// BendrTexturePool.swift — Reusable intermediate texture allocator
// Avoids per-frame MTLTexture allocation overhead during multi-pass rendering

import Metal
import Foundation

/// A pool of reusable Metal textures for intermediate render passes.
/// Created per-render-call and drained afterwards. Textures are recycled
/// between render calls when dimensions match.
final class BendrTexturePool {

    private var available: [MTLTexture] = []
    private var totalPooledBytes: Int = 0
    private let lock = NSLock()
    private var memoryPressureSource: DispatchSourceMemoryPressure?

    private static let maxPooledTextures = 4
    private static let maxPooledBytes = 144 * 1024 * 1024

    init() {
        let source = DispatchSource.makeMemoryPressureSource(
            eventMask: [.warning, .critical],
            queue: .global(qos: .utility)
        )
        source.setEventHandler { [weak self] in
            self?.drain()
        }
        source.resume()
        self.memoryPressureSource = source
    }

    deinit {
        memoryPressureSource?.cancel()
    }

    private static func bytesPerPixel(for format: MTLPixelFormat) -> Int {
        switch format {
        case .rgba16Float: return 8
        case .rgba32Float: return 16
        default: return 4
        }
    }

    private static func estimatedBytes(for texture: MTLTexture) -> Int {
        return texture.width * texture.height * bytesPerPixel(for: texture.pixelFormat)
    }

    /// Acquire a texture matching the given dimensions, format, and required usage flags.
    /// Returns a recycled texture if one matches, otherwise creates a new one.
    func acquire(device: MTLDevice,
                 width: Int,
                 height: Int,
                 format: MTLPixelFormat = .bgra8Unorm,
                 usage: MTLTextureUsage = [.shaderRead, .shaderWrite]) -> MTLTexture? {
        lock.lock()
        defer { lock.unlock() }

        // Look for a matching recycled texture covering required usage flags
        if let idx = available.firstIndex(where: {
            $0.width == width && $0.height == height && $0.pixelFormat == format && $0.usage.isSuperset(of: usage)
        }) {
            let tex = available.remove(at: idx)
            totalPooledBytes = max(0, totalPooledBytes - Self.estimatedBytes(for: tex))
            return tex
        }

        // Create a new texture
        let desc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: format,
            width: width,
            height: height,
            mipmapped: false
        )
        desc.usage = usage
        desc.storageMode = .private  // GPU-only for intermediates
        return device.makeTexture(descriptor: desc)
    }

    /// Acquire a float16 texture (used for HDR intermediates like scan processor accumulation)
    func acquireFloat16(device: MTLDevice, width: Int, height: Int) -> MTLTexture? {
        return acquire(device: device, width: width, height: height,
                       format: .rgba16Float, usage: [.shaderRead, .shaderWrite, .renderTarget])
    }

    /// Return a texture to the pool for reuse, evicting oldest entries to stay within count and byte budgets.
    func release(_ texture: MTLTexture) {
        let texBytes = Self.estimatedBytes(for: texture)
        if texBytes > Self.maxPooledBytes / 2 {
            return
        }
        lock.lock()
        defer { lock.unlock() }
        while !available.isEmpty && (available.count >= Self.maxPooledTextures || totalPooledBytes + texBytes > Self.maxPooledBytes) {
            let oldest = available.removeFirst()
            totalPooledBytes = max(0, totalPooledBytes - Self.estimatedBytes(for: oldest))
        }
        available.append(texture)
        totalPooledBytes += texBytes
    }

    /// Release all pooled textures. Call between render operations
    /// if memory pressure is a concern.
    func drain() {
        lock.lock()
        defer { lock.unlock() }
        available.removeAll()
        totalPooledBytes = 0
    }

    /// Current number of pooled textures
    var count: Int {
        lock.lock()
        defer { lock.unlock() }
        return available.count
    }
}

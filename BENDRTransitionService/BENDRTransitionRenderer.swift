// BENDRTransitionRenderer.swift: Metal compute pipeline runner for BENDR Transition
// Executes single-pass fast path when melt is off, or deterministic ping-pong unroll in one command buffer.

import Foundation
import Metal
import CoreMedia
import FxPlug

enum BENDRTransitionRenderer {

    static func renderSequence(
        destination: FxImageTile,
        pairs: [(FxImageTile, FxImageTile)],
        state: TransitionState,
        renderTime: CMTime
    ) throws {
        guard !pairs.isEmpty else { return }

        guard let context = BendrMetalContext.context(for: destination.deviceRegistryID) else {
            throw BendrError.renderFailed("Unable to obtain Metal context")
        }

        guard let dstTexture = destination.metalTexture(for: context.device) else {
            throw BendrError.textureCreationFailed
        }

        let pipeline = try context.computePipeline(named: "bendrTransition")
        let width = dstTexture.width
        let height = dstTexture.height
        let resVec = SIMD2<Float>(Float(width), Float(height))

        guard let commandBuffer = context.makeCommandBuffer() else {
            throw BendrError.commandBufferFailed
        }

        // Resolve textures up front so one missing historical frame degrades to current/last valid pair
        let lastIdx = pairs.count - 1
        var resolvedPairs: [(MTLTexture, MTLTexture)] = []
        resolvedPairs.reserveCapacity(pairs.count)
        for pair in pairs {
            if let tA = pair.0.metalTexture(for: context.device),
               let tB = pair.1.metalTexture(for: context.device) {
                resolvedPairs.append((tA, tB))
            } else if let prevValid = resolvedPairs.last {
                resolvedPairs.append(prevValid)
            }
        }
        if resolvedPairs.isEmpty {
            throw BendrError.textureCreationFailed
        }

        // Fast path: stateless single-pass directly into destination tile
        if resolvedPairs.count == 1 {
            guard let encoder = commandBuffer.makeComputeCommandEncoder() else {
                throw BendrError.commandBufferFailed
            }

            let (texA, texB) = resolvedPairs[0]
            var p = state.gpu
            p.hasPrev = 0.0
            p.res = resVec

            encoder.setComputePipelineState(pipeline)
            encoder.setTexture(texA, index: 0)
            encoder.setTexture(texB, index: 1)
            encoder.setTexture(texA, index: 2)
            encoder.setTexture(dstTexture, index: 3)
            encoder.setBytes(&p, length: MemoryLayout<TransitionParams>.stride, index: 0)

            BendrRender.dispatch(encoder: encoder, pipeline: pipeline, width: width, height: height)
            encoder.endEncoding()

            commandBuffer.commit()
            commandBuffer.waitUntilCompleted()
            if let err = commandBuffer.error {
                throw BendrError.renderFailed(err.localizedDescription)
            }
            return
        }

        // Multi-frame deterministic unroll using pooled RGBA16F ping-pong textures
        guard let pingTex = context.texturePool.acquireFloat16(device: context.device, width: width, height: height),
              let pongTex = context.texturePool.acquireFloat16(device: context.device, width: width, height: height) else {
            throw BendrError.textureCreationFailed
        }
        defer {
            context.texturePool.release(pingTex)
            context.texturePool.release(pongTex)
        }

        let frameDur = state.frameDurationCMTime
        let startT = state.effectStartCMTime
        let stepLastIdx = resolvedPairs.count - 1

        for s in 0..<resolvedPairs.count {
            guard let encoder = commandBuffer.makeComputeCommandEncoder() else {
                throw BendrError.commandBufferFailed
            }

            let (texA, texB) = resolvedPairs[s]
            let stepsBack = min(lastIdx, stepLastIdx - s)
            var stepCMTime = (stepsBack == 0)
                ? renderTime
                : CMTimeSubtract(renderTime, CMTimeMultiply(frameDur, multiplier: Int32(stepsBack)))
            if state.hasTiming && CMTimeCompare(stepCMTime, startT) < 0 {
                stepCMTime = startT
            }
            let stepSec = CMTimeGetSeconds(stepCMTime)

            var stepParams = state.gpu
            stepParams.abMix = state.resolvedAbMix(atTimeSec: stepSec)
            stepParams.time = Float(stepSec.isFinite ? stepSec : 0.0)
            stepParams.hasPrev = (s == 0) ? 0.0 : 1.0
            stepParams.res = resVec

            let prevTex: MTLTexture = (s == 0) ? texA : ((s % 2 == 1) ? pingTex : pongTex)
            let outTex: MTLTexture = (s == stepLastIdx) ? dstTexture : ((s % 2 == 0) ? pingTex : pongTex)

            encoder.setComputePipelineState(pipeline)
            encoder.setTexture(texA, index: 0)
            encoder.setTexture(texB, index: 1)
            encoder.setTexture(prevTex, index: 2)
            encoder.setTexture(outTex, index: 3)
            encoder.setBytes(&stepParams, length: MemoryLayout<TransitionParams>.stride, index: 0)

            BendrRender.dispatch(encoder: encoder, pipeline: pipeline, width: width, height: height)
            encoder.endEncoding()
        }

        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()

        if let err = commandBuffer.error {
            throw BendrError.renderFailed(err.localizedDescription)
        }
    }
}

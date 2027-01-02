// BENDRTransitionRenderer.swift: Metal compute pipeline runner for BENDR Transition
// Executes single-pass fast path when melt is off, or deterministic ping-pong unroll in one command buffer.

import Foundation
import Metal
import CoreMedia
import FxPlug

enum BENDRTransitionRenderer {

    private struct ResolvedStep {
        let texA: MTLTexture
        let texB: MTLTexture
        let flipYA: Float
        let flipYB: Float
        let time: CMTime
    }

    static func renderSequence(
        destination: FxImageTile,
        steps: [(tileA: FxImageTile?, tileB: FxImageTile?, time: CMTime)],
        state: TransitionState,
        renderTime: CMTime
    ) throws {
        guard !steps.isEmpty else { return }

        guard let context = BendrMetalContext.context(for: destination.deviceRegistryID) else {
            throw BendrError.renderFailed("Unable to obtain Metal context")
        }

        guard let dstTexture = destination.metalTexture(for: context.device),
              let transparentTex = context.transparentBlackTexture() else {
            throw BendrError.textureCreationFailed
        }

        let pipeline = try context.computePipeline(named: "bendrTransition")
        let width = dstTexture.width
        let height = dstTexture.height
        let resVec = SIMD2<Float>(Float(width), Float(height))
        let flipYDst: Float = (destination.imageOrigin == FxImageOrigin.TOP_LEFT) ? 1.0 : 0.0

        // Extract textures and origins independently per channel
        var rawA = [(tex: MTLTexture, flipY: Float)?](repeating: nil, count: steps.count)
        var rawB = [(tex: MTLTexture, flipY: Float)?](repeating: nil, count: steps.count)
        var anyValid = false

        for (i, step) in steps.enumerated() {
            if let tileA = step.tileA, let texA = tileA.metalTexture(for: context.device) {
                rawA[i] = (texA, tileA.imageOrigin == FxImageOrigin.TOP_LEFT ? 1.0 : 0.0)
                anyValid = true
            }
            if let tileB = step.tileB, let texB = tileB.metalTexture(for: context.device) {
                rawB[i] = (texB, tileB.imageOrigin == FxImageOrigin.TOP_LEFT ? 1.0 : 0.0)
                anyValid = true
            }
        }
        guard anyValid else {
            throw BendrError.textureCreationFailed
        }

        let lastIdx = steps.count - 1
        func resolveFallback(in raw: [(tex: MTLTexture, flipY: Float)?], at index: Int) -> (MTLTexture, Float) {
            if let direct = raw[index] {
                return direct
            }
            // Single-clip intro/outro: if the current frame itself is missing, do not pull stale media
            if raw[lastIdx] == nil {
                return (transparentTex, flipYDst)
            }
            // Missing historical step: prefer nearest later valid frame, then nearest earlier valid frame
            if index < lastIdx {
                for j in (index + 1)...lastIdx {
                    if let candidate = raw[j] { return candidate }
                }
            }
            if index > 0 {
                for j in stride(from: index - 1, through: 0, by: -1) {
                    if let candidate = raw[j] { return candidate }
                }
            }
            return (transparentTex, flipYDst)
        }

        var resolvedSteps: [ResolvedStep] = []
        resolvedSteps.reserveCapacity(steps.count)
        for i in 0..<steps.count {
            let (texA, fA) = resolveFallback(in: rawA, at: i)
            let (texB, fB) = resolveFallback(in: rawB, at: i)
            resolvedSteps.append(ResolvedStep(texA: texA, texB: texB, flipYA: fA, flipYB: fB, time: steps[i].time))
        }

        guard let commandBuffer = context.makeCommandBuffer() else {
            throw BendrError.commandBufferFailed
        }

        // Fast path: stateless single-pass directly into destination tile
        if resolvedSteps.count == 1 {
            guard let encoder = commandBuffer.makeComputeCommandEncoder() else {
                throw BendrError.commandBufferFailed
            }

            let step = resolvedSteps[0]
            let stepSec = CMTimeGetSeconds(step.time)
            var p = state.gpu
            if !state.stepAbMix.isEmpty {
                p.abMix = state.stepAbMix[0]
            } else if stepSec.isFinite {
                p.abMix = state.resolvedAbMix(atTimeSec: stepSec)
            }
            p.time = state.localShaderTime(atTimeSec: stepSec.isFinite ? stepSec : CMTimeGetSeconds(renderTime))
            p.flipYDst = flipYDst
            p.flipYA = step.flipYA
            p.flipYB = step.flipYB
            p.flipYPrev = step.flipYA
            p.hasPrev = 0.0
            p.res = resVec

            encoder.setComputePipelineState(pipeline)
            encoder.setTexture(step.texA, index: 0)
            encoder.setTexture(step.texB, index: 1)
            encoder.setTexture(step.texA, index: 2)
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

        let stepLastIdx = resolvedSteps.count - 1
        for s in 0..<resolvedSteps.count {
            guard let encoder = commandBuffer.makeComputeCommandEncoder() else {
                throw BendrError.commandBufferFailed
            }

            let step = resolvedSteps[s]
            let stepSec = CMTimeGetSeconds(step.time)

            var stepParams = state.gpu
            if s < state.stepAbMix.count {
                stepParams.abMix = state.stepAbMix[s]
            } else {
                stepParams.abMix = state.resolvedAbMix(atTimeSec: stepSec)
            }
            stepParams.time = state.localShaderTime(atTimeSec: stepSec)
            stepParams.flipYDst = flipYDst
            stepParams.flipYA = step.flipYA
            stepParams.flipYB = step.flipYB
            stepParams.flipYPrev = (s == 0) ? step.flipYA : flipYDst
            stepParams.hasPrev = (s == 0) ? 0.0 : 1.0
            stepParams.res = resVec

            let prevTex: MTLTexture = (s == 0) ? step.texA : ((s % 2 == 1) ? pingTex : pongTex)
            let outTex: MTLTexture = (s == stepLastIdx) ? dstTexture : ((s % 2 == 0) ? pingTex : pongTex)

            encoder.setComputePipelineState(pipeline)
            encoder.setTexture(step.texA, index: 0)
            encoder.setTexture(step.texB, index: 1)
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

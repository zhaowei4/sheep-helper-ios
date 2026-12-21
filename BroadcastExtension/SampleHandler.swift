// SampleHandler.swift
// ReplayKit Broadcast Upload Extension：接收系统录屏帧 → vImage 缩放到 720 宽 → TCP 发给主 App

import ReplayKit
import CoreMedia
import CoreVideo
import Accelerate
import QuartzCore

final class SampleHandler: RPBroadcastSampleHandler {
    private let sender = FrameSender()
    private let stateLock = NSLock()
    private var lastSentAt: CFTimeInterval = 0
    private let minInterval: CFTimeInterval = 0.18   // ≈5.5 fps，够闭环决策又不压垮扩展内存/CPU
    private let targetWidth = 720

    override func broadcastStarted(withSetupInfo setupInfo: [String: NSObject]?) {
        stateLock.lock()
        lastSentAt = 0
        stateLock.unlock()
        sender.reset()
    }

    override func broadcastPaused() {}

    override func broadcastResumed() {}

    override func broadcastFinished() {
        sender.reset()
    }

    override func processSampleBuffer(_ sampleBuffer: CMSampleBuffer, with sampleBufferType: RPSampleBufferType) {
        guard sampleBufferType == .video else { return }
        let now = CACurrentMediaTime()
        stateLock.lock()
        if now - lastSentAt < minInterval {
            stateLock.unlock()
            return
        }
        lastSentAt = now
        stateLock.unlock()

        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }
        let srcW = CVPixelBufferGetWidth(pixelBuffer)
        let srcH = CVPixelBufferGetHeight(pixelBuffer)
        let srcRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
        guard srcW > 0, srcH > 0, srcRow > 0, let base = CVPixelBufferGetBaseAddress(pixelBuffer) else { return }

        let dstW = min(targetWidth, srcW)
        let dstH = max(1, Int((Double(srcH) * Double(dstW) / Double(srcW)).rounded()))
        var out = [UInt8](repeating: 0, count: dstW * dstH * 4)
        var srcBuf = vImage_Buffer(data: base, height: vImagePixelCount(srcH), width: vImagePixelCount(srcW), rowBytes: srcRow)
        let err: vImage_Error = out.withUnsafeMutableBytes { raw -> vImage_Error in
            guard let p = raw.baseAddress else { return -1 }
            var dstBuf = vImage_Buffer(data: p, height: vImagePixelCount(dstH), width: vImagePixelCount(dstW), rowBytes: dstW * 4)
            return vImageScale_ARGB8888(&srcBuf, &dstBuf, nil, vImage_Flags(kvImageHighQualityResampling))
        }
        guard err == kvImageNoError else { return }
        let ts = UInt64(Date().timeIntervalSince1970 * 1000.0)
        sender.send(width: dstW, height: dstH, timestampMs: ts, bgra: out)
    }
}

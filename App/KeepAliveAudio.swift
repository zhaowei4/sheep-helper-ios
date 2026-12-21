// KeepAliveAudio.swift
// 静音音频后台保活：让 App 切到后台（用户在微信/游戏里）时仍保持运行，
// 以便持续分析录屏帧、刷新悬浮圈牌窗口、执行自动点击。
// 需要 Info.plist 里的 UIBackgroundModes = audio。

import AVFoundation
import Foundation

final class KeepAliveAudio {
    static let shared = KeepAliveAudio()
    private var player: AVAudioPlayer?
    private let lock = NSLock()
    private var active = false

    func setActive(_ on: Bool) {
        lock.lock()
        active = on
        lock.unlock()
        DispatchQueue.main.async {
            if on { self.start() } else { self.stop() }
        }
    }

    private func start() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true)
        if player == nil {
            let data = KeepAliveAudio.silentWav(seconds: 1.0)
            player = try? AVAudioPlayer(data: data)
            player?.numberOfLoops = -1
            player?.volume = 0.0
            player?.prepareToPlay()
        }
        player?.play()
    }

    private func stop() {
        player?.stop()
    }

    /// 生成 1 秒 16-bit 单声道 44.1kHz 的静音 WAV
    static func silentWav(seconds: Double) -> Data {
        let sampleRate = 44100
        let channels = 1
        let bitsPerSample = 16
        let frames = Int(Double(sampleRate) * seconds)
        let dataBytes = frames * channels * bitsPerSample / 8
        var d = Data(capacity: 44 + dataBytes)
        func appendU32(_ v: UInt32) {
            var x = v.littleEndian
            withUnsafeBytes(of: &x) { d.append(contentsOf: $0) }
        }
        func appendU16(_ v: UInt16) {
            var x = v.littleEndian
            withUnsafeBytes(of: &x) { d.append(contentsOf: $0) }
        }
        d.append(contentsOf: Array("RIFF".utf8))
        appendU32(UInt32(36 + dataBytes))
        d.append(contentsOf: Array("WAVE".utf8))
        d.append(contentsOf: Array("fmt ".utf8))
        appendU32(16)
        appendU16(1)
        appendU16(UInt16(channels))
        appendU32(UInt32(sampleRate))
        appendU32(UInt32(sampleRate * channels * bitsPerSample / 8))
        appendU16(UInt16(channels * bitsPerSample / 8))
        appendU16(UInt16(bitsPerSample))
        d.append(contentsOf: Array("data".utf8))
        appendU32(UInt32(dataBytes))
        d.append(Data(count: dataBytes))
        return d
    }
}

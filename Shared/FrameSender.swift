// FrameSender.swift
// 广播扩展 → 主 App 的本机 TCP 帧发送端（BSD socket，非阻塞写，断线自动重连）

import Foundation
import Darwin

final class FrameSender {
    private var fd: Int32 = -1
    private let lock = NSLock()
    private var lastConnectAttempt: CFTimeInterval = 0

    /// 断开并重置（广播开始/结束时调用）
    func reset() {
        lock.lock()
        if fd >= 0 {
            close(fd)
            fd = -1
        }
        lastConnectAttempt = 0
        lock.unlock()
    }

    /// 发送一帧；未连接时每 0.4s 尝试重连一次，连不上就丢帧（不阻塞录屏管线）
    func send(width: Int, height: Int, timestampMs: UInt64, bgra: [UInt8]) {
        lock.lock()
        defer { lock.unlock() }
        if fd < 0 {
            let now = CFAbsoluteTimeGetCurrent()
            if now - lastConnectAttempt < 0.4 { return }
            lastConnectAttempt = now
            fd = FrameSender.connectLoopback(port: FrameProtocol.defaultPort)
            if fd < 0 { return }
        }
        var packet = FrameProtocol.encodeHeader(width: width, height: height, bytesPerRow: width * 4, timestampMs: timestampMs)
        packet.reserveCapacity(packet.count + bgra.count)
        packet.append(contentsOf: bgra)
        if !FrameSender.writeAll(fd: fd, bytes: packet, timeoutMs: 120) {
            close(fd)
            fd = -1
            lastConnectAttempt = 0
        }
    }

    private static func connectLoopback(port: UInt16) -> Int32 {
        let s = socket(AF_INET, SOCK_STREAM, 0)
        if s < 0 { return -1 }
        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = port.bigEndian
        addr.sin_addr = in_addr(s_addr: inet_addr("127.0.0.1"))
        let r: Int32 = withUnsafePointer(to: &addr) { ptr -> Int32 in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                Darwin.connect(s, sa, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        if r != 0 {
            close(s)
            return -1
        }
        let flags = fcntl(s, F_GETFL, 0)
        _ = fcntl(s, F_SETFL, flags | O_NONBLOCK)
        var one: Int32 = 1
        _ = setsockopt(s, IPPROTO_TCP, TCP_NODELAY, &one, socklen_t(MemoryLayout<Int32>.size))
        return s
    }

    private static func writeAll(fd: Int32, bytes: [UInt8], timeoutMs: Int) -> Bool {
        let deadline = CFAbsoluteTimeGetCurrent() + Double(timeoutMs) / 1000.0
        var sent = 0
        let total = bytes.count
        while sent < total {
            let n: Int = bytes.withUnsafeBytes { raw -> Int in
                guard let base = raw.baseAddress else { return -1 }
                return Darwin.send(fd, base.advanced(by: sent), total - sent, 0)
            }
            if n > 0 {
                sent += n
                continue
            }
            if n < 0 {
                if errno == EINTR { continue }
                if errno == EAGAIN || errno == EWOULDBLOCK {
                    if CFAbsoluteTimeGetCurrent() > deadline { return false }
                    usleep(500)
                    continue
                }
                return false
            }
            return false
        }
        return true
    }
}

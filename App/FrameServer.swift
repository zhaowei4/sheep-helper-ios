// FrameServer.swift
// 监听 127.0.0.1:45671，接收广播扩展发来的 BGRA 帧（BSD socket 阻塞读，独立线程）

import Foundation
import Darwin
import SheepCore

final class FrameServer {
    private var listenFD: Int32 = -1
    private var clientFD: Int32 = -1
    private let lock = NSLock()
    private var _latest: RawFrame?
    private var running = false

    var latest: RawFrame? {
        lock.lock()
        defer { lock.unlock() }
        return _latest
    }

    @discardableResult
    func start(port: UInt16 = FrameProtocol.defaultPort) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if listenFD >= 0 { return true }
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        if fd < 0 { return false }
        var one: Int32 = 1
        _ = setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &one, socklen_t(MemoryLayout<Int32>.size))
        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = port.bigEndian
        addr.sin_addr = in_addr(s_addr: inet_addr("127.0.0.1"))
        let br: Int32 = withUnsafePointer(to: &addr) { ptr -> Int32 in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                bind(fd, sa, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        if br != 0 {
            close(fd)
            return false
        }
        if listen(fd, 4) != 0 {
            close(fd)
            return false
        }
        listenFD = fd
        running = true
        let t = Thread { [weak self] in
            self?.acceptLoop()
        }
        t.name = "sheephelper.frameserver.accept"
        t.start()
        return true
    }

    func stop() {
        lock.lock()
        running = false
        if listenFD >= 0 {
            close(listenFD)
            listenFD = -1
        }
        if clientFD >= 0 {
            close(clientFD)
            clientFD = -1
        }
        lock.unlock()
    }

    private func acceptLoop() {
        while true {
            lock.lock()
            let lfd = listenFD
            let alive = running
            lock.unlock()
            if lfd < 0 || !alive { break }
            var caddr = sockaddr_in()
            var clen = socklen_t(MemoryLayout<sockaddr_in>.size)
            let cfd: Int32 = withUnsafeMutablePointer(to: &caddr) { ptr -> Int32 in
                ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                    accept(lfd, sa, &clen)
                }
            }
            if cfd < 0 {
                if errno == EINTR { continue }
                lock.lock()
                let stillRunning = running
                lock.unlock()
                if !stillRunning { break }
                usleep(50_000)
                continue
            }
            lock.lock()
            if clientFD >= 0 {
                close(clientFD)
            }
            clientFD = cfd
            lock.unlock()
            readLoop(fd: cfd)
        }
    }

    private func readLoop(fd: Int32) {
        let headerSize = FrameProtocol.headerSize
        var header = [UInt8](repeating: 0, count: headerSize)
        while true {
            lock.lock()
            let alive = running
            lock.unlock()
            if !alive { break }
            guard FrameServer.readExact(fd: fd, buf: &header, count: headerSize) else { break }
            guard let h = FrameProtocol.decodeHeader(header) else { break }
            guard h.width > 0, h.height > 0, h.width <= FrameProtocol.maxWidth, h.height <= FrameProtocol.maxHeight,
                  h.bytesPerRow >= h.width * 4, h.bytesPerRow <= h.width * 8 else { break }
            let payload = h.bytesPerRow * h.height
            guard payload > 0, payload <= FrameProtocol.maxPayload else { break }
            var body = [UInt8](repeating: 0, count: payload)
            guard FrameServer.readExact(fd: fd, buf: &body, count: payload) else { break }
            let frame: RawFrame
            if h.bytesPerRow == h.width * 4 {
                frame = RawFrame(width: h.width, height: h.height, bgra: body, timestampMs: h.timestampMs)
            } else {
                // 去掉行填充
                var compact = [UInt8](repeating: 0, count: h.width * 4 * h.height)
                let rowBytes = h.width * 4
                for y in 0..<h.height {
                    let src = y * h.bytesPerRow
                    let dst = y * rowBytes
                    compact.replaceSubrange(dst..<(dst + rowBytes), with: body[src..<(src + rowBytes)])
                }
                frame = RawFrame(width: h.width, height: h.height, bgra: compact, timestampMs: h.timestampMs)
            }
            lock.lock()
            _latest = frame
            lock.unlock()
        }
        lock.lock()
        if clientFD == fd { clientFD = -1 }
        lock.unlock()
        close(fd)
    }

    private static func readExact(fd: Int32, buf: inout [UInt8], count: Int) -> Bool {
        var got = 0
        while got < count {
            let n: Int = buf.withUnsafeMutableBytes { raw -> Int in
                guard let base = raw.baseAddress else { return -1 }
                return recv(fd, base.advanced(by: got), count - got, 0)
            }
            if n > 0 {
                got += n
                continue
            }
            if n == 0 { return false }   // 对端关闭
            if errno == EINTR { continue }
            return false
        }
        return true
    }
}

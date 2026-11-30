//
//  CastRelayServer.swift
//  LiveTV
//
//  Created by 10-N3344 on 11/27/26.
//

import Foundation
import Network
import AVFoundation
import GoogleCast
import Darwin

// Chromecast가 직접 받을 수 없는 HLS 스트림(Referer 같은 요청 헤더가 필요한 주소)을
// 폰이 대신 받아서 넘겨 주는 작은 HTTP 서버. 같은 Wi-Fi 안에서만 쓴다.
//
//   Chromecast → http://폰IP:포트/<토큰>/... → 폰이 헤더를 붙여 원본 서버에서 받아 → Chromecast
//
// 재생 목록(m3u8)은 안의 조각·키 주소를 모두 이 서버 주소로 바꿔서 돌려준다.
// Cast 연결이 끝나면 서버를 끄고, 서버가 켜져 있는 동안은 무음 오디오를 재생해 앱이 백그라운드에서 멈추지 않게 한다.
final class CastRelayServer: NSObject {

    static let shared = CastRelayServer()

    enum RelayError: LocalizedError {
        case noNetwork
        case startFailed

        var errorDescription: String? {
            switch self {
            case .noNetwork:
                return "Wi-Fi에 연결되어 있지 않습니다."
            case .startFailed:
                return "Cast 중계 서버를 시작하지 못했습니다."
            }
        }
    }

    private let queue = DispatchQueue(label: "\(Bundle.main.bundleIdentifier ?? "LiveTV").castrelay")
    private let session = URLSession(configuration: .ephemeral)
    private var listener: NWListener?
    private var token = ""
    private var origin = "" // http://폰IP:포트
    private var upstreamPlaylist: URL?
    private var headers: [String: String] = [:]
    private var keepAlivePlayer: AVAudioPlayer?

    private override init() {
        super.init()
        // Cast 연결이 끝나면 화면과 관계없이 서버를 끈다. SDK는 리스너를 약하게 보유하므로 싱글턴이 직접 등록한다.
        GCKCastContext.sharedInstance().sessionManager.add(self)
    }

    // MARK: - 시작과 종료
    // 원본 재생 목록 주소와 필요한 헤더를 받아, Chromecast에 보낼 중계 주소를 돌려준다.
    func start(upstream: String, headers: [String: String]) async throws -> String {
        guard let upstreamUrl = URL(string: upstream) else { throw RelayError.startFailed }
        guard let ip = Self.wifiIPv4Address() else { throw RelayError.noNetwork }

        let port = try await ensureListening()
        queue.sync {
            // 채널을 바꾸면 이전 주소는 쓸 수 없게 토큰을 새로 만든다.
            self.token = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
            self.origin = "http://\(ip):\(port)"
            self.upstreamPlaylist = upstreamUrl
            self.headers = headers
        }
        startKeepAlive()
        let relayUrl = "\(origin)/\(token)/playlist.m3u8"
        DLog("[CAST.RELAY] started origin=\(origin) upstream=\(LogMask.url(upstream)) headers=\(headers.keys.sorted().joined(separator: ","))")
        return relayUrl
    }

    func stop() {
        queue.async {
            self.listener?.cancel()
            self.listener = nil
            self.upstreamPlaylist = nil
            self.token = ""
        }
        DispatchQueue.main.async {
            self.keepAlivePlayer?.stop()
            self.keepAlivePlayer = nil
        }
        DLog("[CAST.RELAY] stopped")
    }

    private func ensureListening() async throws -> UInt16 {
        if let existing = queue.sync(execute: { listener?.port?.rawValue }) {
            return existing
        }
        let newListener: NWListener
        do {
            newListener = try NWListener(using: .tcp)
        } catch {
            DLog("[CAST.RELAY] listener-create-failed error=\(error.localizedDescription)", level: .error)
            throw RelayError.startFailed
        }
        newListener.newConnectionHandler = { [weak self] connection in
            self?.handle(connection)
        }
        return try await withCheckedThrowingContinuation { continuation in
            // 상태 변경이 여러 번 와도 대기를 한 번만 끝낸다. 핸들러는 다른 스레드에서 불리므로 잠금으로 보호한다.
            let resumeOnce = ResumeOnce()
            newListener.stateUpdateHandler = { [weak self] state in
                switch state {
                case .ready:
                    guard resumeOnce.take() else { return }
                    self?.listener = newListener
                    continuation.resume(returning: newListener.port?.rawValue ?? 0)
                case .failed(let error):
                    guard resumeOnce.take() else { return }
                    DLog("[CAST.RELAY] listener-failed error=\(error.localizedDescription)", level: .error)
                    continuation.resume(throwing: RelayError.startFailed)
                default:
                    break
                }
            }
            newListener.start(queue: queue)
        }
    }

    // MARK: - 요청 처리
    private func handle(_ connection: NWConnection) {
        connection.start(queue: queue)
        receive(on: connection, buffer: Data())
    }

    private func receive(on connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 16 * 1024) { [weak self] data, _, isComplete, error in
            guard let self = self else { return }
            var buffer = buffer
            if let data = data { buffer.append(data) }
            if let end = buffer.range(of: Data("\r\n\r\n".utf8)) {
                let head = String(decoding: buffer[..<end.lowerBound], as: UTF8.self)
                self.respond(toRequest: head, on: connection)
            } else if error != nil || isComplete || buffer.count > 32 * 1024 {
                connection.cancel()
            } else {
                self.receive(on: connection, buffer: buffer)
            }
        }
    }

    private func respond(toRequest head: String, on connection: NWConnection) {
        let lines = head.components(separatedBy: "\r\n")
        let requestLine = lines.first?.split(separator: " ").map(String.init) ?? []
        guard requestLine.count >= 2 else {
            send(status: 400, on: connection)
            return
        }
        let method = requestLine[0]
        let path = requestLine[1]

        // 브라우저 기반 수신기의 CORS 확인 요청
        if method == "OPTIONS" {
            send(status: 204, on: connection)
            return
        }
        guard method == "GET" else {
            send(status: 405, on: connection)
            return
        }
        // 토큰이 맞지 않으면 같은 Wi-Fi의 다른 기기가 접근해도 응답하지 않는다.
        let prefix = "/\(token)/"
        guard token.isEmpty == false, path.hasPrefix(prefix) else {
            send(status: 403, on: connection)
            return
        }

        let route = String(path.dropFirst(prefix.count))
        let upstream: URL?
        if route == "playlist.m3u8" {
            upstream = upstreamPlaylist
        } else if route.hasPrefix("p/") {
            upstream = Self.decode(String(route.dropFirst(2)))
        } else {
            upstream = nil
        }
        guard let upstreamUrl = upstream, ["http", "https"].contains(upstreamUrl.scheme?.lowercased() ?? "") else {
            send(status: 404, on: connection)
            return
        }

        var request = URLRequest(url: upstreamUrl)
        request.timeoutInterval = 15
        headers.forEach { request.setValue($1, forHTTPHeaderField: $0) }
        if let range = lines.first(where: { $0.lowercased().hasPrefix("range:") }) {
            request.setValue(range.dropFirst("range:".count).trimmingCharacters(in: .whitespaces), forHTTPHeaderField: "Range")
        }

        session.dataTask(with: request) { [weak self] data, response, error in
            guard let self = self else { return }
            guard let data = data, let http = response as? HTTPURLResponse else {
                DLog("[CAST.RELAY] upstream-failed url=\(LogMask.url(upstreamUrl.absoluteString)) error=\(error?.localizedDescription ?? "")", level: .error)
                self.send(status: 502, on: connection)
                return
            }
            var body = data
            var contentType = http.value(forHTTPHeaderField: "Content-Type") ?? "application/octet-stream"
            // 재생 목록이면 안의 주소를 모두 이 서버 주소로 바꾼다.
            if let text = String(data: data.prefix(16), encoding: .utf8), text.hasPrefix("#EXTM3U"),
               let playlist = String(data: data, encoding: .utf8) {
                body = Data(self.rewrite(playlist: playlist, base: upstreamUrl).utf8)
                contentType = "application/vnd.apple.mpegurl"
            }
            DLog("[CAST.RELAY] served status=\(http.statusCode) type=\(contentType) bytes=\(body.count) url=\(LogMask.url(upstreamUrl.absoluteString))", level: .debug)
            var extra: [String: String] = ["Content-Type": contentType]
            if let contentRange = http.value(forHTTPHeaderField: "Content-Range") {
                extra["Content-Range"] = contentRange
            }
            self.send(status: http.statusCode, headers: extra, body: body, on: connection)
        }.resume()
    }

    private func send(status: Int, headers: [String: String] = [:], body: Data = Data(), on connection: NWConnection) {
        var lines = ["HTTP/1.1 \(status) \(HTTPURLResponse.localizedString(forStatusCode: status))"]
        var all = headers
        all["Content-Length"] = "\(body.count)"
        all["Connection"] = "close"
        // 브라우저 기반 수신기가 받을 수 있도록 CORS를 허용한다.
        all["Access-Control-Allow-Origin"] = "*"
        all["Access-Control-Allow-Methods"] = "GET, OPTIONS"
        all["Access-Control-Allow-Headers"] = "*"
        all["Access-Control-Expose-Headers"] = "Content-Length, Content-Range"
        all.forEach { lines.append("\($0): \($1)") }
        var response = Data((lines.joined(separator: "\r\n") + "\r\n\r\n").utf8)
        response.append(body)
        connection.send(content: response, completion: .contentProcessed { _ in
            connection.cancel()
        })
    }

    // MARK: - 재생 목록 바꾸기
    private func rewrite(playlist: String, base: URL) -> String {
        let uriPattern = try? NSRegularExpression(pattern: "URI=\"([^\"]*)\"")
        return playlist.components(separatedBy: .newlines).map { rawLine -> String in
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard line.isEmpty == false else { return "" }
            if line.hasPrefix("#") {
                // 키·초기화 조각 같은 태그 안의 URI="..."도 바꾼다.
                guard let regex = uriPattern else { return line }
                var result = line
                let matches = regex.matches(in: line, range: NSRange(line.startIndex..., in: line)).reversed()
                for match in matches {
                    guard let whole = Range(match.range, in: result), let value = Range(match.range(at: 1), in: line) else { continue }
                    result.replaceSubrange(whole, with: "URI=\"\(proxied(String(line[value]), base: base))\"")
                }
                return result
            }
            return proxied(line, base: base)
        }.joined(separator: "\n")
    }

    private func proxied(_ reference: String, base: URL) -> String {
        guard let absolute = URL(string: reference, relativeTo: base)?.absoluteURL else { return reference }
        return "\(origin)/\(token)/p/\(Self.encode(absolute.absoluteString))"
    }

    private static func encode(_ text: String) -> String {
        return Data(text.utf8).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private static func decode(_ text: String) -> URL? {
        var base64 = text.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while base64.count % 4 != 0 { base64 += "=" }
        guard let data = Data(base64Encoded: base64), let string = String(data: data, encoding: .utf8) else { return nil }
        return URL(string: string)
    }

    // MARK: - 백그라운드 유지
    // 서버가 켜져 있는 동안 무음을 반복 재생해, 화면을 끄거나 다른 앱을 써도 iOS가 앱을 멈추지 않게 한다. (UIBackgroundModes = audio)
    private func startKeepAlive() {
        DispatchQueue.main.async {
            guard self.keepAlivePlayer == nil else { return }
            do {
                // 다른 앱의 소리를 끊지 않도록 섞어서 재생한다.
                let session = AVAudioSession.sharedInstance()
                try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
                try session.setActive(true)
                let player = try AVAudioPlayer(data: Self.silentWav())
                player.numberOfLoops = -1
                player.volume = 0
                player.prepareToPlay()
                player.play()
                self.keepAlivePlayer = player
                DLog("[CAST.RELAY] keepalive-started")
            } catch {
                DLog("[CAST.RELAY] keepalive-failed error=\(error.localizedDescription)", level: .error)
            }
        }
    }

    // 1초짜리 무음 WAV(8kHz, 모노, 16비트)
    private static func silentWav() -> Data {
        let sampleRate: UInt32 = 8000
        let dataSize = sampleRate * 2
        var data = Data()
        func append32(_ value: UInt32) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        func append16(_ value: UInt16) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        data.append(Data("RIFF".utf8))
        append32(36 + dataSize)
        data.append(Data("WAVEfmt ".utf8))
        append32(16)
        append16(1) // PCM
        append16(1) // 모노
        append32(sampleRate)
        append32(sampleRate * 2)
        append16(2)
        append16(16)
        data.append(Data("data".utf8))
        append32(dataSize)
        data.append(Data(count: Int(dataSize)))
        return data
    }

    // MARK: - 네트워크
    // Wi-Fi(en0)의 IPv4 주소. Chromecast가 접속할 폰 주소다.
    private static func wifiIPv4Address() -> String? {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0, let first = list else { return nil }
        defer { freeifaddrs(list) }
        for pointer in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let interface = pointer.pointee
            guard let address = interface.ifa_addr, address.pointee.sa_family == UInt8(AF_INET),
                  String(cString: interface.ifa_name) == "en0" else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            getnameinfo(address, socklen_t(address.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST)
            return String(cString: host)
        }
        return nil
    }
}

// 한 번만 true를 돌려주는 잠금 보호 플래그
private final class ResumeOnce: @unchecked Sendable {
    private let lock = NSLock()
    private var isTaken = false

    func take() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if isTaken { return false }
        isTaken = true
        return true
    }
}

// MARK: - GCKSessionManagerListener
extension CastRelayServer: GCKSessionManagerListener {

    func sessionManager(_ sessionManager: GCKSessionManager, didEnd session: GCKSession, withError error: Error?) {
        stop()
    }

    func sessionManager(_ sessionManager: GCKSessionManager, didFailToStart session: GCKSession, withError error: Error) {
        stop()
    }
}

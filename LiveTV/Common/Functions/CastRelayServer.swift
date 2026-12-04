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

    // 조각 미리 받기: 재생이 끊기지 않도록 지금 요청된 조각 뒤의 조각 몇 개를 먼저 받아 둔다. 모두 queue에서만 다룬다.
    private struct CachedSegment {
        var status: Int
        var contentType: String
        var data: Data
    }
    private var segmentOrder: [String] = [] // 최근 재생 목록의 조각 주소(원본) 순서
    private var segmentIndex: [String: Int] = [:]
    private var cache: [String: CachedSegment] = [:]
    private var cacheOrder: [String] = []
    private var inFlight = Set<String>() // 미리 받는 중인 조각
    private var pending: [String: [NWConnection]] = [:] // 미리 받는 중인 조각을 기다리는 요청
    // 설정(CastRelaySettings)에서 바꾼 값을 다음 요청부터 쓴다.
    private var prefetchCount: Int { return CastRelaySettings.prefetchCount }
    private var cacheLimit: Int { return CastRelaySettings.prefetchCount + 6 }

    // Cast 재생 상태 기록용
    private var lastPlayerState = -1
    private var bufferingCount = 0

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
        // token과 origin은 queue에서 바뀌므로, 바꾼 값을 같은 자리에서 꺼내 쓴다.
        // 두 곳에서 동시에 start()를 불러도 문자열을 읽는 중에 쓰는 일이 없도록 queue 밖에서는 읽지 않는다.
        let (currentOrigin, currentToken) = queue.sync { () -> (String, String) in
            // 채널을 바꾸면 이전 주소는 쓸 수 없게 토큰을 새로 만든다.
            self.token = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
            self.origin = "http://\(ip):\(port)"
            self.upstreamPlaylist = upstreamUrl
            self.headers = headers
            self.resetSegmentCache()
            return (self.origin, self.token)
        }
        if CastRelaySettings.keepsAliveInBackground {
            startKeepAlive()
        }
        let relayUrl = "\(currentOrigin)/\(currentToken)/playlist.m3u8"
        DLog("[CAST.RELAY] started origin=\(currentOrigin) upstream=\(LogMask.url(upstream)) headers=\(headers.keys.sorted().joined(separator: ","))")
#if DEVELOP
        // Chromecast 없이도 중계가 되는지 폰 자신에게서 확인한다. 같은 Wi-Fi의 Mac에서 아래 주소를 열어 볼 수도 있다.
        DLog("[CAST.RELAY] test-url=\(relayUrl)")
        Task { await selfTest(port: port, token: currentToken, origin: currentOrigin) }
#endif
        return relayUrl
    }

#if DEVELOP
    // 폰 자신(127.0.0.1)으로 중계 주소에 접속해 재생 목록과 첫 조각을 받아 본다. 원본 서버에서 헤더를 붙여 받고,
    // 재생 목록 안의 조각 주소가 이 서버 주소로 바뀌었는지 확인한다.
    private func selfTest(port: UInt16, token: String, origin: String) async {
        let local = "http://127.0.0.1:\(port)"
        guard let playlistUrl = URL(string: "\(local)/\(token)/playlist.m3u8") else { return }
        do {
            let (data, response) = try await URLSession.shared.data(from: playlistUrl)
            let http = response as? HTTPURLResponse
            let lines = String(decoding: data, as: UTF8.self).split(whereSeparator: \.isNewline).map(String.init)
            let uris = lines.filter { $0.hasPrefix("#") == false }
            let isRewritten = uris.first?.hasPrefix(origin) ?? false
            DLog("[CAST.RELAY] selftest playlist status=\(http?.statusCode ?? 0) type=\(http?.value(forHTTPHeaderField: "Content-Type") ?? "") uris=\(uris.count) rewritten=\(isRewritten)")
            guard let first = uris.first, let segmentUrl = URL(string: first.replacingOccurrences(of: origin, with: local)) else { return }
            let (segment, segmentResponse) = try await URLSession.shared.data(from: segmentUrl)
            let segmentHttp = segmentResponse as? HTTPURLResponse
            DLog("[CAST.RELAY] selftest segment status=\(segmentHttp?.statusCode ?? 0) type=\(segmentHttp?.value(forHTTPHeaderField: "Content-Type") ?? "") bytes=\(segment.count)")
        } catch {
            DLog("[CAST.RELAY] selftest failed error=\(error.localizedDescription)", level: .error)
        }
    }
#endif

    // 중계 서버를 켜고, 연결된 Cast 기기에 HLS 영상을 보낸다. 연결된 기기가 없으면 서버만 켜 둔다.
    // 스포츠 채널(라이브)과 VOD(끝이 있는 영상)가 함께 쓴다.
    // Cast SDK(GCKRemoteMediaClient)는 메인 스레드에서만 부를 수 있다. start()를 기다린 뒤에는 다른 스레드로 돌아올 수 있으므로
    // 이 함수 전체를 메인에서 실행한다(start()는 자체로 다른 스레드에서 돈다).
    @MainActor
    func cast(url: String, title: String, headers: [String: String], isLive: Bool) async throws {
        let relayUrl = try await start(upstream: url, headers: headers)
        guard let mediaUrl = URL(string: relayUrl) else { throw RelayError.startFailed }

        let metadata = GCKMediaMetadata(metadataType: .movie)
        metadata.setString(title, forKey: kGCKMetadataKeyTitle)

        let mediaInfoBuilder = GCKMediaInformationBuilder(contentURL: mediaUrl)
        mediaInfoBuilder.streamType = isLive ? .live : .buffered
        mediaInfoBuilder.contentType = "application/x-mpegURL"
        mediaInfoBuilder.metadata = metadata

        let loadRequestBuilder = GCKMediaLoadRequestDataBuilder()
        loadRequestBuilder.mediaInformation = mediaInfoBuilder.build()
        loadRequestBuilder.autoplay = true

        guard let client = GCKCastContext.sharedInstance().sessionManager.currentSession?.remoteMediaClient else {
            DLog("[CAST.RELAY] cast skipped reason=no-session")
            return
        }
        // 재생 상태 변화(버퍼링, 끝, 오류)를 [CAST.STATE] 로그로 남긴다.
        client.remove(self)
        client.add(self)
        lastPlayerState = -1
        bufferingCount = 0
        client.loadMedia(with: loadRequestBuilder.build())
        DLog("[CAST.RELAY] cast loaded isLive=\(isLive) title=\(title)")
    }

    // 설정 화면에 보여 줄 현재 상태. 서버가 켜져 있는지와 접속 포트다.
    var isRunning: Bool {
        return queue.sync { listener != nil }
    }

    var listeningPort: UInt16? {
        return queue.sync { listener?.port?.rawValue }
    }

    // Chromecast가 접속할 폰의 Wi-Fi 주소. Wi-Fi에 연결되어 있지 않으면 nil이다.
    static var wifiAddress: String? {
        return wifiIPv4Address()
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

        let range = lines.first(where: { $0.lowercased().hasPrefix("range:") })
            .map { String($0.dropFirst("range:".count)).trimmingCharacters(in: .whitespaces) }
        serve(upstreamUrl, range: range, on: connection)
    }

    // 요청된 주소를 돌려준다. 미리 받아 둔 조각이 있으면 바로, 받는 중이면 끝나기를 기다렸다가, 없으면 원본에서 받는다.
    private func serve(_ upstreamUrl: URL, range: String?, on connection: NWConnection) {
        let key = upstreamUrl.absoluteString
        if range == nil, segmentIndex[key] != nil {
            if let cached = cache.removeValue(forKey: key) {
                cacheOrder.removeAll { $0 == key }
                DLog("[CAST.RELAY] served-cached bytes=\(cached.data.count) url=\(LogMask.url(key))", level: .debug)
                send(status: cached.status, headers: ["Content-Type": cached.contentType], body: cached.data, on: connection)
                prefetch(after: key)
                return
            }
            if inFlight.contains(key) {
                pending[key, default: []].append(connection)
                return
            }
        }
        fetchUpstream(upstreamUrl, range: range, on: connection)
    }

    private func makeRequest(_ url: URL, range: String?) -> URLRequest {
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        headers.forEach { request.setValue($1, forHTTPHeaderField: $0) }
        if let range = range {
            request.setValue(range, forHTTPHeaderField: "Range")
        }
        return request
    }

    private func fetchUpstream(_ upstreamUrl: URL, range: String?, on connection: NWConnection) {
        let key = upstreamUrl.absoluteString
        let started = Date()
        session.dataTask(with: makeRequest(upstreamUrl, range: range)) { [weak self] data, response, error in
            guard let self = self else { return }
            self.queue.async {
                guard let data = data, let http = response as? HTTPURLResponse else {
                    DLog("[CAST.RELAY] upstream-failed url=\(LogMask.url(key)) error=\(error?.localizedDescription ?? "")", level: .error)
                    self.send(status: 502, on: connection)
                    return
                }
                let upstreamMs = Int(Date().timeIntervalSince(started) * 1000)
                var body = data
                var contentType = http.value(forHTTPHeaderField: "Content-Type") ?? "application/octet-stream"
                // 재생 목록이면 안의 주소를 모두 이 서버 주소로 바꾼다.
                if let text = String(data: data.prefix(16), encoding: .utf8), text.hasPrefix("#EXTM3U"),
                   let playlist = String(data: data, encoding: .utf8) {
                    body = Data(self.rewrite(playlist: playlist, base: upstreamUrl).utf8)
                    contentType = "application/vnd.apple.mpegurl"
                }
                // upstreamMs가 길면 원본 서버나 폰의 인터넷이 느린 것이다.
                DLog("[CAST.RELAY] served status=\(http.statusCode) type=\(contentType) bytes=\(body.count) upstreamMs=\(upstreamMs) url=\(LogMask.url(key))", level: .debug)
                var extra: [String: String] = ["Content-Type": contentType]
                if let contentRange = http.value(forHTTPHeaderField: "Content-Range") {
                    extra["Content-Range"] = contentRange
                }
                self.send(status: http.statusCode, headers: extra, body: body, on: connection)
                if range == nil, self.segmentIndex[key] != nil {
                    self.prefetch(after: key)
                }
            }
        }.resume()
    }

    // MARK: - 조각 미리 받기
    private func resetSegmentCache() {
        segmentOrder = []
        segmentIndex = [:]
        cache = [:]
        cacheOrder = []
        pending = [:]
    }

    // 방금 요청된 조각 뒤의 조각 몇 개를 미리 받아 둔다. 플레이어가 순서대로 요청하므로 다음 요청이 바로 처리된다.
    private func prefetch(after key: String) {
        guard prefetchCount > 0, let index = segmentIndex[key], index + 1 < segmentOrder.count else { return }
        let end = min(index + prefetchCount, segmentOrder.count - 1)
        for next in segmentOrder[(index + 1)...end] {
            guard cache[next] == nil, inFlight.contains(next) == false,
                  let url = URL(string: next), ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { continue }
            inFlight.insert(next)
            let started = Date()
            session.dataTask(with: makeRequest(url, range: nil)) { [weak self] data, response, _ in
                guard let self = self else { return }
                self.queue.async {
                    self.inFlight.remove(next)
                    let waiting = self.pending.removeValue(forKey: next) ?? []
                    guard let data = data, let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                        // 미리 받기에 실패했으면 기다리던 요청은 일반 요청으로 다시 받는다.
                        waiting.forEach { self.fetchUpstream(url, range: nil, on: $0) }
                        return
                    }
                    let segment = CachedSegment(status: 200,
                                                contentType: http.value(forHTTPHeaderField: "Content-Type") ?? "application/octet-stream",
                                                data: data)
                    DLog("[CAST.RELAY] prefetched bytes=\(data.count) upstreamMs=\(Int(Date().timeIntervalSince(started) * 1000)) waiting=\(waiting.count) url=\(LogMask.url(next))", level: .debug)
                    if waiting.isEmpty {
                        self.storeCache(next, segment)
                    } else {
                        waiting.forEach {
                            self.send(status: segment.status, headers: ["Content-Type": segment.contentType], body: segment.data, on: $0)
                        }
                        self.prefetch(after: next)
                    }
                }
            }.resume()
        }
    }

    private func storeCache(_ key: String, _ segment: CachedSegment) {
        cache[key] = segment
        cacheOrder.append(key)
        // 메모리를 아끼려고 오래된 것부터 버린다.
        while cacheOrder.count > cacheLimit {
            let oldest = cacheOrder.removeFirst()
            cache.removeValue(forKey: oldest)
        }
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
        var segments: [String] = []
        let rewritten = playlist.components(separatedBy: .newlines).map { rawLine -> String in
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
            if let absolute = URL(string: line, relativeTo: base)?.absoluteURL.absoluteString {
                segments.append(absolute)
            }
            return proxied(line, base: base)
        }.joined(separator: "\n")

        // 조각이 있는 재생 목록이면 순서를 기억해 미리 받기에 쓴다(새 재생 목록이 오면 바뀐다).
        if playlist.contains("#EXTINF") {
            var index: [String: Int] = [:]
            for (offset, segment) in segments.enumerated() where index[segment] == nil {
                index[segment] = offset
            }
            segmentOrder = segments
            segmentIndex = index
        }
        return rewritten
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

// MARK: - GCKRemoteMediaClientListener
extension CastRelayServer: GCKRemoteMediaClientListener {

    // 재생 상태가 바뀔 때만 남긴다. state: 1 idle, 2 playing, 3 paused, 4 buffering, 5 loading.
    // idle일 때 idleReason: 1 finished, 2 cancelled, 3 interrupted, 4 error.
    // 버퍼링 횟수가 많으면 중계가 느린 것이고, idleReason 4면 수신기가 영상을 받지 못해 멈춘 것이다.
    func remoteMediaClient(_ client: GCKRemoteMediaClient, didUpdate mediaStatus: GCKMediaStatus?) {
        guard let status = mediaStatus else { return }
        let state = Int(status.playerState.rawValue)
        guard state != lastPlayerState else { return }
        lastPlayerState = state
        if state == 4 { bufferingCount += 1 }
        DLog("[CAST.STATE] state=\(state) idleReason=\(status.idleReason.rawValue) bufferingCount=\(bufferingCount) position=\(Int(client.approximateStreamPosition()))")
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

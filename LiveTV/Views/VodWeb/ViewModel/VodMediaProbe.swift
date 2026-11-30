//
//  VodMediaProbe.swift
//  LiveTV
//
//  Created by 10-N3344 on 11/27/26.
//

#if DEVELOP
import Foundation

// 감지한 영상 주소를 앱이 직접 받아 보고, 네이티브 재생(AVPlayer)과 Cast가 가능한지 가리는 정보를 [VOD.PROBE] 로그로 남긴다.
// 개발용(DEVELOP) 임시 확인 코드다. 방향이 정해지면 지운다. 토큰은 LogMask로 가리고, 키는 길이만 남긴다.
// 쿠키 없는 임시 세션으로 요청하므로 Chromecast처럼 헤더와 쿠키 없이 받을 수 있는지도 같이 보인다.
enum VodMediaProbe {

    private struct Result {
        var status: Int
        var contentType: String
        var allowOrigin: String
        var data: Data
    }

    private static let session = URLSession(configuration: .ephemeral)
    private static let userAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"

    // MARK: - 진입점
    static func run(media: [VodMediaModel]) async {
        DLog("[VOD.PROBE] start candidates=\(media.count)")

        // 재생 목록: sid가 붙은 xhr-manifest가 플레이어가 실제로 요청한 주소다.
        let manifest = media.last(where: { $0.kind == "xhr-manifest" }) ?? media.last(where: { $0.kind == "hls-loadSource" })
        if let manifest = manifest {
            // 플레이어가 속한 프레임(bunny-video.com)이 보내는 Referer·Origin을 흉내 낸다.
            await probePlaylist(label: "manifest", urlString: manifest.url, referer: LogMask.origin(manifest.frameUrl) + "/")
        } else {
            DLog("[VOD.PROBE] manifest not-detected (영상을 재생한 뒤 다시 점검하세요)", level: .error)
        }

        // Cast용 주소: Chromecast는 헤더 없이 받으므로 Referer 없이 확인한다.
        if let cast = media.last(where: { $0.url.contains("cast=") }) {
            await probePlaylist(label: "cast", urlString: cast.url, referer: nil)
        } else {
            DLog("[VOD.PROBE] cast not-detected")
        }
        DLog("[VOD.PROBE] end")
    }

    // MARK: - 재생 목록
    private static func probePlaylist(label: String, urlString: String, referer: String?) async {
        DLog("[VOD.PROBE] \(label) url=\(LogMask.url(urlString)) referer=\(referer ?? "none")")

        // 같은 주소를 헤더 있음/없음으로 받아 비교한다. 둘 다 실패하면 토큰이 한 번만 유효하거나 이미 만료된 것이다.
        let withHeader = await fetch(urlString, referer: referer)
        log(label, "playlist(with-header)", withHeader)
        if referer != nil {
            let withoutHeader = await fetch(urlString, referer: nil)
            log(label, "playlist(no-header)", withoutHeader)
        }

        guard let result = withHeader, result.status == 200 else { return }
        let text = String(decoding: result.data, as: UTF8.self)
        await analyze(label: label, text: text, base: urlString, referer: referer, depth: 0)
    }

    private static func analyze(label: String, text: String, base: String, referer: String?, depth: Int) async {
        let lines = text.split(whereSeparator: \.isNewline).map { String($0).trimmingCharacters(in: .whitespaces) }.filter { $0.isEmpty == false }
        guard lines.first?.hasPrefix("#EXTM3U") == true else {
            DLog("[VOD.PROBE] \(label) not-m3u8 firstLine=\(lines.first.map { String($0.prefix(12)) } ?? "")", level: .error)
            return
        }

        let tags = Set(lines.filter { $0.hasPrefix("#") }.map { $0.split(separator: ":").first.map(String.init) ?? $0 })
        let uris = lines.filter { $0.hasPrefix("#") == false }
        let isMaster = lines.contains { $0.hasPrefix("#EXT-X-STREAM-INF") }
        DLog("[VOD.PROBE] \(label) playlist type=\(isMaster ? "master" : "media") lines=\(lines.count) uris=\(uris.count) endlist=\(tags.contains("#EXT-X-ENDLIST")) tags=\(tags.sorted().joined(separator: ","))")

        // 마스터 목록이면 첫 화질 목록을 한 번 더 따라간다.
        if isMaster {
            guard depth == 0, let first = uris.first, let variantUrl = resolve(first, base: base) else { return }
            DLog("[VOD.PROBE] \(label) variant first=\(LogMask.url(variantUrl)) count=\(uris.count)")
            let result = await fetch(variantUrl, referer: referer)
            log(label, "variant", result)
            if let result = result, result.status == 200 {
                await analyze(label: label, text: String(decoding: result.data, as: UTF8.self), base: variantUrl, referer: referer, depth: 1)
            }
            return
        }

        // 암호화: 키 요청 주소가 JS가 붙인 값 없이 받아지는지가 네이티브 재생의 핵심이다.
        for line in lines where line.hasPrefix("#EXT-X-KEY") {
            let method = capture(line, pattern: "METHOD=([^,]+)") ?? "?"
            let hasIV = line.contains("IV=")
            if let uri = capture(line, pattern: "URI=\"([^\"]+)\""), let keyUrl = resolve(uri, base: base) {
                DLog("[VOD.PROBE] \(label) key method=\(method) iv=\(hasIV) uri=\(LogMask.url(keyUrl))")
                await probeKey(label: label, urlString: keyUrl, referer: referer)
            } else {
                DLog("[VOD.PROBE] \(label) key method=\(method) iv=\(hasIV) uri=none")
            }
        }

        // 조각: 이름은 .gif지만 실제 내용이 무엇인지, 도메인이 어떻게 바뀌는지 본다.
        let segmentHosts = uris.prefix(5).compactMap { resolve($0, base: base).flatMap { URL(string: $0)?.host } }
        DLog("[VOD.PROBE] \(label) segments count=\(uris.count) hosts(first5)=\(segmentHosts.joined(separator: ","))")
        if let first = uris.first, let segmentUrl = resolve(first, base: base) {
            await probeSegment(label: label, urlString: segmentUrl, referer: referer)
        }
    }

    // MARK: - 키·조각
    private static func probeKey(label: String, urlString: String, referer: String?) async {
        let withHeader = await fetch(urlString, referer: referer)
        log(label, "key(with-header)", withHeader, showLength: true)
        if referer != nil {
            let withoutHeader = await fetch(urlString, referer: nil)
            log(label, "key(no-header)", withoutHeader, showLength: true)
        }
    }

    private static func probeSegment(label: String, urlString: String, referer: String?) async {
        let withHeader = await fetchHead(urlString, referer: referer)
        DLog("[VOD.PROBE] \(label) segment(with-header) url=\(LogMask.url(urlString)) \(describe(withHeader))")
        if referer != nil {
            let withoutHeader = await fetchHead(urlString, referer: nil)
            DLog("[VOD.PROBE] \(label) segment(no-header) \(describe(withoutHeader))")
        }
    }

    // MARK: - 요청
    private static func makeRequest(_ urlString: String, referer: String?) -> URLRequest? {
        guard let url = URL(string: urlString) else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        if let referer = referer {
            request.setValue(referer, forHTTPHeaderField: "Referer")
            request.setValue(LogMask.origin(referer), forHTTPHeaderField: "Origin")
        }
        return request
    }

    private static func fetch(_ urlString: String, referer: String?) async -> Result? {
        guard let request = makeRequest(urlString, referer: referer) else { return nil }
        do {
            let (data, response) = try await session.data(for: request)
            let http = response as? HTTPURLResponse
            return Result(status: http?.statusCode ?? 0,
                          contentType: http?.value(forHTTPHeaderField: "Content-Type") ?? "",
                          allowOrigin: http?.value(forHTTPHeaderField: "Access-Control-Allow-Origin") ?? "",
                          data: data)
        } catch {
            DLog("[VOD.PROBE] request-failed url=\(LogMask.url(urlString)) error=\(error.localizedDescription)", level: .error)
            return nil
        }
    }

    // 조각은 앞 16바이트만 읽고 끊는다.
    private static func fetchHead(_ urlString: String, referer: String?) async -> (status: Int, contentType: String, head: [UInt8])? {
        guard let request = makeRequest(urlString, referer: referer) else { return nil }
        do {
            let (bytes, response) = try await session.bytes(for: request)
            let http = response as? HTTPURLResponse
            var head: [UInt8] = []
            for try await byte in bytes {
                head.append(byte)
                if head.count >= 16 { break }
            }
            return (http?.statusCode ?? 0, http?.value(forHTTPHeaderField: "Content-Type") ?? "", head)
        } catch {
            DLog("[VOD.PROBE] request-failed url=\(LogMask.url(urlString)) error=\(error.localizedDescription)", level: .error)
            return nil
        }
    }

    // MARK: - 도우미
    private static func log(_ label: String, _ name: String, _ result: Result?, showLength: Bool = false) {
        guard let result = result else {
            DLog("[VOD.PROBE] \(label) \(name) no-response", level: .error)
            return
        }
        // CORS 허용 여부(acao)는 Chromecast 수신기가 받으려면 필요하다. 키 내용은 남기지 않고 길이만 남긴다.
        DLog("[VOD.PROBE] \(label) \(name) status=\(result.status) type=\(result.contentType) acao=\(result.allowOrigin.isEmpty ? "none" : result.allowOrigin) bytes=\(result.data.count)\(showLength ? " (AES-128 키는 16)" : "")")
    }

    private static func describe(_ result: (status: Int, contentType: String, head: [UInt8])?) -> String {
        guard let result = result else { return "no-response" }
        return "status=\(result.status) type=\(result.contentType) signature=\(signature(result.head))"
    }

    // 파일 앞부분으로 실제 형식을 짐작한다. 이름이 .gif여도 MPEG-TS(0x47)나 fMP4일 수 있다.
    private static func signature(_ head: [UInt8]) -> String {
        guard head.isEmpty == false else { return "empty" }
        if head.first == 0x47 { return "mpeg-ts" }
        let text = String(decoding: head.prefix(6), as: UTF8.self)
        if text.hasPrefix("GIF8") { return "gif" }
        if head.count >= 8, ["ftyp", "styp", "moof"].contains(String(decoding: head[4..<8], as: UTF8.self)) { return "fmp4" }
        return "unknown(" + head.prefix(4).map { String(format: "%02x", $0) }.joined() + ")"
    }

    private static func resolve(_ reference: String, base: String) -> String? {
        guard let baseUrl = URL(string: base) else { return nil }
        return URL(string: reference, relativeTo: baseUrl)?.absoluteURL.absoluteString
    }

    private static func capture(_ text: String, pattern: String) -> String? {
        guard let range = text.range(of: pattern, options: .regularExpression) else { return nil }
        let matched = String(text[range])
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: matched, range: NSRange(matched.startIndex..., in: matched)),
              match.numberOfRanges > 1, let valueRange = Range(match.range(at: 1), in: matched) else { return nil }
        return String(matched[valueRange])
    }
}
#endif

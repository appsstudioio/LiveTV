//
//  SportsListViewModel.swift
//  LiveTV
//
//  Created by 10-N3344 on 11/26/26.
//

import Foundation
import Combine

final class SportsListViewModel: BaseViewModel {

    struct State {
        var updateUI = PassthroughSubject<(Void), Never>()
    }

    // MARK: - variables
    var state = State()
    // 선택한 종목의 경기만 담는다.
    private(set) var listData: [SportsMatchModel] = []
    private(set) var selectedCategory: SportsCategory = .soccer
    private var allMatches: [SportsMatchModel] = []

    // 웹뷰와 같은 모바일 User-Agent를 쓴다.
    private let userAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"
}

// MARK: - 목록
extension SportsListViewModel {

    func setListData(_ matches: [SportsMatchModel]) {
        self.allMatches = matches
        self.listData = matches.filter { $0.category == selectedCategory }
        state.updateUI.send()
    }

    func changeCategory(_ category: SportsCategory) {
        guard selectedCategory != category else { return }
        self.selectedCategory = category
        self.listData = allMatches.filter { $0.category == category }
        state.updateUI.send()
    }

    // iframe 주소는 broad.php를 열 때마다 새로 읽어 온 값을 받는다.
    func fetchList(iframeUrl: String) async throws -> SportsListPage {
        let html = try await fetchHtml(urlString: iframeUrl, referer: pageReferer)
        return try parseList(html)
    }

    func parseList(_ html: String) throws -> SportsListPage {
        let doc: Document = try SwiftSoup.parse(html)

        guard let configText = try doc.select("script#broadcast-config").first()?.data(),
              let configData = configText.data(using: .utf8),
              let config = try JSONSerialization.jsonObject(with: configData) as? [String: Any],
              let viewUrl = config["viewUrl"] as? String,
              let embedToken = config["embedToken"] as? String else {
            throw SportsListError.parseFailed
        }

        var onAir: [SportsMatchModel] = []
        var waiting: [SportsMatchModel] = []
        var addedChannels = Set<String>()

        for row in try doc.select("tr[data-media-row]").array() {
            guard let category = try SportsCategory(rawValue: row.attr("data-category")) else { continue }

            let time = try row.select("td.media-time").text()
            let league = try row.select("td.media-league").text()
            let teamNames = try row.select("span.team-title > span").array().map { try $0.text() }
            let title = try (teamNames.isEmpty ? row.select("td.media-title").text() : teamNames.joined(separator: " "))
            guard title.isEmpty == false else { continue }

            // 채널 번호는 live + 숫자만 받는다. 방송 전인 경기는 버튼이 없다.
            var channel: String?
            if let value = try row.select("button[data-channel]").first()?.attr("data-channel"),
               value.range(of: "^live\\d{1,6}$", options: .regularExpression) != nil {
                channel = value
            }

            if let channel = channel {
                // 같은 채널이 두 번 나오면 한 번만 보여 준다.
                guard addedChannels.insert(channel).inserted else { continue }
                onAir.append(.init(category: category, time: time, league: league, title: title, channel: channel))
            } else {
                waiting.append(.init(category: category, time: time, league: league, title: title, channel: nil))
            }
        }

        // 볼 수 있는 경기를 위에, 방송 전 경기를 아래에 둔다.
        return SportsListPage(matches: onAir + waiting, viewUrl: viewUrl, embedToken: embedToken)
    }
}

// MARK: - 재생 주소
extension SportsListViewModel {

    // 채널을 선택할 때마다 목록 페이지에서 토큰을 새로 받고, 재생 페이지에서 스트림 주소를 새로 읽는다.
    // 페이지는 WebRTC 주소만 쓰지만 같은 경로의 HLS(m3u8)를 AVPlayer로 재생한다.
    func resolveStream(channel: String, iframeUrl: String) async throws -> (url: String, headers: [String: String]) {
        let page = try await fetchList(iframeUrl: iframeUrl)
        let streamReferer = originOf(iframeUrl)

        guard var components = URLComponents(string: page.viewUrl) else { throw SportsListError.invalidUrl }
        components.queryItems = [
            URLQueryItem(name: "ch", value: channel),
            URLQueryItem(name: "mode", value: "single"),
            URLQueryItem(name: "slot", value: "1"),
            URLQueryItem(name: "embed_token", value: page.embedToken)
        ]
        guard let viewUrl = components.url?.absoluteString else { throw SportsListError.invalidUrl }

        let html = try await fetchHtml(urlString: viewUrl, referer: streamReferer)
        guard let streamUrl = extractStreamUrl(html) else { throw SportsListError.streamNotFound }
        return (streamUrl, ["Referer": streamReferer])
    }

    func extractStreamUrl(_ html: String) -> String? {
        // 페이지가 HLS 주소를 직접 주면 그대로 쓴다.
        if let range = html.range(of: "https?://[^\"'\\s\\\\]+\\.m3u8[^\"'\\s\\\\]*", options: .regularExpression) {
            return String(html[range])
        }
        // webrtc://호스트/경로?쿼리 → https://호스트/경로.m3u8?쿼리
        guard let range = html.range(of: "webrtc://[^\"'\\s\\\\]+", options: .regularExpression) else { return nil }
        let webrtcUrl = String(html[range]).replacingOccurrences(of: "webrtc://", with: "")
        let parts = webrtcUrl.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
        guard let path = parts.first, path.isEmpty == false else { return nil }
        let query = parts.count > 1 ? "?" + parts[1] : ""
        return "https://" + path + ".m3u8" + query
    }
}

// MARK: - 요청
extension SportsListViewModel {

    // 목록 서버는 사이트(broad.php)가 iframe으로 불러올 때의 Referer만 받는다.
    private var pageReferer: String {
        return BaseHostUrlDefine.sportsHostURL + "/"
    }

    private func originOf(_ urlString: String) -> String {
        guard let url = URL(string: urlString), let scheme = url.scheme, let host = url.host else { return urlString }
        return "\(scheme)://\(host)/"
    }

    private func fetchHtml(urlString: String, referer: String) async throws -> String {
        guard let url = URL(string: urlString) else { throw SportsListError.invalidUrl }
        var request = URLRequest(url: url)
        request.timeoutInterval = 10
        // 주소와 토큰이 매번 바뀌므로 캐시를 쓰지 않는다.
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue(referer, forHTTPHeaderField: "Referer")

        let (data, response) = try await URLSession.shared.data(for: request)
        if let httpResponse = response as? HTTPURLResponse, (200...299).contains(httpResponse.statusCode) == false {
            throw SportsListError.badResponse(httpResponse.statusCode)
        }
        return String(decoding: data, as: UTF8.self)
    }
}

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

    // 웹뷰의 iframe에 그려진 목록 화면(HTML)에서 경기를 읽는다.
    func parseList(_ html: String) throws -> [SportsMatchModel] {
        let doc: Document = try SwiftSoup.parse(html)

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

        guard onAir.isEmpty == false || waiting.isEmpty == false else { throw SportsListError.parseFailed }
        // 볼 수 있는 경기를 위에, 방송 전 경기를 아래에 둔다.
        return onAir + waiting
    }
}

// MARK: - 재생 주소
extension SportsListViewModel {

    // 플레이어 프레임에서 읽은 주소를 HLS(m3u8) 주소로 바꾼다.
    // 사이트 플레이어는 WebRTC 주소만 쓰지만, 같은 경로의 HLS를 AVPlayer로 재생한다.
    func extractStreamUrl(_ text: String) -> String? {
        // 이미 HLS 주소면 그대로 쓴다.
        if let range = text.range(of: "https?://[^\"'\\s\\\\]+\\.m3u8[^\"'\\s\\\\]*", options: .regularExpression) {
            return String(text[range])
        }
        // webrtc://호스트/경로?쿼리 → https://호스트/경로.m3u8?쿼리
        guard let range = text.range(of: "webrtc://[^\"'\\s\\\\]+", options: .regularExpression) else { return nil }
        let webrtcUrl = String(text[range]).replacingOccurrences(of: "webrtc://", with: "")
        let parts = webrtcUrl.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
        guard let path = parts.first, path.isEmpty == false else { return nil }
        let query = parts.count > 1 ? "?" + parts[1] : ""
        return "https://" + path + ".m3u8" + query
    }
}

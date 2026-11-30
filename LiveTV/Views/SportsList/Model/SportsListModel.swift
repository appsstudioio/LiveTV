//
//  SportsListModel.swift
//  LiveTV
//
//  Created by 10-N3344 on 11/26/26.
//

import Foundation

// 스포츠 종목. rawValue는 목록 HTML의 data-category 값이다.
enum SportsCategory: String, CaseIterable {
    case soccer = "1"
    case basketball = "2"

    var title: String {
        switch self {
        case .soccer:
            return "축구"
        case .basketball:
            return "농구"
        }
    }

    // 종목을 한눈에 알아보도록 칩과 경기 줄에 함께 쓰는 SF Symbol
    var symbolName: String {
        switch self {
        case .soccer:
            return "soccerball"
        case .basketball:
            return "basketball"
        }
    }
}

// 스포츠 채널 목록의 경기 한 줄
struct SportsMatchModel {
    var category: SportsCategory
    var time: String // 시작 시간 (예: 19:00)
    var league: String // 리그 이름 (예: ACL2)
    var title: String // 경기명 (예: 팀A vs 팀B)
    var channel: String? // 방송 채널 번호(예: live600). 방송 전인 경기는 없다.

    var isOnAir: Bool {
        return channel != nil
    }
}

enum SportsListError: LocalizedError {
    case invalidUrl
    case invalidHost
    case parseFailed
    case streamNotFound
    case timeout

    var errorDescription: String? {
        switch self {
        case .invalidUrl:
            return "잘못된 주소입니다."
        case .invalidHost:
            return "스포츠 채널 서버 주소가 설정되지 않았습니다. SPORTS_BASE_URL 설정을 확인해 주세요."
        case .parseFailed:
            return "경기 목록을 읽지 못했습니다."
        case .streamNotFound:
            return "재생 가능한 영상을 찾지 못했습니다."
        case .timeout:
            return "사이트 응답이 없습니다."
        }
    }
}

// 사이트 화면(WKWebView)의 모든 프레임에 넣는 읽기 스크립트.
// 사이트는 목록 서버를 iframe 안에서만 열리게 막아 두었다. 그래서 주소를 앱이 직접 받지 않고,
// 사이트를 정상으로 열어 iframe 안에 그려진 목록과 플레이어 화면을 읽는다.
enum SportsWebScript {
    static let handlerName = "sportsFrameHandler"

    // iframe 안에서만 실행한다. 목록 화면이 나타나면 HTML을, 플레이어 화면에 영상 주소가 나타나면 그 주소를 앱에 보낸다.
    // 목록 서버는 처음에 확인용 빈 페이지를 보여 주고 곧 실제 목록으로 바꾸므로, 몇 초 동안 반복해서 확인한다.
    static let readFrames = #"""
    (function () {
        if (window === window.top || window.__sportsScan) { return; }
        window.__sportsScan = true;
        var sentList = false;
        var sentStream = false;
        function send(body) {
            try { window.webkit.messageHandlers.sportsFrameHandler.postMessage(body); } catch (e) {}
        }
        function scan() {
            var html = document.documentElement ? document.documentElement.outerHTML : '';
            if (!sentList && document.querySelector('tr[data-media-row]')) {
                sentList = true;
                send({ kind: 'list', html: html, frame: location.href });
            }
            if (!sentStream) {
                var match = html.match(/webrtc:\/\/[^"'\s\\]+/) || html.match(/https?:\/\/[^"'\s\\]+\.m3u8[^"'\s\\]*/);
                if (match) {
                    sentStream = true;
                    send({ kind: 'stream', url: match[0], frame: location.href });
                }
            }
            return sentList || sentStream;
        }
        var tries = 0;
        var timer = setInterval(function () {
            tries++;
            if (scan() || tries > 60) { clearInterval(timer); }
        }, 500);
    })();
    """#

    // 목록 프레임에서 실행해 채널 버튼을 누른다. 사이트 스크립트가 그 안에 플레이어 프레임을 만든다.
    static let clickChannel = """
    var button = document.querySelector('button[data-action="select-channel"][data-channel="' + channel + '"]');
    if (!button) { return 'no-button'; }
    button.click();
    return 'clicked';
    """
}

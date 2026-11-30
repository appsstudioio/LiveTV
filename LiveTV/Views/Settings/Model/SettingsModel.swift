//
//  SettingsModel.swift
//  LiveTV
//
//  Created by 10-N3344 on 11/27/26.
//

import Foundation

enum SettingsSection: Int, CaseIterable {
    case vod
    case info

    var title: String {
        switch self {
        case .vod:
            return "VOD 채널"
        case .info:
            return "앱 정보"
        }
    }

    var footer: String? {
        switch self {
        case .vod:
            return "VOD 채널의 홈 주소입니다. 도메인이 바뀌면 새 주소를 입력하세요."
        case .info:
            return nil
        }
    }

    var rows: [SettingsRow] {
        switch self {
        case .vod:
            return [.vodBaseUrl, .vodReset]
        case .info:
            return [.appVersion]
        }
    }
}

enum SettingsRow {
    case vodBaseUrl // VOD URL
    case vodReset // VOD URL을 처음 값으로 되돌리기
    case appVersion

    var title: String {
        switch self {
        case .vodBaseUrl:
            return "VOD URL"
        case .vodReset:
            return "기본값으로 되돌리기"
        case .appVersion:
            return "버전"
        }
    }
}

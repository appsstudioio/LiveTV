//
//  SettingsModel.swift
//  LiveTV
//
//  Created by 10-N3344 on 11/27/26.
//

import Foundation

enum SettingsSection: Int, CaseIterable {
    case vod
    case relay
    case log
    case info

    var title: String {
        switch self {
        case .vod:
            return "VOD 채널"
        case .relay:
            return "Cast 중계 서버"
        case .log:
            return "로그"
        case .info:
            return "앱 정보"
        }
    }

    var footer: String? {
        switch self {
        case .vod:
            return "VOD 채널의 홈 주소입니다. 도메인이 바뀌면 새 주소를 입력하세요."
        case .relay:
            return "Cast로 보낼 때 폰이 영상을 대신 받아서 넘겨 주는 서버입니다. 미리 받는 조각이 많을수록 끊김이 줄지만 데이터와 메모리를 더 씁니다. 백그라운드 유지는 화면을 꺼도 중계가 이어지게 무음을 재생합니다. 바꾼 값은 다음 Cast부터 적용됩니다."
        case .log:
            return "오류와 Cast·VOD 동작이 파일로 쌓입니다(30일, 최대 50MB). 문제가 생기면 날짜별 로그에서 복사하거나 공유해 전달하세요. 삭제는 로그 보기에서 합니다."
        case .info:
            return nil
        }
    }

    var rows: [SettingsRow] {
        switch self {
        case .vod:
            return [.vodBaseUrl, .vodReset]
        case .relay:
            return [.relayStatus, .relayAddress, .relayPrefetch, .relayKeepAlive]
        case .log:
            return [.logEnabled, .logView]
        case .info:
            return [.appVersion]
        }
    }
}

enum SettingsRow {
    case vodBaseUrl // VOD URL
    case vodReset // VOD URL을 처음 값으로 되돌리기
    case relayStatus // 중계 서버 상태(읽기 전용)
    case relayAddress // 폰의 Wi-Fi 주소와 포트(읽기 전용)
    case relayPrefetch // 미리 받을 조각 수
    case relayKeepAlive // 백그라운드 유지(무음 재생)
    case logEnabled // 파일 로그 기록
    case logView // 로그 보기(날짜별 목록, 삭제 포함)
    case appVersion

    var title: String {
        switch self {
        case .vodBaseUrl:
            return "VOD URL"
        case .vodReset:
            return "기본값으로 되돌리기"
        case .relayStatus:
            return "중계 서버"
        case .relayAddress:
            return "주소"
        case .relayPrefetch:
            return "미리 받을 조각"
        case .relayKeepAlive:
            return "백그라운드 유지"
        case .logEnabled:
            return "로그 기록"
        case .logView:
            return "로그 보기"
        case .appVersion:
            return "버전"
        }
    }

    // 오른쪽에 스위치를 두는 행
    var isSwitch: Bool {
        return self == .relayKeepAlive || self == .logEnabled
    }

    // 눌러도 아무 일이 없는 행
    var isReadOnly: Bool {
        return self == .relayStatus || self == .relayAddress || self == .appVersion || isSwitch
    }

    var isDestructive: Bool {
        return self == .vodReset
    }
}

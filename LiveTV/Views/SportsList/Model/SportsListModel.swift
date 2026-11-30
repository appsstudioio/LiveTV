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

// 목록 페이지에서 읽어 온 값. 채널을 선택할 때 같은 페이지의 토큰이 필요하다.
struct SportsListPage {
    var matches: [SportsMatchModel]
    var viewUrl: String // 채널 하나를 재생하는 페이지 주소
    var embedToken: String // 재생 페이지 요청에 붙이는 토큰
}

enum SportsListError: LocalizedError {
    case invalidUrl
    case invalidHost
    case badResponse(Int)
    case parseFailed
    case streamNotFound
    case timeout

    var errorDescription: String? {
        switch self {
        case .invalidUrl:
            return "잘못된 주소입니다."
        case .invalidHost:
            return "스포츠 채널 서버 주소가 설정되지 않았습니다. SPORTS_BASE_URL 설정을 확인해 주세요."
        case .badResponse(let statusCode):
            return "서버 응답 오류입니다. (\(statusCode))"
        case .parseFailed:
            return "경기 목록을 읽지 못했습니다."
        case .streamNotFound:
            return "재생 가능한 영상을 찾지 못했습니다."
        case .timeout:
            return "사이트 응답이 없습니다."
        }
    }
}

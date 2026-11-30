//
//  BaseModel.swift
//  LiveTV
//
//  Created by 10-N3344 on 10/17/24.
//
import Foundation

// MARK: - 공통 API Model
public struct BaseResponseModel: Codable {
    var result: String?
    var error: String?
}


// NotificationCenter Name
enum NotificationList {
    case showChannelLoad // 채널 보기
    case showSportsChannelLoad // 스포츠 채널 보기
    case changedVodBaseUrl // VOD 기본 URL 변경
}

extension NotificationList {
    var name: NSNotification.Name {
        switch self {
        case .showChannelLoad:
            return NSNotification.Name(rawValue: "ShowChannelLoad")
        case .showSportsChannelLoad:
            return NSNotification.Name(rawValue: "ShowSportsChannelLoad")
        case .changedVodBaseUrl:
            return NSNotification.Name(rawValue: "ChangedVodBaseUrl")
        }
    }
}

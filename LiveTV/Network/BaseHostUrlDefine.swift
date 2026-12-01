//
//  BaseHostUrlDefine.swift
//  LiveTV
//
//  Created by 10-N3344 on 2023/09/05.
//

import Foundation

public class BaseHostUrlDefine {
    static var hostURL: String {
        return Bundle.getInfoPlistValue(forKey: .baseURL)
    }

    // 스포츠 채널 서버. CommonUtils의 키 목록에 없어 키 이름으로 읽는다(Info.plist SportsBaseURL = xcconfig SPORTS_BASE_URL).
    // xcconfig의 이스케이프(\/\/)를 지우는 처리가 getInfoPlistValue 안에 있으므로 Bundle을 직접 읽지 않는다.
    static var sportsHostURL: String {
        return Bundle.getInfoPlistValue(forKeyString: "SportsBaseURL")
    }

    // VOD 채널의 기본 URL(홈 경로 포함). 사용자가 설정에서 바꾸면 UserDefaults 값을 쓴다(VodSettings).
    static var vodBaseURL: String {
        return Bundle.getInfoPlistValue(forKeyString: "VodBaseURL")
    }
}

enum BaseUrlPathDefine {
    case tvList
    case radioList
    case sportsList
}

extension BaseUrlPathDefine {
    var url: String {
        let host = BaseHostUrlDefine.hostURL
        switch self {
        case .tvList:
            return host + "/index.php"
        case .radioList:
            return host + "/index3.php"
        case .sportsList:
            return BaseHostUrlDefine.sportsHostURL + "/broad.php"
        }
    }
}

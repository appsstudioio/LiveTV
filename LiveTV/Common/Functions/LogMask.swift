//
//  LogMask.swift
//  LiveTV
//
//  Created by 10-N3344 on 11/27/26.
//

import Foundation

// 로그와 화면에 주소를 보여 줄 때 토큰이 드러나지 않게 가린다.
// 로그 메시지는 "[영역.기능] 이벤트 key=value" 형식으로 DLog에 남긴다. 예: DLog("[VOD.WEB] nav-start url=\(LogMask.url(text))")
enum LogMask {
    // 쿼리 값은 길이만 남긴다. 예: https://host/path?t(10)&sig(64)
    static func url(_ text: String) -> String {
        guard let components = URLComponents(string: text), let host = components.host else { return text }
        let query = components.queryItems?.map { "\($0.name)(\(($0.value ?? "").count))" }.joined(separator: "&") ?? ""
        return (components.scheme ?? "") + "://" + host + components.path + (query.isEmpty ? "" : "?" + query)
    }

    static func origin(_ text: String) -> String {
        guard let url = URL(string: text), let scheme = url.scheme, let host = url.host else { return text }
        return "\(scheme)://\(host)"
    }
}

//
//  VodSettings.swift
//  LiveTV
//
//  Created by 10-N3344 on 11/27/26.
//

import Foundation

// VOD 채널 설정. 저장하는 값은 기본 URL 하나뿐이다(예: https://tvwiki67.net/popular).
// VOD 화면은 이 주소를 홈으로 열고, 주소창에 입력한 "/경로"는 이 주소의 호스트에 붙인다.
enum VodSettings {

    // 호스트만 저장하던 이전 키("vod.host")와 구분해서, 저장한 값이 홈 경로 없이 쓰이지 않게 한다.
    private static let baseUrlKey = "vod.url"

    static var baseUrl: String {
        return UserDefaults.standard.string(forKey: baseUrlKey) ?? defaultBaseUrl
    }

    static var defaultBaseUrl: String {
        return BaseHostUrlDefine.vodBaseURL
    }

    static var isCustomized: Bool {
        return UserDefaults.standard.string(forKey: baseUrlKey) != nil
    }

    // 기본 URL의 스킴과 호스트(예: https://tvwiki67.net). "/경로" 입력을 붙일 때 쓴다.
    static var origin: String {
        return originOf(baseUrl) ?? baseUrl
    }

    // "tvwiki67.net/popular"처럼 스킴이 없으면 https를 붙이고, 해시(#...)는 지운다.
    // 경로가 없으면 호스트만 남긴다.
    static func normalizedBaseUrl(_ input: String) -> String? {
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.isEmpty == false else { return nil }
        if text.contains("://") == false {
            text = "https://" + text
        }
        guard var components = URLComponents(string: text),
              let scheme = components.scheme?.lowercased(), ["http", "https"].contains(scheme),
              let host = components.host, host.isEmpty == false else { return nil }
        components.scheme = scheme
        components.fragment = nil
        if components.path == "/" {
            components.path = ""
        }
        return components.string
    }

    // 올바른 주소면 저장하고 VOD 화면에 알린다.
    @discardableResult
    static func saveBaseUrl(_ input: String) -> Bool {
        guard let normalized = normalizedBaseUrl(input) else {
            DLog("[APP.SETTINGS] vod-url-save-failed reason=invalid input=\(LogMask.url(input))", level: .error)
            return false
        }
        UserDefaults.standard.set(normalized, forKey: baseUrlKey)
        DLog("[APP.SETTINGS] vod-url-saved value=\(normalized)")
        NotificationCenter.default.post(name: NotificationList.changedVodBaseUrl.name, object: nil)
        return true
    }

    static func reset() {
        UserDefaults.standard.removeObject(forKey: baseUrlKey)
        DLog("[APP.SETTINGS] vod-url-reset value=\(defaultBaseUrl)")
        NotificationCenter.default.post(name: NotificationList.changedVodBaseUrl.name, object: nil)
    }

    private static func originOf(_ text: String) -> String? {
        guard let url = URL(string: text), let scheme = url.scheme, let host = url.host else { return nil }
        let port = url.port.map { ":\($0)" } ?? ""
        return "\(scheme)://\(host)\(port)"
    }
}

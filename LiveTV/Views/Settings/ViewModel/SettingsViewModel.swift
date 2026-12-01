//
//  SettingsViewModel.swift
//  LiveTV
//
//  Created by 10-N3344 on 11/27/26.
//

import Foundation
import Combine

final class SettingsViewModel: BaseViewModel {

    struct State {
        var updateUI = PassthroughSubject<(Void), Never>()
    }

    // MARK: - variables
    var state = State()
    let sections = SettingsSection.allCases
}

extension SettingsViewModel {

    // 행 오른쪽(또는 아래)에 보여 줄 값
    func value(for row: SettingsRow) -> String? {
        switch row {
        case .vodBaseUrl:
            return VodSettings.baseUrl
        case .vodReset:
            return VodSettings.isCustomized ? "처음 값: \(VodSettings.defaultBaseUrl)" : "지금 처음 값을 쓰고 있습니다."
        case .relayStatus:
            return CastRelayServer.shared.isRunning ? "켜짐" : "꺼짐"
        case .relayAddress:
            return relayAddressText
        case .relayPrefetch:
            return prefetchTitle(CastRelaySettings.prefetchCount)
        case .relayKeepAlive, .logEnabled:
            return nil
        case .logView:
            return logSizeText
        case .appVersion:
            let info = Bundle.main.infoDictionary
            let version = info?["CFBundleShortVersionString"] as? String ?? ""
            let build = info?["CFBundleVersion"] as? String ?? ""
            return "\(version) (\(build))"
        }
    }

    // 폰의 Wi-Fi 주소. 서버가 켜져 있으면 접속 포트도 함께 보여 준다.
    private var relayAddressText: String {
        guard let address = CastRelayServer.wifiAddress else { return "Wi-Fi에 연결되어 있지 않음" }
        if CastRelayServer.shared.isRunning, let port = CastRelayServer.shared.listeningPort {
            return "\(address):\(port)"
        }
        return address
    }

    // 상태·주소 행 왼쪽에 보여 줄 아이콘과 색
    func icon(for row: SettingsRow) -> (name: String, color: ComponentColor)? {
        switch row {
        case .relayStatus:
            return CastRelayServer.shared.isRunning ? ("antenna.radiowaves.left.and.right", .success) : ("antenna.radiowaves.left.and.right.slash", .contentTertiary)
        case .relayAddress:
            return CastRelayServer.wifiAddress != nil ? ("wifi", .success) : ("wifi.slash", .error)
        default:
            return nil
        }
    }

    func prefetchTitle(_ count: Int) -> String {
        return count == 0 ? "사용 안 함" : "\(count)개"
    }

    private var logSizeText: String {
        let size = AppLogStore.totalSize
        return size == 0 ? "쌓인 로그 없음" : ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file)
    }

    // MARK: - 스위치
    func isOn(_ row: SettingsRow) -> Bool {
        switch row {
        case .relayKeepAlive:
            return CastRelaySettings.keepsAliveInBackground
        case .logEnabled:
            return AppLogStore.isEnabled
        default:
            return false
        }
    }

    func setOn(_ isOn: Bool, for row: SettingsRow) {
        switch row {
        case .relayKeepAlive:
            CastRelaySettings.keepsAliveInBackground = isOn
            DLog("[APP.SETTINGS] relay-keepalive value=\(isOn)")
        case .logEnabled:
            // 끄기 전에 남겨 두어야 꺼졌다는 기록이 파일에 남는다.
            DLog("[APP.SETTINGS] file-log value=\(isOn)")
            AppLogStore.isEnabled = isOn
        default:
            break
        }
    }

    // MARK: - 값 바꾸기
    // 올바른 주소면 저장하고, 아니면 false를 돌려준다.
    func saveVodBaseUrl(_ input: String) -> Bool {
        let isSaved = VodSettings.saveBaseUrl(input)
        if isSaved {
            state.updateUI.send()
        }
        return isSaved
    }

    func resetVodBaseUrl() {
        VodSettings.reset()
        state.updateUI.send()
    }

    func savePrefetchCount(_ count: Int) {
        CastRelaySettings.prefetchCount = count
        DLog("[APP.SETTINGS] relay-prefetch value=\(count)")
        state.updateUI.send()
    }
}

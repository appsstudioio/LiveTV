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
        case .appVersion:
            let info = Bundle.main.infoDictionary
            let version = info?["CFBundleShortVersionString"] as? String ?? ""
            let build = info?["CFBundleVersion"] as? String ?? ""
            return "\(version) (\(build))"
        }
    }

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
}

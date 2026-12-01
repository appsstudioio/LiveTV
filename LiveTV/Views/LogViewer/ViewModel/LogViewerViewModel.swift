//
//  LogViewerViewModel.swift
//  LiveTV
//
//  Created by 10-N3344 on 12/1/26.
//

import Foundation
import Combine

// 날짜별 로그 목록
final class LogViewerViewModel: BaseViewModel {

    struct State {
        var updateUI = PassthroughSubject<(Void), Never>()
    }

    // MARK: - variables
    var state = State()
    private(set) var items: [LogDayItem] = []
}

extension LogViewerViewModel {

    // 파일을 읽는 동안 화면이 멈추지 않도록 백그라운드에서 읽고, 끝나면 화면에 알린다.
    func reload() {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let loaded = AppLogStore.days().map { LogDayItem(day: $0, count: AppLogStore.entryCount(of: $0)) }
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.items = loaded
                self.state.updateUI.send()
            }
        }
    }

    // 날짜 하나의 로그를 지운다.
    func delete(at index: Int) {
        guard items.indices.contains(index) else { return }
        AppLogStore.clear(day: items[index].day)
        items.remove(at: index)
        state.updateUI.send()
    }

    func deleteAll() {
        AppLogStore.clearAll()
        items = []
        state.updateUI.send()
    }
}

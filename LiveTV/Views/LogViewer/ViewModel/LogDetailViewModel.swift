//
//  LogDetailViewModel.swift
//  LiveTV
//
//  Created by 10-N3344 on 12/1/26.
//

import Foundation
import Combine

// 날짜 하나의 로그 상세
final class LogDetailViewModel: BaseViewModel {

    struct State {
        var updateUI = PassthroughSubject<(Void), Never>()
    }

    // MARK: - variables
    var state = State()
    let day: AppLogStore.Day
    private(set) var filter: LogFilter = .all
    private(set) var text = ""
    private(set) var entryCount = 0
    private var entries: [AppLogStore.Entry] = []

    init(day: AppLogStore.Day) {
        self.day = day
        super.init()
    }
}

extension LogDetailViewModel {

    // 파일을 읽는 동안 화면이 멈추지 않도록 백그라운드에서 읽고, 끝나면 화면에 알린다.
    func reload() {
        let day = self.day
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let loaded = AppLogStore.entries(of: day)
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.entries = loaded
                self.applyFilter()
            }
        }
    }

    func changeFilter(_ filter: LogFilter) {
        guard self.filter != filter else { return }
        self.filter = filter
        applyFilter()
    }

    private func applyFilter() {
        let filtered = entries.filter { filter.matches($0) }
        entryCount = filtered.count
        // 복사·공유로 전달할 때 어느 날짜의 로그인지 알 수 있게 머리글을 붙인다.
        let header = "[LiveTV 로그 \(day.date) · \(filter.title)]"
        text = filtered.isEmpty ? "" : header + "\n\n" + filtered.map { $0.displayText }.joined(separator: "\n\n")
        state.updateUI.send()
    }
}

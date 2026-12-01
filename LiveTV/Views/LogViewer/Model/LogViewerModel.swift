//
//  LogViewerModel.swift
//  LiveTV
//
//  Created by 10-N3344 on 12/1/26.
//

import Foundation

// 로그 목록의 날짜 한 줄
struct LogDayItem {
    var day: AppLogStore.Day
    var count: Int // 그날 쌓인 로그 수

    var date: String {
        return day.date
    }

    // 예: "42건 · 128 KB"
    var summary: String {
        return "\(count)건 · " + ByteCountFormatter.string(fromByteCount: Int64(day.size), countStyle: .file)
    }
}

// 로그 상세 화면에서 고르는 종류
enum LogFilter: Int, CaseIterable {
    case all
    case cast
    case error

    var title: String {
        switch self {
        case .all:
            return "전체"
        case .cast:
            return "Cast"
        case .error:
            return "오류"
        }
    }

    func matches(_ entry: AppLogStore.Entry) -> Bool {
        switch self {
        case .all:
            return true
        case .cast:
            return entry.message.contains("[CAST.") || entry.message.contains("[VOD.CAST]")
        case .error:
            return entry.level == "error"
        }
    }
}

//
//  AppLogStore.swift
//  LiveTV
//
//  Created by 10-N3344 on 12/1/26.
//

import Foundation

// 앱 안에 쌓이는 파일 로그를 읽고 지우는 도우미.
// 파일은 CommonUtils의 DebugLoggerManager가 Documents/Logs에 쓴다(하루 단위 파일, 30일, 최대 50MB, 디스크 여유 1GB 미만이면 중단).
// DLog가 오류와 "[영역.기능]" 태그가 붙은 로그를 모든 빌드에서 이 파일에 남긴다.
enum AppLogStore {

    // 파일 하나의 로그 한 건
    struct Entry {
        var time: String // HH:mm:ss
        var level: String // info, error 등
        var message: String
        var source: String // 파일명:줄

        var displayText: String {
            return "\(time) [\(level)] \(message)" + (source.isEmpty ? "" : " (\(source))")
        }
    }

    // 날짜 하나의 로그. 파일 하나가 512KB를 넘으면 같은 날짜에 파일이 여러 개가 된다(yyyy-MM-dd_NN.log).
    struct Day {
        var date: String // yyyy-MM-dd
        var files: [URL]
        var size: Int
    }

    private static let enabledKey = "log.fileEnabled"
    // 날짜 하나에서 읽는 최대 로그 수. 너무 큰 날도 화면이 멈추지 않게 한다.
    private static let maxEntries = 3000

    // 설정에서 끌 수 있다. 기본은 켜짐이다.
    static var isEnabled: Bool {
        get { return UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: enabledKey) }
    }

    static var directory: URL {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return documents.appendingPathComponent("Logs", isDirectory: true)
    }

    private static func logFiles() -> [URL] {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "log" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    private static func size(of file: URL) -> Int {
        return (try? FileManager.default.attributesOfItem(atPath: file.path)[.size]) as? Int ?? 0
    }

    static var totalSize: Int {
        return logFiles().reduce(0) { $0 + size(of: $1) }
    }

    // 날짜별 로그 목록. 최신 날짜가 앞에 온다.
    static func days() -> [Day] {
        var grouped: [String: Day] = [:]
        for file in logFiles() {
            // 파일 이름 앞 10글자가 날짜(yyyy-MM-dd)다.
            let name = file.lastPathComponent
            guard name.count >= 10 else { continue }
            let date = String(name.prefix(10))
            var day = grouped[date] ?? Day(date: date, files: [], size: 0)
            day.files.append(file)
            day.size += size(of: file)
            grouped[date] = day
        }
        return grouped.values.sorted { $0.date > $1.date }
    }

    // 날짜 하나의 로그를 오래된 것부터 읽는다.
    static func entries(of day: Day) -> [Entry] {
        var result: [Entry] = []
        for file in day.files {
            guard let text = try? String(contentsOf: file, encoding: .utf8) else { continue }
            result.append(contentsOf: parse(text))
        }
        return Array(result.suffix(maxEntries))
    }

    // 목록에 보여 줄 로그 수. 내용을 풀어 읽지 않고 한 건의 첫 줄만 센다.
    static func entryCount(of day: Day) -> Int {
        var count = 0
        for file in day.files {
            guard let text = try? String(contentsOf: file, encoding: .utf8) else { continue }
            for line in text.components(separatedBy: .newlines) where parseHeader(line) != nil {
                count += 1
            }
        }
        return count
    }

    // 파일 한 건은 "[HH:mm:ss] [level] 메시지" 줄로 시작하고, 이어서 "↪ File:", "↪ Func: ..., Line: N", "↪ Params:" 줄이 온다.
    private static func parse(_ text: String) -> [Entry] {
        var entries: [Entry] = []
        var current: Entry?
        var fileName = ""
        var lineNumber = ""

        func finish() {
            guard var entry = current else { return }
            if fileName.isEmpty == false {
                entry.source = lineNumber.isEmpty ? fileName : "\(fileName):\(lineNumber)"
            }
            entries.append(entry)
        }

        for rawLine in text.components(separatedBy: .newlines) {
            if let header = parseHeader(rawLine) {
                finish()
                current = Entry(time: header.time, level: header.level, message: header.message, source: "")
                fileName = ""
                lineNumber = ""
            } else if rawLine.hasPrefix("↪ File: ") {
                fileName = String(rawLine.dropFirst("↪ File: ".count))
            } else if rawLine.hasPrefix("↪ Func: ") {
                if let range = rawLine.range(of: "Line: ") {
                    lineNumber = String(rawLine[range.upperBound...])
                }
            } else if rawLine.hasPrefix("↪ Params:") {
                continue
            } else if rawLine.isEmpty == false, current != nil {
                // 여러 줄 메시지의 이어지는 줄
                current?.message += "\n" + rawLine
            }
        }
        finish()
        return entries
    }

    private static func parseHeader(_ line: String) -> (time: String, level: String, message: String)? {
        // 예: [14:03:21] [info] [CAST.RELAY] started ...
        guard line.hasPrefix("["), line.count > 12 else { return nil }
        let chars = Array(line)
        guard chars[9] == "]", chars[3] == ":", chars[6] == ":" else { return nil }
        let time = String(chars[1..<9])
        let rest = String(chars[11...])
        guard rest.hasPrefix("["), let close = rest.firstIndex(of: "]") else { return nil }
        let level = String(rest[rest.index(after: rest.startIndex)..<close])
        let message = String(rest[rest.index(after: close)...]).trimmingCharacters(in: .whitespaces)
        return (time, level, message)
    }

    // 날짜 하나의 로그 파일을 지운다. 폴더는 DebugLoggerManager가 계속 쓰므로 남겨 둔다.
    static func clear(day: Day) {
        for file in day.files {
            try? FileManager.default.removeItem(at: file)
        }
    }

    static func clearAll() {
        for file in logFiles() {
            try? FileManager.default.removeItem(at: file)
        }
        try? FileManager.default.removeItem(at: directory.appendingPathComponent("logs.zip"))
    }
}

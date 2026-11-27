import Foundation
import AppKit
import SwiftUI

@MainActor
final class SearchService: ObservableObject {
    @Published var query: String = ""
    @Published var results: [SearchResultItem] = []

    weak var systemData: SystemDataService?
    weak var calendarService: CalendarService?

    private struct InstalledApp {
        let name: String
        let url: URL
        let icon: NSImage
    }

    private let settingsPanes: [(name: String, uri: String, icon: String)] = [
        ("Wi-Fi Settings", "x-apple.systempreferences:com.apple.wifi-settings-extension", "wifi"),
        ("Bluetooth Settings", "x-apple.systempreferences:com.apple.BluetoothSettings", "antenna.radiowaves.left.and.right"),
        ("Sound Settings", "x-apple.systempreferences:com.apple.Sound-Settings.extension", "speaker.wave.2.fill"),
        ("Displays Settings", "x-apple.systempreferences:com.apple.Displays-Settings.extension", "display"),
        ("Battery Settings", "x-apple.systempreferences:com.apple.Battery-Settings.extension", "battery.100"),
        ("Privacy & Security", "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension", "lock.shield.fill")
    ]

    private var cachedApps: [InstalledApp] = []
    private var fileSearchWorkItem: DispatchWorkItem?
    private var cachedFiles: [URL] = []

    init(systemData: SystemDataService? = nil, calendarService: CalendarService? = nil) {
        self.systemData = systemData
        self.calendarService = calendarService
        indexApplications()
    }

    func indexApplications() {
        DispatchQueue.global(qos: .userInitiated).async {
            let dirs = [
                "/Applications",
                "/System/Applications",
                "/System/Applications/Utilities",
                NSHomeDirectory() + "/Applications"
            ]
            var apps: [InstalledApp] = []
            var seenNames = Set<String>()

            for dir in dirs {
                let dirURL = URL(fileURLWithPath: dir)
                guard let contents = try? FileManager.default.contentsOfDirectory(
                    at: dirURL,
                    includingPropertiesForKeys: nil,
                    options: [.skipsHiddenFiles]
                ) else { continue }

                for item in contents where item.pathExtension == "app" {
                    let name = item.deletingPathExtension().lastPathComponent
                    if !seenNames.contains(name) {
                        seenNames.insert(name)
                        let icon = NSWorkspace.shared.icon(forFile: item.path)
                        apps.append(InstalledApp(name: name, url: item, icon: icon))
                    }
                }
            }

            let sorted = apps.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            Task { @MainActor in
                self.cachedApps = sorted
                self.updateResults()
            }
        }
    }

    func updateQuery(_ newQuery: String) {
        query = newQuery
        updateResults()
        scheduleFileSearch(for: newQuery)
    }

    func execute(_ item: SearchResultItem) {
        switch item.kind {
        case .calculator(_, let value):
            systemData?.copyToClipboard(value)
        case .colorPreview(let hex, _):
            systemData?.copyToClipboard(hex)
        case .clipboard(let text):
            systemData?.copyToClipboard(text)
        case .calendarEvent(_, let url):
            if let url {
                NSWorkspace.shared.open(url)
            } else if let calURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iCal") {
                NSWorkspace.shared.openApplication(at: calURL, configuration: NSWorkspace.OpenConfiguration())
            }
        case .app(let bundleURL):
            NSWorkspace.shared.open(bundleURL)
        case .file(let url):
            NSWorkspace.shared.open(url)
        case .systemSettings(let url):
            NSWorkspace.shared.open(url)
        case .webQuery(_, _, let url):
            NSWorkspace.shared.open(url)
        }
    }

    private func scheduleFileSearch(for text: String) {
        fileSearchWorkItem?.cancel()
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else {
            cachedFiles = []
            updateResults()
            return
        }

        let work = DispatchWorkItem { [weak self] in
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/mdfind")
            proc.arguments = ["-onlyin", NSHomeDirectory(), "-name", trimmed]
            let pipe = Pipe()
            proc.standardOutput = pipe
            try? proc.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            proc.waitUntilExit()

            let output = String(data: data, encoding: .utf8) ?? ""
            let urls = output.split(separator: "\n").prefix(5).map { URL(fileURLWithPath: String($0)) }
            Task { @MainActor in
                self?.cachedFiles = Array(urls)
                self?.updateResults()
            }
        }
        fileSearchWorkItem = work
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 0.18, execute: work)
    }

    private func updateResults() {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            var defaults: [SearchResultItem] = []
            if let latestClip = systemData?.clipboardHistory.first {
                defaults.append(SearchResultItem(
                    title: "Clipboard: \(latestClip.preview)",
                    subtitle: "Copied from \(latestClip.sourceApp ?? "MacBook") • Return to copy",
                    iconName: "doc.on.clipboard",
                    appIcon: nil,
                    kind: .clipboard(text: latestClip.text)
                ))
            }
            if let nextEvent = calendarService?.nextUpcomingEvent {
                defaults.append(SearchResultItem(
                    title: "Next: \(nextEvent.title)",
                    subtitle: "\(nextEvent.timeRangeString) • Calendar",
                    iconName: "calendar",
                    appIcon: nil,
                    kind: .calendarEvent(title: nextEvent.title, meetingURL: nextEvent.meetingURL)
                ))
            }
            defaults.append(contentsOf: cachedApps.prefix(5).map {
                SearchResultItem(
                    title: $0.name,
                    subtitle: "Application",
                    iconName: nil,
                    appIcon: $0.icon,
                    kind: .app(bundleURL: $0.url)
                )
            })
            results = defaults
            return
        }

        var items: [SearchResultItem] = []

        if let calcValue = SafeMathEvaluator.evaluate(trimmed) {
            items.append(SearchResultItem(
                title: "= \(calcValue)",
                subtitle: "Calculator • Press Return to copy result",
                iconName: "equal.square.fill",
                appIcon: nil,
                kind: .calculator(expression: trimmed, value: calcValue)
            ))
        }

        if let (hex, color) = parseHexColor(trimmed) {
            items.append(SearchResultItem(
                title: hex.uppercased(),
                subtitle: "Color Swatch • Press Return to copy HEX",
                iconName: "paintpalette.fill",
                appIcon: nil,
                kind: .colorPreview(hex: hex.uppercased(), color: color)
            ))
        }

        // Match live MacBook apps
        let scoredApps = cachedApps.compactMap { app -> (InstalledApp, Int)? in
            guard let score = fuzzyScore(query: trimmed, target: app.name) else { return nil }
            return (app, score)
        }
        .sorted { $0.1 > $1.1 }
        .prefix(5)

        for (app, _) in scoredApps {
            items.append(SearchResultItem(
                title: app.name,
                subtitle: "Launch App • \(app.url.path)",
                iconName: nil,
                appIcon: app.icon,
                kind: .app(bundleURL: app.url)
            ))
        }

        // Match System Settings panes
        for pane in settingsPanes where pane.name.localizedCaseInsensitiveContains(trimmed) {
            if let url = URL(string: pane.uri) {
                items.append(SearchResultItem(
                    title: pane.name,
                    subtitle: "macOS System Settings",
                    iconName: pane.icon,
                    appIcon: nil,
                    kind: .systemSettings(url: url)
                ))
            }
        }

        // Match MacBook Calendar events
        if let events = calendarService?.events {
            for ev in events where ev.title.localizedCaseInsensitiveContains(trimmed) {
                items.append(SearchResultItem(
                    title: ev.title,
                    subtitle: "Calendar • \(ev.timeRangeString)",
                    iconName: "calendar",
                    appIcon: nil,
                    kind: .calendarEvent(title: ev.title, meetingURL: ev.meetingURL)
                ))
            }
        }

        // Match Clipboard History
        if let clips = systemData?.clipboardHistory {
            for clip in clips where clip.text.localizedCaseInsensitiveContains(trimmed) {
                items.append(SearchResultItem(
                    title: "Clipboard: \(clip.preview)",
                    subtitle: "Copied from \(clip.sourceApp ?? "MacBook")",
                    iconName: "doc.on.clipboard",
                    appIcon: nil,
                    kind: .clipboard(text: clip.text)
                ))
            }
        }

        // Spotlight Files
        for fileURL in cachedFiles.prefix(4) {
            items.append(SearchResultItem(
                title: fileURL.lastPathComponent,
                subtitle: fileURL.deletingLastPathComponent().path.replacingOccurrences(of: NSHomeDirectory(), with: "~"),
                iconName: nil,
                appIcon: NSWorkspace.shared.icon(forFile: fileURL.path),
                kind: .file(url: fileURL)
            ))
        }

        if let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
           let googleURL = URL(string: "https://www.google.com/search?q=\(encoded)") {
            items.append(SearchResultItem(
                title: "Search Web for \"\(trimmed)\"",
                subtitle: "Google Search in default browser",
                iconName: "globe",
                appIcon: nil,
                kind: .webQuery(query: trimmed, engineName: "Google", url: googleURL)
            ))
        }

        results = items
    }

    private func fuzzyScore(query: String, target: String) -> Int? {
        let q = query.lowercased()
        let t = target.lowercased()
        if t == q { return 1000 }
        if t.hasPrefix(q) { return 750 - t.count }
        if t.contains(q) { return 500 - t.count }

        var qIdx = q.startIndex
        var score = 100
        for char in t {
            if qIdx < q.endIndex && char == q[qIdx] {
                qIdx = q.index(after: qIdx)
                score += 15
            }
        }
        return qIdx == q.endIndex ? score : nil
    }

    private func parseHexColor(_ input: String) -> (String, Color)? {
        var cleaned = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("#") { cleaned.removeFirst() }
        guard cleaned.count == 6, let val = UInt64(cleaned, radix: 16) else { return nil }
        let r = Double((val >> 16) & 0xFF) / 255.0
        let g = Double((val >> 8) & 0xFF) / 255.0
        let b = Double(val & 0xFF) / 255.0
        return ("#\(cleaned)", Color(red: r, green: g, blue: b))
    }
}

enum SafeMathEvaluator {
    static func evaluate(_ raw: String) -> String? {
        var expr = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !expr.isEmpty else { return nil }

        if let range = expr.range(of: "% of ") {
            let lhs = String(expr[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
            let rhs = String(expr[range.upperBound...]).trimmingCharacters(in: .whitespaces)
            if let p = Double(lhs), let base = Double(rhs) {
                return formatNumber((p / 100.0) * base)
            }
        }

        let operators = CharacterSet(charactersIn: "+-*/^%")
        guard expr.rangeOfCharacter(from: operators) != nil else { return nil }

        expr = expr.replacingOccurrences(of: " ", with: "")
        var parser = Parser(Array(expr))
        guard let result = parser.parseExpression(), parser.isAtEnd, result.isFinite else {
            return nil
        }
        return formatNumber(result)
    }

    private static func formatNumber(_ value: Double) -> String {
        if value.rounded() == value && abs(value) < 1e12 {
            return String(Int64(value))
        }
        let formatter = NumberFormatter()
        formatter.maximumFractionDigits = 6
        formatter.minimumFractionDigits = 0
        formatter.usesGroupingSeparator = true
        return formatter.string(from: NSNumber(value: value)) ?? String(value)
    }

    private struct Parser {
        private let chars: [Character]
        private var index = 0

        init(_ chars: [Character]) {
            self.chars = chars
        }

        var isAtEnd: Bool { index >= chars.count }

        mutating func parseExpression() -> Double? {
            guard var value = parseTerm() else { return nil }
            while !isAtEnd {
                let op = chars[index]
                if op == "+" || op == "-" {
                    index += 1
                    guard let rhs = parseTerm() else { return nil }
                    value = (op == "+") ? (value + rhs) : (value - rhs)
                } else {
                    break
                }
            }
            return value
        }

        private mutating func parseTerm() -> Double? {
            guard var value = parsePower() else { return nil }
            while !isAtEnd {
                let op = chars[index]
                if op == "*" || op == "/" || op == "%" {
                    index += 1
                    guard let rhs = parsePower() else { return nil }
                    if op == "*" { value *= rhs }
                    else if op == "/" {
                        guard rhs != 0 else { return nil }
                        value /= rhs
                    } else {
                        guard rhs != 0 else { return nil }
                        value = value.truncatingRemainder(dividingBy: rhs)
                    }
                } else {
                    break
                }
            }
            return value
        }

        private mutating func parsePower() -> Double? {
            guard var base = parseUnary() else { return nil }
            if !isAtEnd && chars[index] == "^" {
                index += 1
                guard let exp = parsePower() else { return nil }
                base = pow(base, exp)
            }
            return base
        }

        private mutating func parseUnary() -> Double? {
            if !isAtEnd && chars[index] == "-" {
                index += 1
                guard let v = parseUnary() else { return nil }
                return -v
            }
            if !isAtEnd && chars[index] == "+" {
                index += 1
                return parseUnary()
            }
            return parsePrimary()
        }

        private mutating func parsePrimary() -> Double? {
            guard !isAtEnd else { return nil }
            if chars[index] == "(" {
                index += 1
                guard let val = parseExpression(), !isAtEnd, chars[index] == ")" else { return nil }
                index += 1
                return val
            }
            let start = index
            var seenDot = false
            while !isAtEnd {
                let c = chars[index]
                if c.isNumber {
                    index += 1
                } else if c == "." && !seenDot {
                    seenDot = true
                    index += 1
                } else {
                    break
                }
            }
            guard index > start else { return nil }
            return Double(String(chars[start..<index]))
        }
    }
}

import Foundation

@MainActor
final class FreeUpService: ObservableObject {
    @Published var categories: [CleanupItem] = []
    @Published var isScanning: Bool = false
    @Published var isCleaning: Bool = false
    @Published var lastFreedBytes: Int64 = 0
    @Published var statusMessage: String?

    var totalSelectedBytes: Int64 {
        categories.filter(\.isSelected).reduce(0) { $0 + $1.sizeBytes }
    }

    var totalReclaimableFormatted: String {
        ByteCountFormatter.string(fromByteCount: totalSelectedBytes, countStyle: .file)
    }

    init() {
        scan()
    }

    func scan() {
        guard !isScanning else { return }
        isScanning = true
        statusMessage = nil

        let home = URL(fileURLWithPath: NSHomeDirectory())
        let targets: [(String, String, URL, Bool, Bool)] = [
            ("User App Caches", "Safe temporary caches in ~/Library/Caches", home.appendingPathComponent("Library/Caches"), true, true),
            ("System & App Logs", "Diagnostic logs in ~/Library/Logs", home.appendingPathComponent("Library/Logs"), true, true),
            ("Xcode DerivedData", "Rebuildable compiler indexes & build cache", home.appendingPathComponent("Library/Developer/Xcode/DerivedData"), true, false),
            ("Trash Bin", "Items already waiting in ~/.Trash", home.appendingPathComponent(".Trash"), true, false)
        ]

        DispatchQueue.global(qos: .utility).async {
            var scanned: [CleanupItem] = []
            for (name, subtitle, url, contentsOnly, defaultSelected) in targets {
                let bytes = Self.directorySize(at: url)
                scanned.append(CleanupItem(
                    name: name,
                    subtitle: subtitle,
                    path: url,
                    sizeBytes: bytes,
                    isSelected: defaultSelected && bytes > 0,
                    isSafeToDeleteContentsOnly: contentsOnly
                ))
            }

            // Also scan large >50MB files in ~/Downloads
            let downloadsURL = home.appendingPathComponent("Downloads")
            let largeSize = Self.largeDownloadsSize(at: downloadsURL, minBytes: 50 * 1024 * 1024)
            scanned.append(CleanupItem(
                name: "Large Downloads (>50 MB)",
                subtitle: "Moves large installers/archives in ~/Downloads to Trash",
                path: downloadsURL,
                sizeBytes: largeSize,
                isSelected: false,
                isSafeToDeleteContentsOnly: false
            ))

            Task { @MainActor in
                self.categories = scanned
                self.isScanning = false
            }
        }
    }

    func toggleSelection(_ item: CleanupItem) {
        guard let idx = categories.firstIndex(where: { $0.id == item.id }) else { return }
        categories[idx].isSelected.toggle()
    }

    func cleanSelected() {
        let selected = categories.filter { $0.isSelected && $0.sizeBytes > 0 }
        guard !selected.isEmpty, !isCleaning else { return }
        isCleaning = true

        DispatchQueue.global(qos: .userInitiated).async {
            var freed: Int64 = 0
            let fm = FileManager.default
            for item in selected {
                guard let children = try? fm.contentsOfDirectory(at: item.path, includingPropertiesForKeys: [.fileSizeKey]) else { continue }
                for child in children {
                    let size = Self.directorySize(at: child)
                    if item.isSafeToDeleteContentsOnly {
                        do {
                            try fm.removeItem(at: child)
                            freed += size
                        } catch {}
                    } else if size >= 50 * 1024 * 1024 {
                        do {
                            try fm.trashItem(at: child, resultingItemURL: nil)
                            freed += size
                        } catch {}
                    }
                }
            }

            Task { @MainActor in
                self.lastFreedBytes = freed
                self.isCleaning = false
                let formatted = ByteCountFormatter.string(fromByteCount: freed, countStyle: .file)
                self.statusMessage = "Cleaned \(formatted) safely"
                self.scan()
            }
        }
    }

    private nonisolated static func largeDownloadsSize(at url: URL, minBytes: Int64) -> Int64 {
        guard let children = try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else {
            return 0
        }
        var total: Int64 = 0
        for child in children {
            let size = directorySize(at: child)
            if size >= minBytes {
                total += size
            }
        }
        return total
    }

    private nonisolated static func directorySize(at url: URL) -> Int64 {
        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: url.path, isDirectory: &isDir) else { return 0 }
        if !isDir.boolValue {
            let attrs = try? fm.attributesOfItem(atPath: url.path)
            return (attrs?[.size] as? NSNumber)?.int64Value ?? 0
        }
        guard let enumerator = fm.enumerator(
            at: url,
            includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey],
            options: [.skipsHiddenFiles],
            errorHandler: nil
        ) else { return 0 }

        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            if let values = try? fileURL.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]),
               values.isRegularFile == true,
               let size = values.fileSize {
                total += Int64(size)
            }
        }
        return total
    }
}

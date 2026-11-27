import Foundation
import AppKit
import PDFKit

@MainActor
final class ShelfAndFilesService: ObservableObject {
    @Published var items: [ShelfItem] = []
    @Published var recentMacFiles: [ShelfItem] = []
    @Published var statusMessage: String?
    @Published var searchQuery: String = ""
    @Published var foundFiles: [URL] = []
    @Published var isSearching: Bool = false

    init() {
        loadRecentMacFiles()
    }

    func loadRecentMacFiles() {
        DispatchQueue.global(qos: .utility).async {
            let home = URL(fileURLWithPath: NSHomeDirectory())
            let folders = [
                home.appendingPathComponent("Desktop"),
                home.appendingPathComponent("Downloads")
            ]

            var collected: [(URL, Date, Int64, Bool)] = []
            let fm = FileManager.default
            let keys: [URLResourceKey] = [.contentModificationDateKey, .fileSizeKey, .isDirectoryKey]

            for folder in folders {
                guard let urls = try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]) else { continue }
                for url in urls {
                    guard let vals = try? url.resourceValues(forKeys: Set(keys)),
                          let modDate = vals.contentModificationDate else { continue }
                    let size = Int64(vals.fileSize ?? 0)
                    let isDir = vals.isDirectory ?? false
                    collected.append((url, modDate, size, isDir))
                }
            }

            let topRecent = collected
                .sorted { $0.1 > $1.1 }
                .prefix(10)
                .map { url, modDate, size, isDir in
                    ShelfItem(
                        id: UUID(),
                        url: url,
                        name: url.lastPathComponent,
                        fileSizeBytes: size,
                        addedAt: modDate,
                        isDirectory: isDir
                    )
                }

            Task { @MainActor in
                self.recentMacFiles = topRecent
            }
        }
    }

    func addFiles(_ urls: [URL]) {
        for url in urls {
            guard !items.contains(where: { $0.url == url }) else { continue }
            let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
            let size = (attrs?[.size] as? NSNumber)?.int64Value ?? 0
            var isDir: ObjCBool = false
            FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir)

            let item = ShelfItem(
                id: UUID(),
                url: url,
                name: url.lastPathComponent,
                fileSizeBytes: size,
                addedAt: Date(),
                isDirectory: isDir.boolValue
            )
            items.insert(item, at: 0)
        }
        if !urls.isEmpty {
            showStatus("Added \(urls.count) item(s) to Shelf")
        }
    }

    func removeItem(_ item: ShelfItem) {
        items.removeAll { $0.id == item.id }
    }

    func clearAll() {
        items.removeAll()
        showStatus("Shelf cleared")
    }

    func revealInFinder(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    func copyPath(_ url: URL) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(url.path, forType: .string)
        showStatus("Copied path: \(url.lastPathComponent)")
    }

    func shareItems(_ urls: [URL], from view: NSView?) {
        guard !urls.isEmpty else { return }
        let picker = NSSharingServicePicker(items: urls)
        if let view {
            picker.show(relativeTo: view.bounds, of: view, preferredEdge: .minY)
        }
    }

    enum ConvertTarget: String, CaseIterable {
        case png = "PNG"
        case jpeg = "JPEG"
        case pdf = "PDF"
        case zip = "ZIP"
    }

    func convertItem(_ item: ShelfItem, to target: ConvertTarget) {
        let sourceURL = item.url
        let baseURL = sourceURL.deletingPathExtension()

        switch target {
        case .png, .jpeg:
            guard let image = NSImage(contentsOf: sourceURL),
                  let tiff = image.tiffRepresentation,
                  let bitmap = NSBitmapImageRep(data: tiff) else {
                showStatus("Not a supported image")
                return
            }
            let fileType: NSBitmapImageRep.FileType = (target == .png) ? .png : .jpeg
            let ext = (target == .png) ? "png" : "jpg"
            let outURL = uniqueURL(baseURL.appendingPathExtension(ext))
            let props: [NSBitmapImageRep.PropertyKey: Any] = (target == .jpeg) ? [.compressionFactor: 0.9] : [:]
            if let data = bitmap.representation(using: fileType, properties: props) {
                do {
                    try data.write(to: outURL)
                    addFiles([outURL])
                    showStatus("Converted → \(outURL.lastPathComponent)")
                } catch {
                    showStatus("Conversion failed: \(error.localizedDescription)")
                }
            }

        case .pdf:
            guard let image = NSImage(contentsOf: sourceURL),
                  let page = PDFPage(image: image) else {
                showStatus("Only images can convert to PDF directly")
                return
            }
            let doc = PDFDocument()
            doc.insert(page, at: 0)
            let outURL = uniqueURL(baseURL.appendingPathExtension("pdf"))
            if doc.write(to: outURL) {
                addFiles([outURL])
                showStatus("Exported → \(outURL.lastPathComponent)")
            }

        case .zip:
            let outURL = uniqueURL(baseURL.appendingPathExtension("zip"))
            DispatchQueue.global(qos: .userInitiated).async {
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
                proc.currentDirectoryURL = sourceURL.deletingLastPathComponent()
                proc.arguments = ["-r", "-q", outURL.path, sourceURL.lastPathComponent]
                try? proc.run()
                proc.waitUntilExit()
                Task { @MainActor in
                    if proc.terminationStatus == 0 {
                        self.addFiles([outURL])
                        self.showStatus("Zipped → \(outURL.lastPathComponent)")
                    } else {
                        self.showStatus("Zip failed")
                    }
                }
            }
        }
    }

    func findFiles(matching query: String) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else {
            foundFiles = []
            return
        }
        isSearching = true
        DispatchQueue.global(qos: .userInitiated).async {
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/mdfind")
            proc.arguments = ["-onlyin", NSHomeDirectory(), "-name", trimmed]
            let pipe = Pipe()
            proc.standardOutput = pipe
            try? proc.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            proc.waitUntilExit()

            let output = String(data: data, encoding: .utf8) ?? ""
            let urls = output
                .split(separator: "\n")
                .prefix(16)
                .map { URL(fileURLWithPath: String($0)) }

            Task { @MainActor in
                self.isSearching = false
                self.foundFiles = Array(urls)
            }
        }
    }

    private func uniqueURL(_ url: URL) -> URL {
        var candidate = url
        var counter = 2
        let ext = url.pathExtension
        let stem = url.deletingPathExtension().lastPathComponent
        let dir = url.deletingLastPathComponent()
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = dir.appendingPathComponent("\(stem)-\(counter)").appendingPathExtension(ext)
            counter += 1
        }
        return candidate
    }

    private func showStatus(_ msg: String) {
        statusMessage = msg
        Task {
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            if self.statusMessage == msg {
                self.statusMessage = nil
            }
        }
    }
}

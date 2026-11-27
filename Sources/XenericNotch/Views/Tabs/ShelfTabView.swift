import SwiftUI
import AppKit

struct ShelfTabView: View {
    @ObservedObject var shelfService: ShelfAndFilesService
    @ObservedObject var systemData: SystemDataService
    @State private var mode: ShelfMode = .shelf

    enum ShelfMode: String, CaseIterable {
        case shelf = "Shelf & Recents"
        case find = "Find Files"
        case clipboard = "Clipboard"
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                Picker("", selection: $mode) {
                    ForEach(ShelfMode.allCases, id: \.self) { m in
                        Text(m.rawValue).tag(m)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 280)

                Spacer()

                if mode == .find {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 11))
                            .foregroundColor(.blue)
                        TextField("Spotlight filename...", text: $shelfService.searchQuery)
                            .textFieldStyle(.plain)
                            .font(.system(size: 11.5))
                            .foregroundColor(.white)
                            .onChange(of: shelfService.searchQuery) { _, newValue in
                                shelfService.findFiles(matching: newValue)
                            }
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(Color.white.opacity(0.07))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                } else {
                    Button {
                        shelfService.loadRecentMacFiles()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 11))
                            .foregroundColor(.white.opacity(0.8))
                            .padding(6)
                            .background(Color.white.opacity(0.08))
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)

                    Button {
                        openFilePicker()
                    } label: {
                        Label("Add File", systemImage: "plus")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.black)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color.white)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }

            if let status = shelfService.statusMessage {
                Text(status)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(Color(red: 0.45, green: 0.85, blue: 1.0))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            switch mode {
            case .find:
                findBody
            case .clipboard:
                clipboardBody
            case .shelf:
                shelfAndRecentsBody
            }
        }
    }

    private var shelfAndRecentsBody: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                if !shelfService.items.isEmpty {
                    HStack {
                        Text("PINNED ON SHELF")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundColor(.white.opacity(0.45))
                        Spacer()
                        Button("Clear") { shelfService.clearAll() }
                            .buttonStyle(.plain)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(.white.opacity(0.55))
                    }
                    ForEach(shelfService.items) { item in
                        fileRow(item, isPinned: true)
                    }
                }

                Text("RECENT ON MACBOOK (DESKTOP & DOWNLOADS)")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundColor(.white.opacity(0.45))
                    .padding(.top, shelfService.items.isEmpty ? 0 : 4)

                if shelfService.recentMacFiles.isEmpty {
                    Text("No recent files found in Desktop or Downloads. Drag any file onto the notch to pin it here.")
                        .font(.system(size: 11.5))
                        .foregroundColor(.white.opacity(0.5))
                        .padding(.vertical, 16)
                } else {
                    ForEach(shelfService.recentMacFiles) { item in
                        fileRow(item, isPinned: false)
                    }
                }
            }
        }
    }

    private func fileRow(_ item: ShelfItem, isPinned: Bool) -> some View {
        HStack(spacing: 10) {
            Image(nsImage: item.icon)
                .resizable()
                .frame(width: 26, height: 26)

            VStack(alignment: .leading, spacing: 1) {
                Text(item.name)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                Text("\(item.formattedSize) • \(item.url.deletingLastPathComponent().lastPathComponent)")
                    .font(.system(size: 10))
                    .foregroundColor(.white.opacity(0.5))
            }

            Spacer()

            Menu {
                if item.isImage {
                    Button("Convert to PNG") { shelfService.convertItem(item, to: .png) }
                    Button("Convert to JPEG") { shelfService.convertItem(item, to: .jpeg) }
                    Button("Export as PDF") { shelfService.convertItem(item, to: .pdf) }
                }
                Button("Compress (.zip)") { shelfService.convertItem(item, to: .zip) }
            } label: {
                Text("Convert")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.blue.opacity(0.35))
                    .clipShape(Capsule())
            }
            .menuStyle(.borderlessButton)

            ShareButtonAnchor(url: item.url, shelfService: shelfService)

            Button {
                shelfService.revealInFinder(item.url)
            } label: {
                Image(systemName: "folder")
                    .font(.system(size: 11))
                    .foregroundColor(.white.opacity(0.8))
                    .padding(6)
                    .background(Color.white.opacity(0.08))
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)

            if isPinned {
                Button {
                    shelfService.removeItem(item)
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.white.opacity(0.6))
                        .padding(6)
                        .background(Color.white.opacity(0.06))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color.white.opacity(0.05))
        .clipShape(RoundedRectangle(cornerRadius: 11))
    }

    private var findBody: some View {
        ScrollView {
            if shelfService.foundFiles.isEmpty {
                Text(shelfService.searchQuery.count < 2 ? "Type at least 2 characters to search your Mac via Spotlight..." : "No matching files found.")
                    .font(.system(size: 12))
                    .foregroundColor(.white.opacity(0.5))
                    .padding(.top, 42)
            } else {
                VStack(spacing: 6) {
                    ForEach(shelfService.foundFiles, id: \.self) { url in
                        HStack(spacing: 10) {
                            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                                .resizable()
                                .frame(width: 22, height: 22)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(url.lastPathComponent)
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                                Text(url.deletingLastPathComponent().path.replacingOccurrences(of: NSHomeDirectory(), with: "~"))
                                    .font(.system(size: 10))
                                    .foregroundColor(.white.opacity(0.45))
                                    .lineLimit(1)
                            }
                            Spacer()
                            Button("Pin") {
                                shelfService.addFiles([url])
                                mode = .shelf
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 10.5, weight: .semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.blue.opacity(0.35))
                            .foregroundColor(.white)
                            .clipShape(Capsule())

                            Button("Open") {
                                NSWorkspace.shared.open(url)
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 10.5))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.white.opacity(0.1))
                            .foregroundColor(.white)
                            .clipShape(Capsule())
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.white.opacity(0.05))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                }
            }
        }
    }

    private var clipboardBody: some View {
        ScrollView {
            if systemData.clipboardHistory.isEmpty {
                Text("Copy text anywhere on your Mac and it will appear here locally (passwords are automatically skipped).")
                    .font(.system(size: 11.5))
                    .foregroundColor(.white.opacity(0.55))
                    .padding(.top, 36)
            } else {
                VStack(spacing: 6) {
                    ForEach(systemData.clipboardHistory) { entry in
                        HStack(spacing: 10) {
                            Image(systemName: "doc.on.clipboard")
                                .font(.system(size: 12))
                                .foregroundColor(.blue.opacity(0.9))
                            VStack(alignment: .leading, spacing: 1) {
                                Text(entry.preview)
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundColor(.white)
                                    .lineLimit(2)
                                Text("\(entry.sourceApp ?? "MacBook") • \(entry.copiedAt.formatted(date: .omitted, time: .shortened))")
                                    .font(.system(size: 9.5))
                                    .foregroundColor(.white.opacity(0.45))
                            }
                            Spacer()
                            Button("Copy") {
                                systemData.copyToClipboard(entry.text)
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 10.5, weight: .semibold))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(Color.white)
                            .foregroundColor(.black)
                            .clipShape(Capsule())
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.white.opacity(0.05))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                }
            }
        }
    }

    private func openFilePicker() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        if panel.runModal() == .OK {
            shelfService.addFiles(panel.urls)
        }
    }
}

private struct ShareButtonAnchor: NSViewRepresentable {
    let url: URL
    let shelfService: ShelfAndFilesService

    func makeNSView(context: Context) -> NSButton {
        let btn = NSButton(title: "Share", target: context.coordinator, action: #selector(Coordinator.sharePressed(_:)))
        btn.bezelStyle = .rounded
        btn.controlSize = .small
        btn.font = .systemFont(ofSize: 10.5, weight: .semibold)
        return btn
    }

    func updateNSView(_ nsView: NSButton, context: Context) {
        context.coordinator.url = url
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(url: url, shelfService: shelfService)
    }

    @MainActor
    final class Coordinator: NSObject {
        var url: URL
        let shelfService: ShelfAndFilesService

        init(url: URL, shelfService: ShelfAndFilesService) {
            self.url = url
            self.shelfService = shelfService
        }

        @objc func sharePressed(_ sender: NSButton) {
            shelfService.shareItems([url], from: sender)
        }
    }
}

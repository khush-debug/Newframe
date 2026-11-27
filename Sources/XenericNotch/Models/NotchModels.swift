import SwiftUI
import AppKit

enum NotchTab: String, CaseIterable, Identifiable {
    case today = "Today"
    case music = "Music"
    case shelf = "Shelf"
    case search = "Search"
    case ask = "Ask & Talk"
    case freeUp = "FreeUp"
    case pets = "Pets"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .today: return "calendar"
        case .music: return "music.note"
        case .shelf: return "tray.and.arrow.down.fill"
        case .search: return "magnifyingglass"
        case .ask: return "sparkles"
        case .freeUp: return "internaldrive"
        case .pets: return "pawprint.fill"
        }
    }

    var accentColor: Color {
        switch self {
        case .today: return Color(red: 0.98, green: 0.42, blue: 0.36)
        case .music: return Color(red: 0.18, green: 0.84, blue: 0.48)
        case .shelf: return Color(red: 0.34, green: 0.64, blue: 1.0)
        case .search: return Color(red: 0.68, green: 0.56, blue: 1.0)
        case .ask: return Color(red: 0.96, green: 0.65, blue: 0.24)
        case .freeUp: return Color(red: 0.24, green: 0.82, blue: 0.82)
        case .pets: return Color(red: 0.98, green: 0.54, blue: 0.74)
        }
    }
}

enum NotchPresentationState: Equatable {
    case compact
    case hovering
    case expanded
}

struct CalendarEventItem: Identifiable, Equatable {
    let id: String
    let title: String
    let startDate: Date
    let endDate: Date
    let location: String?
    let meetingURL: URL?
    let calendarColor: Color
    let isAllDay: Bool

    var timeRangeString: String {
        if isAllDay { return "All Day" }
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        return "\(formatter.string(from: startDate)) – \(formatter.string(from: endDate))"
    }

    func minutesUntilStart(from now: Date = Date()) -> Int {
        Int(ceil(startDate.timeIntervalSince(now) / 60.0))
    }
}

struct ReminderItem: Identifiable, Equatable {
    let id: String
    let title: String
    let dueDate: Date?
    let listName: String
    let listColor: Color
    var isCompleted: Bool
    let priority: Int
}

enum MusicSource: String {
    case spotify = "Spotify"
    case appleMusic = "Apple Music"
    case idle = "No Media Playing"
}

struct MusicTrackInfo: Equatable {
    var title: String
    var artist: String
    var album: String
    var isPlaying: Bool
    var duration: Double
    var position: Double
    var source: MusicSource
    var artworkImage: NSImage?

    static let placeholder = MusicTrackInfo(
        title: "Nothing Playing",
        artist: "Open Spotify or Apple Music",
        album: "MacBook Audio Ready",
        isPlaying: false,
        duration: 1,
        position: 0,
        source: .idle,
        artworkImage: nil
    )
}

struct ShelfItem: Identifiable, Equatable {
    let id: UUID
    let url: URL
    let name: String
    let fileSizeBytes: Int64
    let addedAt: Date
    let isDirectory: Bool

    var formattedSize: String {
        ByteCountFormatter.string(fromByteCount: fileSizeBytes, countStyle: .file)
    }

    var fileExtension: String {
        url.pathExtension.lowercased()
    }

    var isImage: Bool {
        ["png", "jpg", "jpeg", "webp", "tiff", "heic", "bmp", "gif"].contains(fileExtension)
    }

    var icon: NSImage {
        NSWorkspace.shared.icon(forFile: url.path)
    }
}

enum SearchResultKind {
    case calculator(expression: String, value: String)
    case colorPreview(hex: String, color: Color)
    case clipboard(text: String)
    case calendarEvent(title: String, meetingURL: URL?)
    case app(bundleURL: URL)
    case file(url: URL)
    case systemSettings(url: URL)
    case webQuery(query: String, engineName: String, url: URL)
}

struct SearchResultItem: Identifiable {
    let id = UUID()
    let title: String
    let subtitle: String
    let iconName: String?
    let appIcon: NSImage?
    let kind: SearchResultKind
}

enum AIProviderKind: String, CaseIterable, Identifiable {
    case openAI = "OpenAI"
    case claude = "Claude"
    case gemini = "Gemini"
    case localOllama = "Mac Local"

    var id: String { rawValue }

    var defaultModel: String {
        switch self {
        case .openAI: return "gpt-4o-mini"
        case .claude: return "claude-3-5-sonnet-latest"
        case .gemini: return "gemini-2.0-flash"
        case .localOllama: return "llama3.2"
        }
    }

    var badgeColor: Color {
        switch self {
        case .openAI: return Color(red: 0.25, green: 0.78, blue: 0.62)
        case .claude: return Color(red: 0.90, green: 0.56, blue: 0.34)
        case .gemini: return Color(red: 0.38, green: 0.60, blue: 1.0)
        case .localOllama: return Color(red: 0.74, green: 0.58, blue: 1.0)
        }
    }
}

struct ChatMessage: Identifiable, Equatable {
    let id = UUID()
    let isUser: Bool
    let text: String
    let provider: AIProviderKind?
    let timestamp = Date()
}

struct MCPServerConfig: Identifiable, Codable, Equatable {
    var id = UUID()
    var name: String
    var endpoint: String
    var enabled: Bool
}

struct CleanupItem: Identifiable, Equatable {
    let id = UUID()
    let name: String
    let subtitle: String
    let path: URL
    var sizeBytes: Int64
    var isSelected: Bool
    let isSafeToDeleteContentsOnly: Bool

    var formattedSize: String {
        ByteCountFormatter.string(fromByteCount: sizeBytes, countStyle: .file)
    }
}

enum NotchPetKind: String, CaseIterable, Identifiable {
    case pixelCat = "Mochi Cat"
    case cyberFox = "Kitsune Fox"
    case ghostBlob = "Aura Blob"

    var id: String { rawValue }

    var emoji: String {
        switch self {
        case .pixelCat: return "🐱"
        case .cyberFox: return "🦊"
        case .ghostBlob: return "👾"
        }
    }

    var accent: Color {
        switch self {
        case .pixelCat: return Color(red: 0.98, green: 0.64, blue: 0.80)
        case .cyberFox: return Color(red: 0.99, green: 0.58, blue: 0.26)
        case .ghostBlob: return Color(red: 0.56, green: 0.78, blue: 1.0)
        }
    }
}

enum DrawingTool: String, CaseIterable, Identifiable {
    case pen = "Pen"
    case highlighter = "Highlighter"
    case arrow = "Arrow"
    case rectangle = "Rect"
    case eraser = "Eraser"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .pen: return "pencil.tip"
        case .highlighter: return "highlighter"
        case .arrow: return "arrow.up.right"
        case .rectangle: return "rectangle"
        case .eraser: return "eraser"
        }
    }
}

import SwiftUI
import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var notchState = NotchState()
    private var systemData = SystemDataService()
    private var calendarService = CalendarService()
    private var musicService = MusicService()
    private var shelfService = ShelfAndFilesService()
    private lazy var searchService = SearchService(systemData: systemData, calendarService: calendarService)
    private lazy var aiService = AIService(systemData: systemData, calendarService: calendarService)
    private var freeUpService = FreeUpService()
    private var windowController: NotchWindowController?
    private var heartbeatTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.applicationIconImage = Self.makeDockIcon()
        setupMainMenu()

        windowController = NotchWindowController(
            state: notchState,
            systemData: systemData,
            calendarService: calendarService,
            musicService: musicService,
            shelfService: shelfService,
            searchService: searchService,
            aiService: aiService,
            freeUpService: freeUpService
        )

        calendarService.onPreMeetingAlert = { [weak self] event, mins in
            guard let self else { return }
            self.notchState.showTransientAlert(
                title: "\(event.title) in \(mins)m",
                icon: "video.fill",
                color: event.calendarColor,
                duration: 6.0
            )
        }

        aiService.onClapWakeDetected = { [weak self] in
            guard let self else { return }
            self.notchState.showTransientAlert(title: "Clap detected!", icon: "hands.clap.fill", color: .orange, duration: 2.0)
            self.windowController?.openTabFromDock(.ask)
        }

        heartbeatTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.tickEverySecond()
            }
        }

        // Briefly reveal the notch on launch so it's immediately visible at the top bezel
        windowController?.openTabFromDock(.today)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        windowController?.toggleFromDock()
        return true
    }

    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let menu = NSMenu()
        menu.addItem(withTitle: "Toggle Notch Island", action: #selector(dockToggleNotch), keyEquivalent: "")
        menu.addItem(withTitle: "Search (⌥Space)", action: #selector(dockOpenSearch), keyEquivalent: "")
        menu.addItem(withTitle: "Ask & Talk AI (⌥⇧Space)", action: #selector(dockOpenAsk), keyEquivalent: "")
        menu.addItem(withTitle: "Draw Over Screen (⌥⇧D)", action: #selector(dockToggleDraw), keyEquivalent: "")
        for item in menu.items {
            item.target = self
        }
        return menu
    }

    private func setupMainMenu() {
        let mainMenu = NSMenu()
        let appMenuItem = NSMenuItem()
        mainMenu.addItem(appMenuItem)

        let appMenu = NSMenu(title: "New Frame")
        appMenu.addItem(withTitle: "Toggle Notch Island", action: #selector(dockToggleNotch), keyEquivalent: "n")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit New Frame", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        for item in appMenu.items where item.action != #selector(NSApplication.terminate(_:)) {
            item.target = self
        }
        appMenuItem.submenu = appMenu

        NSApp.mainMenu = mainMenu
    }

    @objc private func dockToggleNotch() {
        windowController?.toggleFromDock()
    }

    @objc private func dockOpenSearch() {
        windowController?.openTabFromDock(.search)
    }

    @objc private func dockOpenAsk() {
        windowController?.openTabFromDock(.ask)
    }

    @objc private func dockToggleDraw() {
        windowController?.toggleDrawOverlay()
    }

    private func tickEverySecond() {
        if notchState.petSecondsRemaining > 0 {
            notchState.petSecondsRemaining -= 1
            if notchState.petSecondsRemaining == 0 {
                notchState.isBreakDue = true
                notchState.showTransientAlert(
                    title: "\(notchState.activePet.emoji) Break time! Stretch",
                    icon: "cup.and.saucer.fill",
                    color: notchState.activePet.accent,
                    duration: 8.0
                )
            }
        }

        if Int(Date().timeIntervalSince1970) % 15 == 0 {
            calendarService.checkMeetingReminders(leadMinutes: notchState.meetingReminderLeadMinutes)
        }
    }

    private static func makeDockIcon() -> NSImage {
        let size = NSSize(width: 512, height: 512)
        let image = NSImage(size: size)
        image.lockFocus()

        let rect = NSRect(origin: .zero, size: size).insetBy(dx: 36, dy: 36)
        let squircle = NSBezierPath(roundedRect: rect, xRadius: 96, yRadius: 96)

        let gradient = NSGradient(
            starting: NSColor(calibratedRed: 0.08, green: 0.09, blue: 0.14, alpha: 1.0),
            ending: NSColor(calibratedRed: 0.02, green: 0.02, blue: 0.03, alpha: 1.0)
        )
        gradient?.draw(in: squircle, angle: -90)

        NSColor(white: 1.0, alpha: 0.14).setStroke()
        squircle.lineWidth = 4
        squircle.stroke()

        let notchRect = NSRect(x: 106, y: 276, width: 300, height: 112)
        let notchPath = NSBezierPath(roundedRect: notchRect, xRadius: 44, yRadius: 44)
        NSColor(calibratedRed: 0.01, green: 0.01, blue: 0.015, alpha: 1.0).setFill()
        notchPath.fill()

        NSColor(calibratedRed: 0.35, green: 0.68, blue: 1.0, alpha: 0.65).setStroke()
        notchPath.lineWidth = 4
        notchPath.stroke()

        let barColors: [NSColor] = [
            NSColor(calibratedRed: 0.22, green: 0.88, blue: 0.54, alpha: 1.0),
            NSColor(calibratedRed: 0.34, green: 0.64, blue: 1.0, alpha: 1.0),
            NSColor(calibratedRed: 0.98, green: 0.58, blue: 0.26, alpha: 1.0),
            NSColor(calibratedRed: 0.98, green: 0.54, blue: 0.74, alpha: 1.0)
        ]
        let heights: [CGFloat] = [34, 54, 42, 28]
        for i in 0..<4 {
            let barRect = NSRect(x: 196 + CGFloat(i) * 32, y: 312, width: 16, height: heights[i])
            let bar = NSBezierPath(roundedRect: barRect, xRadius: 8, yRadius: 8)
            barColors[i].setFill()
            bar.fill()
        }

        image.unlockFocus()
        return image
    }
}

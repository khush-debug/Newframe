import AppKit
import SwiftUI
import Carbon
import Combine

final class NotchPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

final class NotchDropContainerView<Content: View>: NSHostingView<Content> {
    var onDragEntered: (() -> Void)?
    var onDragExited: (() -> Void)?
    var onFilesDropped: (([URL]) -> Void)?
    var visibleSizeProvider: (() -> CGSize)?

    required init(rootView: Content) {
        super.init(rootView: rootView)
        registerForDraggedTypes([.fileURL, .URL])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let size = visibleSizeProvider?() else {
            return super.hitTest(point)
        }
        let localPoint = convert(point, from: superview)
        let originX = (bounds.width - size.width) / 2.0
        let originY = isFlipped ? 0.0 : (bounds.height - size.height)
        let visibleRect = CGRect(x: originX, y: originY, width: size.width, height: size.height)
        guard visibleRect.contains(localPoint) else {
            return nil
        }
        return super.hitTest(point)
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        onDragEntered?()
        return .copy
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        onDragExited?()
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let pasteboard = sender.draggingPasteboard
        let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        if !urls.isEmpty {
            onFilesDropped?(urls)
            return true
        }
        return false
    }
}

@MainActor
final class NotchWindowController {
    private var panel: NotchPanel?
    private var statusItem: NSStatusItem?
    private var globalClickMonitor: Any?
    private var globalMoveMonitor: Any?
    private var localMoveMonitor: Any?
    private var screenObserver: NSObjectProtocol?
    private var presentationCancellable: AnyCancellable?
    private var shrinkWorkItem: DispatchWorkItem?
    private var hotKeyRefs: [EventHotKeyRef?] = []
    private var hotKeyHandlerRef: EventHandlerRef?

    let state: NotchState
    let shelfService: ShelfAndFilesService
    let drawController = DrawWindowController()

    init(
        state: NotchState,
        systemData: SystemDataService,
        calendarService: CalendarService,
        musicService: MusicService,
        shelfService: ShelfAndFilesService,
        searchService: SearchService,
        aiService: AIService,
        freeUpService: FreeUpService
    ) {
        self.state = state
        self.shelfService = shelfService

        setupPanel(
            systemData: systemData,
            calendarService: calendarService,
            musicService: musicService,
            shelfService: shelfService,
            searchService: searchService,
            aiService: aiService,
            freeUpService: freeUpService
        )
        setupMenuBarItem()
        setupMouseMonitors()
        observePresentationChanges()
        setupScreenChangeListener()
        registerGlobalHotKeys()
    }

    private func setupPanel(
        systemData: SystemDataService,
        calendarService: CalendarService,
        musicService: MusicService,
        shelfService: ShelfAndFilesService,
        searchService: SearchService,
        aiService: AIService,
        freeUpService: FreeUpService
    ) {
        let metrics = NotchMetrics.current()
        state.metrics = metrics

        // Start compact at the physical notch so zero screen area outside the notch is covered
        let compactFrame = compactPanelFrame(for: metrics)

        let panel = NotchPanel(
            contentRect: compactFrame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .statusBar + 2
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.acceptsMouseMovedEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]

        let rootView = NotchIslandView(
            state: state,
            systemData: systemData,
            calendarService: calendarService,
            musicService: musicService,
            shelfService: shelfService,
            searchService: searchService,
            aiService: aiService,
            freeUpService: freeUpService,
            onToggleDraw: { [weak self] in
                self?.toggleDrawOverlay()
            },
            onRequestKeyFocus: { [weak self] in
                self?.activateKeyFocus()
            }
        )

        let hostingView = NotchDropContainerView(rootView: rootView)
        hostingView.visibleSizeProvider = { [weak self] in
            self?.state.currentSize ?? .zero
        }
        hostingView.onDragEntered = { [weak self] in
            guard let self else { return }
            self.expandPanelFrameIfNeeded()
            self.state.isDragTargeted = true
            self.state.expand(to: .shelf)
        }
        hostingView.onDragExited = { [weak self] in
            self?.state.isDragTargeted = false
        }
        hostingView.onFilesDropped = { [weak self] urls in
            guard let self else { return }
            self.state.isDragTargeted = false
            self.shelfService.addFiles(urls)
            self.state.expand(to: .shelf)
        }

        panel.contentView = hostingView
        panel.orderFrontRegardless()
        self.panel = panel
    }

    private func compactPanelFrame(for metrics: NotchMetrics) -> CGRect {
        let w = metrics.compactWidth + 16
        let h = metrics.compactHeight + 10
        return CGRect(
            x: metrics.screenFrame.midX - w / 2,
            y: metrics.screenFrame.maxY - h,
            width: w,
            height: h
        )
    }

    private func expandedPanelFrame(for metrics: NotchMetrics) -> CGRect {
        let size = metrics.panelSize
        return CGRect(
            x: metrics.screenFrame.midX - size.width / 2,
            y: metrics.screenFrame.maxY - size.height,
            width: size.width,
            height: size.height
        )
    }

    private func expandPanelFrameIfNeeded() {
        shrinkWorkItem?.cancel()
        shrinkWorkItem = nil
        guard let panel else { return }
        let target = expandedPanelFrame(for: state.metrics)
        if panel.frame != target {
            panel.setFrame(target, display: true)
        }
    }

    private func scheduleCompactFrameShrink() {
        shrinkWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            guard let self, self.state.presentation == .compact, let panel = self.panel else { return }
            panel.setFrame(self.compactPanelFrame(for: self.state.metrics), display: true)
            self.updateMousePassThrough()
        }
        shrinkWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.36, execute: item)
    }

    private func observePresentationChanges() {
        presentationCancellable = state.$presentation
            .receive(on: RunLoop.main)
            .sink { [weak self] presentation in
                guard let self else { return }
                switch presentation {
                case .compact:
                    self.scheduleCompactFrameShrink()
                case .hovering, .expanded:
                    self.expandPanelFrameIfNeeded()
                }
                self.updateMousePassThrough()
            }
    }

    func repositionPanel() {
        let metrics = NotchMetrics.current()
        state.metrics = metrics
        let frame = state.presentation == .compact ? compactPanelFrame(for: metrics) : expandedPanelFrame(for: metrics)
        panel?.setFrame(frame, display: true)
        updateMousePassThrough()
    }

    func activateKeyFocus() {
        expandPanelFrameIfNeeded()
        panel?.ignoresMouseEvents = false
        NSApp.activate(ignoringOtherApps: true)
        panel?.makeKeyAndOrderFront(nil)
    }

    func toggleDrawOverlay() {
        state.collapse(force: true)
        drawController.toggle { [weak self] active in
            self?.state.isDrawModeActive = active
        }
    }

    func toggleFromDock() {
        expandPanelFrameIfNeeded()
        state.toggle()
        if state.isExpanded { activateKeyFocus() }
    }

    func openTabFromDock(_ tab: NotchTab) {
        expandPanelFrameIfNeeded()
        state.expand(to: tab)
        activateKeyFocus()
    }

    private func setupMenuBarItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            button.image = NSImage(systemSymbolName: "rectangle.topthird.inset.filled", accessibilityDescription: "New Frame")
        }

        let menu = NSMenu()
        menu.addItem(withTitle: "Toggle Notch Island (⌥N)", action: #selector(menuToggleNotch), keyEquivalent: "")
        menu.addItem(withTitle: "Search Bar (⌥Space)", action: #selector(menuOpenSearch), keyEquivalent: "")
        menu.addItem(withTitle: "Ask & Talk AI (⌥⇧Space)", action: #selector(menuOpenAsk), keyEquivalent: "")
        menu.addItem(withTitle: "Draw Over Screen (⌥⇧D)", action: #selector(menuToggleDraw), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit New Frame", action: #selector(menuQuit), keyEquivalent: "q")

        for menuItem in menu.items {
            menuItem.target = self
        }
        item.menu = menu
        self.statusItem = item
    }

    @objc private func menuToggleNotch() {
        expandPanelFrameIfNeeded()
        state.toggle()
        if state.isExpanded { activateKeyFocus() }
    }

    @objc private func menuOpenSearch() {
        expandPanelFrameIfNeeded()
        state.expand(to: .search)
        activateKeyFocus()
    }

    @objc private func menuOpenAsk() {
        expandPanelFrameIfNeeded()
        state.expand(to: .ask)
        activateKeyFocus()
    }

    @objc private func menuToggleDraw() {
        toggleDrawOverlay()
    }

    @objc private func menuQuit() {
        NSApp.terminate(nil)
    }

    // MARK: - Mouse Pass-Through & Outside Click Collapse
    private func setupMouseMonitors() {
        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.state.isExpanded, !self.state.isPinnedOpen else { return }
                let mouseLoc = NSEvent.mouseLocation
                if !self.activeNotchScreenRect().contains(mouseLoc) {
                    self.state.collapse()
                }
            }
        }

        globalMoveMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged]) { [weak self] event in
            Task { @MainActor in
                self?.handlePointerMove(isDragging: event.type == .leftMouseDragged)
            }
        }

        localMoveMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged]) { [weak self] event in
            Task { @MainActor in
                self?.handlePointerMove(isDragging: event.type == .leftMouseDragged)
            }
            return event
        }
    }

    private func handlePointerMove(isDragging: Bool) {
        let mouseLoc = NSEvent.mouseLocation
        let notchRect = activeNotchScreenRect()
        let inside = notchRect.contains(mouseLoc)

        if inside {
            panel?.ignoresMouseEvents = false
            if isDragging && !state.isExpanded {
                expandPanelFrameIfNeeded()
                state.isDragTargeted = true
                state.expand(to: .shelf)
            } else if state.presentation == .compact {
                expandPanelFrameIfNeeded()
                withAnimation(.spring(response: 0.24, dampingFraction: 0.8)) {
                    state.presentation = .hovering
                }
            }
        } else {
            panel?.ignoresMouseEvents = true
            if state.presentation == .hovering {
                withAnimation(.spring(response: 0.24, dampingFraction: 0.82)) {
                    state.presentation = .compact
                }
            }
        }
    }

    private func updateMousePassThrough() {
        let inside = activeNotchScreenRect().contains(NSEvent.mouseLocation)
        panel?.ignoresMouseEvents = !inside
    }

    private func activeNotchScreenRect() -> CGRect {
        let size = state.currentSize
        let screen = state.metrics.screenFrame
        return CGRect(
            x: screen.midX - size.width / 2,
            y: screen.maxY - size.height,
            width: size.width,
            height: size.height
        )
    }

    private func setupScreenChangeListener() {
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.repositionPanel()
            }
        }
    }

    // MARK: - Carbon Global Hotkeys (⌥Space, ⌥N, ⌥⇧D, ⌥⇧Space)
    private func registerGlobalHotKeys() {
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()

        let callback: EventHandlerUPP = { _, eventRef, userData in
            guard let eventRef, let userData else { return noErr }
            var hotKeyID = EventHotKeyID()
            GetEventParameter(
                eventRef,
                EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID),
                nil,
                MemoryLayout<EventHotKeyID>.size,
                nil,
                &hotKeyID
            )
            let controller = Unmanaged<NotchWindowController>.fromOpaque(userData).takeUnretainedValue()
            Task { @MainActor in
                controller.handleHotKey(id: hotKeyID.id)
            }
            return noErr
        }

        InstallEventHandler(GetApplicationEventTarget(), callback, 1, &eventType, selfPtr, &hotKeyHandlerRef)

        registerHotKey(id: 1, keyCode: UInt32(kVK_Space), modifiers: UInt32(optionKey))
        registerHotKey(id: 2, keyCode: UInt32(kVK_ANSI_N), modifiers: UInt32(optionKey))
        registerHotKey(id: 3, keyCode: UInt32(kVK_ANSI_D), modifiers: UInt32(optionKey | shiftKey))
        registerHotKey(id: 4, keyCode: UInt32(kVK_Space), modifiers: UInt32(optionKey | shiftKey))
    }

    private func registerHotKey(id: UInt32, keyCode: UInt32, modifiers: UInt32) {
        var ref: EventHotKeyRef?
        let hotKeyID = EventHotKeyID(signature: OSType(0x584E5243), id: id)
        RegisterEventHotKey(keyCode, modifiers, hotKeyID, GetApplicationEventTarget(), 0, &ref)
        hotKeyRefs.append(ref)
    }

    private func handleHotKey(id: UInt32) {
        expandPanelFrameIfNeeded()
        switch id {
        case 1:
            state.toggle(tab: .search)
            if state.isExpanded { activateKeyFocus() }
        case 2:
            state.toggle()
            if state.isExpanded { activateKeyFocus() }
        case 3:
            toggleDrawOverlay()
        case 4:
            state.toggle(tab: .ask)
            if state.isExpanded { activateKeyFocus() }
        default:
            break
        }
    }
}

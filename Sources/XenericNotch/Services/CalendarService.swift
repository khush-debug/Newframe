import Foundation
import EventKit
import SwiftUI
import AppKit

@MainActor
final class CalendarService: ObservableObject {
    @Published var events: [CalendarEventItem] = []
    @Published var reminders: [ReminderItem] = []
    @Published var eventAuthStatus: EKAuthorizationStatus = EKEventStore.authorizationStatus(for: .event)
    @Published var reminderAuthStatus: EKAuthorizationStatus = EKEventStore.authorizationStatus(for: .reminder)

    private let store = EKEventStore()
    private var notifiedEventIDs: Set<String> = []
    private var timer: Timer?
    private var storeObserver: NSObjectProtocol?

    var onPreMeetingAlert: ((CalendarEventItem, Int) -> Void)?

    var isCalendarAuthorized: Bool {
        eventAuthStatus == .fullAccess
    }

    var isRemindersAuthorized: Bool {
        reminderAuthStatus == .fullAccess
    }

    init() {
        refreshAuthorizationStatus()
        if eventAuthStatus == .notDetermined || reminderAuthStatus == .notDetermined {
            requestAllAccess()
        } else {
            loadAll()
        }
        observeStoreChanges()
        startPolling()
    }

    func refreshAuthorizationStatus() {
        eventAuthStatus = EKEventStore.authorizationStatus(for: .event)
        reminderAuthStatus = EKEventStore.authorizationStatus(for: .reminder)
    }

    func requestAllAccess() {
        requestCalendarAccess()
        requestRemindersAccess()
    }

    func requestCalendarAccess() {
        store.requestFullAccessToEvents { [weak self] granted, _ in
            Task { @MainActor in
                guard let self else { return }
                self.refreshAuthorizationStatus()
                if granted {
                    self.loadEvents()
                }
            }
        }
    }

    func requestRemindersAccess() {
        store.requestFullAccessToReminders { [weak self] granted, _ in
            Task { @MainActor in
                guard let self else { return }
                self.refreshAuthorizationStatus()
                if granted {
                    self.loadReminders()
                }
            }
        }
    }

    func openCalendarPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
            NSWorkspace.shared.open(url)
        }
    }

    func openRemindersPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Reminders") {
            NSWorkspace.shared.open(url)
        }
    }

    func loadAll() {
        refreshAuthorizationStatus()
        loadEvents()
        loadReminders()
    }

    func loadEvents() {
        refreshAuthorizationStatus()
        guard isCalendarAuthorized else {
            events = []
            return
        }

        let calendar = Calendar.current
        let startOfDay = calendar.startOfDay(for: Date())
        let endOfRange = calendar.date(byAdding: .day, value: 3, to: startOfDay) ?? Date().addingTimeInterval(259200)

        let predicate = store.predicateForEvents(withStart: startOfDay, end: endOfRange, calendars: nil)
        let ekEvents = store.events(matching: predicate)
            .sorted { $0.startDate < $1.startDate }

        events = ekEvents.map { ev in
            let url = ev.url ?? Self.extractMeetingURL(from: ev.location) ?? Self.extractMeetingURL(from: ev.notes)
            let cgColor = ev.calendar.cgColor
            let color = cgColor.flatMap { Color(cgColor: $0) } ?? Color.red
            return CalendarEventItem(
                id: ev.eventIdentifier ?? UUID().uuidString,
                title: ev.title ?? "Untitled Event",
                startDate: ev.startDate,
                endDate: ev.endDate,
                location: ev.location,
                meetingURL: url,
                calendarColor: color,
                isAllDay: ev.isAllDay
            )
        }
    }

    func loadReminders() {
        refreshAuthorizationStatus()
        guard isRemindersAuthorized else {
            reminders = []
            return
        }

        let predicate = store.predicateForIncompleteReminders(
            withDueDateStarting: nil,
            ending: nil,
            calendars: nil
        )
        store.fetchReminders(matching: predicate) { [weak self] ekReminders in
            let mapped = (ekReminders ?? [])
                .sorted { lhs, rhs in
                    let lDate = lhs.dueDateComponents?.date ?? .distantFuture
                    let rDate = rhs.dueDateComponents?.date ?? .distantFuture
                    return lDate < rDate
                }
                .prefix(12)
                .map { rem in
                    let color = rem.calendar.cgColor.flatMap { Color(cgColor: $0) } ?? Color.orange
                    return ReminderItem(
                        id: rem.calendarItemIdentifier,
                        title: rem.title ?? "Untitled Reminder",
                        dueDate: rem.dueDateComponents?.date,
                        listName: rem.calendar.title,
                        listColor: color,
                        isCompleted: rem.isCompleted,
                        priority: rem.priority
                    )
                }

            Task { @MainActor in
                self?.reminders = Array(mapped)
            }
        }
    }

    func toggleReminder(_ item: ReminderItem) {
        guard let ekReminder = store.calendarItem(withIdentifier: item.id) as? EKReminder else { return }
        ekReminder.isCompleted.toggle()
        do {
            try store.save(ekReminder, commit: true)
            loadReminders()
        } catch {
            loadReminders()
        }
    }

    var nextUpcomingEvent: CalendarEventItem? {
        let now = Date()
        return events.first { !$0.isAllDay && $0.endDate > now }
    }

    func checkMeetingReminders(leadMinutes: Int) {
        let now = Date()
        for event in events where !event.isAllDay {
            let mins = event.minutesUntilStart(from: now)
            if mins > 0 && mins <= leadMinutes && !notifiedEventIDs.contains(event.id) {
                notifiedEventIDs.insert(event.id)
                onPreMeetingAlert?(event, mins)
                break
            }
        }
    }

    private func observeStoreChanges() {
        storeObserver = NotificationCenter.default.addObserver(
            forName: .EKEventStoreChanged,
            object: store,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.loadAll()
            }
        }
    }

    private func startPolling() {
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.loadAll()
            }
        }
    }

    private static func extractMeetingURL(from text: String?) -> URL? {
        guard let text, !text.isEmpty else { return nil }
        let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        let matches = detector?.matches(in: text, options: [], range: range) ?? []
        for match in matches {
            if let url = match.url {
                let host = url.host?.lowercased() ?? ""
                if host.contains("zoom") || host.contains("meet.google") || host.contains("teams.microsoft") || host.contains("webex") || host.contains("around") {
                    return url
                }
            }
        }
        return matches.first?.url
    }
}

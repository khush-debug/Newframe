import SwiftUI
import AppKit
import EventKit

struct TodayTabView: View {
    @ObservedObject var calendarService: CalendarService
    @ObservedObject var systemData: SystemDataService
    @ObservedObject var state: NotchState

    private var todayString: String {
        let f = DateFormatter()
        f.dateFormat = "EEEE, MMM d"
        return f.string(from: Date())
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Header with real date, battery & reminder lead time
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(todayString)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(.white)
                    Text("Live MacBook Calendar & Reminders • \(systemData.frontmostAppName)")
                        .font(.system(size: 10.5))
                        .foregroundColor(.white.opacity(0.55))
                }

                Spacer()

                if systemData.hasBattery {
                    HStack(spacing: 4) {
                        Image(systemName: systemData.isCharging ? "battery.100.bolt" : "battery.75")
                            .font(.system(size: 10.5))
                            .foregroundColor(systemData.batteryLevel <= 20 && !systemData.isCharging ? .red : .green)
                        Text("\(systemData.batteryLevel)%")
                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                            .foregroundColor(.white.opacity(0.85))
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.white.opacity(0.08))
                    .clipShape(Capsule())
                }

                Menu {
                    ForEach([5, 10, 15], id: \.self) { mins in
                        Button("Remind \(mins)m before") {
                            state.meetingReminderLeadMinutes = mins
                        }
                    }
                } label: {
                    Label("\(state.meetingReminderLeadMinutes)m lead", systemImage: "bell.fill")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundColor(.white.opacity(0.85))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.white.opacity(0.08))
                        .clipShape(Capsule())
                }
                .menuStyle(.borderlessButton)

                Button {
                    calendarService.loadAll()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(.white.opacity(0.8))
                        .padding(6)
                        .background(Color.white.opacity(0.08))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 12) {
                // Left column: Calendar Events
                VStack(alignment: .leading, spacing: 6) {
                    Text("CALENDAR")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundColor(.white.opacity(0.45))

                    if !calendarService.isCalendarAuthorized {
                        permissionCard(
                            icon: "calendar.badge.exclamationmark",
                            title: "Connect Apple Calendar",
                            subtitle: calendarService.eventAuthStatus == .denied
                                ? "Enable access in System Settings → Privacy → Calendars."
                                : "Allow access to show your real MacBook meetings.",
                            buttonTitle: calendarService.eventAuthStatus == .denied ? "Open Settings" : "Allow Calendar",
                            action: {
                                if calendarService.eventAuthStatus == .denied {
                                    calendarService.openCalendarPrivacySettings()
                                } else {
                                    calendarService.requestCalendarAccess()
                                }
                            }
                        )
                    } else if calendarService.events.isEmpty {
                        emptyCard(icon: "calendar.badge.checkmark", title: "No upcoming events", subtitle: "Your Apple Calendar is clear for the next 3 days.")
                    } else {
                        ScrollView {
                            VStack(spacing: 6) {
                                ForEach(calendarService.events.prefix(6)) { event in
                                    HStack(spacing: 8) {
                                        RoundedRectangle(cornerRadius: 2.5)
                                            .fill(event.calendarColor)
                                            .frame(width: 3.5, height: 32)

                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(event.title)
                                                .font(.system(size: 12, weight: .semibold))
                                                .foregroundColor(.white)
                                                .lineLimit(1)
                                            Text(event.timeRangeString)
                                                .font(.system(size: 10))
                                                .foregroundColor(.white.opacity(0.55))
                                        }

                                        Spacer()

                                        let mins = event.minutesUntilStart()
                                        if !event.isAllDay && mins > 0 && mins <= 60 {
                                            Text("in \(mins)m")
                                                .font(.system(size: 10, weight: .bold))
                                                .foregroundColor(mins <= state.meetingReminderLeadMinutes ? .orange : .white.opacity(0.85))
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 3)
                                                .background(Color.white.opacity(0.08))
                                                .clipShape(Capsule())
                                        }

                                        if let url = event.meetingURL {
                                            Button("Join") {
                                                NSWorkspace.shared.open(url)
                                            }
                                            .buttonStyle(.plain)
                                            .font(.system(size: 10, weight: .bold))
                                            .foregroundColor(.black)
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 4)
                                            .background(event.calendarColor)
                                            .clipShape(Capsule())
                                        }
                                    }
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 6)
                                    .background(Color.white.opacity(0.05))
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                                }
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity)

                // Right column: Apple Reminders
                VStack(alignment: .leading, spacing: 6) {
                    Text("REMINDERS")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundColor(.white.opacity(0.45))

                    if !calendarService.isRemindersAuthorized {
                        permissionCard(
                            icon: "checklist",
                            title: "Connect Apple Reminders",
                            subtitle: calendarService.reminderAuthStatus == .denied
                                ? "Enable access in System Settings → Privacy → Reminders."
                                : "View and complete your MacBook reminders here.",
                            buttonTitle: calendarService.reminderAuthStatus == .denied ? "Open Settings" : "Allow Reminders",
                            action: {
                                if calendarService.reminderAuthStatus == .denied {
                                    calendarService.openRemindersPrivacySettings()
                                } else {
                                    calendarService.requestRemindersAccess()
                                }
                            }
                        )
                    } else if calendarService.reminders.isEmpty {
                        emptyCard(icon: "checkmark.seal.fill", title: "All caught up", subtitle: "No incomplete items in Apple Reminders.")
                    } else {
                        ScrollView {
                            VStack(spacing: 6) {
                                ForEach(calendarService.reminders) { rem in
                                    Button {
                                        calendarService.toggleReminder(rem)
                                    } label: {
                                        HStack(spacing: 8) {
                                            Image(systemName: rem.isCompleted ? "checkmark.circle.fill" : "circle")
                                                .font(.system(size: 14))
                                                .foregroundColor(rem.listColor)

                                            VStack(alignment: .leading, spacing: 1) {
                                                Text(rem.title)
                                                    .font(.system(size: 11.5, weight: .medium))
                                                    .foregroundColor(.white)
                                                    .lineLimit(1)
                                                HStack(spacing: 5) {
                                                    Text(rem.listName)
                                                        .font(.system(size: 9.5))
                                                        .foregroundColor(.white.opacity(0.45))
                                                    if let due = rem.dueDate {
                                                        Text("• \(due.formatted(date: .abbreviated, time: .shortened))")
                                                            .font(.system(size: 9.5))
                                                            .foregroundColor(due < Date() ? .red.opacity(0.85) : .white.opacity(0.45))
                                                            .lineLimit(1)
                                                    }
                                                }
                                            }
                                            Spacer()
                                        }
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 6)
                                        .background(Color.white.opacity(0.05))
                                        .clipShape(RoundedRectangle(cornerRadius: 10))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func permissionCard(icon: String, title: String, subtitle: String, buttonTitle: String, action: @escaping () -> Void) -> some View {
        VStack(spacing: 7) {
            Image(systemName: icon)
                .font(.system(size: 20))
                .foregroundColor(.orange)
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.white)
            Text(subtitle)
                .font(.system(size: 10))
                .foregroundColor(.white.opacity(0.55))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 8)
            Button(buttonTitle, action: action)
                .buttonStyle(.plain)
                .font(.system(size: 10.5, weight: .bold))
                .foregroundColor(.black)
                .padding(.horizontal, 11)
                .padding(.vertical, 5)
                .background(Color.white)
                .clipShape(Capsule())
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.white.opacity(0.04))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func emptyCard(icon: String, title: String, subtitle: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 20))
                .foregroundColor(.green.opacity(0.85))
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.white)
            Text(subtitle)
                .font(.system(size: 10))
                .foregroundColor(.white.opacity(0.5))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.white.opacity(0.04))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

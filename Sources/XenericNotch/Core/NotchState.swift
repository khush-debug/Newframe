import SwiftUI
import Combine

@MainActor
final class NotchState: ObservableObject {
    @Published var presentation: NotchPresentationState = .compact
    @Published var selectedTab: NotchTab = .today
    @Published var isPinnedOpen: Bool = false
    @Published var isDragTargeted: Bool = false
    @Published var metrics: NotchMetrics = NotchMetrics.current()

    // Alert / toast pill inside compact notch
    @Published var transientAlertTitle: String?
    @Published var transientAlertIcon: String = "bell.badge.fill"
    @Published var transientAlertColor: Color = .orange

    // Feature sub-states
    @Published var isDrawModeActive: Bool = false
    @Published var activePet: NotchPetKind = .pixelCat
    @Published var petBreakIntervalMinutes: Int = 45
    @Published var petSecondsRemaining: Int = 45 * 60
    @Published var petMoodMessage: String = "Purring quietly in the notch"
    @Published var isBreakDue: Bool = false

    // Meeting reminder threshold (minutes before event)
    @Published var meetingReminderLeadMinutes: Int = 10

    var isExpanded: Bool {
        presentation == .expanded
    }

    var currentSize: CGSize {
        switch presentation {
        case .compact:
            return CGSize(width: metrics.compactWidth, height: metrics.compactHeight)
        case .hovering:
            return CGSize(width: metrics.hoverWidth, height: metrics.hoverHeight)
        case .expanded:
            return CGSize(width: metrics.expandedWidth, height: metrics.expandedHeight)
        }
    }

    func expand(to tab: NotchTab? = nil) {
        if let tab {
            selectedTab = tab
        }
        withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
            presentation = .expanded
        }
    }

    func collapse(force: Bool = false) {
        if isPinnedOpen && !force { return }
        withAnimation(.spring(response: 0.30, dampingFraction: 0.82)) {
            presentation = .compact
            isDragTargeted = false
        }
    }

    func toggle(tab: NotchTab? = nil) {
        if isExpanded {
            if let tab, tab != selectedTab {
                selectedTab = tab
            } else {
                collapse(force: true)
            }
        } else {
            expand(to: tab)
        }
    }

    func showTransientAlert(title: String, icon: String = "sparkles", color: Color = .orange, duration: TimeInterval = 4.0) {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
            transientAlertTitle = title
            transientAlertIcon = icon
            transientAlertColor = color
        }
        Task {
            try? await Task.sleep(nanoseconds: UInt64(duration * 1_000_000_000))
            if self.transientAlertTitle == title {
                withAnimation(.easeOut(duration: 0.25)) {
                    self.transientAlertTitle = nil
                }
            }
        }
    }
}

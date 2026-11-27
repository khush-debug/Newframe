import SwiftUI

struct NotchIslandView: View {
    @ObservedObject var state: NotchState
    @ObservedObject var systemData: SystemDataService
    @ObservedObject var calendarService: CalendarService
    @ObservedObject var musicService: MusicService
    @ObservedObject var shelfService: ShelfAndFilesService
    @ObservedObject var searchService: SearchService
    @ObservedObject var aiService: AIService
    @ObservedObject var freeUpService: FreeUpService

    let onToggleDraw: () -> Void
    let onRequestKeyFocus: () -> Void

    var body: some View {
        let size = state.currentSize

        ZStack(alignment: .top) {
            VStack(spacing: 0) {
                if state.isExpanded {
                    expandedNotchContent
                        .frame(width: size.width, height: size.height)
                } else {
                    compactNotchContent
                        .frame(width: size.width, height: size.height)
                }
            }
            .background(
                NotchSilhouetteShape(
                    topCornerRadius: state.isExpanded ? 14 : 9,
                    bottomCornerRadius: state.isExpanded ? 26 : 15
                )
                .fill(Color(red: 0.025, green: 0.025, blue: 0.032))
            )
            .overlay(
                NotchSilhouetteShape(
                    topCornerRadius: state.isExpanded ? 14 : 9,
                    bottomCornerRadius: state.isExpanded ? 26 : 15
                )
                .stroke(
                    state.isDragTargeted
                        ? Color.blue.opacity(0.9)
                        : Color.white.opacity(state.isExpanded ? 0.14 : 0.09),
                    lineWidth: state.isDragTargeted ? 1.8 : 1.0
                )
            )
            .shadow(color: .black.opacity(state.isExpanded ? 0.55 : 0.25), radius: state.isExpanded ? 26 : 8, y: state.isExpanded ? 12 : 4)
            .onTapGesture {
                if !state.isExpanded {
                    state.expand()
                    onRequestKeyFocus()
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    // MARK: - Compact / Hovering Notch (sits around hardware notch)
    private var compactNotchContent: some View {
        HStack(spacing: 0) {
            // Left Wing Ear: Alert pill or Notch Pet
            HStack(spacing: 5) {
                if let alert = state.transientAlertTitle {
                    Image(systemName: state.transientAlertIcon)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(state.transientAlertColor)
                    Text(alert)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                } else {
                    NotchPetSprite(
                        pet: state.activePet,
                        isExcited: musicService.track.isPlaying || state.isBreakDue,
                        isBreakDue: state.isBreakDue,
                        size: 16
                    )
                    if state.presentation == .hovering {
                        Text(state.isBreakDue ? "Break!" : "Open")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundColor(.white.opacity(0.85))
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 14)

            // Center spacer aligned to physical MacBook camera notch
            Spacer()
                .frame(width: max(state.metrics.physicalNotchWidth - 16, 140))

            // Right Wing Ear: Music Visualizer or Next Meeting Countdown
            HStack(spacing: 5) {
                if musicService.track.isPlaying {
                    HStack(alignment: .bottom, spacing: 2) {
                        ForEach(0..<4, id: \.self) { idx in
                            Capsule()
                                .fill(Color(red: 0.20, green: 0.88, blue: 0.50))
                                .frame(width: 2.5, height: 3 + musicService.audioLevels[idx] * 11)
                        }
                    }
                    .frame(height: 14)
                } else if let next = calendarService.nextUpcomingEvent,
                          next.minutesUntilStart() <= 60,
                          next.minutesUntilStart() > 0 {
                    Circle()
                        .fill(next.calendarColor)
                        .frame(width: 6, height: 6)
                    Text("\(next.minutesUntilStart())m")
                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                        .foregroundColor(.white.opacity(0.9))
                } else {
                    Circle()
                        .fill(aiService.isClapToWakeEnabled ? Color.orange : Color.white.opacity(0.28))
                        .frame(width: 6, height: 6)
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.trailing, 14)
        }
        .padding(.bottom, 2)
    }

    // MARK: - Expanded Notch Island
    private var expandedNotchContent: some View {
        VStack(spacing: 10) {
            // Top bar: Left utility status, Center notch clearance, Right quick actions
            HStack(spacing: 8) {
                // Brand + Pet badge + live Mac battery/app pill
                HStack(spacing: 6) {
                    NotchPetSprite(
                        pet: state.activePet,
                        isExcited: musicService.track.isPlaying,
                        isBreakDue: state.isBreakDue,
                        size: 15
                    )
                    Text("New Frame")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundColor(.white.opacity(0.9))

                    if systemData.hasBattery {
                        Text("• \(systemData.batteryLevel)%")
                            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                            .foregroundColor(systemData.isCharging ? .green : .white.opacity(0.55))
                    }
                }
                .padding(.leading, 4)

                Spacer()

                // Quick Draw ("pens over everything")
                Button {
                    onToggleDraw()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "pencil.tip.crop.circle")
                            .font(.system(size: 11))
                        Text("Draw")
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                    .foregroundColor(state.isDrawModeActive ? .black : .white.opacity(0.85))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(state.isDrawModeActive ? Color.yellow : Color.white.opacity(0.08))
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .help("Draw over any screen (⌥⇧D)")

                // Pin toggle
                Button {
                    state.isPinnedOpen.toggle()
                } label: {
                    Image(systemName: state.isPinnedOpen ? "pin.fill" : "pin")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(state.isPinnedOpen ? .orange : .white.opacity(0.65))
                        .frame(width: 24, height: 24)
                        .background(Color.white.opacity(0.07))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .help("Keep notch expanded")

                // Collapse button
                Button {
                    state.collapse(force: true)
                } label: {
                    Image(systemName: "chevron.up")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundColor(.white.opacity(0.65))
                        .frame(width: 24, height: 24)
                        .background(Color.white.opacity(0.07))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
            }
            .padding(.top, max(state.metrics.physicalNotchHeight - 10, 14))
            .padding(.horizontal, 18)

            // Navigation Tab Strip
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(NotchTab.allCases) { tab in
                        Button {
                            withAnimation(.spring(response: 0.25, dampingFraction: 0.82)) {
                                state.selectedTab = tab
                            }
                            if tab == .search || tab == .ask {
                                onRequestKeyFocus()
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: tab.icon)
                                    .font(.system(size: 11, weight: .semibold))
                                Text(tab.rawValue)
                                    .font(.system(size: 11.5, weight: .semibold))
                            }
                            .foregroundColor(state.selectedTab == tab ? .black : .white.opacity(0.75))
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .background(state.selectedTab == tab ? tab.accentColor : Color.white.opacity(0.07))
                            .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 18)
            }

            // Active Tab Content Area
            Group {
                switch state.selectedTab {
                case .today:
                    TodayTabView(calendarService: calendarService, systemData: systemData, state: state)
                case .music:
                    MusicTabView(musicService: musicService, systemData: systemData)
                case .shelf:
                    ShelfTabView(shelfService: shelfService, systemData: systemData)
                case .search:
                    SearchTabView(searchService: searchService)
                case .ask:
                    AskTabView(aiService: aiService)
                case .freeUp:
                    FreeUpTabView(freeUpService: freeUpService, systemData: systemData)
                case .pets:
                    PetsTabView(state: state)
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 14)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

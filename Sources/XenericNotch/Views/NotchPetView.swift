import SwiftUI

struct NotchPetSprite: View {
    let pet: NotchPetKind
    let isExcited: Bool
    let isBreakDue: Bool
    let size: CGFloat

    @State private var bounce: Bool = false

    var body: some View {
        ZStack {
            Circle()
                .fill(pet.accent.opacity(isBreakDue ? 0.35 : 0.16))
                .frame(width: size + 6, height: size + 6)

            Text(pet.emoji)
                .font(.system(size: size))
                .offset(y: bounce ? (isExcited ? -3.0 : -1.4) : 0.8)
                .rotationEffect(.degrees(bounce && isBreakDue ? 8 : 0))
        }
        .onAppear {
            withAnimation(.easeInOut(duration: isExcited ? 0.38 : 1.1).repeatForever(autoreverses: true)) {
                bounce = true
            }
        }
    }
}

struct PetsTabView: View {
    @ObservedObject var state: NotchState

    private var formattedCountdown: String {
        let mins = state.petSecondsRemaining / 60
        let secs = state.petSecondsRemaining % 60
        return String(format: "%02d:%02d", mins, secs)
    }

    var body: some View {
        HStack(spacing: 16) {
            // Left: Companion Stage
            VStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16)
                        .fill(Color.white.opacity(0.05))
                        .overlay(
                            RoundedRectangle(cornerRadius: 16)
                                .stroke(state.activePet.accent.opacity(0.35), lineWidth: 1)
                        )

                    VStack(spacing: 8) {
                        NotchPetSprite(
                            pet: state.activePet,
                            isExcited: state.isBreakDue,
                            isBreakDue: state.isBreakDue,
                            size: 46
                        )

                        Text(state.activePet.rawValue)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.white)

                        Text(state.isBreakDue ? "Time to stretch & hydrate!" : state.petMoodMessage)
                            .font(.system(size: 11))
                            .foregroundColor(state.isBreakDue ? state.activePet.accent : .white.opacity(0.62))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 10)
                    }
                    .padding(.vertical, 12)
                }

                HStack(spacing: 6) {
                    ForEach(NotchPetKind.allCases) { pet in
                        Button {
                            state.activePet = pet
                            state.petMoodMessage = "\(pet.rawValue) hopped onto the notch!"
                        } label: {
                            HStack(spacing: 4) {
                                Text(pet.emoji)
                                Text(pet.rawValue.components(separatedBy: " ").first ?? "")
                                    .font(.system(size: 11, weight: .medium))
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(state.activePet == pet ? pet.accent.opacity(0.25) : Color.white.opacity(0.06))
                            .foregroundColor(.white)
                            .clipShape(Capsule())
                            .overlay(
                                Capsule().stroke(state.activePet == pet ? pet.accent : Color.clear, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(maxWidth: .infinity)

            // Right: Break Reminder & Care Controls
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("Break Guardian", systemImage: "heart.text.square.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
                    Spacer()
                    Text(formattedCountdown)
                        .font(.system(size: 18, weight: .bold, design: .monospaced))
                        .foregroundColor(state.isBreakDue ? .orange : state.activePet.accent)
                }

                Text("Your notch pet watches your focus streak and gently taps the notch when it's time to rest your eyes and stretch.")
                    .font(.system(size: 11))
                    .foregroundColor(.white.opacity(0.6))
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 8) {
                    Text("Interval:")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.white.opacity(0.7))

                    ForEach([20, 45, 60], id: \.self) { mins in
                        Button("\(mins)m") {
                            state.petBreakIntervalMinutes = mins
                            state.petSecondsRemaining = mins * 60
                            state.isBreakDue = false
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: .semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(state.petBreakIntervalMinutes == mins ? Color.white : Color.white.opacity(0.08))
                        .foregroundColor(state.petBreakIntervalMinutes == mins ? .black : .white)
                        .clipShape(Capsule())
                    }
                }

                Spacer()

                HStack(spacing: 8) {
                    Button {
                        state.isBreakDue = false
                        state.petSecondsRemaining = state.petBreakIntervalMinutes * 60
                        state.petMoodMessage = "Refreshed! Back in focus mode."
                    } label: {
                        Label(state.isBreakDue ? "Took Break!" : "Reset Timer", systemImage: "checkmark.circle.fill")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.black)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(state.activePet.accent)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)

                    Button {
                        state.isBreakDue = true
                        state.petSecondsRemaining = 0
                        state.showTransientAlert(title: "\(state.activePet.emoji) Break time! Rest eyes 20s", icon: "cup.and.saucer.fill", color: state.activePet.accent)
                    } label: {
                        Text("Test Nudge")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Color.white.opacity(0.09))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(14)
            .background(Color.white.opacity(0.04))
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .frame(maxWidth: .infinity)
        }
    }
}

import SwiftUI

struct FreeUpTabView: View {
    @ObservedObject var freeUpService: FreeUpService
    @ObservedObject var systemData: SystemDataService

    var body: some View {
        VStack(spacing: 10) {
            // Real MacBook SSD Disk Usage Bar
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("MacBook SSD • \(systemData.diskSummary)")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.white)
                        Text("Scans real ~/Library/Caches, Logs, DerivedData, Trash & large Downloads.")
                            .font(.system(size: 10.5))
                            .foregroundColor(.white.opacity(0.55))
                    }
                    Spacer()

                    Button {
                        systemData.refreshAll()
                        freeUpService.scan()
                    } label: {
                        Label(freeUpService.isScanning ? "Scanning..." : "Rescan", systemImage: "arrow.clockwise")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color.white.opacity(0.09))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(freeUpService.isScanning)
                }

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.1)).frame(height: 6)
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [Color(red: 0.24, green: 0.82, blue: 0.82), Color.blue],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: geo.size.width * systemData.diskUsedFraction, height: 6)
                    }
                }
                .frame(height: 6)
            }

            if let msg = freeUpService.statusMessage {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.seal.fill")
                        .foregroundColor(.teal)
                    Text(msg)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(.teal)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            ScrollView {
                VStack(spacing: 6) {
                    ForEach(freeUpService.categories) { item in
                        Button {
                            freeUpService.toggleSelection(item)
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: item.isSelected ? "checkmark.circle.fill" : "circle")
                                    .font(.system(size: 15))
                                    .foregroundColor(item.isSelected ? .teal : .white.opacity(0.35))

                                VStack(alignment: .leading, spacing: 1) {
                                    Text(item.name)
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(.white)
                                    Text(item.subtitle)
                                        .font(.system(size: 10))
                                        .foregroundColor(.white.opacity(0.5))
                                }

                                Spacer()

                                Text(item.formattedSize)
                                    .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                                    .foregroundColor(item.sizeBytes > 0 ? .white : .white.opacity(0.4))
                            }
                            .padding(.horizontal, 11)
                            .padding(.vertical, 8)
                            .background(Color.white.opacity(0.05))
                            .clipShape(RoundedRectangle(cornerRadius: 11))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            HStack {
                Text("Selected to clean: \(freeUpService.totalReclaimableFormatted)")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.white.opacity(0.85))
                Spacer()
                Button {
                    freeUpService.cleanSelected()
                } label: {
                    HStack(spacing: 6) {
                        if freeUpService.isCleaning {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "sparkles")
                        }
                        Text(freeUpService.isCleaning ? "Cleaning..." : "Clean Safely")
                    }
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(.black)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(freeUpService.totalSelectedBytes > 0 ? Color(red: 0.24, green: 0.86, blue: 0.84) : Color.white.opacity(0.25))
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(freeUpService.totalSelectedBytes == 0 || freeUpService.isCleaning)
            }
        }
    }
}

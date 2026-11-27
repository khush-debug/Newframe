import SwiftUI

struct SearchTabView: View {
    @ObservedObject var searchService: SearchService
    @FocusState private var isSearchFocused: Bool
    @State private var selectedIndex: Int = 0
    @State private var copiedBanner: String?

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.purple.opacity(0.9))

                TextField("Search apps, math (e.g. 15% of 420), #hex, files, or web...", text: $searchService.query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundColor(.white)
                    .focused($isSearchFocused)
                    .onChange(of: searchService.query) { _, newValue in
                        selectedIndex = 0
                        searchService.updateQuery(newValue)
                    }
                    .onSubmit {
                        if searchService.results.indices.contains(selectedIndex) {
                            trigger(searchService.results[selectedIndex])
                        }
                    }

                if !searchService.query.isEmpty {
                    Button {
                        searchService.updateQuery("")
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.white.opacity(0.45))
                    }
                    .buttonStyle(.plain)
                }

                Text("⌥ Space")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundColor(.white.opacity(0.45))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(Color.white.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 5))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(Color.white.opacity(0.07))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.12), lineWidth: 1))

            if let copiedBanner {
                Text(copiedBanner)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(Color.green.opacity(0.9))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            ScrollView {
                VStack(spacing: 5) {
                    ForEach(Array(searchService.results.enumerated()), id: \.element.id) { idx, item in
                        Button {
                            trigger(item)
                        } label: {
                            HStack(spacing: 10) {
                                resultIcon(for: item)

                                VStack(alignment: .leading, spacing: 1) {
                                    Text(item.title)
                                        .font(.system(size: 12.5, weight: .semibold))
                                        .foregroundColor(.white)
                                        .lineLimit(1)
                                    Text(item.subtitle)
                                        .font(.system(size: 10.5))
                                        .foregroundColor(.white.opacity(0.5))
                                        .lineLimit(1)
                                }

                                Spacer()

                                if idx == selectedIndex {
                                    Text("↵")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundColor(.white.opacity(0.6))
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(idx == selectedIndex ? Color.white.opacity(0.12) : Color.white.opacity(0.04))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                        .buttonStyle(.plain)
                        .onHover { inside in
                            if inside { selectedIndex = idx }
                        }
                    }
                }
            }
        }
        .onAppear {
            isSearchFocused = true
            searchService.updateQuery(searchService.query)
        }
    }

    @ViewBuilder
    private func resultIcon(for item: SearchResultItem) -> some View {
        switch item.kind {
        case .colorPreview(_, let color):
            RoundedRectangle(cornerRadius: 6)
                .fill(color)
                .frame(width: 24, height: 24)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.white.opacity(0.35), lineWidth: 1))
        default:
            if let appIcon = item.appIcon {
                Image(nsImage: appIcon)
                    .resizable()
                    .frame(width: 24, height: 24)
            } else {
                Image(systemName: item.iconName ?? "sparkles")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.purple.opacity(0.9))
                    .frame(width: 24, height: 24)
                    .background(Color.white.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            }
        }
    }

    private func trigger(_ item: SearchResultItem) {
        searchService.execute(item)
        switch item.kind {
        case .calculator(_, let value):
            copiedBanner = "Copied \(value) to clipboard"
        case .colorPreview(let hex, _):
            copiedBanner = "Copied \(hex) to clipboard"
        default:
            break
        }
    }
}

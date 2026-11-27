import SwiftUI
import AppKit

struct DrawStroke: Identifiable {
    let id = UUID()
    let tool: DrawingTool
    let color: Color
    let lineWidth: CGFloat
    var points: [CGPoint]
}

@MainActor
final class DrawCanvasState: ObservableObject {
    @Published var strokes: [DrawStroke] = []
    @Published var currentStroke: DrawStroke?
    @Published var selectedTool: DrawingTool = .pen
    @Published var selectedColor: Color = Color(red: 0.98, green: 0.36, blue: 0.34)
    @Published var brushWidth: CGFloat = 4.5

    let palette: [Color] = [
        Color(red: 0.98, green: 0.36, blue: 0.34),
        Color(red: 0.99, green: 0.72, blue: 0.22),
        Color(red: 0.24, green: 0.86, blue: 0.52),
        Color(red: 0.30, green: 0.65, blue: 1.00),
        Color(red: 0.78, green: 0.48, blue: 1.00),
        .white
    ]

    func beginStroke(at point: CGPoint) {
        if selectedTool == .eraser {
            eraseNear(point)
            return
        }
        let width: CGFloat = (selectedTool == .highlighter) ? brushWidth * 3.8 : brushWidth
        let color: Color = (selectedTool == .highlighter) ? selectedColor.opacity(0.36) : selectedColor
        currentStroke = DrawStroke(tool: selectedTool, color: color, lineWidth: width, points: [point])
    }

    func continueStroke(at point: CGPoint) {
        if selectedTool == .eraser {
            eraseNear(point)
            return
        }
        guard var stroke = currentStroke else { return }
        if stroke.tool == .arrow || stroke.tool == .rectangle {
            if stroke.points.count <= 1 {
                stroke.points.append(point)
            } else {
                stroke.points[1] = point
            }
        } else {
            stroke.points.append(point)
        }
        currentStroke = stroke
    }

    func endStroke() {
        if let stroke = currentStroke, !stroke.points.isEmpty {
            strokes.append(stroke)
        }
        currentStroke = nil
    }

    func undo() {
        if !strokes.isEmpty {
            strokes.removeLast()
        }
    }

    func clear() {
        strokes.removeAll()
        currentStroke = nil
    }

    private func eraseNear(_ point: CGPoint) {
        let threshold: CGFloat = 24
        strokes.removeAll { stroke in
            stroke.points.contains { p in
                hypot(p.x - point.x, p.y - point.y) < threshold
            }
        }
    }
}

struct DrawOverlayView: View {
    @ObservedObject var canvasState: DrawCanvasState
    let onClose: () -> Void

    var body: some View {
        ZStack(alignment: .top) {
            // Subtle dim border so user knows screen draw mode is active, while keeping screen clearly visible
            Color.black.opacity(0.03)
                .ignoresSafeArea()

            Canvas { context, _ in
                for stroke in canvasState.strokes {
                    draw(stroke, in: &context)
                }
                if let active = canvasState.currentStroke {
                    draw(active, in: &context)
                }
            }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        if canvasState.currentStroke == nil {
                            canvasState.beginStroke(at: value.location)
                        } else {
                            canvasState.continueStroke(at: value.location)
                        }
                    }
                    .onEnded { _ in
                        canvasState.endStroke()
                    }
            )

            // Floating Draw Toolbar anchored below the notch
            HStack(spacing: 10) {
                HStack(spacing: 4) {
                    ForEach(DrawingTool.allCases) { tool in
                        Button {
                            canvasState.selectedTool = tool
                        } label: {
                            Image(systemName: tool.icon)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(canvasState.selectedTool == tool ? .black : .white.opacity(0.85))
                                .frame(width: 28, height: 28)
                                .background(canvasState.selectedTool == tool ? Color.white : Color.white.opacity(0.08))
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                        .buttonStyle(.plain)
                        .help(tool.rawValue)
                    }
                }

                Divider().frame(height: 20).background(Color.white.opacity(0.2))

                HStack(spacing: 6) {
                    ForEach(Array(canvasState.palette.enumerated()), id: \.offset) { _, color in
                        Circle()
                            .fill(color)
                            .frame(width: 16, height: 16)
                            .overlay(
                                Circle()
                                    .stroke(Color.white, lineWidth: canvasState.selectedColor == color ? 2 : 0)
                                    .padding(-2)
                            )
                            .onTapGesture {
                                canvasState.selectedColor = color
                                if canvasState.selectedTool == .eraser {
                                    canvasState.selectedTool = .pen
                                }
                            }
                    }
                }

                Divider().frame(height: 20).background(Color.white.opacity(0.2))

                Button {
                    canvasState.undo()
                } label: {
                    Image(systemName: "arrow.uturn.backward")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white.opacity(0.9))
                        .frame(width: 28, height: 28)
                        .background(Color.white.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)

                Button {
                    canvasState.clear()
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.red.opacity(0.9))
                        .frame(width: 28, height: 28)
                        .background(Color.white.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)

                Button {
                    onClose()
                } label: {
                    Text("Done (Esc)")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.black)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.white)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(.ultraThinMaterial)
            .background(Color.black.opacity(0.75))
            .clipShape(Capsule())
            .overlay(Capsule().stroke(Color.white.opacity(0.18), lineWidth: 1))
            .shadow(color: .black.opacity(0.4), radius: 18, y: 8)
            .padding(.top, 54)
        }
    }

    private func draw(_ stroke: DrawStroke, in context: inout GraphicsContext) {
        guard let first = stroke.points.first else { return }

        switch stroke.tool {
        case .pen, .highlighter:
            var path = Path()
            path.move(to: first)
            for pt in stroke.points.dropFirst() {
                path.addLine(to: pt)
            }
            context.stroke(
                path,
                with: .color(stroke.color),
                style: StrokeStyle(lineWidth: stroke.lineWidth, lineCap: .round, lineJoin: .round)
            )

        case .rectangle:
            guard let last = stroke.points.last else { return }
            let rect = CGRect(
                x: min(first.x, last.x),
                y: min(first.y, last.y),
                width: abs(last.x - first.x),
                height: abs(last.y - first.y)
            )
            context.stroke(
                Path(roundedRect: rect, cornerRadius: 6),
                with: .color(stroke.color),
                style: StrokeStyle(lineWidth: stroke.lineWidth, lineCap: .round, lineJoin: .round)
            )

        case .arrow:
            guard let last = stroke.points.last else { return }
            var path = Path()
            path.move(to: first)
            path.addLine(to: last)

            let angle = atan2(last.y - first.y, last.x - first.x)
            let headLen: CGFloat = 16
            let p1 = CGPoint(x: last.x - headLen * cos(angle - .pi / 6), y: last.y - headLen * sin(angle - .pi / 6))
            let p2 = CGPoint(x: last.x - headLen * cos(angle + .pi / 6), y: last.y - headLen * sin(angle + .pi / 6))
            path.move(to: last)
            path.addLine(to: p1)
            path.move(to: last)
            path.addLine(to: p2)

            context.stroke(
                path,
                with: .color(stroke.color),
                style: StrokeStyle(lineWidth: stroke.lineWidth, lineCap: .round, lineJoin: .round)
            )

        case .eraser:
            break
        }
    }
}

@MainActor
final class DrawWindowController {
    private var panel: NSPanel?
    let canvasState = DrawCanvasState()
    private var keyMonitor: Any?

    func toggle(onStateChange: @escaping (Bool) -> Void) {
        if panel != nil {
            close()
            onStateChange(false)
        } else {
            open(onStateChange: onStateChange)
            onStateChange(true)
        }
    }

    func open(onStateChange: @escaping (Bool) -> Void) {
        guard panel == nil, let screen = NSScreen.main else { return }
        let overlay = NSPanel(
            contentRect: screen.frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        overlay.level = .screenSaver
        overlay.backgroundColor = .clear
        overlay.isOpaque = false
        overlay.hasShadow = false
        overlay.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        overlay.contentView = NSHostingView(rootView: DrawOverlayView(canvasState: canvasState) { [weak self] in
            self?.close()
            onStateChange(false)
        })
        overlay.makeKeyAndOrderFront(nil)
        self.panel = overlay

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 { // Esc
                self?.close()
                onStateChange(false)
                return nil
            }
            return event
        }
    }

    func close() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
        panel?.orderOut(nil)
        panel = nil
    }
}

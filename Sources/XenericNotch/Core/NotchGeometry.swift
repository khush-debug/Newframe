import SwiftUI
import AppKit

struct NotchMetrics {
    let screenFrame: CGRect
    let hasHardwareNotch: Bool
    let physicalNotchWidth: CGFloat
    let physicalNotchHeight: CGFloat

    var compactWidth: CGFloat {
        // Hardware notch + left & right wing ears for Pet / Visualizer / Meeting badge
        max(physicalNotchWidth + 112, 304)
    }

    var compactHeight: CGFloat {
        max(physicalNotchHeight, 34)
    }

    var hoverWidth: CGFloat {
        compactWidth + 28
    }

    var hoverHeight: CGFloat {
        compactHeight + 8
    }

    var expandedWidth: CGFloat {
        min(700, screenFrame.width - 48)
    }

    var expandedHeight: CGFloat {
        368
    }

    /// Maximum panel canvas size so window frame never needs constant reallocation during spring animation
    var panelSize: CGSize {
        CGSize(width: expandedWidth + 40, height: expandedHeight + 28)
    }

    static func current(for screen: NSScreen? = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? NSScreen.main) -> NotchMetrics {
        guard let screen else {
            return NotchMetrics(
                screenFrame: CGRect(x: 0, y: 0, width: 1440, height: 900),
                hasHardwareNotch: false,
                physicalNotchWidth: 188,
                physicalNotchHeight: 34
            )
        }

        let topInset = screen.safeAreaInsets.top
        var notchWidth: CGFloat = 188
        var hasNotch = false

        if topInset > 0,
           let leftArea = screen.auxiliaryTopLeftArea,
           let rightArea = screen.auxiliaryTopRightArea {
            let gap = screen.frame.width - leftArea.width - rightArea.width
            if gap > 80 && gap < 360 {
                notchWidth = gap
                hasNotch = true
            }
        }

        return NotchMetrics(
            screenFrame: screen.frame,
            hasHardwareNotch: hasNotch,
            physicalNotchWidth: notchWidth,
            physicalNotchHeight: hasNotch ? topInset : 34
        )
    }
}

/// Authentic MacBook Dynamic Island / Notch silhouette with concave top ears and smooth bottom corners.
struct NotchSilhouetteShape: Shape {
    var topCornerRadius: CGFloat = 10
    var bottomCornerRadius: CGFloat = 22

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(topCornerRadius, bottomCornerRadius) }
        set {
            topCornerRadius = newValue.first
            bottomCornerRadius = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let topR = min(topCornerRadius, rect.width / 6, rect.height / 3)
        let botR = min(bottomCornerRadius, rect.width / 2 - topR, rect.height - topR)

        // Start at far top-left (flush with top bezel, flaring outward)
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))

        // Concave flare into left side wall
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + topR, y: rect.minY + topR),
            control: CGPoint(x: rect.minX + topR, y: rect.minY)
        )

        // Left vertical edge down to bottom-left corner
        path.addLine(to: CGPoint(x: rect.minX + topR, y: rect.maxY - botR))

        // Bottom-left rounded corner
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + topR + botR, y: rect.maxY),
            control: CGPoint(x: rect.minX + topR, y: rect.maxY)
        )

        // Bottom edge
        path.addLine(to: CGPoint(x: rect.maxX - topR - botR, y: rect.maxY))

        // Bottom-right rounded corner
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX - topR, y: rect.maxY - botR),
            control: CGPoint(x: rect.maxX - topR, y: rect.maxY)
        )

        // Right vertical edge up to concave flare
        path.addLine(to: CGPoint(x: rect.maxX - topR, y: rect.minY + topR))

        // Concave flare out to far top-right
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY),
            control: CGPoint(x: rect.maxX - topR, y: rect.minY)
        )

        path.closeSubpath()
        return path
    }
}

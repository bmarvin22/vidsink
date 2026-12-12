import SwiftUI

/// The VidSink mark: a down feather that points down, so it also reads as the download arrow.
/// The numbers match `scripts/make-icon.swift`, so the sidebar and the icon agree.
struct VidSinkMark: View {
    var size: CGFloat = 22
    var showsPlate: Bool = true

    private var radius: CGFloat { size * 0.255 }
    private var detail: Bool { size >= 44 }

    var body: some View {
        ZStack {
            if showsPlate {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(Theme.markPlate)
                    .overlay(
                        RoundedRectangle(cornerRadius: radius, style: .continuous)
                            .strokeBorder(Theme.markInk.opacity(0.10), lineWidth: max(0.5, size * 0.012))
                    )
            }
            // The same margin as the app icon, so the sidebar mark and the Dock icon look alike.
            FeatherShape(detail: detail)
                .fill(Theme.markInk, style: FillStyle(eoFill: true))
                .padding(size * (size < 40 ? 0.06 : 0.075))
        }
        .frame(width: size, height: size)
        .accessibilityLabel("VidSink")
    }
}

// MARK: - The shape

struct FeatherShape: Shape {
    var detail: Bool

    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        let cx = rect.midX
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * w, y: rect.minY + y * h)
        }

        var path = Path()

        // Body: a leaf with a round head and a point at the bottom. The same wide body as the
        // app icon, so the sidebar mark and the Dock icon are one drawing.
        path.move(to: point(0.5, 0.98))
        path.addCurve(to: point(0.83, 0.47), control1: point(0.60, 0.89), control2: point(0.83, 0.71))
        path.addCurve(to: point(0.50, 0.02), control1: point(0.83, 0.22), control2: point(0.67, 0.02))
        path.addCurve(to: point(0.17, 0.47), control1: point(0.33, 0.02), control2: point(0.17, 0.22))
        path.addCurve(to: point(0.50, 0.98), control1: point(0.17, 0.71), control2: point(0.40, 0.89))
        path.closeSubpath()

        // The spine: one slit, clear of both ends, so the body keeps its outline.
        let halfSpine = (detail ? 0.030 : 0.048) * w
        path.addRoundedRect(
            in: CGRect(x: cx - halfSpine, y: rect.minY + 0.18 * h,
                       width: halfSpine * 2, height: 0.74 * h),
            cornerSize: CGSize(width: halfSpine, height: halfSpine)
        )

        // Barbs: short slits that leave the silhouette alone.
        if detail {
            for step in 0..<3 {
                let y = rect.minY + (0.34 + 0.15 * CGFloat(step)) * h
                for side in [CGFloat(1), CGFloat(-1)] {
                    var barb = Path()
                    barb.move(to: CGPoint(x: cx + side * 0.09 * w, y: y))
                    barb.addLine(to: CGPoint(x: cx + side * 0.21 * w, y: y - 0.075 * h))
                    path.addPath(barb.strokedPath(StrokeStyle(lineWidth: 0.026 * w, lineCap: .round)))
                }
            }
        }
        return path
    }
}

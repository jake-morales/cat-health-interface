import SwiftUI

/// A three-tier poop silhouette (SF Symbols has no equivalent), so it can be tinted like a symbol.
struct PoopShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        // (minX, minY, maxX, maxY) as fractions of the rect, bottom tier first.
        let tiers: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
            (0.00, 0.62, 1.00, 1.00),
            (0.12, 0.38, 0.88, 0.68),
            (0.26, 0.16, 0.74, 0.42),
        ]
        for (x0, y0, x1, y1) in tiers {
            let tier = CGRect(
                x: rect.minX + x0 * rect.width,
                y: rect.minY + y0 * rect.height,
                width: (x1 - x0) * rect.width,
                height: (y1 - y0) * rect.height
            )
            let radius = tier.height / 2
            path.addRoundedRect(in: tier, cornerSize: CGSize(width: radius, height: radius))
        }
        path.addEllipse(in: CGRect(
            x: rect.minX + 0.40 * rect.width,
            y: rect.minY,
            width: 0.26 * rect.width,
            height: 0.22 * rect.height
        ))
        return path
    }
}

struct PoopIcon: View {
    var size: CGFloat = 24
    var color: Color = Theme.poop

    var body: some View {
        PoopShape()
            .fill(color)
            .frame(width: size, height: size * 0.9)
            .accessibilityHidden(true)
    }
}

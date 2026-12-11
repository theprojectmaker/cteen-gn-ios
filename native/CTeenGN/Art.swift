import SwiftUI

// Drawn pictures for the challenge cards, in the logo's flat stamped style.

enum ChallengeArtKind { case tefillin, menorah }

struct ChallengeArt: View {
    let kind: ChallengeArtKind
    var color: Color = Brand.aqua
    var flame: Color = Brand.orange
    var body: some View {
        Canvas { ctx, size in
            let u = min(size.width, size.height)
            let ox = (size.width - u) / 2, oy = (size.height - u) / 2
            switch kind {
            case .menorah:
                func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: ox + x * u, y: oy + y * u) }
                let top: CGFloat = 0.26, yc: CGFloat = 0.46
                var arms = Path()
                arms.move(to: pt(0.5, top - 0.05)); arms.addLine(to: pt(0.5, 0.92))
                for i in 1...4 {
                    let r = CGFloat(i) * 0.105
                    arms.move(to: pt(0.5 + r, top)); arms.addLine(to: pt(0.5 + r, yc))
                    arms.addArc(center: pt(0.5, yc), radius: r * u, startAngle: .degrees(0), endAngle: .degrees(180), clockwise: false)
                    arms.addLine(to: pt(0.5 - r, top))
                }
                ctx.stroke(arms, with: .color(color), style: StrokeStyle(lineWidth: 0.045 * u, lineCap: .butt, lineJoin: .round))
                ctx.fill(Path(CGRect(x: ox + 0.3 * u, y: oy + 0.9 * u, width: 0.4 * u, height: 0.07 * u)), with: .color(color))
                for i in -4...4 {
                    let x = 0.5 + CGFloat(i) * 0.105
                    let y = i == 0 ? top - 0.05 : top
                    var f = Path()
                    f.move(to: pt(x, y - 0.13))
                    f.addQuadCurve(to: pt(x, y - 0.02), control: pt(x + 0.065, y - 0.03))
                    f.addQuadCurve(to: pt(x, y - 0.13), control: pt(x - 0.065, y - 0.03))
                    ctx.fill(f, with: .color(flame))
                }
            case .tefillin:
                // Same drawing as the app's tefillin icon (24-point grid).
                let k = u / 24
                func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: ox + x * k, y: oy + y * k) }
                func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> Path {
                    Path(roundedRect: CGRect(x: ox + x * k, y: oy + y * k, width: w * k, height: h * k), cornerRadius: r * k)
                }
                var strap = Path()
                strap.move(to: pt(19.5, 13.8))
                strap.addCurve(to: pt(20.1, 18.1), control1: pt(21.8, 14.0), control2: pt(22.1, 16.8))
                strap.addCurve(to: pt(8.8, 20.3), control1: pt(17.8, 19.6), control2: pt(12.6, 19.5))
                strap.addCurve(to: pt(5.5, 22.5), control1: pt(6.8, 20.7), control2: pt(5.8, 21.6))
                ctx.stroke(strap, with: .color(flame), style: StrokeStyle(lineWidth: 1.5 * k, lineCap: .round, lineJoin: .round))
                ctx.fill(box(7, 2.5, 10, 10, 1.2), with: .color(color))
                ctx.fill(box(4.5, 12.5, 15, 2.8, 0.8), with: .color(color))
                var shin = Path()
                shin.move(to: pt(9.4, 5.2)); shin.addLine(to: pt(9.4, 8.5))
                shin.addCurve(to: pt(11, 10.1), control1: pt(9.4, 9.5), control2: pt(10, 10.1))
                shin.addLine(to: pt(13, 10.1))
                shin.addCurve(to: pt(14.6, 8.5), control1: pt(14, 10.1), control2: pt(14.6, 9.5))
                shin.addLine(to: pt(14.6, 5.2))
                shin.move(to: pt(12, 5.2)); shin.addLine(to: pt(12, 10.1))
                ctx.stroke(shin, with: .color(Brand.ink), style: StrokeStyle(lineWidth: 1.3 * k, lineCap: .round, lineJoin: .round))
            }
        }
        .accessibilityHidden(true)
    }
}

/// A challenge or contest card: words and a Join block on the left, the drawing on the right.
struct ChallengeBanner: View {
    let art: ChallengeArtKind
    var color: Color = Brand.aqua
    let eyebrow: String
    let title: String
    let line: String
    let button: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(eyebrow.uppercased()).font(blockFont(14)).foregroundStyle(color)
                    Text(title.uppercased()).font(blockFont(28)).foregroundStyle(.white)
                        .lineLimit(2).minimumScaleFactor(0.7).multilineTextAlignment(.leading)
                    Text(line).font(.subheadline).foregroundStyle(.white.opacity(0.7))
                        .lineLimit(2).multilineTextAlignment(.leading)
                    Text(button.uppercased()).font(blockFont(17)).foregroundStyle(Brand.ink)
                        .padding(.horizontal, 16).frame(height: 34).background(color)
                        .padding(.top, 8)
                }
                Spacer(minLength: 0)
                ChallengeArt(kind: art, color: art == .menorah ? .white : Brand.aqua)
                    .frame(width: 104, height: 104)
            }
            .padding(16)
            .background(Brand.panel)
            .overlay(alignment: .top) { Rectangle().fill(color).frame(height: 4) }
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(PressStyle())
    }
}

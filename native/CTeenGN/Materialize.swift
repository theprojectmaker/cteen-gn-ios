import SwiftUI

// The calendar's blue "this is the day you're on" tile. It is made of a 10 by 10 grid of little squares:
// when you pick another day the squares lift off, swarm across and lock back together on the new day.

struct PickSwarm: ViewModifier, Animatable {
    /// 0 = sitting on the old day, 1 = settled on the new one.
    var progress: Double
    /// Positions in the month grid, counted left to right, top to bottom.
    let from: Int
    let to: Int
    var color: Color = Brand.aqua
    var rowHeight: CGFloat = 58
    var gap: CGFloat = 4
    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        content.background {
            Canvas { ctx, size in
                let w = (size.width - gap * 6) / 7
                func rect(_ slot: Int) -> CGRect {
                    CGRect(x: CGFloat(slot % 7) * (w + gap), y: CGFloat(slot / 7) * (rowHeight + gap), width: w, height: rowHeight)
                }
                let a = rect(from), b = rect(to)
                if progress >= 1 || from == to {
                    ctx.fill(Path(b), with: .color(color))
                    return
                }
                let n = 10
                let pw = w / CGFloat(n), ph = rowHeight / CGFloat(n)
                var r: UInt64 = 0x9E3779B97F4A7C15
                func next() -> Double {
                    r ^= r << 13; r ^= r >> 7; r ^= r << 17
                    return Double(r % 10_000) / 10_000
                }
                for y in 0..<n {
                    for x in 0..<n {
                        // Each square leaves at its own moment and wanders a little on the way.
                        let wait = next() * 0.38
                        let wx = (next() - 0.5) * w * 1.5
                        let wy = (next() - 0.5) * rowHeight * 1.5
                        let t = min(1, max(0, (progress - wait) / 0.62))
                        let e = t * t * (3 - 2 * t)
                        let air = sin(.pi * e)
                        let ox = (CGFloat(x) + 0.5) * pw, oy = (CGFloat(y) + 0.5) * ph
                        let cx = a.minX + (b.minX - a.minX) * e + ox + wx * air
                        let cy = a.minY + (b.minY - a.minY) * e + oy + wy * air
                        let s = 1 - 0.45 * air
                        // A touch of overlap at rest so the tile is solid, with gaps opening in flight.
                        let sw = (pw + 0.6) * s, sh = (ph + 0.6) * s
                        ctx.fill(Path(CGRect(x: cx - sw / 2, y: cy - sh / 2, width: sw, height: sh)),
                                 with: .color(color.opacity(1 - 0.25 * air)))
                    }
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

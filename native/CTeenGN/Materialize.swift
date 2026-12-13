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
                // Which way the tile is heading, so the squares on the leading side set off first
                // and the rest follow in a wave instead of everything scattering at once.
                let vx = b.midX - a.midX, vy = b.midY - a.midY
                let len = max(1, (vx * vx + vy * vy).squareRoot())
                let ux = vx / len, uy = vy / len
                let reach = (abs(ux) * w + abs(uy) * rowHeight) / 2
                for y in 0..<n {
                    for x in 0..<n {
                        let ox = (CGFloat(x) + 0.5) * pw, oy = (CGFloat(y) + 0.5) * ph
                        let ahead = ((ox - w / 2) * ux + (oy - rowHeight / 2) * uy) / max(1, reach)   // -1 back … 1 front
                        let wait = 0.11 * (1 - ahead) + next() * 0.06
                        let wx = (next() - 0.5) * w * 0.55
                        let wy = (next() - 0.5) * rowHeight * 0.55
                        let t = min(1, max(0, (progress - wait) / 0.72))
                        // Smootherstep: no jerk leaving or arriving.
                        let e = t * t * t * (t * (t * 6 - 15) + 10)
                        let air = sin(.pi * e)
                        let cx = a.minX + (b.minX - a.minX) * e + ox + wx * air
                        let cy = a.minY + (b.minY - a.minY) * e + oy + wy * air
                        let s = 1 - 0.3 * air
                        // A touch of overlap at rest so the tile is solid, with gaps opening in flight.
                        let sw = (pw + 0.6) * s, sh = (ph + 0.6) * s
                        ctx.fill(Path(CGRect(x: cx - sw / 2, y: cy - sh / 2, width: sw, height: sh)),
                                 with: .color(color.opacity(1 - 0.15 * air)))
                    }
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

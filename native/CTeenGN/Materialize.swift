import SwiftUI

// A tile that assembles itself out of a 10 by 10 grid of little squares: they drift in from around the tile,
// lock into place, then give way to the real content.

private struct PixelGrid: ViewModifier, Animatable {
    var progress: Double
    let seed: Int
    let color: Color
    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    private static func smooth(_ a: Double, _ b: Double, _ x: Double) -> Double {
        let t = min(1, max(0, (x - a) / (b - a)))
        return t * t * (3 - 2 * t)
    }

    func body(content: Content) -> some View {
        content
            .opacity(Self.smooth(0.6, 1, progress))
            .overlay {
                if progress < 1 {
                    Canvas { ctx, size in
                        let n = 10
                        let pw = size.width / CGFloat(n), ph = size.height / CGFloat(n)
                        // The squares melt away as the content comes in.
                        let fade = 1 - Self.smooth(0.72, 1, progress)
                        var r = UInt64(truncatingIfNeeded: seed &* 2654435761 &+ 97) | 1
                        func next() -> Double {
                            r ^= r << 13; r ^= r >> 7; r ^= r << 17
                            return Double(r % 10_000) / 10_000
                        }
                        for y in 0..<n {
                            for x in 0..<n {
                                let wait = next() * 0.4
                                let dx = (next() - 0.5) * size.width * 1.7
                                let dy = (next() - 0.5) * size.height * 1.7
                                let t = min(1, max(0, (progress - wait) / 0.42))
                                guard t > 0 else { continue }
                                let e = 1 - pow(1 - t, 3)
                                let s = 0.35 + 0.65 * e
                                let cx = (CGFloat(x) + 0.5) * pw + dx * (1 - e)
                                let cy = (CGFloat(y) + 0.5) * ph + dy * (1 - e)
                                // A hair of gap between squares so it reads as a grid while it forms.
                                let w = (pw - 1) * s, h = (ph - 1) * s
                                ctx.fill(Path(CGRect(x: cx - w / 2, y: cy - h / 2, width: w, height: h)),
                                         with: .color(color.opacity(e * fade)))
                            }
                        }
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
            }
    }
}

/// Wraps a tile: every time `trigger` changes (and when it first shows) the tile assembles from squares.
struct Materialize<Trigger: Equatable, Content: View>: View {
    let trigger: Trigger
    /// Seconds to wait first, so a grid of tiles ripples instead of popping all at once.
    var delay: Double = 0
    var seed: Int = 0
    var color: Color = .white.opacity(0.22)
    @ViewBuilder let content: () -> Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var progress: Double = 1

    var body: some View {
        content()
            .modifier(PixelGrid(progress: progress, seed: seed, color: color))
            .task(id: trigger) {
                guard !reduceMotion else { progress = 1; return }
                var off = Transaction(); off.disablesAnimations = true
                withTransaction(off) { progress = 0 }
                try? await Task.sleep(for: .milliseconds(20))
                guard !Task.isCancelled else { return }
                var seconds = 0.75
                #if DEBUG
                // `-slowPixels` at launch stretches it out so it can be looked at.
                if ProcessInfo.processInfo.arguments.contains("-slowPixels") { seconds = 8 }
                #endif
                withAnimation(.linear(duration: seconds).delay(delay)) { progress = 1 }
            }
    }
}

import SwiftUI
import CoreText

// The CTeen GN look, the same brand as the Expo app (src/theme.ts): deep navy, cyan for "do this",
// orange for "now", heavy slanted condensed capitals for titles and numbers, Apple's system font for sentences.

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: alpha)
    }
}

enum Palette {
    static let bg = Color(hex: 0x0B1220)
    static let glow = Color(hex: 0x16274A)
    static let card = Color(hex: 0x111B30)
    static let raised = Color(hex: 0x17233D)
    static let ink = Color(hex: 0xF3F6FA)
    static let sub = Color(hex: 0x93A1B5)
    static let faint = Color(hex: 0x6F7F96)
    static let line = Color.white.opacity(0.09)
    static let lineStrong = Color.white.opacity(0.14)
    static let blue = Color(hex: 0x1FC3F0)
    static let onBlue = Color(hex: 0x07111F)
    static let orange = Color(hex: 0xFF7A2F)
    static let orangeText = Color(hex: 0xFF8D42)
    static let onOrange = Color(hex: 0x0B1220)
}

enum Fonts {
    static let files = [
        "BarlowCondensed_700Bold",
        "BarlowCondensed_700Bold_Italic",
        "BarlowCondensed_800ExtraBold_Italic",
        "BarlowCondensed_900Black_Italic",
    ]

    static func registerFonts() {
        for name in files {
            if let url = Bundle.main.url(forResource: name, withExtension: "ttf") {
                CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            }
        }
    }

    /// Headlines, event titles, button labels (always capitals).
    static func display(_ size: CGFloat) -> Font { .custom("BarlowCondensed-ExtraBoldItalic", fixedSize: size) }
    /// Big numerals: times, the scoreboard.
    static func numeral(_ size: CGFloat) -> Font { .custom("BarlowCondensed-BlackItalic", fixedSize: size) }
    /// Small upright labels.
    static func label(_ size: CGFloat) -> Font { .custom("BarlowCondensed-Bold", fixedSize: size) }
    /// The quiet half of a number pair ("/30", "DAYS").
    static func quiet(_ size: CGFloat) -> Font { .custom("BarlowCondensed-BoldItalic", fixedSize: size) }
}

/// The page background: navy with a soft glow at the top right.
struct Backdrop: View {
    var body: some View {
        ZStack {
            Palette.bg
            RadialGradient(colors: [Palette.glow, Palette.bg.opacity(0)],
                           center: .topTrailing, startRadius: 0, endRadius: 520)
        }
        .ignoresSafeArea()
    }
}

/// The slanted page-marker bars used across the app.
struct SlantBars: View {
    let count: Int
    let index: Int
    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<count, id: \.self) { i in
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(i == index ? Palette.blue : Color.white.opacity(0.14))
                    .frame(width: i == index ? 20 : 10, height: 6)
                    .transformEffect(CGAffineTransform(a: 1, b: 0, c: -0.29, d: 1, tx: 1.5, ty: 0))
            }
        }
        .animation(.snappy, value: index)
        .accessibilityElement()
        .accessibilityLabel("Event \(index + 1) of \(count)")
    }
}

/// A big full-width button in the flyer style.
struct SlabButton: View {
    enum Kind { case cyan, orange, ghost }
    let title: String
    var kind: Kind = .cyan
    var height: CGFloat = 52
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title.uppercased())
                .font(Fonts.display(height >= 48 ? 21 : 17))
                .padding(.trailing, 2)
                .frame(maxWidth: .infinity)
                .frame(height: height)
                .foregroundStyle(foreground)
                .background(background, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay {
                    if kind == .ghost {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(Palette.lineStrong, lineWidth: 1.5)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
    }

    private var foreground: Color {
        switch kind {
        case .cyan: Palette.onBlue
        case .orange: Palette.onOrange
        case .ghost: Palette.ink
        }
    }
    private var background: Color {
        switch kind {
        case .cyan: Palette.blue
        case .orange: Palette.orange
        case .ghost: .clear
        }
    }
}

/// Pressed things shrink a touch and dim, like iOS controls.
struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(.snappy(duration: 0.18), value: configuration.isPressed)
    }
}

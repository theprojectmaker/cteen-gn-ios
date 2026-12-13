import SwiftUI

// A short confirmation that slides up at the bottom ("You're in") and leaves by itself.

struct Toast: Equatable, Identifiable {
    let id = UUID()
    var title: String
    var detail: String
    var good = true
}

extension Store {
    /// Shows a confirmation for a couple of seconds.
    func flash(_ title: String, _ detail: String, good: Bool = true) {
        let t = Toast(title: title, detail: detail, good: good)
        toast = t
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.4))
            if toast?.id == t.id { toast = nil }
        }
    }
}

/// A tick that draws itself.
private struct Tick: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX + r.width * 0.08, y: r.minY + r.height * 0.55))
        p.addLine(to: CGPoint(x: r.minX + r.width * 0.38, y: r.minY + r.height * 0.84))
        p.addLine(to: CGPoint(x: r.minX + r.width * 0.94, y: r.minY + r.height * 0.16))
        return p
    }
}

private struct ToastBar: View {
    let toast: Toast
    @State private var drawn = false
    @State private var drained = false
    var body: some View {
        let mark = toast.good ? Brand.aqua : Color.white
        HStack(spacing: 0) {
            // The stamp: a solid block with the tick drawing itself in.
            ZStack {
                mark
                if toast.good {
                    Tick().trim(from: 0, to: drawn ? 1 : 0)
                        .stroke(Brand.ink, style: StrokeStyle(lineWidth: 4, lineCap: .square, lineJoin: .miter))
                        .frame(width: 20, height: 18)
                } else {
                    Rectangle().fill(Brand.ink).frame(width: drawn ? 18 : 0, height: 4)
                }
            }
            .frame(width: 50)
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(toast.title.uppercased()).font(blockFont(24)).foregroundStyle(.white)
                    .lineLimit(1).layoutPriority(1)
                if !toast.detail.isEmpty {
                    Text(toast.detail).font(.footnote.weight(.semibold)).foregroundStyle(.white.opacity(0.65))
                        .lineLimit(1).truncationMode(.tail)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
        }
        .frame(height: 50)
        .background(Brand.panel)
        // A thin line that runs out as the bar's time runs out.
        .overlay(alignment: .bottomLeading) {
            GeometryReader { g in
                Rectangle().fill(mark).frame(width: drained ? 0 : g.size.width, height: 2)
                    .frame(maxHeight: .infinity, alignment: .bottom)
            }
            .padding(.leading, 50)
        }
        .overlay { Rectangle().strokeBorder(mark.opacity(0.55), lineWidth: 1) }
        .shadow(color: .black.opacity(0.5), radius: 16, y: 6)
        .padding(.horizontal, 20)
        .onAppear {
            withAnimation(.easeOut(duration: 0.32).delay(0.18)) { drawn = true }
            withAnimation(.linear(duration: 2.2).delay(0.2)) { drained = true }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isStaticText)
    }
}

private struct ToastHost: ViewModifier {
    @Environment(Store.self) private var store
    /// How far above the bottom edge it sits (clear of the tab bar or a page's button).
    let lift: CGFloat
    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if let t = store.toast {
                    ToastBar(toast: t)
                        .id(t.id)
                        .padding(.bottom, lift)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.easeOut(duration: 0.28), value: store.toast)
    }
}

extension View {
    /// Lets this screen show the app's confirmations. A pop-up covers the screen behind it, so each one needs its own.
    func toasts(lift: CGFloat) -> some View { modifier(ToastHost(lift: lift)) }
}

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

private struct ToastBar: View {
    let toast: Toast
    @State private var landed = false
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: toast.good ? "checkmark" : "minus")
                .font(.system(size: 18, weight: .black))
                .foregroundStyle(toast.good ? Brand.aqua : .white)
                .frame(width: 42, height: 42)
                .background(Brand.ink)
                .scaleEffect(landed ? 1 : 0.7)
            VStack(alignment: .leading, spacing: 0) {
                Text(toast.title.uppercased()).font(blockFont(26)).foregroundStyle(Brand.ink)
                if !toast.detail.isEmpty {
                    Text(toast.detail).font(.footnote.weight(.semibold)).foregroundStyle(Brand.ink.opacity(0.75)).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(toast.good ? Brand.aqua : Color.white)
        .shadow(color: .black.opacity(0.45), radius: 18, y: 8)
        .padding(.horizontal, 20)
        .onAppear { withAnimation(.easeOut(duration: 0.3).delay(0.12)) { landed = true } }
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

import SwiftUI

// The event and challenge pages, as native sheets that slide up over Home.

struct EventSheet: View {
    let occ: Occurrence
    let onSignUp: () -> Void
    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let e = occ.event
        let big = occ.bigTime
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Color.clear
                    .frame(maxWidth: .infinity)
                    .frame(height: 380)
                    .overlay { EventPicture(occ: occ) }
                    .clipped()
                    .contentShape(Rectangle())

                VStack(alignment: .leading, spacing: 18) {
                    let tag = occ.tag(.now)
                    Text([tag, occ.dayText].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(Fonts.label(14)).tracking(1.4).foregroundStyle(Palette.orangeText)

                    Text(e.title.uppercased())
                        .font(Fonts.display(40))
                        .foregroundStyle(Palette.ink)
                        .padding(.trailing, 5)
                        .fixedSize(horizontal: false, vertical: true)

                    VStack(alignment: .leading, spacing: 12) {
                        fact("clock", big.ampm.isEmpty ? big.text.capitalized : "\(big.text) \(big.ampm)")
                        if e.isWeekly { fact("repeat", "Every " + When.weekdayName(occ.start).capitalized) }
                        if let p = e.place, !p.isEmpty { fact("mappin.and.ellipse", p) }
                        if let p = e.price, !p.isEmpty { fact("ticket", p) }
                    }

                    if let a = e.about, !a.isEmpty {
                        Text(a)
                            .font(.body)
                            .foregroundStyle(Palette.ink.opacity(0.9))
                            .lineSpacing(3)
                    }
                }
                .padding(20)
            }
        }
        .scrollIndicators(.hidden)
        .background(Palette.bg)
        .safeAreaInset(edge: .bottom) {
            Group {
                if e.signsUpInApp {
                    SlabButton(title: "I'm in", kind: .cyan, action: onSignUp)
                } else if let s = e.url, let u = URL(string: s) {
                    SlabButton(title: "Register", kind: .cyan) { openURL(u) }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .overlay(alignment: .topTrailing) {
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Palette.ink)
                    .frame(width: 40, height: 40)
            }
            .glassEffect(.regular.interactive(), in: .circle)
            .padding(16)
            .accessibilityLabel("Close")
        }
        .presentationDragIndicator(.visible)
        .presentationBackground(Palette.bg)
    }

    private func fact(_ icon: String, _ text: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Palette.blue)
                .frame(width: 22)
            Text(text).font(.body.weight(.medium)).foregroundStyle(Palette.ink)
        }
    }
}

struct ChallengeSheet: View {
    let challenge: Challenge
    let onJoin: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(challenge.shortTitle.uppercased())
                .font(Fonts.label(14)).tracking(1.4).foregroundStyle(Palette.sub)
            Text(challenge.title.uppercased())
                .font(Fonts.display(40)).foregroundStyle(Palette.ink).padding(.trailing, 5)
                .fixedSize(horizontal: false, vertical: true)
            if let prize = challenge.prize {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: "trophy.fill").foregroundStyle(Palette.orange)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(prize.main).font(.headline).foregroundStyle(Palette.ink)
                        if !prize.detail.isEmpty { Text(prize.detail).font(.subheadline).foregroundStyle(Palette.sub) }
                    }
                }
            }
            if let a = challenge.about, !a.isEmpty {
                Text(a).font(.body).foregroundStyle(Palette.ink.opacity(0.9)).lineSpacing(3)
            }
            Spacer(minLength: 0)
            SlabButton(title: "Join the challenge", kind: .cyan, action: onJoin)
        }
        .padding(24)
        .padding(.top, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Palette.bg)
    }
}

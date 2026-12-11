import SwiftUI

// The event and challenge pages, as sheets that slide up, in the Stamp look.

struct EventSheet: View {
    let occ: Occurrence
    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let e = occ.event
        let big = occ.bigTime
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                EventPicture(occ: occ)

                VStack(alignment: .leading, spacing: 16) {
                    let tag = occ.tag(.now)
                    if !tag.isEmpty || e.scope == "intl" {
                        HStack(spacing: 6) {
                            if !tag.isEmpty { Stamp(text: tag, color: Brand.orange, size: 15) }
                            if e.scope == "intl" { Stamp(text: "International", color: .white, size: 15) }
                        }
                    }
                    Text(e.title.uppercased())
                        .font(blockFont(36))
                        .foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)

                    VStack(alignment: .leading, spacing: 0) {
                        fact("calendar", occ.dayText, first: true)
                        if !big.ampm.isEmpty { fact("clock.fill", "\(big.text) \(big.ampm)") }
                        else if let t = e.time, !t.isEmpty { fact("clock.fill", t) }
                        if e.isWeekly { fact("repeat", "Every " + When.weekdayName(occ.start)) }
                        if let p = e.place, !p.isEmpty { fact("mappin", p) }
                        if let p = e.price, !p.isEmpty { fact("ticket.fill", p) }
                    }
                    .background(Brand.panel)
                    .clipShape(RoundedRectangle(cornerRadius: 6))

                    HStack(spacing: 8) {
                        action("calendar.badge.plus", "Calendar") {
                            openURL(Store.api.appending(path: "events/\(e.id)/ics"))
                        }
                        if let p = e.place, !p.isEmpty, let u = mapsURL(p) {
                            action("location.fill", "Directions") { openURL(u) }
                        }
                        ShareLink(item: shareText) { actionLabel("square.and.arrow.up", "Share") }
                            .buttonStyle(PressStyle())
                    }

                    if let a = e.about, !a.isEmpty {
                        Text(a)
                            .font(.body)
                            .foregroundStyle(.white.opacity(0.8))
                            .lineSpacing(3)
                    }
                }
                .padding(20)
            }
        }
        .scrollIndicators(.hidden)
        .background(Brand.night)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 8) {
                if e.signsUpInApp {
                    RSVPButton(occ: occ, wide: true)
                    if let s = e.payUrl, let u = URL(string: s), !s.isEmpty {
                        Button { openURL(u) } label: {
                            HStack(spacing: 8) {
                                Text("GET YOUR TICKET").font(blockFont(20))
                                Image(systemName: "arrow.up.right").font(.system(size: 14, weight: .black))
                            }
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity).frame(height: 48)
                            .overlay(Rectangle().strokeBorder(.white.opacity(0.7), lineWidth: 2))
                        }
                        .buttonStyle(PressStyle())
                    }
                } else if let s = e.url, let u = URL(string: s) {
                    SheetButton(title: "Register", icon: "arrow.up.right") { openURL(u) }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(Brand.night)
        }
        .overlay(alignment: .topTrailing) { CloseButton { dismiss() } }
        .presentationDragIndicator(.visible)
        .presentationBackground(Brand.night)
    }

    private var shareText: String {
        var parts = [occ.event.title, occ.whenWhereLine.capitalized]
        parts.append("CTeen Great Neck")
        return parts.joined(separator: "\n")
    }

    private func mapsURL(_ place: String) -> URL? {
        var c = URLComponents(string: "https://maps.apple.com/")
        c?.queryItems = [URLQueryItem(name: "q", value: place)]
        return c?.url
    }

    private func action(_ icon: String, _ title: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) { actionLabel(icon, title) }.buttonStyle(PressStyle())
    }

    private func actionLabel(_ icon: String, _ title: String) -> some View {
        VStack(spacing: 5) {
            Image(systemName: icon).font(.system(size: 16, weight: .bold)).foregroundStyle(Brand.aqua)
            Text(title.uppercased()).font(blockFont(14)).foregroundStyle(.white)
        }
        .frame(maxWidth: .infinity).frame(height: 58)
        .background(Brand.panel, in: RoundedRectangle(cornerRadius: 6))
    }

    private func fact(_ icon: String, _ text: String, first: Bool = false) -> some View {
        VStack(spacing: 0) {
            if !first { Rectangle().fill(.white.opacity(0.08)).frame(height: 1).padding(.leading, 50) }
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Brand.aqua)
                    .frame(width: 22)
                Text(text.uppercased()).font(blockFont(19)).foregroundStyle(.white)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14).padding(.vertical, 12)
        }
        .accessibilityElement(children: .combine)
    }
}

struct ChallengeSheet: View {
    let challenge: Challenge
    let onJoin: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("CHALLENGE").font(blockFont(15)).foregroundStyle(Brand.aqua)
                        Text(challenge.title.uppercased())
                            .font(blockFont(36)).foregroundStyle(.white)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    ChallengeArt(kind: challenge.id == "tefillin" ? .tefillin : .menorah,
                                 color: challenge.id == "tefillin" ? Brand.aqua : .white)
                        .frame(width: 84, height: 84)
                }
                .padding(.trailing, 44)
                if let prize = challenge.prize {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("PRIZE").font(blockFont(14)).foregroundStyle(Brand.orange)
                        Text(prize.main.uppercased()).font(blockFont(24)).foregroundStyle(.white)
                            .fixedSize(horizontal: false, vertical: true)
                        if !prize.detail.isEmpty {
                            Text(prize.detail).font(.subheadline).foregroundStyle(.white.opacity(0.6))
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Brand.panel)
                    .overlay(alignment: .top) { Rectangle().fill(Brand.orange).frame(height: 4) }
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .accessibilityElement(children: .combine)
                }
                if let a = challenge.about, !a.isEmpty {
                    Text(a).font(.body).foregroundStyle(.white.opacity(0.8)).lineSpacing(3)
                }
            }
            .padding(20)
            .padding(.top, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            SheetButton(title: "Join the challenge", action: onJoin)
                .padding(.horizontal, 20).padding(.vertical, 12)
                .background(Brand.night)
        }
        .overlay(alignment: .topTrailing) { CloseButton { dismiss() } }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Brand.night)
    }
}

/// The wide aqua block at the bottom of a sheet.
struct SheetButton: View {
    let title: String
    var icon: String? = nil
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Text(title.uppercased()).font(blockFont(22))
                if let icon { Image(systemName: icon).font(.system(size: 15, weight: .black)) }
            }
            .foregroundStyle(Brand.ink)
            .frame(maxWidth: .infinity).frame(height: 54)
            .background(Brand.aqua)
        }
        .buttonStyle(PressStyle())
    }
}

/// The square close button in a sheet's top corner.
struct CloseButton: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 14, weight: .black))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(Brand.ink.opacity(0.85))
        }
        .buttonStyle(PressStyle())
        .padding(16)
        .accessibilityLabel("Close")
    }
}

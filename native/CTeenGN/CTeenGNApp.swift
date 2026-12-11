import SwiftUI

// CTeen GN, native preview. Only Home is rebuilt so far; the other tabs say what is coming.

@main
struct CTeenGNApp: App {
    @State private var store = Store()

    init() {
        Fonts.registerFonts()
    }

    var body: some Scene {
        WindowGroup {
            RootTabs()
                .environment(store)
                .preferredColorScheme(.dark)
                .tint(Brand.aqua)
                .task { await store.load() }
        }
    }
}

enum AppTab: String, CaseIterable, Identifiable {
    case home, events, feed, chapter
    var id: String { rawValue }
    var title: String {
        switch self { case .home: "Home"; case .events: "Events"; case .feed: "Feed"; case .chapter: "Chapter" }
    }
    var icon: String {
        switch self { case .home: "house.fill"; case .events: "calendar"; case .feed: "newspaper.fill"; case .chapter: "person.3.fill" }
    }
}

/// The four tabs, with our own bottom bar in the Stamp look instead of the system glass one.
/// TabView still keeps each tab alive (scroll position etc.); only its bar is hidden.
struct RootTabs: View {
    @State private var tab: AppTab = .home
    @Environment(Store.self) private var store
    var body: some View {
        @Bindable var store = store
        TabView(selection: $tab) {
            Tab(value: AppTab.home) { HomeView().toolbarVisibility(.hidden, for: .tabBar) }
            Tab(value: AppTab.events) { EventsView().toolbarVisibility(.hidden, for: .tabBar) }
            Tab(value: AppTab.feed) { FeedView().toolbarVisibility(.hidden, for: .tabBar) }
            Tab(value: AppTab.chapter) { ChapterView().toolbarVisibility(.hidden, for: .tabBar) }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { StampTabBar(tab: $tab) }
        .sheet(isPresented: $store.showAccount) { AccountSheet() }
    }
}

/// Solid dark bar; the open tab sits on a worn aqua stamp that slides between tabs.
struct StampTabBar: View {
    /// How tall the bar is above the home indicator. Screens inside the tabs don't see it in their
    /// safe area (the TabView sits under it), so they leave this much room themselves.
    static let height: CGFloat = 40
    @Binding var tab: AppTab
    @Namespace private var ns
    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases) { t in
                let on = t == tab
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) { tab = t }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: t.icon).font(.system(size: 19, weight: .bold))
                        Text(t.title.uppercased()).font(blockFont(13))
                    }
                    .foregroundStyle(on ? Brand.ink : .white.opacity(0.55))
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background {
                        if on {
                            Rectangle().fill(Brand.aqua)
                                .padding(.horizontal, 6)
                                .matchedGeometryEffect(id: "stamp", in: ns)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(t.title)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, 6)
        // Sits down in the home-indicator strip so there is no empty band under the tabs.
        .padding(.bottom, -18)
        .background {
            Brand.panel
                .overlay(alignment: .top) { Rectangle().fill(.white.opacity(0.08)).frame(height: 1) }
                .ignoresSafeArea(edges: .bottom)
        }
        .sensoryFeedback(.selection, trigger: tab)
    }
}

/// A tab that has not been rebuilt natively yet.
struct ComingNext: View {
    let title: String
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(Fonts.display(36))
                .foregroundStyle(Palette.ink)
                .padding(.trailing, 5)
            Text("This tab hasn't been rebuilt in the native version yet. Home is the first screen; this one comes next.")
                .font(.body)
                .foregroundStyle(Palette.sub)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(Backdrop())
    }
}

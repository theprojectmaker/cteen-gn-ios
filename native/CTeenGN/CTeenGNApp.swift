import SwiftUI
import UserNotifications

// CTeen GN, native version: five tabs in the Stamp look, event sign-up and an account page.

@main
struct CTeenGNApp: App {
    @State private var store = Store()
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    init() {
        Fonts.registerFonts()
        UNUserNotificationCenter.current().delegate = NotifyDelegate.shared
    }

    var body: some Scene {
        WindowGroup {
            RootTabs()
                .environment(store)
                .preferredColorScheme(.dark)
                .tint(Brand.aqua)
                .task { await store.load() }
                #if DEBUG
                .task { OldApp.selfTest() }
                #endif
                .task { await store.loadPortal() }
                .task(id: store.me.accountId) { await Leader.shared.check(store.me) }
                #if DEBUG
                // `-demoToast` at launch shows the confirmation without signing anyone up (for checking the look).
                .task {
                    guard ProcessInfo.processInfo.arguments.contains("-demoToast") else { return }
                    try? await Task.sleep(for: .seconds(1.5))
                    store.flash("You're in", "Sun, Dec 13 · Sunday Teen Minyan")
                }
                #endif
        }
    }
}

enum AppTab: String, CaseIterable, Identifiable {
    case home, events, calendar, feed, chapter
    var id: String { rawValue }
    var title: String {
        switch self { case .home: "Home"; case .events: "Events"; case .calendar: "Calendar"; case .feed: "Feed"; case .chapter: "Chapter" }
    }
    var icon: String {
        switch self { case .home: "house.fill"; case .events: "ticket.fill"; case .calendar: "calendar"; case .feed: "newspaper.fill"; case .chapter: "person.3.fill" }
    }
}

/// The five tabs, with our own bottom bar in the Stamp look instead of the system glass one.
/// TabView still keeps each tab alive (scroll position etc.); only its bar is hidden.
struct RootTabs: View {
    @State private var tab: AppTab = .home
    @State private var noteEvent: Occurrence?
    @State private var noteChallenge: Challenge?
    @State private var notePost: Post?
    @Environment(Store.self) private var store
    /// First launch: nobody has been through the welcome and there is no name yet.
    private var needsWelcome: Bool {
        #if DEBUG
        // `-welcome` at launch shows it again (for checking the look).
        if ProcessInfo.processInfo.arguments.contains("-welcome") { return !store.welcomeDemoDone }
        #endif
        return store.me.welcomed != true && !store.me.hasProfile
    }

    var body: some View {
        @Bindable var store = store
        TabView(selection: $tab) {
            Tab(value: AppTab.home) { HomeView().toolbarVisibility(.hidden, for: .tabBar) }
            Tab(value: AppTab.events) { EventsView().toolbarVisibility(.hidden, for: .tabBar) }
            Tab(value: AppTab.calendar) { CalendarView().toolbarVisibility(.hidden, for: .tabBar) }
            Tab(value: AppTab.feed) { FeedView().toolbarVisibility(.hidden, for: .tabBar) }
            Tab(value: AppTab.chapter) { ChapterView().toolbarVisibility(.hidden, for: .tabBar) }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { StampTabBar(tab: $tab) }
        .toasts(lift: StampTabBar.height - 2)
        .inAppLinks()
        .sheet(isPresented: $store.showAccount) { AccountSheet() }
        .sheet(item: $noteEvent) { EventSheet(occ: $0) }
        .fullScreenCover(item: $noteChallenge) { ChallengeSheet(challenge: $0) }
        .sheet(item: $notePost) { PostSheet(post: $0) }
        .overlay {
            if !needsWelcome {
                PopupLayer { t in
                    switch t.type {
                    case "event": noteEvent = store.upcoming.first { $0.event.id == t.id }
                    case "challenge": noteChallenge = store.content.challenges.first { $0.id == t.id }
                    case "post": notePost = store.content.posts.first { $0.id == t.id }
                    default: break
                    }
                }
            }
        }
        .fullScreenCover(isPresented: $store.showNotes) {
            NotesPage { go in
                store.showNotes = false
                // Let the page close before the next one opens.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                    switch go {
                    case .feed: tab = .feed
                    case .event(let o): noteEvent = o
                    case .challenge(let c): noteChallenge = c
                    case .nothing: break
                    }
                }
            }
        }
        .fullScreenCover(isPresented: Binding(get: { needsWelcome }, set: { _ in })) { WelcomeFlow() }
        .task { await store.checkNotify(); store.startPush() }
        .onChange(of: store.notifyAllowed) { _, _ in store.startPush() }
        .onReceive(NotificationCenter.default.publisher(for: .gotPushAddress)) { n in
            if let hex = n.object as? String { Task { await store.registerPush(apns: hex) } }
        }
        .task(id: store.remindersKey) { await store.scheduleReminders() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
            Task { await store.checkNotify() }
        }
        .onChange(of: tab) { _, t in if t == .feed { store.markFeedSeen() } }
        .onChange(of: store.goTo) { _, t in if let t { tab = t; store.goTo = nil } }
    }
}

/// Solid dark bar; the open tab lights up aqua under a short rule that slides between tabs.
struct StampTabBar: View {
    /// How tall the bar is above the home indicator. Screens inside the tabs don't see it in their
    /// safe area (the TabView sits under it), so they leave this much room themselves.
    static let height: CGFloat = 40
    @Binding var tab: AppTab
    @Environment(Store.self) private var store
    @Namespace private var ns
    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases) { t in
                let on = t == tab
                Button {
                    withAnimation(.easeOut(duration: 0.18)) { tab = t }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: t.icon).font(.system(size: 20, weight: .bold))
                            .overlay(alignment: .topTrailing) {
                                if t == .feed, !on, store.unreadPosts > 0 {
                                    Text("\(min(store.unreadPosts, 9))").font(blockFont(12)).foregroundStyle(Brand.ink)
                                        .frame(width: 16, height: 16).background(Brand.orange, in: Circle())
                                        .offset(x: 10, y: -6)
                                }
                            }
                        Text(t.title.uppercased()).font(blockFont(13))
                    }
                    .foregroundStyle(on ? Brand.aqua : .white.opacity(0.5))
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .overlay(alignment: .top) {
                        if on {
                            Rectangle().fill(Brand.aqua)
                                .frame(width: 34, height: 3)
                                .matchedGeometryEffect(id: "stamp", in: ns)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(t == .feed && store.unreadPosts > 0 ? "Feed, \(store.unreadPosts) new" : t.title)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(.horizontal, 6)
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

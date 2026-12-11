import SwiftUI

// CTeen GN, native preview. Only Home is rebuilt so far; the other tabs say what is coming.

@main
struct CTeenGNApp: App {
    @State private var store = Store()
    @AppStorage("homeLook") private var lookRaw = LookKind.stamp.rawValue

    init() {
        Fonts.registerFonts()
    }

    var body: some Scene {
        WindowGroup {
            RootTabs()
                .environment(store)
                .preferredColorScheme(lookRaw == LookKind.bright.rawValue ? .light : .dark)
                .tint(lookRaw == LookKind.bright.rawValue ? Color(hex: 0x0BAFE6) : Brand.aqua)
                .task { await store.load() }
        }
    }
}

struct RootTabs: View {
    var body: some View {
        TabView {
            Tab("Home", systemImage: "house.fill") {
                HomeView()
            }
            Tab("Events", systemImage: "calendar") {
                ComingNext(title: "Events")
            }
            Tab("Feed", systemImage: "newspaper.fill") {
                ComingNext(title: "Feed")
            }
            Tab("Chapter", systemImage: "person.3.fill") {
                ComingNext(title: "Chapter")
            }
        }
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

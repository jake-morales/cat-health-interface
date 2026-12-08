import SwiftUI

@main
struct CHIApp: App {
    @State private var session: Session
    @State private var api: APIClient
    @State private var catStore: CatStore

    init() {
        let session = Session()
        let api = APIClient(session: session)
        _session = State(initialValue: session)
        _api = State(initialValue: api)
        _catStore = State(initialValue: CatStore(api: api))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(session)
                .environment(api)
                .environment(catStore)
        }
    }
}

struct RootView: View {
    @Environment(Session.self) private var session
    @Environment(CatStore.self) private var catStore

    var body: some View {
        Group {
            if session.isLoggedIn {
                MainView()
            } else {
                LoginView()
            }
        }
        .onChange(of: session.isLoggedIn) { _, loggedIn in
            if !loggedIn { catStore.reset() }
        }
    }
}

struct MainView: View {
    @Environment(CatStore.self) private var catStore

    var body: some View {
        TabView {
            PoopsView()
                .tabItem { Label("Poops", systemImage: "list.bullet.clipboard") }
            CatsView()
                .tabItem { Label("Cats", systemImage: "pawprint") }
            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape") }
        }
        .task { await catStore.refresh() }
    }
}

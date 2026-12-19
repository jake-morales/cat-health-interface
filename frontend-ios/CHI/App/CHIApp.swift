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
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView {
            PoopsView()
                .tabItem { Label("Poops", systemImage: "list.bullet.clipboard") }
            VomitsView()
                .tabItem { Label("Vomits", systemImage: "drop") }
            MedicationsView()
                .tabItem { Label("Meds", systemImage: "pills") }
            CatsView()
                .tabItem { Label("Cats", systemImage: "pawprint") }
                // Pending invites from other parents; answered at the top of the Cats tab.
                .badge(catStore.receivedInvites.count)
            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape") }
        }
        .task { await catStore.refresh() }
        .onChange(of: scenePhase, initial: true) { _, phase in
            // Check for new invites whenever the app comes to the foreground.
            if phase == .active { Task { await catStore.refreshInvites() } }
        }
    }
}

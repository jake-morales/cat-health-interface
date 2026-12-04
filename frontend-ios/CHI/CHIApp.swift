import SwiftUI

@main
struct CHIApp: App {
    @State private var session: AuthSession
    @State private var api: APIClient

    init() {
        let session = AuthSession()
        _session = State(initialValue: session)
        _api = State(initialValue: APIClient(session: session))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(session)
                .environment(api)
                .tint(Theme.primary)
        }
    }
}

/// Shows the login flow or the app, depending on whether there is a stored token.
struct RootView: View {
    @Environment(AuthSession.self) private var session

    var body: some View {
        ZStack {
            if session.isLoggedIn {
                AppShell()
                    .transition(.opacity)
            } else {
                AuthView()
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: session.isLoggedIn)
    }
}

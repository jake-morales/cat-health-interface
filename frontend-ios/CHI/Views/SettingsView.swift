import SwiftUI

struct SettingsView: View {
    @Environment(Session.self) private var session
    @State private var confirmLogout = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Server") {
                    LabeledContent("Address", value: session.server)
                }
                Section {
                    Button("Log out", role: .destructive) { confirmLogout = true }
                } footer: {
                    Text("To change servers, log out and open Server on the login screen.")
                }
                Section {
                    LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "–")
                }
            }
            .navigationTitle("Settings")
            .confirmationDialog("Log out?", isPresented: $confirmLogout, titleVisibility: .visible) {
                Button("Log out", role: .destructive) { session.signOut() }
            }
        }
    }
}

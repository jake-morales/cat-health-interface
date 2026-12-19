import SwiftUI

struct SettingsView: View {
    @Environment(Session.self) private var session
    @Environment(CatStore.self) private var catStore
    @State private var confirmLogout = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    NavigationLink {
                        CatsView()
                    } label: {
                        HStack {
                            Label("Cats", systemImage: "pawprint")
                            Spacer()
                            if !catStore.receivedInvites.isEmpty {
                                CountBadge(count: catStore.receivedInvites.count)
                            }
                        }
                    }
                }
                Section("Server") {
                    LabeledContent("Server", value: session.environment.label)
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

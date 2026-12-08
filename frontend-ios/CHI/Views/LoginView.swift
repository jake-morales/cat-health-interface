import SwiftUI

struct LoginView: View {
    @Environment(Session.self) private var session
    @Environment(APIClient.self) private var api

    private enum Mode: String, CaseIterable { case login = "Log in", signup = "Sign up" }
    private enum Field { case username, password }

    @State private var mode: Mode = .login
    @State private var username = ""
    @State private var password = ""
    @State private var error: String?
    @State private var loading = false
    @State private var showServer = false
    @FocusState private var focus: Field?

    var body: some View {
        @Bindable var session = session
        NavigationStack {
            Form {
                Section {
                    VStack(spacing: 8) {
                        Image(systemName: "pawprint.fill")
                            .font(.system(size: 44))
                            .foregroundStyle(.tint)
                        Text("Cat Health")
                            .font(.title.bold())
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)

                    Picker("Mode", selection: $mode) {
                        ForEach(Mode.allCases, id: \.self) { Text($0.rawValue) }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }

                Section {
                    TextField("Username", text: $username)
                        .textContentType(.username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($focus, equals: .username)
                        .submitLabel(.next)
                        .onSubmit { focus = .password }
                    SecureField("Password", text: $password)
                        .textContentType(mode == .login ? .password : .newPassword)
                        .focused($focus, equals: .password)
                        .submitLabel(.go)
                        .onSubmit { Task { await submit() } }
                } footer: {
                    if let error {
                        Text(error).foregroundStyle(.red)
                    }
                }

                Section {
                    Button {
                        Task { await submit() }
                    } label: {
                        HStack {
                            Spacer()
                            if loading {
                                ProgressView()
                            } else {
                                Text(mode.rawValue).bold()
                            }
                            Spacer()
                        }
                    }
                    .disabled(loading || username.isEmpty || password.isEmpty)
                }

                Section {
                    DisclosureGroup("Server", isExpanded: $showServer) {
                        TextField("https://mychi.online", text: $session.server)
                            .keyboardType(.URL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        if session.server != Session.defaultServer {
                            Button("Use \(Session.defaultServer)") { session.server = Session.defaultServer }
                        }
                    }
                } footer: {
                    if showServer {
                        Text(verbatim: "To use a server on your home network, enter its address, e.g. http://192.168.1.20:8000.")
                    }
                }
            }
            .onChange(of: mode) { error = nil }
        }
    }

    private func submit() async {
        guard !username.isEmpty, !password.isEmpty, !loading else { return }
        error = nil
        loading = true
        defer { loading = false }
        do {
            let auth = mode == .login
                ? try await api.login(username: username, password: password)
                : try await api.register(username: username, password: password)
            session.signIn(auth)
        } catch {
            self.error = error.localizedDescription
        }
    }
}

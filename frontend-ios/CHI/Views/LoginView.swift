import SwiftUI

struct LoginView: View {
    @Environment(Session.self) private var session
    @Environment(APIClient.self) private var api

    private enum Mode: String, CaseIterable { case login = "Log in", signup = "Sign up" }
    private enum Field { case email, password }

    @State private var mode: Mode = .login
    @State private var email = ""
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
                    TextField("Email", text: $email)
                        .textContentType(.username)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($focus, equals: .email)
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
                    .disabled(loading || email.isEmpty || password.isEmpty)
                }

                Section {
                    DisclosureGroup(isExpanded: $showServer) {
                        Group {
                            Picker("Server", selection: $session.environment) {
                                ForEach(ServerEnvironment.allCases, id: \.self) { Text($0.label) }
                            }
                            .pickerStyle(.segmented)
                            TextField(
                                "Server address",
                                text: $session.server,
                                prompt: Text(verbatim: session.environment == .production
                                    ? Session.defaultServer : "http://192.168.1.20:8000")
                            )
                            .keyboardType(.URL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            if session.environment == .production, session.server != Session.defaultServer {
                                Button("Use \(Session.defaultServer)") { session.server = Session.defaultServer }
                            }
                        }
                        .disabled(loading)
                    } label: {
                        LabeledContent("Server", value: session.environment.label)
                    }
                } footer: {
                    if showServer, session.environment == .dev {
                        Text(verbatim: "To use a server on your home network, enter its address, e.g. http://192.168.1.20:8000.")
                    }
                }
            }
            .onChange(of: mode) { error = nil }
            .onChange(of: session.environment) { error = nil }
        }
    }

    private func submit() async {
        guard !email.isEmpty, !password.isEmpty, !loading else { return }
        error = nil
        loading = true
        defer { loading = false }
        do {
            let auth = mode == .login
                ? try await api.login(email: email, password: password)
                : try await api.register(email: email, password: password)
            session.signIn(auth)
        } catch {
            self.error = error.localizedDescription
        }
    }
}

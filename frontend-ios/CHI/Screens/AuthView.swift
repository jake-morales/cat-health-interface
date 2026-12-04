import SwiftUI

/// Log in / create account (one screen, toggled between the two modes).
struct AuthView: View {
    private enum Mode {
        case login, signup
    }

    private enum Field {
        case username, password
    }

    @Environment(APIClient.self) private var api
    @Environment(AuthSession.self) private var session

    @State private var mode: Mode = .login
    @State private var username = ""
    @State private var password = ""
    @State private var errorMessage: String? = nil
    @State private var loading = false
    @FocusState private var focus: Field?

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                form
                    .frame(maxWidth: 400)
                    .padding(24)
                    .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(Theme.background)
        .task {
            focus = .username
        }
    }

    private var form: some View {
        VStack(spacing: 16) {
            Image(systemName: "pawprint.fill")
                .font(.system(size: 40))
                .foregroundStyle(Theme.primary)
                .accessibilityHidden(true)

            Text(mode == .login ? "Log in" : "Create account")
                .font(.system(size: 24, weight: .bold))
                .foregroundStyle(Theme.textPrimary)

            LabeledField("Username") {
                TextField("", text: $username)
                    .textContentType(.username)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.next)
                    .focused($focus, equals: .username)
                    .onSubmit { focus = .password }
                    .inputStyle()
            }

            LabeledField("Password") {
                SecureField("", text: $password)
                    .textContentType(mode == .login ? .password : .newPassword)
                    .submitLabel(.go)
                    .focused($focus, equals: .password)
                    .onSubmit(submit)
                    .inputStyle()
            }

            if let errorMessage {
                ErrorText(errorMessage)
            }

            PrimaryButton(mode == .login ? "Log in" : "Create account", loading: loading, action: submit)

            Button {
                mode = mode == .login ? .signup : .login
                errorMessage = nil
            } label: {
                HStack(spacing: 4) {
                    Text(mode == .login ? "Don't have an account?" : "Already have an account?")
                        .foregroundStyle(Theme.textMuted)
                    Text(mode == .login ? "Sign up" : "Log in")
                        .foregroundStyle(Theme.primary)
                }
                .font(.system(size: 14))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .card(padding: 32)
    }

    private func submit() {
        guard !loading else { return }
        Task { await authenticate() }
    }

    private func authenticate() async {
        errorMessage = nil
        loading = true
        defer { loading = false }
        do {
            let auth: AuthResponse
            switch mode {
            case .login:
                auth = try await api.json(
                    AuthResponse.self, "POST", "/token",
                    form: ["username": username, "password": password],
                    authorized: false,
                    failure: "Invalid username or password"
                )
            case .signup:
                auth = try await api.json(
                    AuthResponse.self, "POST", "/register",
                    body: CredentialsPayload(username: username, password: password),
                    authorized: false,
                    failure: "Could not create account"
                )
            }
            session.signIn(token: auth.accessToken, userId: auth.userId)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

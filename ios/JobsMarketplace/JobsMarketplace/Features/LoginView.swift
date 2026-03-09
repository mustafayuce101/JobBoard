import SwiftUI

/// Presented as a sheet. Wraps `SessionStore.signIn`, which hits
/// OpenIddict's /connect/token (password flow) and stashes the token in Keychain.
struct LoginView: View {
    @Environment(SessionStore.self) private var session
    @Environment(\.dismiss) private var dismiss

    @State private var username = ""
    @State private var password = ""
    @State private var busy = false
    @State private var error: String?

    @FocusState private var focused: Field?
    private enum Field { case user, pass }

    private var canSubmit: Bool {
        !username.isEmpty && !password.isEmpty && !busy
    }

    var body: some View {
        NavigationStack {
            GlassScreen {
                ScrollView {
                    VStack(spacing: 22) {
                        // Hero
                        VStack(spacing: 6) {
                            Image(systemName: "hammer.circle.fill")
                                .font(.system(size: 56))
                                .foregroundStyle(.indigo.gradient)
                            Text("Jobs Marketplace")
                                .font(.title3).bold()
                            Text("Sign in to post and respond")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.top, 12)

                        // Credentials
                        GlassCard {
                            VStack(spacing: 0) {
                                HStack {
                                    Image(systemName: "person")
                                        .foregroundStyle(.secondary)
                                        .frame(width: 20)
                                    TextField("Username", text: $username)
                                        .textContentType(.username)
                                        .textInputAutocapitalization(.never)
                                        .autocorrectionDisabled()
                                        .focused($focused, equals: .user)
                                        .submitLabel(.next)
                                        .onSubmit { focused = .pass }
                                }
                                .padding(14)

                                Divider().opacity(0.3)

                                HStack {
                                    Image(systemName: "lock")
                                        .foregroundStyle(.secondary)
                                        .frame(width: 20)
                                    SecureField("Password", text: $password)
                                        .textContentType(.password)
                                        .focused($focused, equals: .pass)
                                        .submitLabel(.go)
                                        .onSubmit { if canSubmit { submit() } }
                                }
                                .padding(14)
                            }
                        }

                        if let err = error {
                            Label(err, systemImage: "exclamationmark.triangle")
                                .font(.caption)
                                .foregroundStyle(.red)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        Button(action: submit) {
                            if busy { ProgressView().tint(.primary) }
                            else { Text("Sign In") }
                        }
                        .buttonStyle(GlassButtonStyle())
                        .disabled(!canSubmit)

                        // Hint for the MVP test user.
                        Text("Tip: admin / JobsMarket1!")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .padding(20)
                }
            }
            .navigationTitle("Sign In")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
        }
    }

    private func submit() {
        busy = true; error = nil
        Task {
            do {
                try await session.signIn(username: username, password: password)
                dismiss()
            } catch {
                self.error = error.localizedDescription
            }
            busy = false
        }
    }
}

import SwiftUI

struct LoginView: View {
    let store: AppStore
    @AppStorage("serverAddress") private var rememberedServer = ""
    @State private var server = ""
    @State private var username = ""
    @State private var password = ""
    @State private var working = false
    @State private var feedback: String?
    @State private var successfulCheck = false
    #if os(macOS)
    @AppStorage(DeviceSignIn.originPreference) private var savedOrigin = ""
    @State private var rememberOnMac = false
    private var savedLoginMatchesServer: Bool {
        !savedOrigin.isEmpty && (try? ServerAddress(server).origin) == savedOrigin
    }
    #endif

    var body: some View {
        ScrollView {
            VStack(spacing: 25) {
                Brand()
                VStack(alignment: .leading, spacing: 15) {
                    Text("Connect to FamilyRx").font(.title2.bold())
                    Text("Sign in to your private FamilyRx server.").foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 7) {
                        Text("Server address").font(.subheadline.weight(.medium))
                        TextField("https://familyrx.example.ts.net", text: $server)
                            #if os(iOS)
                            .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                            #endif
                            .textFieldStyle(.roundedBorder).disabled(working)
                        Button("Test connection") {
                            Task { await test() }
                        }.disabled(working || server.isEmpty).font(.subheadline)
                    }
                    #if os(macOS)
                    if savedLoginMatchesServer {
                        Button("Sign in with Touch ID or Mac password", systemImage: "touchid") {
                            Task { await deviceLogin() }
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .disabled(working || !DeviceSignIn.available)
                        Text("Or sign in with your FamilyRx username and password.").font(.caption).foregroundStyle(.secondary)
                    }
                    #endif
                    VStack(alignment: .leading, spacing: 7) {
                        Text("Username").font(.subheadline.weight(.medium))
                        TextField("Username", text: $username)
                            #if os(iOS)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                            #endif
                            .textContentType(.username).textFieldStyle(.roundedBorder).disabled(working)
                    }
                    VStack(alignment: .leading, spacing: 7) {
                        Text("Password").font(.subheadline.weight(.medium))
                        SecureField("Password", text: $password).textContentType(.password).textFieldStyle(.roundedBorder).disabled(working)
                            .onSubmit { if canSignIn { Task { await login() } } }
                    }
                    #if os(macOS)
                    if DeviceSignIn.available {
                        Toggle("Remember this login with Touch ID or Mac password", isOn: $rememberOnMac)
                            .toggleStyle(.checkbox)
                            .disabled(working)
                        Text("Optional. The protected login stays on this Mac. The server still checks your credentials.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    if !savedOrigin.isEmpty {
                        Button("Forget saved sign-in", role: .destructive) { Task { await forgetLogin() } }
                            .disabled(working)
                            .buttonStyle(.borderless)
                    }
                    #endif
                    if let feedback = feedback ?? store.notice {
                        Label(feedback, systemImage: successfulCheck ? "checkmark.circle" : "exclamationmark.circle")
                            .font(.footnote).foregroundStyle(successfulCheck ? FamilyTheme.green : .secondary)
                    }
                    Button {
                        Task { await login() }
                    } label: {
                        HStack {
                            if working { ProgressView().controlSize(.small) }
                            Text("Sign in").fontWeight(.semibold).frame(maxWidth: .infinity)
                        }.padding(.vertical, 7)
                    }.buttonStyle(.borderedProminent).disabled(!canSignIn)
                }
                .padding(22)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
                Text("Medical records stay on your server.").foregroundStyle(.secondary).font(.caption)
            }.frame(maxWidth: 460).padding(25).frame(maxWidth: .infinity)
        }
        .onAppear { if server.isEmpty { server = rememberedServer } }
    }
    private var canSignIn: Bool { !working && !server.isEmpty && !username.isEmpty && !password.isEmpty }
    private func test() async {
        working = true; feedback = nil
        defer { working = false }
        do { try await store.testConnection(server); successfulCheck = true; feedback = "FamilyRx server is reachable." }
        catch { successfulCheck = false; feedback = error.localizedDescription }
    }
    private func login() async {
        guard canSignIn else { return }
        working = true; feedback = nil; successfulCheck = false
        let secret = password; password = ""
        defer { working = false }
        do {
            #if os(macOS)
            try await store.signIn(server: server, username: username, password: secret, rememberOnMac: rememberOnMac)
            #else
            try await store.signIn(server: server, username: username, password: secret)
            #endif
        }
        catch { feedback = error.localizedDescription }
    }

    #if os(macOS)
    private func deviceLogin() async {
        guard !working, savedLoginMatchesServer, let origin = try? ServerAddress(server).origin else { return }
        working = true; feedback = nil; successfulCheck = false; password = ""
        defer { working = false }
        do {
            let credentials = try await DeviceSignIn.unlock(origin: origin)
            guard (try? ServerAddress(server).origin) == credentials.origin else { throw DeviceSignIn.Failure.wrongServer }
            try await store.signIn(server: credentials.origin, username: credentials.username, password: credentials.password)
        } catch { feedback = error.localizedDescription }
    }

    private func forgetLogin() async {
        working = true; feedback = nil; successfulCheck = false
        defer { working = false }
        do {
            try await DeviceSignIn.forget()
            savedOrigin = ""
            rememberOnMac = false
        } catch { feedback = error.localizedDescription }
    }
    #endif
}

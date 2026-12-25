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
                            .textFieldStyle(.roundedBorder)
                        Button("Test connection") {
                            Task { await test() }
                        }.disabled(working || server.isEmpty).font(.subheadline)
                    }
                    VStack(alignment: .leading, spacing: 7) {
                        Text("Username").font(.subheadline.weight(.medium))
                        TextField("Username", text: $username)
                            #if os(iOS)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                            #endif
                            .textContentType(.username).textFieldStyle(.roundedBorder)
                    }
                    VStack(alignment: .leading, spacing: 7) {
                        Text("Password").font(.subheadline.weight(.medium))
                        SecureField("Password", text: $password).textContentType(.password).textFieldStyle(.roundedBorder)
                            .onSubmit { if canSignIn { Task { await login() } } }
                    }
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
            }.frame(maxWidth: 440).padding(25).frame(maxWidth: .infinity)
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
        do { try await store.signIn(server: server, username: username, password: secret); rememberedServer = store.serverURL ?? "" }
        catch { feedback = error.localizedDescription }
    }
}

import Foundation
import Observation

@MainActor @Observable
final class AppStore {
    private var client: APIClient?
    private var generation = UUID()
    private var loadID = UUID()
    private(set) var account: Account?
    private(set) var members: [Member] = []
    private(set) var selectedID: Int?
    private(set) var dashboard: Dashboard?
    private(set) var busy = false
    private(set) var refreshing = false
    private(set) var deleting = false
    private(set) var notice: String?
    private(set) var stale = false
    #if os(macOS)
    var deviceSignInNotice: String?
    #endif

    var selected: Member? { members.first { $0.id == selectedID } }
    var writable: Bool { selected?.writable == true && dashboard != nil && !stale && !refreshing && !deleting }
    var canDelete: Bool { writable && dashboard?.supportsEntryDeletion == true }
    var serverURL: String? { client?.server.origin }
    var sessionID: UUID { generation }

    func testConnection(_ text: String) async throws {
        let temporary = APIClient(server: try ServerAddress(text))
        defer { temporary.invalidate() }
        try await temporary.health()
    }

    func signIn(server: String, username: String, password: String, rememberOnMac: Bool = false) async throws {
        reset()
        let api = APIClient(server: try ServerAddress(server))
        client = api
        let token = generation
        busy = true
        defer { if token == generation { busy = false } }
        do {
            try await api.login(username: username, password: password)
            let identity = try await api.account()
            let available = try await api.members()
            guard generation == token else { throw CancellationError() }
            UserDefaults.standard.set(api.server.origin, forKey: "serverAddress")
            #if os(macOS)
            if rememberOnMac {
                do {
                    try await DeviceSignIn.save(.init(origin: api.server.origin, username: username, password: password))
                    UserDefaults.standard.set(api.server.origin, forKey: DeviceSignIn.originPreference)
                } catch {
                    deviceSignInNotice = "Signed in, but the protected Keychain login could not be saved. Use your FamilyRx password next time."
                }
            }
            #endif
            guard generation == token else { throw CancellationError() }
            account = identity
            members = available
            let initial = available.first { $0.id == identity.homeMemberID }?.id ?? available.first?.id
            if let initial { await select(initial) }
        } catch {
            if generation == token { reset() }
            throw error
        }
    }

    func signOut() async {
        let api = client
        reset(invalidate: false)
        if let api { try? await api.logout(); api.invalidate() }
    }

    private func reset(invalidate: Bool = true) {
        if invalidate { client?.invalidate() }
        client = nil
        generation = UUID(); loadID = UUID()
        account = nil; members = []; selectedID = nil; dashboard = nil
        busy = false; refreshing = false; deleting = false; notice = nil; stale = false
        #if os(macOS)
        deviceSignInNotice = nil
        #endif
    }

    func select(_ id: Int) async {
        guard members.contains(where: { $0.id == id }), let api = client else { return }
        let token = generation
        let operation = UUID()
        loadID = operation
        selectedID = id; dashboard = nil; notice = nil; stale = false
        refreshing = true
        defer { if loadID == operation { refreshing = false } }
        do {
            let data = try await api.dashboard(memberID: id)
            guard generation == token, loadID == operation, selectedID == id else { return }
            dashboard = data
        } catch { if generation == token && loadID == operation { handle(error) } }
    }

    func refresh() async {
        guard let api = client, account != nil else { return }
        let token = generation
        let operation = UUID()
        loadID = operation; refreshing = true
        defer { if loadID == operation { refreshing = false } }
        do {
            let identity = try await api.account()
            let available = try await api.members()
            guard generation == token, loadID == operation else { return }
            account = identity; members = available
            let id = available.contains { $0.id == selectedID } ? selectedID : (available.first { $0.id == identity.homeMemberID }?.id ?? available.first?.id)
            if id != selectedID { dashboard = nil }
            selectedID = id
            guard let id else { dashboard = nil; notice = nil; stale = false; return }
            let data = try await api.dashboard(memberID: id)
            guard generation == token, loadID == operation, selectedID == id else { return }
            dashboard = data; notice = nil; stale = false
        } catch { if generation == token && loadID == operation { handle(error) } }
    }

    private func handle(_ error: Error) {
        guard !(error is CancellationError) else { return }
        if error as? APIError == .unauthorized {
            reset(); notice = "Your session expired. Sign in again."
            return
        }
        if error as? APIError == .notFound || error as? APIError == .forbidden { dashboard = nil; members = []; selectedID = nil }
        stale = true
        notice = (error as? APIError)?.localizedDescription ?? "Unable to load FamilyRx."
    }

    func search(kind: String, query: String, profileID: Int, session: UUID) async throws -> [CatalogResult] {
        guard let api = client, selectedID == profileID, generation == session else { throw CancellationError() }
        do {
            let results = try await api.search(kind: kind, query: query)
            guard selectedID == profileID, generation == session else { throw CancellationError() }
            return results
        } catch {
            if generation == session, error as? APIError == .unauthorized { reset(); notice = "Your session expired. Sign in again." }
            throw error
        }
    }

    func catalogStatus() async throws -> [String: CatalogState] {
        guard let api = client else { throw APIError.unauthorized }
        let token = generation
        do {
            let result = try await api.catalogs()
            guard token == generation else { throw CancellationError() }
            return result
        } catch {
            if token == generation, error as? APIError == .unauthorized { reset(); notice = "Your session expired. Sign in again." }
            throw error
        }
    }

    // A confirmed removal is scoped to the original profile, section, and revision.
    // Unknown outcomes require a refresh; never retry automatically.
    func delete(section: String, record: Record, profileID: Int, session: UUID) async {
        guard generation == session, selectedID == profileID else { return }
        guard canDelete, let api = client else {
            notice = "Deletion is not available. Refresh the profile and check the server version."
            return
        }
        guard dashboard?.section(section)?.items.contains(where: { $0.id == record.id && $0.version == record.version }) == true else {
            notice = "This record has changed. Review the latest version before deleting."
            return
        }
        deleting = true
        defer { if generation == session { deleting = false } }
        do {
            _ = try await api.delete(memberID: profileID, section: section, recordID: record.id, version: record.version)
        } catch {
            guard generation == session, selectedID == profileID else { return }
            if error as? APIError == .unauthorized { reset(); notice = "Your session expired. Sign in again."; return }
            if error as? APIError == .conflict || error as? APIError == .notFound || error as? APIError == .forbidden {
                await refresh()
                if generation == session, selectedID == profileID, !stale {
                    notice = "The record changed or your access changed. Review the latest records before trying again."
                }
            } else {
                stale = true
                notice = "Deletion could not be confirmed. Refresh and check the record before trying again."
            }
            return
        }
        guard generation == session, selectedID == profileID else { return }
        await refresh()
        if generation == session, selectedID == profileID, stale {
            notice = "Record deleted, but the updated list could not be loaded. Refresh before editing again."
        }
    }

    // Returns true after the server commits, even if the refresh fails. Never retry a committed write automatically.
    func save(_ draft: EntryDraft, section: String, profileID: Int, session: UUID) async throws -> Bool {
        guard writable, selectedID == profileID, generation == session, let api = client else { throw APIError.forbidden }
        do {
            _ = try await api.save(memberID: profileID, section: section, draft: draft)
        } catch {
            if generation == session, error as? APIError == .unauthorized { reset(); notice = "Your session expired. Sign in again." }
            if generation == session, error as? APIError == .forbidden || error as? APIError == .notFound { await refresh() }
            if error as? APIError == .unavailable || error as? APIError == .invalidResponse { throw APIError.saveUnconfirmed }
            throw error
        }
        guard generation == session, selectedID == profileID else { return true }
        await refresh()
        if generation == session, stale { notice = APIError.saveCommittedRefreshFailed.localizedDescription }
        return true
    }
}

import Foundation

public struct ServerAddress: Equatable, Sendable {
    public let url: URL
    public let origin: String
    public init(_ text: String) throws {
        guard var c = URLComponents(string: text.trimmingCharacters(in: .whitespacesAndNewlines)),
              c.scheme?.lowercased() == "https", let host = c.host, !host.isEmpty,
              c.user == nil, c.password == nil, c.query == nil, c.fragment == nil,
              c.path.isEmpty || c.path == "/", c.port.map({ (1...65535).contains($0) }) ?? true
        else { throw APIError.invalidServer }
        c.scheme = "https"; c.host = host.lowercased(); c.path = ""
        if c.port == 443 { c.port = nil }
        guard let url = c.url else { throw APIError.invalidServer }
        self.url = url
        self.origin = url.absoluteString
    }
}

public enum APIError: LocalizedError, Equatable, Sendable {
    case invalidServer, invalidResponse, unauthorized, forbidden, notFound, conflict, validation, rateLimited, unavailable, saveUnconfirmed, saveCommittedRefreshFailed
    public var errorDescription: String? {
        switch self {
        case .invalidServer: return "Enter an HTTPS FamilyRx server address, without a path or credentials."
        case .invalidResponse: return "The server did not return a supported FamilyRx response."
        case .unauthorized: return "Sign-in is required or your credentials were not accepted."
        case .forbidden: return "Access denied. Check your profile permissions and server HTTPS origin."
        case .notFound: return "This record or profile is no longer available to you."
        case .conflict: return "This record changed on another device. Keep your draft and review the latest version before saving again."
        case .validation: return "The server rejected an entered value. Review the form."
        case .rateLimited: return "Too many sign-in attempts. Try again in five minutes."
        case .unavailable: return "Unable to reach FamilyRx. Check your network, Tailscale connection, and server address."
        case .saveUnconfirmed: return "The save response could not be confirmed. Refresh and check the record before retrying to avoid duplicate entries."
        case .saveCommittedRefreshFailed: return "Saved, but the updated records could not be loaded. Refresh before editing again."
        }
    }
}

private final class NoRedirect: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
}

public final class APIClient: @unchecked Sendable {
    public let server: ServerAddress
    private let session: URLSession
    public init(server: ServerAddress, configuration: URLSessionConfiguration = .ephemeral) {
        self.server = server
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.urlCredentialStorage = nil
        configuration.timeoutIntervalForRequest = 20
        configuration.timeoutIntervalForResource = 35
        session = URLSession(configuration: configuration, delegate: NoRedirect(), delegateQueue: nil)
    }
    deinit { session.invalidateAndCancel() }
    public func invalidate() { session.invalidateAndCancel() }

    private struct Empty: Encodable {}
    private struct Credentials: Encodable { let username: String; let password: String }
    private struct LoginResult: Decodable { let username: String }
    private struct LogoutResult: Decodable { let signed_out: Bool }
    private struct HealthResult: Decodable { let status: String }
    private struct Query: Encodable { let query: String }
    private struct DeleteEntry: Encodable { let id: Int; let version: Int }

    private func request<T: Decodable>(_ path: String, body: Data? = nil) async throws -> T {
        let url = server.url.appendingPathComponent("api/v1").appendingPathComponent(path)
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            request.httpMethod = "POST"
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.setValue(server.origin, forHTTPHeaderField: "Origin")
            request.setValue("1", forHTTPHeaderField: "X-FamilyRx-Request")
        }
        let data: Data
        let response: URLResponse
        do { (data, response) = try await session.data(for: request) }
        catch is CancellationError { throw CancellationError() }
        catch {
            if (error as? URLError)?.code == .cancelled { throw CancellationError() }
            throw APIError.unavailable
        }
        guard let http = response as? HTTPURLResponse, http.url == url else { throw APIError.invalidResponse }
        switch http.statusCode {
        case 200...299:
            do { return try JSONDecoder().decode(T.self, from: data) }
            catch { throw APIError.invalidResponse }
        case 401: throw APIError.unauthorized
        case 403: throw APIError.forbidden
        case 404: throw APIError.notFound
        case 409, 412: throw APIError.conflict
        case 422: throw APIError.validation
        case 429: throw APIError.rateLimited
        case 500...599: throw APIError.unavailable
        default: throw APIError.invalidResponse
        }
    }
    public func health() async throws {
        let result: HealthResult = try await request("health")
        guard result.status == "ok" else { throw APIError.unavailable }
    }
    public func login(username: String, password: String) async throws {
        let _: LoginResult = try await request("auth/login", body: JSONEncoder().encode(Credentials(username: username, password: password)))
    }
    public func logout() async throws { let _: LogoutResult = try await request("auth/logout", body: JSONEncoder().encode(Empty())) }
    public func account() async throws -> Account { try await request("auth/me") }
    public func members() async throws -> [Member] { try await request("members") }
    public func dashboard(memberID: Int) async throws -> Dashboard { try await request("members/\(memberID)/dashboard") }
    public func save(memberID: Int, section: String, draft: EntryDraft) async throws -> SaveResult {
        guard ["medications","conditions","allergies","history","devices","providers","pharmacies","contacts","insurance","directives","notes"].contains(section), draft.valid else { throw APIError.validation }
        return try await request("members/\(memberID)/dashboard/\(section)", body: JSONEncoder().encode(draft))
    }
    public func delete(memberID: Int, section: String, recordID: Int, version: Int) async throws -> DeleteResult {
        guard ["medications","conditions","allergies","history","devices","providers","pharmacies","contacts","insurance","directives","notes"].contains(section), memberID > 0, recordID > 0, version > 0 else { throw APIError.validation }
        let result: DeleteResult = try await request("members/\(memberID)/dashboard/\(section)/delete", body: JSONEncoder().encode(DeleteEntry(id: recordID, version: version)))
        guard result.deleted, result.id == recordID, result.version == version else { throw APIError.invalidResponse }
        return result
    }
    public func search(kind: String, query: String) async throws -> [CatalogResult] {
        guard ["rxnorm","ndc","icd10cm"].contains(kind) else { throw APIError.validation }
        let q = String(query.trimmingCharacters(in: .whitespacesAndNewlines).prefix(120))
        guard q.count >= 2 else { return [] }
        return try await request("catalogs/\(kind)/search", body: JSONEncoder().encode(Query(query: q)))
    }
    public func catalogs() async throws -> [String: CatalogState] { try await request("catalogs/status") }
}

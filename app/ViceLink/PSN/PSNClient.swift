import Foundation
import Security

nonisolated enum PSNError: LocalizedError, Sendable {
    case noSession, expired, rejected(Int, String?), noGame, red(String), privacy, limit, door
    var errorDescription: String? {
        switch self {
        case .noSession: loc("You have not connected your PlayStation account yet.")
        case .expired: loc("The PlayStation connection has expired. Sign in again to keep syncing.")
        case .rejected(let c, let d): loc("PlayStation rejected the request (\(c)). \(d ?? "")")
        case .noGame: loc("Your account has no GTA VI trophies yet. Earn the first one or open the trophy list on the PS5, then sync again.")
        case .red(let t): loc("No connection to PlayStation: \(t)")
        case .privacy: loc("PlayStation will not let the app read this because of the account's privacy settings.")
        case .limit: loc("PlayStation asks to wait a little. The app will try again on its own.")
        case .door: loc("PlayStation has changed its sign-in. Your progress is still here and you can carry on with screenshots.")
        }
    }
}

nonisolated enum Keychain {
    private static let service = "vicelink.psn"
    static func store(_ v: Data, _ key: String) {
        let q: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: key]
        let n: [CFString: Any] = [kSecValueData: v, kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        if SecItemUpdate(q as CFDictionary, n as CFDictionary) == errSecItemNotFound {
            SecItemAdd(q.merging(n) { $1 } as CFDictionary, nil)
        }
    }
    static func read(_ key: String) -> Data? {
        let q: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: key, kSecReturnData: true, kSecMatchLimit: kSecMatchLimitOne]
        var r: CFTypeRef?
        return SecItemCopyMatching(q as CFDictionary, &r) == errSecSuccess ? r as? Data : nil
    }
    static func erase(_ key: String) {
        SecItemDelete([kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: key] as [CFString: Any] as CFDictionary)
    }
}

/// Talks to PlayStation Network the same way the official app does. The password never goes through here: it is typed on Sony's page.
actor PSNClient {
    struct Tokens: Codable, Sendable {
        var access: String
        var refresh: String
        var accessExpires: Date
        var refreshExpires: Date
        /// Sony session pass. It allows asking for new tokens without typing the password again.
        var pass: String?
        var passExpires: Date?
    }
    private struct TokenResponse: Decodable { var access_token: String; var refresh_token: String; var expires_in: Double; var refresh_token_expires_in: Double? }
    private struct SonyError: Decodable { var error: String?; var error_description: String?; var error_code: Int? }

    static let shared = PSNClient()
    static let redirectURI = "com.scee.psxandroid.scecompcall://redirect"
    private static let clientID = "09515159-7237-4370-9b40-3806e67c0891"
    private static let basicAuth = "Basic MDk1MTUxNTktNzIzNy00MzcwLTliNDAtMzgwNmU2N2MwODkxOnVjUGprYTV0bnRCMktxc1A="
    private static let scope = "psn:mobile.v2.core psn:clientapp"
    private static let account = URL(string: "https://ca.account.sony.com/api/authz/v3/oauth")!
    static let mobileAPI = "https://m.np.playstation.com/api"

    private var tokens: Tokens? = (Keychain.read("tokens") ?? Keychain.read("llaves").flatMap(LegacySave.modernised)).flatMap { try? JSONDecoder().decode(Tokens.self, from: $0) }
    private var renewing: Task<Tokens, Error>?
    private let red: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 25
        c.waitsForConnectivity = false
        c.httpShouldSetCookies = false
        c.httpCookieStorage = nil
        return URLSession(configuration: c, delegate: NoRedirects(), delegateQueue: nil)
    }()
    /// Times of the latest requests: never more than 60 per quarter of an hour.
    private var requests: [Date] = []

    var connected: Bool { tokens.map { $0.refreshExpires > .now || ($0.pass != nil && ($0.passExpires ?? .distantFuture) > .now) } ?? false }
    var connectionExpires: Date? { tokens.map { $0.pass != nil ? $0.passExpires ?? $0.refreshExpires : $0.refreshExpires } }

    nonisolated static var signInURL: URL {
        var u = URLComponents(url: account.appending(path: "authorize"), resolvingAgainstBaseURL: false)!
        u.queryItems = [
            .init(name: "access_type", value: "offline"), .init(name: "client_id", value: clientID), .init(name: "redirect_uri", value: redirectURI),
            .init(name: "response_type", value: "code"), .init(name: "scope", value: scope), .init(name: "service_entity", value: "urn:service-entity:psn"),
            .init(name: "ui", value: "pr"), .init(name: "elements_visibility", value: "no_aclink"), .init(name: "device_profile", value: "mobile"), .init(name: "turnOnTrustedBrowser", value: "true"),
        ]
        return u.url!
    }

    func signIn(code: String, pass: String? = nil, expires: Date? = nil) async throws {
        try await requestTokens(["grant_type": "authorization_code", "code": code, "redirect_uri": Self.redirectURI, "token_format": "jwt"], pass: pass, expires: expires)
    }

    func signOut() {
        tokens = nil
        for k in ["tokens", "llaves"] { Keychain.erase(k) } // the second one is from the first builds
    }

    /// Tokens last ten days. The pass gets a new code without bothering anyone.
    private func codeFromPass(_ pass: String) async throws -> String {
        var u = URLComponents(url: Self.account.appending(path: "authorize"), resolvingAgainstBaseURL: false)!
        u.queryItems = [.init(name: "access_type", value: "offline"), .init(name: "client_id", value: Self.clientID), .init(name: "redirect_uri", value: Self.redirectURI), .init(name: "response_type", value: "code"), .init(name: "scope", value: Self.scope), .init(name: "prompt", value: "none")]
        var r = URLRequest(url: u.url!)
        r.httpShouldHandleCookies = false
        r.setValue("npsso=" + pass, forHTTPHeaderField: "Cookie")
        let (_, h) = try await send(r)
        // Sony may swap the pass for a new one: the latest is kept.
        if let m = (h.value(forHTTPHeaderField: "Set-Cookie") ?? "").firstMatch(of: /npsso=([^;,\s]{20,})/) { tokens?.pass = String(m.1); tokens?.passExpires = nil }
        guard let l = h.value(forHTTPHeaderField: "Location"), let c = URLComponents(string: l)?.queryItems?.first(where: { $0.name == "code" })?.value else { throw PSNError.expired }
        return c
    }

    @discardableResult
    private func requestTokens(_ fields: [String: String], pass: String? = nil, expires: Date? = nil) async throws -> Tokens {
        var r = URLRequest(url: Self.account.appending(path: "token"))
        r.httpMethod = "POST"
        r.setValue(Self.basicAuth, forHTTPHeaderField: "Authorization")
        r.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var c = URLComponents()
        c.queryItems = fields.map { URLQueryItem(name: $0.key, value: $0.value) }
        r.httpBody = Data((c.percentEncodedQuery ?? "").replacing("+", with: "%2B").utf8)
        let (d, h) = try await send(r)
        guard h.statusCode == 200 else {
            let e = try? JSONDecoder().decode(SonyError.self, from: d)
            if e?.error_code == 4102 { throw PSNError.door }
            if fields["grant_type"] == "refresh_token", h.statusCode == 400 || h.statusCode == 401 { throw PSNError.expired }
            throw PSNError.rejected(h.statusCode, e?.error_description)
        }
        let v = try JSONDecoder().decode(TokenResponse.self, from: d)
        let l = Tokens(access: v.access_token, refresh: v.refresh_token, accessExpires: .now.addingTimeInterval(v.expires_in - 60), refreshExpires: .now.addingTimeInterval(v.refresh_token_expires_in ?? 863_999), pass: pass ?? tokens?.pass, passExpires: expires ?? tokens?.passExpires)
        tokens = l
        if let j = try? JSONEncoder().encode(l) { Keychain.store(j, "tokens") }
        return l
    }

    private func access() async throws -> String {
        guard let l = tokens else { throw PSNError.noSession }
        if l.accessExpires > .now { return l.access }
        // If several requests arrive at once, the tokens are renewed only once.
        if let t = renewing { return try await t.value.access }
        let t = Task { try await renew(l) }
        renewing = t
        defer { renewing = nil }
        return try await t.value.access
    }

    private func renew(_ l: Tokens) async throws -> Tokens {
        if l.refreshExpires > .now.addingTimeInterval(2 * 86400) || (l.pass == nil && l.refreshExpires > .now) {
            do { return try await requestTokens(["grant_type": "refresh_token", "refresh_token": l.refresh, "token_format": "jwt", "scope": Self.scope]) } catch PSNError.expired where l.pass != nil {}
        }
        if let p = l.pass {
            do { return try await requestTokens(["grant_type": "authorization_code", "code": codeFromPass(p), "redirect_uri": Self.redirectURI, "token_format": "jwt"]) } catch PSNError.expired {
                // The pass is no longer valid (another sign-in cancels it), but the connection may stay alive for a few days.
                tokens?.pass = nil
                tokens?.passExpires = nil
            }
        }
        guard l.refreshExpires > .now else { throw PSNError.expired }
        return try await requestTokens(["grant_type": "refresh_token", "refresh_token": l.refresh, "token_format": "jwt", "scope": Self.scope])
    }

    /// One request per second at most, and 60 every fifteen minutes.
    private func turn() async throws {
        requests.removeAll { $0.timeIntervalSinceNow < -900 }
        guard requests.count < 60 else { throw PSNError.limit }
        let wait = (requests.last.map { 0.35 + $0.timeIntervalSinceNow }) ?? 0
        requests.append(.now.addingTimeInterval(max(0, wait)))
        if wait > 0 { try await Task.sleep(for: .seconds(wait)) }
    }

    private func send(_ r: URLRequest) async throws -> (Data, HTTPURLResponse) {
        do {
            let (d, h) = try await red.data(for: r)
            guard let h = h as? HTTPURLResponse else { throw PSNError.red(loc("unknown response")) }
            return (d, h)
        } catch let e as URLError { throw PSNError.red(e.localizedDescription) }
    }

    func read<T: Decodable & Sendable>(_ kind: T.Type, _ url: String, language: String = "es-ES") async throws -> T {
        try JSONDecoder().decode(kind, from: try await data(url, language: language).0)
    }

    func data(_ url: String, language: String = "es-ES") async throws -> (Data, HTTPURLResponse) {
        guard let u = URL(string: url) else { throw PSNError.red(loc("invalid address")) }
        for attempt in 0..<2 {
            try await turn()
            var r = URLRequest(url: u)
            r.setValue("Bearer " + (try await access()), forHTTPHeaderField: "Authorization")
            r.setValue(language, forHTTPHeaderField: "Accept-Language")
            r.setValue("application/json", forHTTPHeaderField: "Accept")
            let (d, h) = try await send(r)
            switch h.statusCode {
            case 200..<300: return (d, h)
            case 401 where attempt == 0: tokens?.accessExpires = .distantPast
            case 401: throw PSNError.expired
            case 403: throw d.first == UInt8(ascii: "{") ? PSNError.privacy : PSNError.limit
            case 404: throw PSNError.noGame
            case 429: throw PSNError.limit
            default: throw PSNError.rejected(h.statusCode, nil)
            }
        }
        throw PSNError.expired
    }
}

/// With the pass we have to read where Sony sends us, not go there.
private nonisolated final class NoRedirects: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(_ s: URLSession, task: URLSessionTask, willPerformHTTPRedirection r: HTTPURLResponse, newRequest q: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
}

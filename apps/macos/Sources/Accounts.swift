import AuthenticationServices
import SwiftUI

enum Provider: String, CaseIterable, Codable {
    case aniList = "AniList"
    case mal = "MyAnimeList"

    var client: String {
        let key = self == .aniList ? "AniListClientID" : "MALClientID"
        return Bundle.main.object(forInfoDictionaryKey: key) as? String ?? ""
    }

    var callback: String { self == .aniList ? "saizen://anilist/callback" : "saizen://mal/callback" }
    var account: String { "mac." + rawValue }
}

struct AccountToken: Codable {
    let access_token: String
    let refresh_token: String?
    let expires_in: Int?
    var expiresAt: Date?

    static func read(_ provider: Provider) -> AccountToken? {
        guard let text = SaizenKeychain.get(account: provider.account) else { return nil }
        return try? JSONDecoder().decode(Self.self, from: Data(text.utf8))
    }

    func store(_ provider: Provider) throws {
        let data = try JSONEncoder().encode(self)
        guard SaizenKeychain.set(String(decoding: data, as: UTF8.self), account: provider.account) else {
            throw CocoaError(.fileWriteNoPermission)
        }
    }
}

@MainActor
final class Authorization: NSObject, ASWebAuthenticationPresentationContextProviding {
    private var session: ASWebAuthenticationSession?
    private let window: NSWindow

    init(window: NSWindow) { self.window = window }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor { window }

    static let credentialAccount = "mac.AniList.client"

    func signIn(_ provider: Provider) async throws -> AccountToken {
        let secret = provider == .aniList ? SaizenKeychain.get(account: Self.credentialAccount) : nil
        guard !provider.client.isEmpty else { throw URLError(.userAuthenticationRequired) }
        let state = UUID().uuidString
        let verifier = UUID().uuidString + UUID().uuidString
        let url = try Self.authorizationURL(provider, client: provider.client, state: state, verifier: verifier, hasCredential: secret != nil)
        let callback = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<URL, Error>) in
            let session = ASWebAuthenticationSession(url: url, callbackURLScheme: "saizen") { url, error in
                if let url { continuation.resume(returning: url) }
                else { continuation.resume(throwing: error ?? URLError(.cancelled)) }
            }
            self.session = session
            session.presentationContextProvider = self
            session.start()
        }
        session = nil
        if provider == .aniList && secret == nil {
            guard let response = AnilistCallback(callback) else { throw URLError(.badServerResponse) }
            let expiration = response.expiresIn.flatMap(Double.init).map { Date().addingTimeInterval($0) }
            return AccountToken(access_token: response.token, refresh_token: nil, expires_in: nil, expiresAt: expiration)
        }
        let code = try Self.authorizationCode(callback, provider: provider, state: state)
        if provider == .aniList {
            guard let secret, !secret.isEmpty else { throw URLError(.userAuthenticationRequired) }
            return try await Self.token(from: Self.aniListRequest(client: provider.client, secret: secret, code: code))
        }
        return try await Self.malToken(["grant_type": "authorization_code", "code": code,
                                        "code_verifier": verifier, "redirect_uri": provider.callback])
    }

    static func authorizationURL(_ provider: Provider, client: String, state: String, verifier: String, hasCredential: Bool) throws -> URL {
        let base = provider == .aniList ? "https://anilist.co/api/v2/oauth/authorize" : "https://myanimelist.net/v1/oauth2/authorize"
        var parts = URLComponents(string: base)!
        var values = ["client_id": client, "state": state, "redirect_uri": provider.callback, "response_type": "code"]
        // AniList refuses its token sign-in when anything else is sent. See AnilistCallback.
        if provider == .aniList && !hasCredential { values = ["client_id": client, "response_type": "token"] }
        if provider == .mal {
            values["code_challenge"] = verifier
            values["code_challenge_method"] = "plain"
        }
        parts.queryItems = values.map { URLQueryItem(name: $0.key, value: $0.value) }
        guard let url = parts.url else { throw URLError(.badURL) }
        return url
    }

    static func authorizationCode(_ callback: URL, provider: Provider, state: String) throws -> String {
        guard !state.isEmpty, let parts = URLComponents(url: callback, resolvingAgainstBaseURL: false),
              parts.scheme == "saizen", parts.host == (provider == .aniList ? "anilist" : "mal"),
              parts.path == "/callback", parts.fragment == nil,
              parts.user == nil, parts.port == nil, let items = parts.queryItems,
              Set(items.map(\.name)).count == items.count, !items.contains(where: { $0.name == "error" }),
              items.first(where: { $0.name == "state" })?.value == state,
              let code = items.first(where: { $0.name == "code" })?.value, !code.isEmpty else {
            throw URLError(.badServerResponse)
        }
        return code
    }

    static func aniListRequest(client: String, secret: String, code: String) throws -> URLRequest {
        var request = URLRequest(url: URL(string: "https://anilist.co/api/v2/oauth/token")!, timeoutInterval: 20)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONEncoder().encode([
            "grant_type": "authorization_code", "client_id": client, "client_secret": secret,
            "redirect_uri": Provider.aniList.callback, "code": code
        ])
        return request
    }

    static func malToken(_ fields: [String: String]) async throws -> AccountToken {
        var request = URLRequest(url: URL(string: "https://myanimelist.net/v1/oauth2/token")!)
        request.httpMethod = "POST"
        let basic = Data("\(Provider.mal.client):".utf8).base64EncodedString()
        request.setValue("Basic \(basic)", forHTTPHeaderField: "Authorization")
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var values = fields
        values["client_id"] = Provider.mal.client
        request.httpBody = form(values)
        return try await token(from: request)
    }

    private static func token(from request: URLRequest) async throws -> AccountToken {
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw URLError((400..<500).contains(status) && status != 429 ? .userAuthenticationRequired : .badServerResponse) }
        var token = try JSONDecoder().decode(AccountToken.self, from: data)
        guard !token.access_token.isEmpty else { throw URLError(.userAuthenticationRequired) }
        token.expiresAt = Date().addingTimeInterval(Double(token.expires_in ?? 3600))
        return token
    }
}

func form(_ fields: [String: String]) -> Data {
    var parts = URLComponents()
    parts.queryItems = fields.map { URLQueryItem(name: $0.key, value: $0.value) }
    return Data((parts.percentEncodedQuery ?? "").replacingOccurrences(of: "+", with: "%2B").utf8)
}

struct AccountSettings: View {
    let library: Library
    @State private var disconnect: Provider?
    private var accounts: Trackers { library.trackers }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            GroupedSection(header: "Lists", footer: library.incognito ? "Turn off Incognito to change accounts." : "Sign in through your browser. Saizen keeps the session in Keychain.") {
                ForEach(Provider.allCases, id: \.self) { provider in
                    GroupedRow(title: provider.rawValue,
                               symbol: provider == .aniList ? "list.star" : "list.bullet.rectangle",
                               detail: accounts.signedIn.contains(provider) ? "Signed in" : provider.client.isEmpty ? "Unavailable in this build" : "Signed out") {
                        if accounts.signedIn.contains(provider) {
                            Button("Sign out") { disconnect = provider }
                        } else {
                            Button("Sign in") { accounts.connect(provider) }.disabled(provider.client.isEmpty)
                                .buttonStyle(.borderedProminent)
                        }
                    }
                }
            }
            if accounts.connected {
                GroupedSection(footer: accounts.message.isEmpty ? nil : accounts.message) {
                    Button { accounts.refresh() } label: {
                        GroupedRow(title: "Refresh list sync", symbol: "arrow.clockwise",
                                   detail: accounts.busy ? nil : "\(accounts.watching.count) titles in your watching lists") {
                            if accounts.busy { ProgressView().controlSize(.small) }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(PressFeedback())
                    .accessibilityLabel("Refresh list sync")
                }
            } else if !accounts.message.isEmpty {
                Text(accounts.message).font(.ui(12)).foregroundStyle(Color.text2).padding(.horizontal, 16)
            }
        }
        .disabled(accounts.busy || library.incognito)
        .alert("Sign out of \(disconnect?.rawValue ?? "")?", isPresented: Binding(
            get: { disconnect != nil }, set: { if !$0 { disconnect = nil } }
        ), presenting: disconnect) { provider in
            Button("Sign out", role: .destructive) { accounts.disconnect(provider) }
            Button("Cancel", role: .cancel) {}
        }
    }
}

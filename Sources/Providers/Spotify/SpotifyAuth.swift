// Music Spotlight: a Spotlight-style music panel for the macOS menu bar.
// Copyright (C) 2026 Joshua Tyree
//
// This program is free software: you can redistribute it and/or modify it under the terms of the GNU General
// Public License as published by the Free Software Foundation, either version 3 of the License, or (at your
// option) any later version.
//
// This program is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY; without even the
// implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the GNU General Public License
// for more details.
//
// You should have received a copy of the GNU General Public License along with this program. If not, see
// <https://www.gnu.org/licenses/>.

import AppKit
import AuthenticationServices
import CryptoKit
import Foundation
import Observation

struct SpotifyTokens: Codable, Sendable {
    var accessToken: String
    var refreshToken: String
    var expiresAt: Date
}

enum SpotifyError: LocalizedError {
    case missingClientID
    case notSignedIn
    case signInFailed(String)
    case http(Int, String)
    case missingPermission

    var errorDescription: String? {
        switch self {
        case .missingClientID: "Add your Spotify Client ID in Settings first."
        case .notSignedIn: "Sign in to Spotify in Settings."
        case .signInFailed(let reason): "Spotify sign-in failed: \(reason)"
        case .http(let status, let message): "Spotify returned an error (\(status)): \(message)"
        case .missingPermission: "Sign out and sign in to Spotify again in Settings to allow this."
        }
    }
}

/// Signs in to Spotify with OAuth and PKCE, so the app never holds a client secret.
/// See https://developer.spotify.com/documentation/web-api/tutorials/code-pkce-flow
@MainActor
@Observable
final class SpotifyAuth {
    static let redirectURI = "musiccontroller://callback"
    private static let callbackScheme = "musiccontroller"
    // Adding a scope here means existing users must sign in again before the new calls work.
    private static let scopes = [
        "playlist-read-private", "playlist-read-collaborative", "user-modify-playback-state",
        "user-read-recently-played", "user-top-read", "user-library-read",
    ].joined(separator: " ")
    private static let clientIDKey = "spotifyClientID"
    private static let keychainAccount = "spotify-tokens"

    var clientID: String {
        didSet {
            UserDefaults.standard.set(
                clientID.trimmingCharacters(in: .whitespacesAndNewlines), forKey: Self.clientIDKey)
        }
    }
    private(set) var tokens: SpotifyTokens?
    var isSignedIn: Bool { tokens != nil }

    @ObservationIgnored private var session: ASWebAuthenticationSession?
    @ObservationIgnored private let presenter = AuthPresenter()
    @ObservationIgnored private var refreshTask: Task<String, Error>?

    init() {
        clientID = UserDefaults.standard.string(forKey: Self.clientIDKey) ?? ""
        if let data = Keychain.load(account: Self.keychainAccount) {
            tokens = try? JSONDecoder().decode(SpotifyTokens.self, from: data)
        }
    }

    func signIn(anchor: NSWindow?) async throws {
        let clientID = clientID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clientID.isEmpty else { throw SpotifyError.missingClientID }

        let verifier = Self.randomString(length: 64)
        let challenge = Data(SHA256.hash(data: Data(verifier.utf8))).base64URLEncoded()
        let state = Self.randomString(length: 16)

        var components = URLComponents(string: "https://accounts.spotify.com/authorize")
        components?.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "redirect_uri", value: Self.redirectURI),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "code_challenge", value: challenge),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "scope", value: Self.scopes),
        ]
        guard let authURL = components?.url else { throw SpotifyError.signInFailed("Bad sign-in URL.") }

        presenter.anchor = anchor
        let callbackURL: URL = try await withCheckedThrowingContinuation { continuation in
            // Must be @Sendable: the session calls this on a background queue, and a closure
            // created here would otherwise be tied to the main actor and trap at runtime.
            let session = ASWebAuthenticationSession(url: authURL, callbackURLScheme: Self.callbackScheme) {
                @Sendable url, error in
                if let url {
                    continuation.resume(returning: url)
                } else {
                    continuation.resume(throwing: error ?? SpotifyError.signInFailed("No response."))
                }
            }
            session.presentationContextProvider = presenter
            self.session = session
            if !session.start() {
                continuation.resume(throwing: SpotifyError.signInFailed("Couldn't open the sign-in window."))
            }
        }
        session = nil

        let items = URLComponents(url: callbackURL, resolvingAgainstBaseURL: false)?.queryItems ?? []
        if let error = items.first(where: { $0.name == "error" })?.value {
            throw SpotifyError.signInFailed(error)
        }
        guard items.first(where: { $0.name == "state" })?.value == state,
            let code = items.first(where: { $0.name == "code" })?.value
        else { throw SpotifyError.signInFailed("Unexpected response from Spotify.") }

        let tokens = try await requestTokens([
            "grant_type": "authorization_code",
            "code": code,
            "redirect_uri": Self.redirectURI,
            "client_id": clientID,
            "code_verifier": verifier,
        ])
        store(tokens)
    }

    func signOut() {
        tokens = nil
        Keychain.delete(account: Self.keychainAccount)
    }

    /// Returns a valid access token, refreshing it first if it is about to expire.
    func accessToken() async throws -> String {
        guard let tokens else { throw SpotifyError.notSignedIn }
        if tokens.expiresAt.timeIntervalSinceNow > 60 { return tokens.accessToken }
        if let refreshTask { return try await refreshTask.value }

        let task = Task { try await self.refresh(using: tokens.refreshToken) }
        refreshTask = task
        defer { refreshTask = nil }
        return try await task.value
    }

    /// Forces a refresh on the next request, for when Spotify rejects a token early.
    func invalidateAccessToken() {
        tokens?.expiresAt = .distantPast
    }

    private func refresh(using refreshToken: String) async throws -> String {
        do {
            let tokens = try await requestTokens([
                "grant_type": "refresh_token",
                "refresh_token": refreshToken,
                "client_id": clientID.trimmingCharacters(in: .whitespacesAndNewlines),
            ])
            store(tokens)
            return tokens.accessToken
        } catch SpotifyError.http(let status, _) where status == 400 {
            // The refresh token was revoked or expired. The user has to sign in again.
            signOut()
            throw SpotifyError.notSignedIn
        }
    }

    private func store(_ tokens: SpotifyTokens) {
        self.tokens = tokens
        if let data = try? JSONEncoder().encode(tokens) {
            Keychain.save(data, account: Self.keychainAccount)
        }
    }

    private func requestTokens(_ form: [String: String]) async throws -> SpotifyTokens {
        guard let url = URL(string: "https://accounts.spotify.com/api/token") else {
            throw SpotifyError.signInFailed("Bad token URL.")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(Self.formEncode(form).utf8)

        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            struct ErrorBody: Decodable {
                let error: String
                let errorDescription: String?
            }
            let decoder = JSONDecoder()
            decoder.keyDecodingStrategy = .convertFromSnakeCase
            let body = try? decoder.decode(ErrorBody.self, from: data)
            throw SpotifyError.http(status, body?.errorDescription ?? body?.error ?? "Unknown error")
        }

        struct TokenResponse: Decodable {
            let accessToken: String
            let refreshToken: String?
            let expiresIn: Double
        }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let body = try decoder.decode(TokenResponse.self, from: data)
        // Spotify doesn't always send a new refresh token. Keep the old one when it doesn't.
        guard let refreshToken = body.refreshToken ?? tokens?.refreshToken else {
            throw SpotifyError.signInFailed("Spotify didn't return a refresh token.")
        }
        return SpotifyTokens(
            accessToken: body.accessToken,
            refreshToken: refreshToken,
            expiresAt: Date().addingTimeInterval(body.expiresIn)
        )
    }

    private static func formEncode(_ form: [String: String]) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return form.map { key, value in
            "\(key)=\(value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value)"
        }
        .joined(separator: "&")
    }

    private static func randomString(length: Int) -> String {
        let characters = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789")
        var generator = SystemRandomNumberGenerator()
        return String((0..<length).map { _ in characters.randomElement(using: &generator) ?? "a" })
    }
}

@MainActor
private final class AuthPresenter: NSObject, ASWebAuthenticationPresentationContextProviding {
    var anchor: NSWindow?

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        anchor ?? ASPresentationAnchor()
    }
}

extension Data {
    fileprivate func base64URLEncoded() -> String {
        base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

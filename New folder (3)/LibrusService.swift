import Foundation

enum LibrusServiceError: LocalizedError {
    case invalidLoginRedirect
    case loginRejected
    case sessionNotCreated
    case invalidResponse
    case httpStatus(Int, String)

    var errorDescription: String? {
        switch self {
        case .invalidLoginRedirect: "Librus returned an unexpected login redirect."
        case .loginRejected: "Librus rejected the sign-in. Check the username and password."
        case .sessionNotCreated: "Librus did not create an authenticated session."
        case .invalidResponse: "Librus returned data in an unexpected format."
        case let .httpStatus(code, message): "Librus request failed (\(code)): \(message)"
        }
    }
}

private final class NoRedirectDelegate: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

/// Direct client for Librus's undocumented private API. The endpoints and login
/// flow can change without notice; keep this isolated from the presentation layer.
actor LibrusService {
    private let session: URLSession
    private let cookies: HTTPCookieStorage
    private let base = URL(string: "https://synergia.librus.pl")!
    private var referenceCache: [String: (fetchedAt: Date, payload: Any)] = [:]

    init() {
        let storage = HTTPCookieStorage.shared
        storage.cookieAcceptPolicy = .always
        cookies = storage
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = storage
        configuration.httpShouldSetCookies = true
        configuration.timeoutIntervalForRequest = 30
        configuration.timeoutIntervalForResource = 60
        session = URLSession(configuration: configuration, delegate: NoRedirectDelegate(), delegateQueue: nil)
    }

    func signIn(username: String, password: String) async throws {
        clearCookies()
        let portal = URL(string: "/loguj/portalRodzina", relativeTo: base)!
        let (_, portalResponse) = try await request(url: portal, method: "GET")
        guard let authorizationLocation = portalResponse.value(forHTTPHeaderField: "Location"),
              let authorizationURL = resolvedURL(authorizationLocation, relativeTo: portal), isLibrusURL(authorizationURL) else {
            throw LibrusServiceError.invalidLoginRedirect
        }

        _ = try await request(url: authorizationURL, method: "GET")

        var loginURL = URLComponents(url: authorizationURL, resolvingAgainstBaseURL: true)!
        loginURL.queryItems = [URLQueryItem(name: "client_id", value: "46")]
        var loginRequest = URLRequest(url: loginURL.url!)
        loginRequest.httpMethod = "POST"
        loginRequest.setValue("application/x-www-form-urlencoded; charset=UTF-8", forHTTPHeaderField: "Content-Type")
        loginRequest.setValue("https://api.librus.pl", forHTTPHeaderField: "Origin")
        loginRequest.setValue("https://api.librus.pl/OAuth/Authorization?client_id=46", forHTTPHeaderField: "Referer")
        loginRequest.setValue("XMLHttpRequest", forHTTPHeaderField: "X-Requested-With")
        loginRequest.setValue("application/json, text/javascript, */*; q=0.01", forHTTPHeaderField: "Accept")
        loginRequest.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1", forHTTPHeaderField: "User-Agent")
        loginRequest.setValue("same-origin", forHTTPHeaderField: "Sec-Fetch-Site")
        loginRequest.setValue("cors", forHTTPHeaderField: "Sec-Fetch-Mode")
        loginRequest.setValue("empty", forHTTPHeaderField: "Sec-Fetch-Dest")
        loginRequest.httpBody = formBody(["action": "login", "login": username, "pass": password])

        let (loginData, loginResponse) = try await session.data(for: loginRequest)
        guard let http = loginResponse as? HTTPURLResponse else { throw LibrusServiceError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else {
            throw LibrusServiceError.httpStatus(http.statusCode, "Authentication failed")
        }
        guard let result = try? JSONSerialization.jsonObject(with: loginData) as? [String: Any],
              let goTo = result["goTo"] as? String,
              var nextURL = resolvedURL(goTo, relativeTo: authorizationURL), isLibrusURL(nextURL) else {
            throw LibrusServiceError.loginRejected
        }

        var completed = false
        for _ in 0..<10 {
            let (_, response) = try await request(url: nextURL, method: "GET")
            guard (300..<400).contains(response.statusCode),
                  let location = response.value(forHTTPHeaderField: "Location") else {
                completed = true
                break
            }
            guard let redirected = resolvedURL(location, relativeTo: nextURL), isLibrusURL(redirected) else {
                throw LibrusServiceError.invalidLoginRedirect
            }
            nextURL = redirected
        }
        guard completed else { throw LibrusServiceError.invalidLoginRedirect }
        guard cookies.cookies?.contains(where: { $0.name == "oauth_token" && $0.domain.hasSuffix("synergia.librus.pl") }) == true else {
            throw LibrusServiceError.sessionNotCreated
        }
    }

    func logout() {
        clearCookies()
    }

    func getJSON(_ path: String) async throws -> Any {
        guard let url = URL(string: path, relativeTo: base)?.absoluteURL else { throw LibrusServiceError.invalidResponse }
        var (data, response) = try await request(url: url, method: "GET")
        if response.statusCode == 401 {
            let refreshURL = URL(string: "/refreshToken", relativeTo: base)!
            let (_, refreshResponse) = try await request(url: refreshURL, method: "GET")
            if (200..<300).contains(refreshResponse.statusCode) {
                (data, response) = try await request(url: url, method: "GET")
            }
        }
        guard (200..<300).contains(response.statusCode) else {
            let body = String(data: data.prefix(500), encoding: .utf8) ?? ""
            throw LibrusServiceError.httpStatus(response.statusCode, body)
        }
        return try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
    }

    func getReferenceJSON(_ path: String) async throws -> Any {
        if let cached = referenceCache[path], Date().timeIntervalSince(cached.fetchedAt) < 24 * 60 * 60 {
            return cached.payload
        }
        let payload = try await getJSON(path)
        referenceCache[path] = (Date(), payload)
        return payload
    }

    func getMessages(path: String) async throws -> Any {
        _ = try await request(url: URL(string: "/wiadomosci3", relativeTo: base)!, method: "GET")
        let messagesBase = URL(string: "https://wiadomosci.librus.pl/api/")!
        let relativePath = path.hasPrefix("/") ? String(path.dropFirst()) : path
        guard let url = URL(string: relativePath, relativeTo: messagesBase) else {
            throw LibrusServiceError.invalidResponse
        }
        let (data, response) = try await request(url: url, method: "GET")
        guard (200..<300).contains(response.statusCode) else {
            throw LibrusServiceError.httpStatus(response.statusCode, "Messages are unavailable")
        }
        return try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
    }

    private func request(url: URL, method: String) async throws -> (Data, HTTPURLResponse) {
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1", forHTTPHeaderField: "User-Agent")
        request.setValue("application/json, text/plain, */*", forHTTPHeaderField: "Accept")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw LibrusServiceError.invalidResponse }
        return (data, http)
    }

    private func formBody(_ values: [String: String]) -> Data {
        var components = URLComponents()
        components.queryItems = values.map { URLQueryItem(name: $0.key, value: $0.value) }
        return Data((components.percentEncodedQuery ?? "").utf8)
    }

    private func clearCookies() {
        for cookie in cookies.cookies ?? [] {
            let domain = cookie.domain.trimmingCharacters(in: CharacterSet(charactersIn: "."))
            let isLibrusDomain = domain == "librus.pl" || domain.hasSuffix(".librus.pl")
            if isLibrusDomain && cookie.name != "DeviceCookie" {
                cookies.deleteCookie(cookie)
            }
        }
    }

    private func resolvedURL(_ value: String, relativeTo baseURL: URL) -> URL? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("api.librus.pl/") || trimmed.hasPrefix("portal.librus.pl/") {
            return URL(string: "https://\(trimmed)")
        }
        return URL(string: trimmed, relativeTo: baseURL)?.absoluteURL
    }

    private func isLibrusURL(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "https", let host = url.host?.lowercased() else { return false }
        return host == "librus.pl" || host.hasSuffix(".librus.pl")
    }
}

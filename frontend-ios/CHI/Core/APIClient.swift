import Foundation
import Observation

enum APIError: LocalizedError {
    case unauthorized
    case server(String)
    case network
    case badResponse

    var errorDescription: String? {
        switch self {
        case .unauthorized: "Your session has expired. Please log in again."
        case .server(let message): message
        case .network: "Could not connect to the server"
        case .badResponse: "Unexpected response from the server"
        }
    }
}

/// Talks to the CHI backend. A 401 on an authenticated request signs the user out,
/// which sends the app back to the login screen.
@MainActor
@Observable
final class APIClient {
    /// Change this to point the app at a different backend.
    static let baseURL = "https://mychi.online"

    private let session: AuthSession

    init(session: AuthSession) {
        self.session = session
    }

    /// Sends a request and decodes the JSON response as `type`.
    func json<T: Decodable>(
        _ type: T.Type,
        _ method: String,
        _ path: String,
        body: (any Encodable)? = nil,
        form: [String: String]? = nil,
        authorized: Bool = true,
        failure: String
    ) async throws -> T {
        let data = try await send(method, path, body: body, form: form, authorized: authorized, failure: failure)
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw APIError.badResponse
        }
    }

    /// Sends a request and returns the raw response body.
    /// `failure` is the message shown when the server gives no `detail` of its own.
    @discardableResult
    func send(
        _ method: String,
        _ path: String,
        body: (any Encodable)? = nil,
        form: [String: String]? = nil,
        authorized: Bool = true,
        failure: String
    ) async throws -> Data {
        guard let url = URL(string: Self.baseURL + path) else { throw APIError.badResponse }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if authorized, let token = session.token {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(body)
        } else if let form {
            request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            request.httpBody = Data(Self.formEncode(form).utf8)
        }

        let result: (Data, URLResponse)
        do {
            result = try await URLSession.shared.data(for: request)
        } catch {
            throw APIError.network
        }
        let (data, response) = result
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0

        if status == 401 && authorized {
            session.signOut()
            throw APIError.unauthorized
        }
        guard (200..<300).contains(status) else {
            throw APIError.server(Self.detail(from: data) ?? failure)
        }
        return data
    }

    /// FastAPI errors carry `detail`: a string, or a list of validation errors with `msg`.
    private static func detail(from data: Data) -> String? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        if let message = object["detail"] as? String {
            return message
        }
        if let errors = object["detail"] as? [[String: Any]], let message = errors.first?["msg"] as? String {
            return message
        }
        return nil
    }

    private static func formEncode(_ fields: [String: String]) -> String {
        let allowed = CharacterSet(
            charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~"
        )
        return fields
            .map { key, value in
                let k = key.addingPercentEncoding(withAllowedCharacters: allowed) ?? key
                let v = value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
                return "\(k)=\(v)"
            }
            .joined(separator: "&")
    }
}

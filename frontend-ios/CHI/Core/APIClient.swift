import Foundation
import Observation
import UIKit

enum APIError: LocalizedError {
    case badServerURL
    case unauthorized
    case network
    case server(String)

    var errorDescription: String? {
        switch self {
        case .badServerURL: "The server address isn't a valid http(s) URL"
        case .unauthorized: "Your session has expired. Please log in again."
        case .network: "Could not connect to the server"
        case .server(let detail): detail
        }
    }
}

/// Calls the CHI backend. A 401 on an authenticated request signs the session out, which sends
/// the app back to the login screen.
@MainActor
@Observable
final class APIClient {
    /// Most photos one poop or vomit log can have.
    nonisolated static let maxLogPhotos = 5
    nonisolated static let maxNotesLength = 2000
    nonisolated static let maxPhotoBytes = 15 * 1024 * 1024

    /// Tokens last 7 days; one with less than this left is renewed, so at most about once a day.
    private static let renewWhenRemaining: TimeInterval = 6 * 24 * 60 * 60
    /// Wait between renewal attempts, so a failing one isn't repeated on every request.
    private static let renewRetryInterval: TimeInterval = 5 * 60

    @ObservationIgnored private let session: Session
    @ObservationIgnored private var lastRenewAttempt: Date?

    init(session: Session) {
        self.session = session
    }

    // MARK: Auth

    func login(email: String, password: String) async throws -> AuthResponse {
        var form = URLComponents()
        // The OAuth2 token form calls this field "username"; it holds the email.
        form.queryItems = [
            URLQueryItem(name: "username", value: email),
            URLQueryItem(name: "password", value: password),
        ]
        // URLComponents leaves "+" alone, which a form decoder would read as a space.
        let body = (form.percentEncodedQuery ?? "").replacingOccurrences(of: "+", with: "%2B")
        return try await send(
            "token", method: "POST", body: Data(body.utf8),
            contentType: "application/x-www-form-urlencoded", authenticated: false,
            fallback: "Invalid email or password"
        )
    }

    func register(email: String, password: String) async throws -> AuthResponse {
        let body = try JSONEncoder().encode(["email": email, "password": password])
        return try await send(
            "register", method: "POST", body: body, contentType: "application/json",
            authenticated: false, fallback: "Could not create account"
        )
    }

    /// Swaps the token for a fresh one in the background once it's about a day old. Failures are
    /// ignored: the current token still works, and a later request tries again.
    private func renewTokenIfNeeded() {
        guard let token = session.token, let expiry = session.tokenExpiry,
              expiry.timeIntervalSinceNow < Self.renewWhenRemaining
        else { return }
        if let lastRenewAttempt, abs(lastRenewAttempt.timeIntervalSinceNow) < Self.renewRetryInterval { return }
        lastRenewAttempt = Date()
        Task {
            guard let auth: AuthResponse = try? await send(
                "token/renew", method: "POST", fallback: "Could not renew the session"
            ) else { return }
            // The user may have logged out, or into another account, in the meantime.
            guard session.token == token else { return }
            session.signIn(auth)
        }
    }

    // MARK: Cats

    func cats() async throws -> [Cat] {
        try await send("cats/", fallback: "Could not load cats")
    }

    func createCat(_ input: CatInput) async throws -> Cat {
        try await send("cats/", method: "POST", json: input, fallback: "Failed to add cat")
    }

    func updateCat(id: String, _ input: CatInput) async throws -> Cat {
        try await send("cats/\(id)", method: "PATCH", json: input, fallback: "Failed to save")
    }

    func deleteCat(id: String) async throws {
        try await sendNoContent("cats/\(id)", method: "DELETE", fallback: "Failed to delete cat")
    }

    /// Sets or replaces the profile photo. The whole photo is stored; `crop` is the area shown in
    /// the avatar (nil shows the centre).
    func setCatPhoto(catId: String, image: Data, crop: PhotoCrop?) async throws -> Cat {
        var form = MultipartForm()
        if let crop {
            form.addField(name: "crop_x", value: "\(crop.x)")
            form.addField(name: "crop_y", value: "\(crop.y)")
            form.addField(name: "crop_width", value: "\(crop.width)")
            form.addField(name: "crop_height", value: "\(crop.height)")
        }
        form.addFile(name: "file", data: image)
        return try await send(
            "cats/\(catId)/photo", method: "PUT", body: form.finish(),
            contentType: form.contentType, fallback: "Failed to upload photo"
        )
    }

    /// Changes which area of the stored profile photo the avatar shows. Fails if `photoId` is no
    /// longer the cat's photo (another parent may have replaced it).
    func updateCatPhotoCrop(catId: String, photoId: String, crop: PhotoCrop) async throws -> Cat {
        struct Body: Encodable { let photo_id: String; let crop: PhotoCrop }
        return try await send(
            "cats/\(catId)/photo", method: "PATCH", json: Body(photo_id: photoId, crop: crop),
            fallback: "Failed to adjust photo"
        )
    }

    func deleteCatPhoto(catId: String) async throws {
        try await sendNoContent("cats/\(catId)/photo", method: "DELETE", fallback: "Failed to remove photo")
    }

    // MARK: Sharing (see docs/shared-cats.md)

    func catMembers(catId: String) async throws -> [CatMember] {
        try await send("cats/\(catId)/members", fallback: "Couldn't load who manages this cat")
    }

    /// Removes a parent from the cat, or the signed-in user themselves (leaving it).
    func removeCatMember(catId: String, userId: String) async throws {
        try await sendNoContent("cats/\(catId)/members/\(userId)", method: "DELETE", fallback: "Couldn't remove that parent")
    }

    func sentInvites(catId: String) async throws -> [SentInvite] {
        try await send("cats/\(catId)/invites", fallback: "Couldn't load invites")
    }

    /// Invites a parent by email. The server answers the same whether or not an account exists
    /// for the email, so the app always reports the invite as sent.
    func sendInvite(catId: String, email: String) async throws -> SentInvite {
        try await send("cats/\(catId)/invites", method: "POST", json: ["email": email], fallback: "Couldn't send the invite")
    }

    /// Revokes a pending invite or dismisses a declined one.
    func deleteSentInvite(catId: String, inviteId: String) async throws {
        try await sendNoContent("cats/\(catId)/invites/\(inviteId)", method: "DELETE", fallback: "Couldn't update the invite")
    }

    func receivedInvites() async throws -> [ReceivedInvite] {
        try await send("invites/", fallback: "Couldn't load invites")
    }

    func acceptInvite(id: String) async throws {
        try await sendNoContent("invites/\(id)/accept", method: "POST", fallback: "Couldn't accept the invite")
    }

    func declineInvite(id: String) async throws {
        try await sendNoContent("invites/\(id)/decline", method: "POST", fallback: "Couldn't decline the invite")
    }

    // MARK: Poops

    func poops(catId: String) async throws -> [Poop] {
        try await send("poops/?cat_id=\(catId)", fallback: "Could not load poops")
    }

    func createPoop(catId: String, timestamp: Date, hardness: Int, notes: String) async throws -> Poop {
        struct Body: Encodable { let cat_id: String; let timestamp: String; let hardness: Int; let notes: String }
        return try await send(
            "poops/", method: "POST",
            json: Body(cat_id: catId, timestamp: DateCoding.formatTimestamp(timestamp), hardness: hardness, notes: notes),
            fallback: "Failed to add poop"
        )
    }

    func updatePoop(id: String, timestamp: Date, hardness: Int, notes: String) async throws -> Poop {
        struct Body: Encodable { let timestamp: String; let hardness: Int; let notes: String }
        return try await send(
            "poops/\(id)", method: "PATCH",
            json: Body(timestamp: DateCoding.formatTimestamp(timestamp), hardness: hardness, notes: notes),
            fallback: "Failed to save"
        )
    }

    func deletePoop(id: String) async throws {
        try await sendNoContent("poops/\(id)", method: "DELETE", fallback: "Failed to delete")
    }

    func addPoopPhotos(poopId: String, images: [Data]) async throws -> Poop {
        var form = MultipartForm()
        for image in images { form.addFile(name: "files", data: image) }
        return try await send(
            "poops/\(poopId)/photos", method: "POST", body: form.finish(),
            contentType: form.contentType, fallback: "Failed to upload photos"
        )
    }

    func deletePoopPhoto(poopId: String, photoId: String) async throws {
        try await sendNoContent("poops/\(poopId)/photos/\(photoId)", method: "DELETE", fallback: "Failed to remove photo")
    }

    // MARK: Vomits

    func vomits(catId: String) async throws -> [Vomit] {
        try await send("vomits/?cat_id=\(catId)", fallback: "Could not load vomits")
    }

    func createVomit(catId: String, timestamp: Date, notes: String) async throws -> Vomit {
        struct Body: Encodable { let cat_id: String; let timestamp: String; let notes: String }
        return try await send(
            "vomits/", method: "POST",
            json: Body(cat_id: catId, timestamp: DateCoding.formatTimestamp(timestamp), notes: notes),
            fallback: "Failed to add vomit"
        )
    }

    func updateVomit(id: String, timestamp: Date, notes: String) async throws -> Vomit {
        struct Body: Encodable { let timestamp: String; let notes: String }
        return try await send(
            "vomits/\(id)", method: "PATCH",
            json: Body(timestamp: DateCoding.formatTimestamp(timestamp), notes: notes),
            fallback: "Failed to save"
        )
    }

    func deleteVomit(id: String) async throws {
        try await sendNoContent("vomits/\(id)", method: "DELETE", fallback: "Failed to delete")
    }

    func addVomitPhotos(vomitId: String, images: [Data]) async throws -> Vomit {
        var form = MultipartForm()
        for image in images { form.addFile(name: "files", data: image) }
        return try await send(
            "vomits/\(vomitId)/photos", method: "POST", body: form.finish(),
            contentType: form.contentType, fallback: "Failed to upload photos"
        )
    }

    func deleteVomitPhoto(vomitId: String, photoId: String) async throws {
        try await sendNoContent("vomits/\(vomitId)/photos/\(photoId)", method: "DELETE", fallback: "Failed to remove photo")
    }

    /// Days ("YYYY-MM-DD") confirmed as having no vomit.
    func vomitFreeDays(catId: String) async throws -> [String] {
        try await send("cats/\(catId)/vomit-free-days/", fallback: "Could not load no-vomit days")
    }

    func addVomitFreeDay(catId: String, day: String) async throws {
        try await sendNoContent("cats/\(catId)/vomit-free-days/\(day)", method: "PUT", fallback: "Failed to save")
    }

    func deleteVomitFreeDay(catId: String, day: String) async throws {
        try await sendNoContent("cats/\(catId)/vomit-free-days/\(day)", method: "DELETE", fallback: "Failed to save")
    }

    // MARK: Medications

    /// The cat's medications, including ones it no longer takes.
    func medications(catId: String) async throws -> [Medication] {
        try await send("medications/?cat_id=\(catId)", fallback: "Could not load medications")
    }

    func createMedication(catId: String, name: String, dosage: Double, unit: String, active: Bool) async throws -> Medication {
        struct Body: Encodable {
            let cat_id: String; let name: String; let dosage: Double; let unit: String; let active: Bool
        }
        return try await send(
            "medications/", method: "POST",
            json: Body(cat_id: catId, name: name, dosage: dosage, unit: unit, active: active),
            fallback: "Failed to add medication"
        )
    }

    /// Doses already logged keep the amount they were logged with.
    func updateMedication(id: String, name: String, dosage: Double, unit: String, active: Bool) async throws -> Medication {
        struct Body: Encodable { let name: String; let dosage: Double; let unit: String; let active: Bool }
        return try await send(
            "medications/\(id)", method: "PATCH",
            json: Body(name: name, dosage: dosage, unit: unit, active: active),
            fallback: "Failed to save"
        )
    }

    /// Deletes the medication and every dose logged for it.
    func deleteMedication(id: String) async throws {
        try await sendNoContent("medications/\(id)", method: "DELETE", fallback: "Failed to delete")
    }

    func medicationDoses(catId: String) async throws -> [MedicationDose] {
        try await send("medication-doses/?cat_id=\(catId)", fallback: "Could not load doses")
    }

    func createMedicationDose(
        medicationId: String, timestamp: Date, dosage: Double, unit: String, notes: String
    ) async throws -> MedicationDose {
        struct Body: Encodable {
            let medication_id: String; let timestamp: String; let dosage: Double; let unit: String; let notes: String
        }
        return try await send(
            "medication-doses/", method: "POST",
            json: Body(
                medication_id: medicationId, timestamp: DateCoding.formatTimestamp(timestamp),
                dosage: dosage, unit: unit, notes: notes
            ),
            fallback: "Failed to log the dose"
        )
    }

    func updateMedicationDose(
        id: String, timestamp: Date, dosage: Double, unit: String, notes: String
    ) async throws -> MedicationDose {
        struct Body: Encodable { let timestamp: String; let dosage: Double; let unit: String; let notes: String }
        return try await send(
            "medication-doses/\(id)", method: "PATCH",
            json: Body(timestamp: DateCoding.formatTimestamp(timestamp), dosage: dosage, unit: unit, notes: notes),
            fallback: "Failed to save"
        )
    }

    func deleteMedicationDose(id: String) async throws {
        try await sendNoContent("medication-doses/\(id)", method: "DELETE", fallback: "Failed to delete")
    }

    // MARK: Photos

    func photoData(id: String) async throws -> Data {
        let (data, _) = try await perform(
            request("photos/\(id)/file", method: "GET", body: nil, contentType: nil, authenticated: true),
            fallback: "Could not load photo"
        )
        return data
    }

    /// Makes a picked image fit the backend's 15 MB limit. Images under the limit go up unchanged
    /// (the server re-encodes them and converts HEIC); larger ones are scaled down to JPEG.
    nonisolated static func prepareUpload(_ data: Data) -> Data? {
        if data.count <= maxPhotoBytes { return data }
        guard let image = UIImage(data: data) else { return nil }
        let longest = max(image.size.width, image.size.height)
        let scale = min(1, 4032 / longest)
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        return resized.jpegData(compressionQuality: 0.85)
    }

    // MARK: Plumbing

    private func send<T: Decodable>(
        _ path: String, method: String = "GET", json: some Encodable, fallback: String
    ) async throws -> T {
        try await send(path, method: method, body: JSONEncoder().encode(json), contentType: "application/json", fallback: fallback)
    }

    private func send<T: Decodable>(
        _ path: String, method: String = "GET", body: Data? = nil, contentType: String? = nil,
        authenticated: Bool = true, fallback: String
    ) async throws -> T {
        let (data, _) = try await perform(
            request(path, method: method, body: body, contentType: contentType, authenticated: authenticated),
            fallback: fallback
        )
        do {
            return try Self.decoder.decode(T.self, from: data)
        } catch {
            throw APIError.server("Unexpected response from the server")
        }
    }

    private func sendNoContent(_ path: String, method: String, fallback: String) async throws {
        _ = try await perform(
            request(path, method: method, body: nil, contentType: nil, authenticated: true),
            fallback: fallback
        )
    }

    private func request(
        _ path: String, method: String, body: Data?, contentType: String?, authenticated: Bool
    ) throws -> URLRequest {
        guard let base = session.serverURL, let url = URL(string: base.absoluteString + "/" + path) else {
            throw APIError.badServerURL
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.httpBody = body
        if let contentType { request.setValue(contentType, forHTTPHeaderField: "Content-Type") }
        if authenticated {
            guard let token = session.token else { throw APIError.unauthorized }
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        return request
    }

    private func perform(_ request: URLRequest, fallback: String) async throws -> (Data, HTTPURLResponse) {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw APIError.network
        }
        guard let http = response as? HTTPURLResponse else { throw APIError.network }
        let isAuthenticated = request.value(forHTTPHeaderField: "Authorization") != nil
        if http.statusCode == 401, isAuthenticated {
            session.signOut()
            throw APIError.unauthorized
        }
        guard (200..<300).contains(http.statusCode) else {
            throw APIError.server(Self.detail(from: data) ?? fallback)
        }
        if isAuthenticated { renewTokenIfNeeded() }
        return (data, http)
    }

    /// FastAPI errors are `{"detail": "..."}`, or for validation errors `{"detail": [{"msg": ...}]}`.
    private static func detail(from data: Data) -> String? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        if let detail = object["detail"] as? String { return detail }
        if let list = object["detail"] as? [[String: Any]], let msg = list.first?["msg"] as? String { return msg }
        return nil
    }

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let string = try container.decode(String.self)
            guard let date = DateCoding.parseTimestamp(string) else {
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "Bad date: \(string)")
            }
            return date
        }
        return decoder
    }()
}

/// multipart/form-data body. The backend detects image types from their bytes, so files are
/// sent with a generic name and type.
struct MultipartForm {
    private let boundary = "CHI-\(UUID().uuidString)"
    private var body = Data()

    var contentType: String { "multipart/form-data; boundary=\(boundary)" }

    mutating func addFile(name: String, data: Data) {
        body.append(Data("--\(boundary)\r\n".utf8))
        body.append(Data("Content-Disposition: form-data; name=\"\(name)\"; filename=\"photo\"\r\n".utf8))
        body.append(Data("Content-Type: application/octet-stream\r\n\r\n".utf8))
        body.append(data)
        body.append(Data("\r\n".utf8))
    }

    mutating func addField(name: String, value: String) {
        body.append(Data("--\(boundary)\r\n".utf8))
        body.append(Data("Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n".utf8))
        body.append(Data("\(value)\r\n".utf8))
    }

    func finish() -> Data {
        body + Data("--\(boundary)--\r\n".utf8)
    }
}

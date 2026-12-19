import Foundation
import Observation

/// The user's cats, which one is selected (persisted across launches), and the invites other
/// parents have sent the user to help manage theirs.
@MainActor
@Observable
final class CatStore {
    static let selectedCatKey = "selected_cat_id"

    private(set) var cats: [Cat] = []
    private(set) var loading = false
    private(set) var loaded = false
    var error: String?
    /// Pending invites addressed to the user; their count is the badge on the Settings tab.
    private(set) var receivedInvites: [ReceivedInvite] = []

    var selectedCatId: String? {
        didSet { UserDefaults.standard.set(selectedCatId, forKey: Self.selectedCatKey) }
    }

    var selectedCat: Cat? { cats.first { $0.id == selectedCatId } }

    private let api: APIClient

    init(api: APIClient) {
        self.api = api
        selectedCatId = UserDefaults.standard.string(forKey: Self.selectedCatKey)
    }

    func refresh() async {
        loading = true
        defer { loading = false }
        do {
            cats = try await api.cats().sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            error = nil
            loaded = true
            if !cats.contains(where: { $0.id == selectedCatId }) {
                selectedCatId = cats.first?.id
            }
        } catch APIError.unauthorized {
            // Session signed out; the root view switches to login.
        } catch {
            self.error = error.localizedDescription
        }
    }

    func refreshInvites() async {
        do {
            receivedInvites = try await api.receivedInvites()
        } catch {
            // Leave the last list; the badge is only a hint, and cat errors are shown already.
        }
    }

    /// Replaces a cat in the list after an update (e.g. a new photo).
    func replace(_ cat: Cat) {
        if let index = cats.firstIndex(where: { $0.id == cat.id }) {
            cats[index] = cat
        }
    }

    func reset() {
        cats = []
        receivedInvites = []
        loaded = false
        error = nil
        selectedCatId = nil
    }
}

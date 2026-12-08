import Foundation
import Observation

/// The user's cats and which one is selected (persisted across launches).
@MainActor
@Observable
final class CatStore {
    static let selectedCatKey = "selected_cat_id"

    private(set) var cats: [Cat] = []
    private(set) var loading = false
    private(set) var loaded = false
    var error: String?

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

    /// Replaces a cat in the list after an update (e.g. a new photo).
    func replace(_ cat: Cat) {
        if let index = cats.firstIndex(where: { $0.id == cat.id }) {
            cats[index] = cat
        }
    }

    func reset() {
        cats = []
        loaded = false
        error = nil
        selectedCatId = nil
    }
}

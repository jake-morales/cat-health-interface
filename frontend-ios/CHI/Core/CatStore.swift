import Foundation
import Observation

/// The user's cats and which one is selected (persisted across launches).
@MainActor
@Observable
final class CatStore {
    private static let selectedCatKey = "selected_cat_id"

    private(set) var cats: [Cat] = []
    private(set) var isLoading = true
    private(set) var selectedCatId: String?

    var selectedCat: Cat? {
        cats.first { $0.id == selectedCatId }
    }

    init() {
        selectedCatId = UserDefaults.standard.string(forKey: Self.selectedCatKey)
    }

    func refresh(using api: APIClient) async {
        isLoading = true
        defer { isLoading = false }
        guard let fetched = try? await api.json([Cat].self, "GET", "/cats/", failure: "Could not load cats") else {
            return
        }
        cats = fetched
        if let id = selectedCatId, fetched.contains(where: { $0.id == id }) {
            return
        }
        select(fetched.first?.id)
    }

    func select(_ catId: String?) {
        selectedCatId = catId
        if let catId {
            UserDefaults.standard.set(catId, forKey: Self.selectedCatKey)
        } else {
            UserDefaults.standard.removeObject(forKey: Self.selectedCatKey)
        }
    }

    static func clearPersistedSelection() {
        UserDefaults.standard.removeObject(forKey: selectedCatKey)
    }
}

enum AppScreen: Hashable {
    case home, poops, settings
}

/// Which screen is showing and whether the sidebar is open.
@MainActor
@Observable
final class AppNavigation {
    var screen: AppScreen = .home
    var sidebarOpen = false

    func go(to screen: AppScreen) {
        self.screen = screen
        sidebarOpen = false
    }
}

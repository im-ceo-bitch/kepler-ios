import Foundation
import Observation

/// Catalog, saved hotels and the package editor use one device-local list.
/// Keep the existing storage key and payload so earlier saves remain visible.
@MainActor
@Observable
final class IumrahHotelFavorites {
    static let shared = IumrahHotelFavorites()
    private static let key = "iumrah.nuitee.favorites.v1"
    private let defaults: UserDefaults
    private(set) var ids: Set<String>

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        ids = Set(defaults.stringArray(forKey: Self.key) ?? [])
    }

    func toggle(_ id: String) {
        guard !id.isEmpty else { return }
        if ids.contains(id) { ids.remove(id) } else { ids.insert(id) }
        defaults.set(ids.sorted(), forKey: Self.key)
    }
}

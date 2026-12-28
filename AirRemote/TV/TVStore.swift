import Foundation

/// Keeps the user's TVs between launches.
struct TVStore {
    var defaults = UserDefaults.standard

    var tvs: [SavedTV] {
        get {
            let data = defaults.data(forKey: "savedTVs") ?? Data()
            return (try? JSONDecoder().decode([SavedTV].self, from: data)) ?? []
        }
        nonmutating set { defaults.set(try? JSONEncoder().encode(newValue), forKey: "savedTVs") }
    }

    var selectedID: String? {
        get { defaults.string(forKey: "selectedTV") }
        nonmutating set { defaults.set(newValue, forKey: "selectedTV") }
    }
}

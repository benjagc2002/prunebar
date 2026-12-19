import Foundation

/// Everything the user can change, persisted as one JSON blob under `<prefix>config`.
struct EdgeConfiguration: Equatable, Sendable, Codable {
    var placement: EdgePlacement = .notch
    var size: EdgeSize = .medium
    var display: EdgeDisplayChoice = .menuBar
    var hideInFullScreen = true
    var enabled = true

    init(placement: EdgePlacement = .notch, size: EdgeSize = .medium, display: EdgeDisplayChoice = .menuBar,
         hideInFullScreen: Bool = true, enabled: Bool = true) {
        self.placement = placement
        self.size = size
        self.display = display
        self.hideInFullScreen = hideInFullScreen
        self.enabled = enabled
    }

    // Missing or unreadable fields fall back to defaults, so adding a field never loses the rest.
    private enum CodingKeys: String, CodingKey { case placement, size, display, hideInFullScreen, enabled }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        placement = (try? c.decode(EdgePlacement.self, forKey: .placement)) ?? .notch
        size = (try? c.decode(EdgeSize.self, forKey: .size)) ?? .medium
        display = (try? c.decode(EdgeDisplayChoice.self, forKey: .display)) ?? .menuBar
        hideInFullScreen = (try? c.decode(Bool.self, forKey: .hideInFullScreen)) ?? true
        enabled = (try? c.decode(Bool.self, forKey: .enabled)) ?? true
    }

    // MARK: Persistence

    static func storageKey(prefix: String) -> String { prefix + "config" }

    /// Loads the stored configuration. With nothing stored yet, an old on/off bool under `legacyEnabledKey`
    /// (the app's previous setting) becomes `enabled`, and is removed once migrated.
    static func load(from defaults: UserDefaults, prefix: String, legacyEnabledKey: String? = nil) -> EdgeConfiguration {
        if let data = defaults.data(forKey: storageKey(prefix: prefix)),
           let stored = try? JSONDecoder().decode(EdgeConfiguration.self, from: data) {
            return stored
        }
        var config = EdgeConfiguration()
        if let legacyEnabledKey, defaults.object(forKey: legacyEnabledKey) != nil {
            config.enabled = defaults.bool(forKey: legacyEnabledKey)
            config.save(to: defaults, prefix: prefix)
            defaults.removeObject(forKey: legacyEnabledKey)
        }
        return config
    }

    func save(to defaults: UserDefaults, prefix: String) {
        guard let data = try? JSONEncoder().encode(self) else { return }
        defaults.set(data, forKey: Self.storageKey(prefix: prefix))
    }
}

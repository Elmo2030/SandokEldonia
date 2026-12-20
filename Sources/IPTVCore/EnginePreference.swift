import Foundation

public enum VideoEngine: String, Sendable { case mpv, vlc }

/// Source and media type only, no URLs, usernames, or password material.
public struct EnginePreference {
    public static func key(accountID: Int64, kind: ItemType) -> String? {
        guard kind != .live else { return nil }
        return "sandok.engine.v1.\(accountID).\(kind.rawValue)"
    }
    public static func get(accountID: Int64, kind: ItemType, defaults: UserDefaults = .standard) -> VideoEngine? {
        key(accountID: accountID, kind: kind).flatMap { defaults.string(forKey: $0) }.flatMap(VideoEngine.init(rawValue:))
    }
    public static func remember(_ engine: VideoEngine, accountID: Int64, kind: ItemType, defaults: UserDefaults = .standard) {
        if let key = key(accountID: accountID, kind: kind) { defaults.set(engine.rawValue, forKey: key) }
    }
    /// A resume seek is not evidence of playback. Require observed forward progress over multiple samples.
    public struct Confirmation {
        private var previous: Double?
        private var consecutive = 0
        public init() {}
        public mutating func sample(position: Double, playing: Bool) -> Bool {
            defer { previous = position }
            guard playing, position.isFinite, let previous, previous.isFinite,
                  position - previous > 0.05, position - previous < 3 else { consecutive = 0; return false }
            consecutive += 1
            return consecutive >= 3
        }
    }
}

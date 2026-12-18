import Foundation
import IPTVCore
import IPTVAppKit

/// Profile/account/series scoping keeps household preferences isolated.
@MainActor enum SeriesLocalSettings {
    private static func key(_ r: PlayRequest, profile: Int64, kind: String) -> String? {
        guard r.episodeKey != nil, let item = r.item, item.type == .series else { return nil }
        let id = Data(item.streamId.utf8).base64EncodedString()
        return "series.\(kind).\(profile).\(item.accountId).\(id)"
    }
    private static func load<T: Decodable>(_ type: T.Type, key: String, fallback: T) -> T {
        guard let data = UserDefaults.standard.data(forKey: key), let value = try? JSONDecoder().decode(T.self, from: data) else { return fallback }
        return value
    }
    private static func save<T: Encodable>(_ value: T, key: String) {
        if let data = try? JSONEncoder().encode(value) { UserDefaults.standard.set(data, forKey: key) }
    }
    static func keeper(for r: PlayRequest, profile: Int64) -> SeriesPrefsKeeper? {
        guard let key = key(r, profile: profile, kind: "prefs") else { return nil }
        return SeriesPrefsKeeper(prefs: load(SeriesPrefs.self, key: key, fallback: SeriesPrefs())) { save($0, key: key) }
    }
    static func skip(for r: PlayRequest, profile: Int64) -> SkipControls? {
        guard let key = key(r, profile: profile, kind: "marks") else { return nil }
        return SkipControls(marks: load(SkipMarks.self, key: key, fallback: SkipMarks())) { save($0, key: key) }
    }
}

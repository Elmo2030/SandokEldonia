import Foundation

public struct QuranResume: Codable, Hashable {
    public let track: QuranTrack
    public let position: Double
    public init(track: QuranTrack, position: Double) { self.track = track; self.position = position }
}

public struct QuranLibraryState: Codable {
    public var favorites: [QuranTrack] = []
    public var downloads: [QuranTrack] = []
    public var resume: QuranResume?
    public init() {}
}

/// A separate, profile-scoped directory: never modifies the existing IPTV database.
public struct QuranStorage {
    public let directory: URL
    public init(root: URL, profileID: Int64) {
        directory = root.appendingPathComponent("profile-\(profileID)", isDirectory: true)
    }
    private var stateFile: URL { directory.appendingPathComponent("library.json") }
    private var catalogFile: URL { directory.appendingPathComponent("catalog.json") }

    private func write<T: Encodable>(_ value: T, to url: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try JSONEncoder().encode(value).write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
    public func readState() throws -> QuranLibraryState {
        guard FileManager.default.fileExists(atPath: stateFile.path) else { return QuranLibraryState() }
        var s = try JSONDecoder().decode(QuranLibraryState.self, from: Data(contentsOf: stateFile))
        var f = Set<String>(), d = Set<String>()
        s.favorites = s.favorites.filter { $0.isValid && f.insert($0.id).inserted }
        s.downloads = s.downloads.filter { $0.isValid && d.insert($0.id).inserted && localURL($0) != nil }
        if let r = s.resume, !r.track.isValid || !r.position.isFinite || r.position < 0 { s.resume = nil }
        return s
    }
    public func saveState(_ state: QuranLibraryState) throws { try write(state, to: stateFile) }
    public func readCatalog(arabic: Bool) -> QuranCatalog? {
        guard let bytes = try? Data(contentsOf: catalogFile), bytes.count <= 4 * 1024 * 1024,
              let result = try? JSONDecoder().decode(QuranCatalog.self, from: bytes), result.arabic == arabic else { return nil }
        return result
    }
    public func saveCatalog(_ catalog: QuranCatalog) throws { try write(catalog, to: catalogFile) }
    public func destination(_ track: QuranTrack) -> URL? {
        guard track.isValid else { return nil }
        return directory.appendingPathComponent("audio", isDirectory: true).appendingPathComponent(track.id + ".mp3")
    }
    public func localURL(_ track: QuranTrack) -> URL? {
        guard let url = destination(track), let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]),
              values.isRegularFile == true, values.isSymbolicLink != true, (values.fileSize ?? 0) > 128 else { return nil }
        return url
    }
}

import Foundation
import Testing
import GRDB
@testable import IPTVCore

@Test func discoveryRestrictsSubtitleDownloadDestinationsAndFormats() {
    #expect(DiscoveryClient.trustedSubtitleURL(URL(string: "https://dl.opensubtitles.com/file")!))
    for raw in ["https://opensubtitles.com.attacker.example/file", "http://dl.opensubtitles.com/file",
                "https://user:p@dl.opensubtitles.com/file", "https://dl.opensubtitles.com:8443/file", "file:///etc/passwd"] {
        #expect(!DiscoveryClient.trustedSubtitleURL(URL(string: raw)!))
    }
    #expect(DiscoveryClient.validSRT(Data("1\n00:00:01,000 --> 00:00:02,000\nHello".utf8)))
    #expect(!DiscoveryClient.validSRT(Data("<html>not a subtitle</html>".utf8)))
    #expect(!DiscoveryClient.validSRT(Data([0, 1, 2, 255])))
}

@Test func discoveryEnginePreferenceIsIsolatedAndRequiresPlayback() throws {
    let suite = "sandok.test." + UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    #expect(EnginePreference.get(accountID: 1, kind: .movie, defaults: defaults) == nil)
    EnginePreference.remember(.vlc, accountID: 1, kind: .movie, defaults: defaults)
    #expect(EnginePreference.get(accountID: 1, kind: .movie, defaults: defaults) == .vlc)
    #expect(EnginePreference.get(accountID: 2, kind: .movie, defaults: defaults) == nil)
    #expect(EnginePreference.get(accountID: 1, kind: .series, defaults: defaults) == nil)
    EnginePreference.remember(.vlc, accountID: 1, kind: .live, defaults: defaults)
    #expect(EnginePreference.get(accountID: 1, kind: .live, defaults: defaults) == nil)
    var c = EnginePreference.Confirmation()
    // Evaluate mutating calls before #expect; its macro captures the receiver immutably.
    let initial = c.sample(position: 0, playing: true)
    #expect(!initial)
    let resumeJump = c.sample(position: 80, playing: true)
    #expect(!resumeJump)
    let paused = c.sample(position: 80.25, playing: false)
    #expect(!paused)
    let firstAdvance = c.sample(position: 80.5, playing: true)
    #expect(!firstAdvance)
    let secondAdvance = c.sample(position: 80.75, playing: true)
    #expect(!secondAdvance)
    let thirdAdvance = c.sample(position: 81, playing: true)
    #expect(thirdAdvance)
}

@Test func discoveryUpgradeSnapshotPreservesAccountAndOriginalDatabase() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("sandok-upgrade-test-" + UUID().uuidString)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }
    let database = try AppDatabase(path: dir.appendingPathComponent("iptv.sqlite").path)
    try database.dbQueue.write { db in
        try db.execute(sql: "INSERT INTO account (name, kind, server, username) VALUES (?, ?, ?, ?)", arguments: ["Test subscription", "xtream", "https://example.test", "sample"])
    }
    let snapshot = try database.createUpgradeBackup(directory: dir.appendingPathComponent("backups"))
    let restored = try AppDatabase(path: snapshot.path)
    let original = try database.dbQueue.read { try String.fetchOne($0, sql: "SELECT name FROM account") }
    let copied = try restored.dbQueue.read { try String.fetchOne($0, sql: "SELECT name FROM account") }
    #expect(original == "Test subscription")
    #expect(copied == original)
    let mode = try FileManager.default.attributesOfItem(atPath: snapshot.path)[.posixPermissions] as? NSNumber
    #expect(mode?.intValue == 0o600)
}

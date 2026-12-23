import Foundation
import Testing
@testable import IPTVCore

private func quranCornerFixture() throws -> QuranCatalog {
    let readers = Data("""
    {"reciters":[
      {"id":7,"name":"الحصري","moshaf":[
        {"id":11,"name":"حفص","server":"https://server13.mp3quran.net/husr/","surah_list":"3,1,3,114,0,115,abc"},
        {"id":12,"name":"ورش","server":"https://server13.mp3quran.net/other/","surah_list":"1,2"}
      ]},
      {"id":8,"name":"Invalid","moshaf":[{"id":1,"name":"Wrong","server":"https://mp3quran.net.attacker.example/files/","surah_list":"1"}]}
    ]}
    """.utf8)
    let surahs = try JSONSerialization.data(withJSONObject: ["suwar": (1...114).map { ["id": $0, "name": "Surah \($0)"] as [String: Any] }])
    return try QuranCatalog.decode(reciters: readers, surahs: surahs, arabic: true)
}

@Test func quranCornerUsesOnlyDocumentedProvidersAndValidSurahNumbers() throws {
    let r = try #require(QuranEndpoint.recording(server: "https://server13.mp3quran.net/husr/", surah: 1))
    #expect(r.absoluteString == "https://server13.mp3quran.net/husr/001.mp3")
    for raw in ["http://server13.mp3quran.net/husr/", "https://mp3quran.net.attacker.example/husr/",
                "https://user:p@server13.mp3quran.net/husr/", "https://server13.mp3quran.net:8443/husr/",
                "file:///etc/", "https://server13.mp3quran.net/husr/?secret=1", "https://127.0.0.1/husr/"] {
        #expect(QuranEndpoint.recording(server: raw, surah: 1) == nil)
    }
    #expect(QuranEndpoint.recording(server: "https://server13.mp3quran.net/husr/", surah: 0) == nil)
    #expect(QuranEndpoint.recording(server: "https://server13.mp3quran.net/husr/", surah: 115) == nil)
    #expect(QuranEndpoint.reciters.url(arabic: true).absoluteString.hasSuffix("/reciters?language=ar"))
    #expect(QuranEndpoint.suwar.url(arabic: false).absoluteString.hasSuffix("/suwar?language=eng"))
}

@Test func quranCornerCatalogDecodesEditionsAndSparseSurahsInOrder() throws {
    let catalog = try quranCornerFixture()
    #expect(catalog.reciters.count == 1)
    #expect(catalog.surahs.count == 114)
    let reader = try #require(catalog.reciters.first)
    let edition = try #require(reader.moshaf.first)
    let tracks = catalog.tracks(reciter: reader, moshaf: edition)
    #expect(tracks.map(\.surah) == [1, 3, 114])
    #expect(tracks.first?.id == "7-11-1")
    let other = try #require(reader.moshaf.last)
    #expect(catalog.tracks(reciter: reader, moshaf: other).first?.id == "7-12-1")
    #expect(edition.recording(2) == nil)
}

@Test func quranCornerStationsRejectUntrustedMediaAndPreserveTwoHolyCitySources() throws {
    let data = Data("""
    {"radios":[
      {"id":10,"name":"Reader","url":"https://qurango.net/radio/reader"},
      {"id":10,"name":"Duplicate","url":"https://qurango.net/radio/reader"},
      {"id":20,"name":"Wrong","url":"https://qurango.net.evil.example/radio/reader"}
    ]}
    """.utf8)
    let radios = try QuranCatalog.decodeStations(data, kind: .reciter)
    #expect(radios.map(\.id) == ["reciter-10"])
    let tv = QuranCatalog.holyCities(arabic: true)
    #expect(tv.map(\.sourceID) == [3, 4])
    // Evaluate outside #expect to avoid the Swift Testing rethrows/key-path macro expansion bug.
    let allTrusted = tv.allSatisfy { $0.isValid }
    #expect(allTrusted)
    #expect(tv[1].title.contains("السنة"))
}

@Test func quranCornerProfileStorageDoesNotTouchIPTVAndRestoresOfflineState() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("quran-test-" + UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let existing = root.appendingPathComponent("iptv.sqlite")
    try Data("existing database".utf8).write(to: existing)
    let storage = QuranStorage(root: root.appendingPathComponent("QuranCorner"), profileID: 1)
    let other = QuranStorage(root: root.appendingPathComponent("QuranCorner"), profileID: 2)
    let catalog = try quranCornerFixture()
    let reader = try #require(catalog.reciters.first)
    let edition = try #require(reader.moshaf.first)
    let track = try #require(catalog.tracks(reciter: reader, moshaf: edition).first)
    let file = try #require(storage.destination(track))
    try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data([0x49, 0x44, 0x33] + Array(repeating: UInt8(0), count: 256)).write(to: file)
    var state = QuranLibraryState(); state.favorites = [track, track]; state.downloads = [track]
    state.resume = QuranResume(track: track, position: 42)
    try storage.saveState(state)
    try storage.saveCatalog(catalog)
    let restored = try storage.readState()
    let second = try other.readState()
    #expect(restored.favorites.map(\.id) == [track.id])
    #expect(restored.downloads.map(\.id) == [track.id])
    #expect(restored.resume?.position == 42)
    #expect(second.favorites.isEmpty && second.downloads.isEmpty && second.resume == nil)
    #expect(storage.localURL(track) == file)
    #expect(other.localURL(track) == nil)
    #expect(storage.readCatalog(arabic: true)?.surahs.count == 114)
    #expect(storage.readCatalog(arabic: false) == nil)
    let unchanged = try Data(contentsOf: existing)
    #expect(unchanged == Data("existing database".utf8))
    try FileManager.default.removeItem(at: file)
    let afterDeletion = try storage.readState()
    #expect(afterDeletion.downloads.isEmpty)
    #expect(afterDeletion.favorites.count == 1)
}

@Test func quranCornerRecognizesMP3NotHTMLErrors() {
    #expect(QuranNetwork.looksLikeMP3(Data([0x49, 0x44, 0x33])))
    #expect(QuranNetwork.looksLikeMP3(Data([0xff, 0xfb, 0x90])))
    #expect(!QuranNetwork.looksLikeMP3(Data("<html>error</html>".utf8)))
    #expect(!QuranNetwork.looksLikeMP3(Data([0xff])))
}

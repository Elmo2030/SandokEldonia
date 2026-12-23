import Foundation

/// Public MP3Quran v3 catalogue. Only documented media hosts and HTTPS are accepted.
/// No IPTV credentials, cookies, account or tracking requests are used.
public enum QuranEndpoint: String, CaseIterable {
    case reciters, suwar, radios
    case liveTV = "live-tv"

    public func url(arabic: Bool) -> URL {
        var p = URLComponents()
        p.scheme = "https"; p.host = "www.mp3quran.net"; p.path = "/api/v3/" + rawValue
        p.queryItems = [URLQueryItem(name: "language", value: arabic ? "ar" : "eng")]
        return p.url!
    }

    public static func trusted(_ url: URL, audio: Bool = false) -> Bool {
        guard let p = URLComponents(url: url, resolvingAgainstBaseURL: false),
              p.scheme?.lowercased() == "https", p.user == nil, p.password == nil,
              p.port == nil || p.port == 443, p.fragment == nil,
              let host = p.host?.lowercased(), !host.isEmpty else { return false }
        let quran = host == "mp3quran.net" || host.hasSuffix(".mp3quran.net")
        if audio { return quran }
        return quran || host == "qurango.net" || host.hasSuffix(".qurango.net") || host == "win.holol.com"
    }

    public static func recording(server: String, surah: Int) -> URL? {
        guard (1...114).contains(surah), let base = URL(string: server), trusted(base, audio: true),
              let p = URLComponents(url: base, resolvingAgainstBaseURL: false), p.query == nil,
              !p.path.isEmpty, p.path != "/", !p.path.split(separator: "/").contains("..") else { return nil }
        return base.appendingPathComponent(String(format: "%03d.mp3", surah), isDirectory: false)
    }
}

public struct QuranSurah: Codable, Identifiable, Hashable {
    public let id: Int
    public let name: String
}

public struct QuranMoshaf: Codable, Identifiable, Hashable {
    public let id: Int
    public let name: String
    public let server: String
    public let surah_list: String
    public var numbers: [Int] {
        Array(Set(surah_list.split(separator: ",").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
            .filter { (1...114).contains($0) })).sorted()
    }
    public func recording(_ number: Int) -> URL? {
        guard numbers.contains(number) else { return nil }
        return QuranEndpoint.recording(server: server, surah: number)
    }
}

public struct QuranReciter: Codable, Identifiable, Hashable {
    public let id: Int
    public let name: String
    public let moshaf: [QuranMoshaf]
}

public struct QuranTrack: Codable, Identifiable, Hashable {
    public let reciterID: Int
    public let moshafID: Int
    public let surah: Int
    public let reciter: String
    public let edition: String
    public let title: String
    public let url: URL
    public var id: String { "\(reciterID)-\(moshafID)-\(surah)" }
    public var isValid: Bool {
        reciterID > 0 && moshafID > 0 && (1...114).contains(surah) &&
        QuranEndpoint.trusted(url, audio: true) && url.lastPathComponent == String(format: "%03d.mp3", surah) &&
        URLComponents(url: url, resolvingAgainstBaseURL: false)?.query == nil
    }
    public init(reciterID: Int, moshafID: Int, surah: Int, reciter: String, edition: String, title: String, url: URL) {
        self.reciterID = reciterID; self.moshafID = moshafID; self.surah = surah
        self.reciter = reciter; self.edition = edition; self.title = title; self.url = url
    }
}

public struct QuranStation: Codable, Identifiable, Hashable {
    public enum Kind: String, Codable { case reciter, liveTV }
    public let sourceID: Int
    public let title: String
    public let url: URL
    public let kind: Kind
    public var id: String { "\(kind.rawValue)-\(sourceID)" }
    public var isValid: Bool { sourceID > 0 && !title.isEmpty && QuranEndpoint.trusted(url) }
}

public struct QuranCatalog: Codable {
    public let reciters: [QuranReciter]
    public let surahs: [QuranSurah]
    public let fetchedAt: Date
    public let arabic: Bool

    private struct ReciterResponse: Decodable { let reciters: [QuranReciter] }
    private struct SurahResponse: Decodable { let suwar: [QuranSurah] }
    private struct WireStation: Decodable { let id: Int; let name: String; let url: String }
    private struct RadioResponse: Decodable { let radios: [WireStation] }
    private struct TVResponse: Decodable { let livetv: [WireStation] }

    public static func decode(reciters data: Data, surahs: Data, arabic: Bool, now: Date = Date()) throws -> QuranCatalog {
        let readers = try JSONDecoder().decode(ReciterResponse.self, from: data).reciters
        let names = try JSONDecoder().decode(SurahResponse.self, from: surahs).suwar
        var seen = Set<Int>(), surahIDs = Set<Int>()
        let valid = readers.filter { reader in
            reader.id > 0 && !reader.name.isEmpty &&
            reader.moshaf.contains { m in m.id > 0 && !m.name.isEmpty && m.numbers.contains { m.recording($0) != nil } } &&
            seen.insert(reader.id).inserted
        }
        let validNames = names.filter { (1...114).contains($0.id) && !$0.name.isEmpty && surahIDs.insert($0.id).inserted }
        guard !valid.isEmpty, validNames.count == 114 else { throw URLError(.cannotDecodeContentData) }
        return QuranCatalog(reciters: valid, surahs: validNames.sorted { $0.id < $1.id }, fetchedAt: now, arabic: arabic)
    }

    public func tracks(reciter: QuranReciter, moshaf: QuranMoshaf) -> [QuranTrack] {
        let names = Dictionary(surahs.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        return moshaf.numbers.compactMap { n in
            guard let title = names[n], let url = moshaf.recording(n) else { return nil }
            let track = QuranTrack(reciterID: reciter.id, moshafID: moshaf.id, surah: n, reciter: reciter.name,
                                   edition: moshaf.name, title: title, url: url)
            return track.isValid ? track : nil
        }
    }

    public static func decodeStations(_ data: Data, kind: QuranStation.Kind) throws -> [QuranStation] {
        let raw: [WireStation]
        switch kind {
        case .reciter: raw = try JSONDecoder().decode(RadioResponse.self, from: data).radios
        case .liveTV: raw = try JSONDecoder().decode(TVResponse.self, from: data).livetv
        }
        var seen = Set<Int>()
        return raw.compactMap { s in
            guard let url = URL(string: s.url), kind != .liveTV || [3, 4].contains(s.id) else { return nil }
            let station = QuranStation(sourceID: s.id, title: s.name, url: url, kind: kind)
            return station.isValid && seen.insert(s.id).inserted ? station : nil
        }
    }

    /// Documented TV audio feeds, kept as a fallback when the directory is unavailable.
    public static func holyCities(arabic: Bool) -> [QuranStation] {
        [QuranStation(sourceID: 3, title: arabic ? "مكة المكرمة · قناة القرآن الكريم" : "Makkah · Quran TV audio",
                      url: URL(string: "https://win.holol.com/live/quran/playlist.m3u8")!, kind: .liveTV),
         QuranStation(sourceID: 4, title: arabic ? "المدينة المنورة · قناة السنة النبوية" : "Madinah · Sunnah TV audio",
                      url: URL(string: "https://win.holol.com/live/sunnah/playlist.m3u8")!, kind: .liveTV)]
    }

    public static func load(arabic: Bool) async throws -> QuranCatalog {
        async let reciters = QuranNetwork.data(.reciters, arabic: arabic)
        async let surahs = QuranNetwork.data(.suwar, arabic: arabic)
        return try await decode(reciters: reciters, surahs: surahs, arabic: arabic)
    }
    public static func stations(kind: QuranStation.Kind, arabic: Bool) async throws -> [QuranStation] {
        try await decodeStations(QuranNetwork.data(kind == .reciter ? .radios : .liveTV, arabic: arabic), kind: kind)
    }
}

/// Redirects may only remain on the known upstream service, with no credentials. Responses are bounded before decoding.
private final class QuranRedirect: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    let audio: Bool
    init(audio: Bool) { self.audio = audio }
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(request.url.map { QuranEndpoint.trusted($0, audio: audio) } == true ? request : nil)
    }
}

public enum QuranNetwork {
    public static let maxDownloadBytes = 160 * 1024 * 1024
    private static func session(audio: Bool) -> URLSession {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 25; c.timeoutIntervalForResource = audio ? 600 : 40
        c.httpShouldSetCookies = false; c.urlCredentialStorage = nil; c.urlCache = nil
        return URLSession(configuration: c, delegate: QuranRedirect(audio: audio), delegateQueue: nil)
    }
    private static func request(_ url: URL) -> URLRequest {
        var req = URLRequest(url: url)
        req.setValue("SandokEldonia/1.4 (Quran Corner)", forHTTPHeaderField: "User-Agent")
        return req
    }
    private static func validate(_ response: URLResponse, max: Int, audio: Bool) throws {
        guard let r = response as? HTTPURLResponse, (200..<300).contains(r.statusCode),
              let url = r.url, QuranEndpoint.trusted(url, audio: audio),
              r.expectedContentLength <= Int64(max) else { throw URLError(.badServerResponse) }
    }
    static func data(_ endpoint: QuranEndpoint, arabic: Bool) async throws -> Data {
        let s = session(audio: true); defer { s.invalidateAndCancel() }
        let max = 4 * 1024 * 1024
        let (bytes, response) = try await s.bytes(for: request(endpoint.url(arabic: arabic)))
        try validate(response, max: max, audio: true)
        var data = Data()
        for try await byte in bytes {
            guard data.count < max else { throw URLError(.dataLengthExceedsMaximum) }
            data.append(byte)
        }
        try Task.checkCancellation()
        return data
    }

    public static func looksLikeMP3(_ prefix: Data) -> Bool {
        let b = Array(prefix.prefix(3))
        return b.count >= 3 && (b == [0x49, 0x44, 0x33] || (b[0] == 0xff && b[1] & 0xe0 == 0xe0))
    }

    /// One explicit user-selected recording, written in chunks, never parallel bulk fetches.
    /// Partial files are cleaned up on cancellation/error. A completed file is never overwritten.
    public static func download(_ track: QuranTrack, to destination: URL) async throws {
        guard track.isValid, destination.isFileURL else { throw URLError(.badURL) }
        let s = session(audio: true); defer { s.invalidateAndCancel() }
        let (bytes, response) = try await s.bytes(for: request(track.url))
        try validate(response, max: maxDownloadBytes, audio: true)
        guard let mime = response.mimeType?.lowercased(), mime.hasPrefix("audio/") || mime == "application/octet-stream" else {
            throw URLError(.cannotDecodeContentData)
        }
        let fm = FileManager.default
        let folder = destination.deletingLastPathComponent()
        try fm.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let temp = folder.appendingPathComponent(".partial-" + UUID().uuidString)
        guard fm.createFile(atPath: temp.path, contents: nil, attributes: [.posixPermissions: 0o600]) else { throw CocoaError(.fileWriteUnknown) }
        defer { try? fm.removeItem(at: temp) }
        let handle = try FileHandle(forWritingTo: temp)
        defer { try? handle.close() }
        var buffer = Data(), prefix = Data(), count = 0
        buffer.reserveCapacity(64 * 1024)
        for try await byte in bytes {
            guard count < maxDownloadBytes else { throw URLError(.dataLengthExceedsMaximum) }
            count += 1
            if prefix.count < 3 { prefix.append(byte) }
            buffer.append(byte)
            if buffer.count >= 64 * 1024 { try Task.checkCancellation(); try handle.write(contentsOf: buffer); buffer.removeAll(keepingCapacity: true) }
        }
        try Task.checkCancellation()
        guard looksLikeMP3(prefix), count > 128 else { throw URLError(.cannotDecodeContentData) }
        if response.expectedContentLength >= 0 && Int64(count) != response.expectedContentLength { throw URLError(.networkConnectionLost) }
        try handle.write(contentsOf: buffer)
        try handle.close()
        try Task.checkCancellation()
        try fm.moveItem(at: temp, to: destination)
    }
}

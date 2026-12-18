import Foundation

public struct RadioStation: Codable, Identifiable, Hashable {
    public let stationuuid: String
    public let name: String
    public let url: String
    public let url_resolved: String?
    public let country: String?
    public let codec: String?
    public let bitrate: Int?
    public let lastcheckok: Int?
    public var id: String { stationuuid }

    public var streamURL: URL? {
        [url_resolved, url].compactMap { raw -> URL? in
            guard let raw, let p = URLComponents(string: raw),
                  let scheme = p.scheme?.lowercased(), ["http", "https"].contains(scheme),
                  p.user == nil, p.password == nil,
                  let host = p.host?.lowercased(), host.contains("."),
                  !host.hasSuffix(".local"), !host.hasSuffix(".localhost"),
                  !host.hasSuffix(".internal"), !host.hasSuffix(".home"), !host.contains(":"),
                  !host.split(separator: ".").allSatisfy({ $0.allSatisfy(\.isNumber) }) else { return nil }
            return p.url
        }.first
    }
}

/// Public station search; no IPTV account credentials or click tracking.
public enum RadioDirectory {
    public static let mirrors = ["de1.api.radio-browser.info", "nl1.api.radio-browser.info"]

    public static func searchURL(host: String, name: String, country: String, tag: String, offset: Int = 0) -> URL? {
        guard mirrors.contains(host) else { return nil }
        var p = URLComponents()
        p.scheme = "https"; p.host = host; p.path = "/json/stations/search"
        p.queryItems = [URLQueryItem(name: "hidebroken", value: "true"),
                        URLQueryItem(name: "order", value: "clickcount"), URLQueryItem(name: "reverse", value: "true"),
                        URLQueryItem(name: "limit", value: "80"), URLQueryItem(name: "offset", value: String(max(0, offset)))]
        for (key, value) in [("name", name), ("countrycode", country), ("tag", tag)] {
            let cleaned = value.trimmingCharacters(in: .whitespacesAndNewlines)
            if !cleaned.isEmpty { p.queryItems?.append(URLQueryItem(name: key, value: String(cleaned.prefix(100)))) }
        }
        return p.url
    }

    public static func decode(_ data: Data) throws -> [RadioStation] {
        var ids = Set<String>()
        return try JSONDecoder().decode([RadioStation].self, from: data).filter {
            !$0.id.isEmpty && !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            $0.lastcheckok != 0 && $0.streamURL != nil && ids.insert($0.id).inserted
        }
    }

    public static func search(name: String, country: String, tag: String, offset: Int = 0) async throws -> [RadioStation] {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 12; config.timeoutIntervalForResource = 20
        config.httpShouldSetCookies = false; config.urlCache = nil; config.urlCredentialStorage = nil
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        for host in mirrors {
            try Task.checkCancellation()
            guard let url = searchURL(host: host, name: name, country: country, tag: tag, offset: offset) else { continue }
            var req = URLRequest(url: url)
            req.setValue("SandokEldonia/1.2 (Internet radio directory)", forHTTPHeaderField: "User-Agent")
            do {
                let (data, response) = try await session.data(for: req)
                guard let r = response as? HTTPURLResponse, (200..<300).contains(r.statusCode),
                      r.url?.scheme == "https", data.count <= 2_000_000 else { continue }
                return try decode(data)
            } catch { try Task.checkCancellation() }
        }
        throw URLError(.cannotConnectToHost)
    }
}

/// The Egyptian public broadcaster's Cairo feed, separate from the station directory.
/// Source: https://misrquran.gov.eg/home; HLS URL documented by
/// https://github.com/aabdelghani/quran-radio-cairo-webos (readme, no code copied).
/// A CDN URL can rotate; never substitute an unrelated Quran station silently.
public extension RadioDirectory {
    static let cairoQuran = RadioStation(
        stationuuid: "sandok.cairo-quran", name: "إذاعة القرآن الكريم من القاهرة",
        url: "https://service.webvideocore.net/CL1olYogIrDWvwqiIKK7eCxOS4PStqG9DuEjAr2ZjZQtvS3d4y9r0cvRhvS17SGN/a_7a4vuubc6mo8.m3u8",
        url_resolved: nil, country: "Egypt", codec: "HLS", bitrate: nil, lastcheckok: nil)
}

import Foundation

public enum DiscoveryError: Error, LocalizedError {
    case missingCredentials, invalidResponse, http(Int), tooLarge, unsafeDownload, invalidSubtitle
    public var errorDescription: String? {
        switch self {
        case .missingCredentials: return "Configure the service credentials in Settings."
        case .invalidResponse: return "The service returned an unexpected response."
        case .http(let code): return "Service returned HTTP \(code)."
        case .tooLarge: return "Service response exceeded the size limit."
        case .unsafeDownload: return "Subtitle download was refused: untrusted destination."
        case .invalidSubtitle: return "Only text SRT subtitles are supported in this preview."
        }
    }
}

// No provider cookies or authentication headers are forwarded to other hosts.
private final class DiscoveryNoRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

public struct TMDBMatch: Decodable, Identifiable, Sendable {
    public let id: Int
    public let title: String?
    public let name: String?
    public let overview: String?
    public let release_date: String?
    public let first_air_date: String?
    public let vote_average: Double?
    public let poster_path: String?
    public var displayTitle: String { title ?? name ?? "—" }
    public var year: String { String((release_date ?? first_air_date ?? "").prefix(4)) }
    public var posterURL: URL? {
        guard let path = poster_path, path.hasPrefix("/"), !path.contains(".."), !path.contains("?") else { return nil }
        return URL(string: "https://image.tmdb.org/t/p/w185" + path)
    }
}

public struct SubtitleMatch: Identifiable, Sendable {
    public let id: Int
    public let language: String
    public let release: String
    public let hearingImpaired: Bool
}

public struct DiscoveryClient {
    private let session: URLSession
    public init() {
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false
        config.timeoutIntervalForRequest = 25
        config.timeoutIntervalForResource = 45
        session = URLSession(configuration: config, delegate: DiscoveryNoRedirect(), delegateQueue: nil)
    }
    public init(session: URLSession) { self.session = session }

    private func data(_ request: URLRequest, limit: Int = 2_000_000) async throws -> Data {
        let (bytes, response) = try await session.bytes(for: request)
        guard let status = (response as? HTTPURLResponse)?.statusCode else { throw DiscoveryError.invalidResponse }
        guard (200..<300).contains(status) else { throw DiscoveryError.http(status) }
        guard response.expectedContentLength <= Int64(limit) else { throw DiscoveryError.tooLarge }
        var data = Data()
        for try await byte in bytes {
            guard data.count < limit else { throw DiscoveryError.tooLarge }
            data.append(byte)
        }
        return data
    }
    private func url(_ base: String, _ query: [URLQueryItem] = []) throws -> URL {
        guard var parts = URLComponents(string: base) else { throw DiscoveryError.invalidResponse }
        if !query.isEmpty { parts.queryItems = query }
        guard let url = parts.url else { throw DiscoveryError.invalidResponse }
        return url
    }
    private struct TMDBResults: Decodable { let results: [TMDBMatch] }
    public func tmdbSearch(title: String, series: Bool, token: String, language: String = "ar") async throws -> [TMDBMatch] {
        guard !token.isEmpty else { throw DiscoveryError.missingCredentials }
        let endpoint = "https://api.themoviedb.org/3/search/" + (series ? "tv" : "movie")
        var r = URLRequest(url: try url(endpoint, [.init(name: "query", value: title), .init(name: "language", value: language), .init(name: "include_adult", value: "false")]))
        r.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        return Array(try JSONDecoder().decode(TMDBResults.self, from: await data(r)).results.prefix(20))
    }

    private struct SubResults: Decodable {
        struct Entry: Decodable {
            struct Attributes: Decodable {
                struct File: Decodable { let file_id: Int; let file_name: String? }
                let language: String
                let release: String?
                let hearing_impaired: Bool?
                let files: [File]
            }
            let attributes: Attributes
        }
        let data: [Entry]
    }
    private func subtitleRequest(_ path: String, key: String, query: [URLQueryItem] = [], token: String? = nil,
                                 body: [String: Any]? = nil) throws -> URLRequest {
        guard !key.isEmpty else { throw DiscoveryError.missingCredentials }
        var r = URLRequest(url: try url("https://api.opensubtitles.com/api/v1/" + path, query))
        r.setValue(key, forHTTPHeaderField: "Api-Key")
        r.setValue("SandokEldonia v1.3.0", forHTTPHeaderField: "User-Agent")
        r.setValue("application/json", forHTTPHeaderField: "Accept")
        if let token { r.setValue("Bearer " + token, forHTTPHeaderField: "Authorization") }
        if let body {
            r.httpMethod = "POST"; r.httpBody = try JSONSerialization.data(withJSONObject: body)
            r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        return r
    }
    public func subtitleSearch(title: String, languages: String, season: Int?, episode: Int?, key: String) async throws -> [SubtitleMatch] {
        var query = [URLQueryItem(name: "query", value: title), .init(name: "languages", value: languages)]
        if let season { query.append(.init(name: "season_number", value: String(season))) }
        if let episode { query.append(.init(name: "episode_number", value: String(episode))) }
        let r = try subtitleRequest("subtitles", key: key, query: query)
        let result = try JSONDecoder().decode(SubResults.self, from: await data(r))
        var seen = Set<Int>()
        return Array(result.data.flatMap { entry in
            entry.attributes.files.compactMap { file -> SubtitleMatch? in
                guard seen.insert(file.file_id).inserted else { return nil }
                return SubtitleMatch(id: file.file_id, language: entry.attributes.language,
                    release: file.file_name ?? entry.attributes.release ?? "SRT", hearingImpaired: entry.attributes.hearing_impaired ?? false)
            }
        }.prefix(50))
    }
    private struct Login: Decodable { let token: String }
    private struct Link: Decodable { let link: URL }
    public static func trustedSubtitleURL(_ url: URL) -> Bool {
        guard url.scheme == "https", url.user == nil, url.password == nil, url.port == nil || url.port == 443,
              let host = url.host?.lowercased() else { return false }
        return host == "opensubtitles.com" || host.hasSuffix(".opensubtitles.com")
    }
    public static func validSRT(_ data: Data) -> Bool {
        guard let text = String(data: data, encoding: .utf8), !text.contains("\0") else { return false }
        return text.range(of: #"\d{2}:\d{2}:\d{2},\d{3}\s+-->\s+\d{2}:\d{2}:\d{2},\d{3}"#, options: .regularExpression) != nil
    }
    public func downloadSubtitle(id: Int, key: String, username: String, password: String) async throws -> Data {
        guard !username.isEmpty, !password.isEmpty else { throw DiscoveryError.missingCredentials }
        let login = try subtitleRequest("login", key: key, body: ["username": username, "password": password])
        let auth = try JSONDecoder().decode(Login.self, from: await data(login))
        let download = try subtitleRequest("download", key: key, token: auth.token, body: ["file_id": id])
        let link = try JSONDecoder().decode(Link.self, from: await data(download)).link
        guard Self.trustedSubtitleURL(link) else { throw DiscoveryError.unsafeDownload }
        let bytes = try await data(URLRequest(url: link), limit: 2_000_000)
        guard Self.validSRT(bytes) else { throw DiscoveryError.invalidSubtitle }
        return bytes
    }
}

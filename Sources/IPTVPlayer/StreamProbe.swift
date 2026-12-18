import Foundation

/// A bounded, on-demand probe. Only known response categories and numeric status
/// codes escape this type: never the URL, headers, body or credentials.
public enum StreamProbeResult: Equatable, Sendable {
    case unsupportedURL, redirected(Int), httpError(Int), empty(Int)
    case media(Int, String), nonMedia(Int), unknown(Int), unreachable
    case redirectNeedsConsent(Int), redirectStopped(Int, String)
    indirect case viaRedirects(Int, StreamProbeResult)

    /// Only an origin change that passed the URL safety policy can be followed
    /// with the user's explicit consent. Other blocked redirects stay blocked.
    public var canFollowExternalRedirect: Bool {
        switch self {
        case .redirectNeedsConsent: return true
        case .viaRedirects(_, let result): return result.canFollowExternalRedirect
        default: return false
        }
    }

    public var summary: String {
        switch self {
        case .unsupportedURL: return "HTTP/HTTPS stream required"
        case .redirected(let status): return "HTTP \(status): redirect (no usable Location)"
        case .redirectNeedsConsent(let status): return "HTTP \(status): another origin; explicit consent required"
        case .redirectStopped(let status, let reason): return "HTTP \(status): redirect stopped (\(reason))"
        case .viaRedirects(let hops, let result): return "Redirects: \(hops); \(result.summary)"
        case .httpError(let status): return "HTTP \(status): server rejected request"
        case .empty(let status): return "HTTP \(status): empty response"
        case .media(let status, let format): return "HTTP \(status): \(format) signature detected"
        case .nonMedia(let status): return "HTTP \(status): text/HTML/JSON instead of media"
        case .unknown(let status): return "HTTP \(status): unrecognized sample; not proof of corruption"
        case .unreachable: return "No readable HTTP response (network, TLS or timeout)"
        }
    }
}

public enum StreamProbe {
    public static let sampleLimit = 512

    // The server can claim any Content-Type; known media signatures take
    // precedence. This is a hint, not a full decode or a validity check.
    public static func classify(status: Int, mime: String?, sample: Data) -> StreamProbeResult {
        if (300..<400).contains(status) { return .redirected(status) }
        guard (200..<300).contains(status) else { return .httpError(status) }
        guard !sample.isEmpty else { return .empty(status) }
        let bytes = Array(sample.prefix(sampleLimit))
        if bytes.starts(with: [0x1A, 0x45, 0xDF, 0xA3]) { return .media(status, "EBML (MKV/WebM)") }
        if bytes.count >= 8 && Array(bytes[4..<8]) == Array("ftyp".utf8) { return .media(status, "ISO BMFF (MP4)") }
        if bytes.count > 188 && bytes[0] == 0x47 && bytes[188] == 0x47 { return .media(status, "MPEG-TS") }
        let text = String(decoding: bytes, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if text.hasPrefix("#extm3u") { return .media(status, "M3U/HLS") }
        let type = mime?.lowercased() ?? ""
        if text.hasPrefix("<!doctype html") || text.hasPrefix("<html") ||
            text.hasPrefix("{") || text.hasPrefix("[") ||
            type.hasPrefix("text/") || type.contains("json") || type.contains("html") {
            return .nonMedia(status)
        }
        return .unknown(status)
    }

    public static let redirectLimit = 5

    public static func analyze(_ url: URL, allowExternalRedirects: Bool = false) async -> StreamProbeResult {
        guard let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme) else { return .unsupportedURL }
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 8
        config.timeoutIntervalForResource = 12
        config.urlCache = nil
        config.httpShouldSetCookies = false
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        let redirects = ProbeRedirects(allowExternal: allowExternalRedirects, limit: redirectLimit)
        do {
            let (stream, response) = try await session.bytes(for: probeRequest(url), delegate: redirects)
            guard let http = response as? HTTPURLResponse else { return redirects.wrap(.unreachable) }
            if !(200..<300).contains(http.statusCode) {
                return redirects.wrap(redirects.stoppedResult ?? classify(status: http.statusCode, mime: nil, sample: Data()))
            }
            var sample = Data()
            for try await byte in stream {
                try Task.checkCancellation()
                sample.append(byte)
                if sample.count >= sampleLimit { break }
            }
            return redirects.wrap(classify(status: http.statusCode, mime: http.mimeType, sample: sample))
        } catch {
            // Do not include localizedDescription: it can contain the entire URL.
            return redirects.wrap(redirects.stoppedResult ?? .unreachable)
        }
    }
}

// Never forward the old request's Authorization, Cookie, Referer or other
// headers to the Location. Construct a fresh bounded GET with just Range.
// The provider's Location URL can itself contain a temporary stream token;
// it is used only in the request, not retained in diagnostics.
private func probeRequest(_ url: URL) -> URLRequest {
    var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
    request.httpMethod = "GET"
    request.httpShouldHandleCookies = false
    request.setValue("bytes=0-511", forHTTPHeaderField: "Range")
    return request
}

enum ProbeRedirectPolicy {
    enum Decision: Equatable {
        case follow, consentRequired, blocked(String)
    }

    static func decision(from: URL, to: URL, allowExternal: Bool) -> Decision {
        guard let a = URLComponents(url: from, resolvingAgainstBaseURL: true),
              let b = URLComponents(url: to, resolvingAgainstBaseURL: true),
              let oldScheme = a.scheme?.lowercased(), let newScheme = b.scheme?.lowercased(),
              ["http", "https"].contains(oldScheme), ["http", "https"].contains(newScheme),
              let oldHost = a.host?.lowercased(), let newHost = b.host?.lowercased(), !newHost.isEmpty,
              b.user == nil, b.password == nil else { return .blocked("unsafe URL") }
        if oldScheme == "https" && newScheme != "https" {
            return .blocked("HTTPS downgrade")
        }
        let oldPort = a.port ?? (oldScheme == "https" ? 443 : 80)
        let newPort = b.port ?? (newScheme == "https" ? 443 : 80)
        if oldHost == newHost && oldScheme == newScheme && oldPort == newPort { return .follow }
        // A different host should not point at obvious loopback/LAN destinations.
        // This is a conservative literal/name check, not a DNS security boundary.
        if oldHost != newHost && isClearlyLocal(newHost) { return .blocked("local destination") }
        return allowExternal ? .follow : .consentRequired
    }

    private static func isClearlyLocal(_ host: String) -> Bool {
        let h = host.trimmingCharacters(in: CharacterSet(charactersIn: ".[]"))
        if h.contains(":") || h == "localhost" || h.hasSuffix(".localhost") ||
            h.hasSuffix(".local") || h.hasSuffix(".internal") || !h.contains(".") { return true }
        let octets = h.split(separator: ".").compactMap { Int($0) }
        guard octets.count == 4, octets.allSatisfy({ (0...255).contains($0) }) else { return false }
        let a = octets[0], b = octets[1]
        return a == 0 || a == 10 || a == 127 || a >= 224 ||
            (a == 169 && b == 254) || (a == 172 && (16...31).contains(b)) ||
            (a == 192 && b == 168) || (a == 100 && (64...127).contains(b))
    }
}

private final class ProbeRedirects: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    private let allowExternal: Bool
    private let limit: Int
    private let lock = NSLock()
    private var followed = 0
    private var stopped: StreamProbeResult?

    init(allowExternal: Bool, limit: Int) {
        self.allowExternal = allowExternal
        self.limit = limit
    }

    var stoppedResult: StreamProbeResult? { lock.withLock { stopped } }

    func wrap(_ result: StreamProbeResult) -> StreamProbeResult {
        lock.withLock { followed == 0 ? result : .viaRedirects(followed, result) }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        let next: URLRequest? = lock.withLock {
            guard followed < limit else {
                stopped = .redirectStopped(response.statusCode, "redirect limit")
                return nil
            }
            guard let from = response.url, let to = request.url else {
                stopped = .redirectStopped(response.statusCode, "invalid Location")
                return nil
            }
            switch ProbeRedirectPolicy.decision(from: from, to: to, allowExternal: allowExternal) {
            case .follow:
                followed += 1
                return probeRequest(to)
            case .consentRequired:
                stopped = .redirectNeedsConsent(response.statusCode)
                return nil
            case .blocked(let reason):
                stopped = .redirectStopped(response.statusCode, reason)
                return nil
            }
        }
        completionHandler(next)
    }
}

/// Try different demuxer/decoder settings only for initial format/decoder errors,
/// never for a disconnected live channel or a movie that was already playing.
public enum PlaybackCompatibilityPolicy {
    public static func isFormatError(_ error: String?) -> Bool {
        guard let e = error?.lowercased() else { return false }
        return e.contains("unrecognized file format") || e.contains("unsupported format") ||
            e.contains("decoder") || e.contains("no audio or video data")
    }

    public static func shouldTry(isLive: Bool, position: Double, alreadyTried: Bool, error: String?) -> Bool {
        !isLive && position == 0 && !alreadyTried && isFormatError(error)
    }
}

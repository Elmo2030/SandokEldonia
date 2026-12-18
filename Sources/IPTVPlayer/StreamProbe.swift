import Foundation

/// A bounded, on-demand probe. Only known response categories and numeric status
/// codes escape this type: never the URL, headers, body or credentials.
public enum StreamProbeResult: Equatable, Sendable {
    case unsupportedURL, redirected(Int), httpError(Int), empty(Int)
    case media(Int, String), nonMedia(Int), unknown(Int), unreachable

    public var summary: String {
        switch self {
        case .unsupportedURL: return "HTTP/HTTPS stream required"
        case .redirected(let status): return "HTTP \(status): redirect (not followed)"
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

    public static func analyze(_ url: URL) async -> StreamProbeResult {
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
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        request.setValue("bytes=0-511", forHTTPHeaderField: "Range")
        do {
            let (stream, response) = try await session.bytes(for: request, delegate: NoProbeRedirects())
            guard let http = response as? HTTPURLResponse else { return .unreachable }
            if !(200..<300).contains(http.statusCode) {
                return classify(status: http.statusCode, mime: nil, sample: Data())
            }
            var sample = Data()
            for try await byte in stream {
                try Task.checkCancellation()
                sample.append(byte)
                if sample.count >= sampleLimit { break }
            }
            return classify(status: http.statusCode, mime: http.mimeType, sample: sample)
        } catch {
            // Do not include localizedDescription: it can contain the entire URL.
            return .unreachable
        }
    }
}

private final class NoProbeRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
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

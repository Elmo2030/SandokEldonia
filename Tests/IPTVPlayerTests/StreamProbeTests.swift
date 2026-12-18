import Foundation
import Testing
@testable import IPTVPlayer

@Test func streamProbeRecognizesMediaWithoutTrustingExtensionOrMime() {
    #expect(StreamProbe.classify(status: 206, mime: "application/octet-stream", sample: Data([0x1A, 0x45, 0xDF, 0xA3])) == .media(206, "EBML (MKV/WebM)"))
    #expect(StreamProbe.classify(status: 200, mime: "text/plain", sample: Data([0, 0, 0, 32] + Array("ftyp".utf8))) == .media(200, "ISO BMFF (MP4)"))
    #expect(StreamProbe.classify(status: 200, mime: "application/vnd.apple.mpegurl", sample: Data("#EXTM3U\n#EXT-X-VERSION:3".utf8)) == .media(200, "M3U/HLS"))
}

@Test func streamProbeDistinguishesServerFailuresAndDoesNotRevealResponseContent() {
    let secret = Data("<html>password=private123</html>".utf8)
    let result = StreamProbe.classify(status: 200, mime: "video/x-matroska", sample: secret)
    #expect(result == .nonMedia(200))
    #expect(!result.summary.contains("private123"))
    #expect(StreamProbe.classify(status: 403, mime: "text/html", sample: secret) == .httpError(403))
    #expect(StreamProbe.classify(status: 404, mime: nil, sample: secret) == .httpError(404))
    #expect(StreamProbe.classify(status: 302, mime: nil, sample: Data()) == .redirected(302))
    #expect(StreamProbe.classify(status: 200, mime: nil, sample: Data()) == .empty(200))
    #expect(StreamProbe.classify(status: 200, mime: nil, sample: Data([0, 1, 2, 3])) == .unknown(200))
}

@Test func compatibilityRetryIsBoundedAndDoesNotRetryLiveOrNetworkErrors() {
    #expect(PlaybackCompatibilityPolicy.shouldTry(isLive: false, position: 0, alreadyTried: false, error: "unrecognized file format"))
    #expect(!PlaybackCompatibilityPolicy.shouldTry(isLive: false, position: 0, alreadyTried: true, error: "unrecognized file format"))
    #expect(!PlaybackCompatibilityPolicy.shouldTry(isLive: true, position: 0, alreadyTried: false, error: "unrecognized file format"))
    #expect(!PlaybackCompatibilityPolicy.shouldTry(isLive: false, position: 2, alreadyTried: false, error: "decoder error"))
    #expect(!PlaybackCompatibilityPolicy.shouldTry(isLive: false, position: 0, alreadyTried: false, error: "HTTP 403"))
}

@Test func probeUsesActualBoundedRangeRequestAgainstLoopback() async throws {
    let body = Data([0x1A, 0x45, 0xDF, 0xA3]) + Data(count: 1024)
    let server = try #require(TinyHTTPServer(body: body, ranges: true))
    defer { server.stop() }
    let url = try #require(URL(string: "http://127.0.0.1:\(server.port)/series/private/password/1.mkv"))
    let result = await StreamProbe.analyze(url)
    #expect(result == .media(206, "EBML (MKV/WebM)"))
    #expect(server.connectionCount == 1)
    #expect(!result.summary.contains("password"))
}

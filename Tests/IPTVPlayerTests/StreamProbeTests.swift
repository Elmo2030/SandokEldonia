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


@Test func streamProbeFollowsRelativeRedirectToFinalMedia() async throws {
    let body = Data([0x1A, 0x45, 0xDF, 0xA3]) + Data(count: 1024)
    let server = try #require(TinyHTTPServer(body: body, ranges: true,
                                            redirectFrom: "/episode", redirectTo: "/video.mkv?token=private123"))
    defer { server.stop() }
    let url = try #require(URL(string: "http://127.0.0.1:\(server.port)/episode"))
    let result = await StreamProbe.analyze(url)
    #expect(result == .viaRedirects(1, .media(206, "EBML (MKV/WebM)")))
    #expect(server.connectionCount == 2)
    #expect(!result.summary.contains("private123"))
}

@Test func streamProbeRequiresConsentForAnotherOrigin() async throws {
    let media = try #require(TinyHTTPServer(body: Data([0x1A, 0x45, 0xDF, 0xA3]), ranges: true))
    defer { media.stop() }
    let source = try #require(TinyHTTPServer(body: Data(), ranges: false, redirectFrom: "/episode",
                                             redirectTo: "http://127.0.0.1:\(media.port)/video.mkv"))
    defer { source.stop() }
    let url = try #require(URL(string: "http://127.0.0.1:\(source.port)/episode"))
    let blocked = await StreamProbe.analyze(url)
    #expect(blocked == .redirectNeedsConsent(302))
    #expect(blocked.canFollowExternalRedirect)
    #expect(media.connectionCount == 0)
    let followed = await StreamProbe.analyze(url, allowExternalRedirects: true)
    #expect(followed == .viaRedirects(1, .media(206, "EBML (MKV/WebM)")))
    #expect(media.connectionCount == 1)
}

@Test func streamProbeStopsRedirectLoops() async throws {
    let server = try #require(TinyHTTPServer(body: Data(), ranges: false,
                                            redirectFrom: "/loop", redirectTo: "/loop"))
    defer { server.stop() }
    let url = try #require(URL(string: "http://127.0.0.1:\(server.port)/loop"))
    let result = await StreamProbe.analyze(url)
    #expect(result == .viaRedirects(StreamProbe.redirectLimit, .redirectStopped(302, "redirect limit")))
    #expect(server.connectionCount == StreamProbe.redirectLimit + 1)
    #expect(!result.canFollowExternalRedirect)
}

@Test func streamProbeRejectsUnsafeRedirectTargetsEvenWithConsent() throws {
    let origin = try #require(URL(string: "https://provider.example/episode"))
    for destination in ["http://provider.example/video", "https://127.0.0.1/video",
                        "https://192.168.0.1/video", "file:///private/test",
                        "https://user:password@cdn.example/video"] {
        let url = try #require(URL(string: destination))
        let decision = ProbeRedirectPolicy.decision(from: origin, to: url, allowExternal: true)
        if case .blocked = decision {} else { Issue.record("unsafe redirect permitted") }
    }
    let cdn = try #require(URL(string: "https://cdn.example/video?token=private"))
    #expect(ProbeRedirectPolicy.decision(from: origin, to: cdn, allowExternal: false) == .consentRequired)
    #expect(ProbeRedirectPolicy.decision(from: origin, to: cdn, allowExternal: true) == .follow)
}

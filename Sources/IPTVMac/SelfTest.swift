import Foundation
import AppKit
import IPTVPlayer
#if SANDOK_VLC && canImport(VLCKit)
import VLCKit
#endif

/// `IPTVMac --selftest`: plays a generated 3 s silent WAV with the bundled libmpv and exits 0 on success.
/// Proves the shipped engine loads, opens a file and advances its clock on this Mac, without a stream or a window.
enum SelfTest {
    /// Verify the real image lookup used by WonderImage, in a relocated .app.
    /// No application database, playback credentials or user preferences.
    static func runAssets() -> Never {
        let root = Bundle.main.bundleURL.resolvingSymlinksInPath().standardizedFileURL.path
        let assets = ["hero", "movie", "series", "live", "radio", "kids"]
        guard Bundle.main.bundleURL.pathExtension == "app",
              let bundle = AppResources.resourceBundle,
              bundle.bundleURL.resolvingSymlinksInPath().standardizedFileURL.path.hasPrefix(root + "/") else {
            print("asset-selftest: packaged resource bundle unavailable"); exit(1)
        }
        for asset in assets {
            guard let url = AppResources.wonderImageURL(asset),
                  url.resolvingSymlinksInPath().standardizedFileURL.path.hasPrefix(root + "/"),
                  let image = AppResources.wonderImage(asset),
                  image.size.width > 0, image.size.height > 0 else {
                print("asset-selftest: missing or invalid " + asset); exit(1)
            }
            print("asset-selftest: " + asset + " OK")
        }
        guard AppResources.wonderImage("missing-test-asset") == nil else {
            print("asset-selftest: missing asset lookup should be nil"); exit(1)
        }
        print("asset-selftest: all six images load from the relocated app; missing image is safe")
        exit(0)
    }

    static func run() -> Never {
        let r = playWAV()
        print("selftest: \(r.version) time-pos=\(r.pos)")
        exit(r.pos > 0.5 ? 0 : 1)
    }

    /// Plays the generated WAV with a fresh libmpv instance (`--sandbox-probe` reuses it).
    static func playWAV() -> (version: String, pos: Double) {
        let wav = FileManager.default.temporaryDirectory.appendingPathComponent("iptvmac-selftest-\(UUID().uuidString).wav")
        try? silentWAV(seconds: 3).write(to: wav)
        defer { try? FileManager.default.removeItem(at: wav) }
        let p = MPVPlayer(subLang: nil, audioLang: nil)
        p.setProperty("vo", "null")
        p.load(wav.path, start: 0)
        var pos = 0.0
        for _ in 0..<50 {
            Thread.sleep(forTimeInterval: 0.1)
            pos = p.double("time-pos") ?? 0
            if pos > 0.5 { break }
        }
        let version = p.string("mpv-version") ?? "unknown"
        p.shutdown()
        return (version, pos)
    }

    #if SANDOK_VLC && canImport(VLCKit)
    /// Test the actual shipped VLC library, not merely the MPV executable.
    static func runVLC() -> Never {
        let wav = FileManager.default.temporaryDirectory.appendingPathComponent("sandok-vlc-test-\(UUID().uuidString).wav")
        try? silentWAV(seconds: 4).write(to: wav)
        let player = VLCMediaPlayer()
        player.media = VLCMedia(url: wav)
        player.play()
        var pos = 0
        for _ in 0..<100 {
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
            let time: VLCTime? = player.time
            pos = Int(time?.intValue ?? 0)
            if pos > 500 { break }
        }
        player.stop()
        try? FileManager.default.removeItem(at: wav)
        print("vlc-selftest: time-ms=\(pos)")
        exit(pos > 500 ? 0 : 1)
    }
    #endif

    /// 8 kHz mono 16-bit PCM silence.
    static func silentWAV(seconds: Int) -> Data {
        let rate = 8000, dataBytes = rate * seconds * 2
        func le32(_ v: Int) -> Data { withUnsafeBytes(of: UInt32(v).littleEndian) { Data($0) } }
        func le16(_ v: Int) -> Data { withUnsafeBytes(of: UInt16(v).littleEndian) { Data($0) } }
        var d = Data("RIFF".utf8); d += le32(36 + dataBytes); d += Data("WAVEfmt ".utf8)
        d += le32(16); d += le16(1); d += le16(1); d += le32(rate); d += le32(rate * 2); d += le16(2); d += le16(16)
        d += Data("data".utf8); d += le32(dataBytes); d += Data(count: dataBytes)
        return d
    }
}

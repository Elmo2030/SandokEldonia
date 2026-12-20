import Foundation
import Observation
import IPTVPlayer
import IPTVCore
import IPTVAppKit

@MainActor @Observable
final class PlayerModel {
    let mpv: MPVPlayer
    let videoView: MPVVideoView          // one view for the player's lifetime; reparented between hosts
    var position = 0.0
    var duration = 0.0
    var paused = false
    var speed = 1.0
    var skip: SkipControls?
    private var keeper: SeriesPrefsKeeper?
    var tracks: [Track] = []
    var quality: String?                     // "4K", "FHD", "HD", "SD" of the picture being decoded; nil until known
    var error: String?
    private(set) var request: PlayRequest
    /// The live channel a catch-up program was started from: the player's Live button returns to it.
    var liveRequest: PlayRequest?
    let preview = SeekPreview()             // thumbnails for the seek bar's hover bubble (its own hidden engine, opened on the first hover)
    private var retries = 0
    private var timer: Timer?
    private var ticks = 0
    private var closed = false
    private var retryPending = false
    private(set) var compatibilityMode = false
    private(set) var attemptedCompatibility = false
    private(set) var analysis: StreamProbeResult?
    private(set) var analyzing = false
    private(set) var alternateActive = false
    private(set) var awaitingPreferredVLC = false
    private var mpvConfirmation = EnginePreference.Confirmation()
    private var rememberMPV = false
    private var downloadedSubtitles: [URL] = []
    var preferredEngine: VideoEngine? {
        guard let item = request.item, !request.isLive else { return nil }
        return EnginePreference.get(accountID: item.accountId, kind: item.type)
    }
    private func persistEngine(_ engine: VideoEngine) {
        guard let item = request.item, !request.isLive else { return }
        EnginePreference.remember(engine, accountID: item.accountId, kind: item.type)
    }
    private func startPreferred() {
        #if SANDOK_VLC && canImport(VLCKit)
        if preferredEngine == .vlc {
            mpv.stop()
            awaitingPreferredVLC = true
            error = assistText("VLC is your saved engine. Open VLC or retry with MPV.", "VLC هو المحرك المفضل لهذا المصدر. افتح VLC أو أعد المحاولة بـ MPV.")
            return
        }
        #endif
        awaitingPreferredVLC = false
        rememberMPV = preferredEngine != .vlc; mpvConfirmation = EnginePreference.Confirmation()
        mpv.load(request.url, start: request.start)
    }
    func attachDownloadedSubtitle(_ data: Data) {
        guard !closed, !alternateActive, !awaitingPreferredVLC, DiscoveryClient.validSRT(data) else { return }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("sandok-subtitle-\(UUID().uuidString).srt")
        do {
            try data.write(to: file, options: .atomic)
            downloadedSubtitles.append(file)
            mpv.addSubtitle(file)
        } catch { self.error = assistText("Could not save subtitle.", "تعذر حفظ الترجمة.") }
    }
    private func clearDownloadedSubtitles() {
        for file in downloadedSubtitles { try? FileManager.default.removeItem(at: file) }
        downloadedSubtitles = []
    }
    @ObservationIgnored private var probeTask: Task<Void, Never>?
    private var lastPos = 0.0
    var onSaveProgress: ((Double, Double, _ background: Bool) -> Void)?
    /// Called when a movie/episode reaches its end (true) and when it leaves the end again, e.g. after a seek back (false).
    var onEndChanged: ((Bool) -> Void)?
    /// Called once when the sleep timer runs out.
    var onSleep: (() -> Void)?
    private var sleepTimer = SleepTimer()        // lives and dies with the player, so it carries over channel/episode changes
    private(set) var sleepMinutesLeft: Int?      // for the moon button; nil = off
    private var wasAtEnd = false
    private var loadGen = 0                      // bumped on every explicit load, so a stale retry timer cannot reload an old item
    private var activity: NSObjectProtocol?       // keeps the display awake while a video plays (vo=libmpv has no window of its own)

    init(request: PlayRequest, keeper: SeriesPrefsKeeper? = nil, skip: SkipControls? = nil) {
        let d = UserDefaults.standard
        let mpv = MPVPlayer(subLang: d.string(forKey: "prefSubLang"), audioLang: d.string(forKey: "prefAudioLang"))
        self.mpv = mpv
        self.videoView = MPVVideoView(player: mpv)
        self.request = request
        self.keeper = keeper; self.skip = skip
        applySubtitleStyle()
        applyVideoScale()
        applyBuffer()
        mpv.onEndFile = { [weak self] isError in
            guard isError else { return }
            Task { @MainActor in self?.handleFailure() }
        }
        applySpeed(keeper?.speed ?? 1)
        startPreferred()
        activity = ProcessInfo.processInfo.beginActivity(options: [.idleDisplaySleepDisabled, .idleSystemSleepDisabled], reason: "Playing video")
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    /// Clamped to 0.25...4 and rounded to 0.05. `speed` is set at once (the 0.5 s tick would make a dragged slider jump back).
    func setSpeed(_ s: Double) {
        applySpeed(s); keeper?.speedChanged(speed)
    }
    private func applySpeed(_ s: Double) {
        let v = PlaybackSpeed.normalized(s)
        speed = v
        mpv.setProperty("speed", String(v))
    }
    func stepSpeed(up: Bool) { setSpeed(PlaybackSpeed.step(from: speed, up: up)) }
    func toggleDoubleSpeed() { setSpeed(speed == 2 ? 1 : 2) }

    func applySubtitleStyle() {
        let d = UserDefaults.standard
        mpv.setProperty("sub-scale", String(d.object(forKey: "subScale") as? Double ?? 1.0))
        mpv.setProperty("sub-delay", String(d.object(forKey: "subDelay") as? Double ?? 0))
    }

    func applyVideoScale() { mpv.apply(VideoScale(rawValue: UserDefaults.standard.string(forKey: "videoScale") ?? "") ?? .fit) }
    func applyBuffer() { mpv.apply(BufferSize(rawValue: UserDefaults.standard.string(forKey: "bufferSize") ?? "") ?? .normal) }

    /// 0 turns the timer off.
    func setSleep(minutes: Int, now: Date = Date()) {
        sleepTimer.set(minutes: minutes, now: now)
        sleepMinutesLeft = sleepTimer.remainingMinutes(now: now)
    }

    /// A position of 0 means "nothing played yet" (file still loading or load failed): saving it would erase the resume point.
    private func saveIfLoaded(background: Bool = false) { if !request.isLive, position > 0 { onSaveProgress?(position, duration, background) } }

    func replace(with new: PlayRequest, keeper: SeriesPrefsKeeper? = nil, skip: SkipControls? = nil) {
        guard !alternateActive else { return }
        saveIfLoaded()
        clearDownloadedSubtitles()
        loadGen += 1
        wasAtEnd = true   // the old file may still report its end for a tick; only a real false -> true change counts
        if new.isLive { liveRequest = nil }
        request = new; retries = 0; error = nil; position = 0; duration = 0; lastPos = 0; retryPending = false
        resetAssist()
        preview.reset()
        self.keeper = keeper; self.skip = skip
        tracks = []
        mpv.setProperty("sid", "auto")
        applySpeed(keeper?.speed ?? 1)
        startPreferred()
    }

    /// The pointer is over the seek bar at `time`. Network sources get thumbnails only when the user turned the setting on (a second connection).
    func previewHover(_ time: Double) {
        preview.hover(time, duration: duration) { [request] in
            PreviewSource.path(for: request.url, isLive: request.isLive, networkAllowed: UserDefaults.standard.bool(forKey: "seekPreview"))
        }
    }

    private func handleFailure() {
        guard !closed, !retryPending, !alternateActive, !awaitingPreferredVLC else { return }
        switch PlaybackRetry.decide(isLive: request.isLive, attempt: retries, position: position, requestedStart: request.start) {
        case .retry(let delay, let start):
            retries += 1
            retryPending = true
            let gen = loadGen
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self, !self.closed, self.loadGen == gen else { return }
                self.retryPending = false
                // time-pos restarts after a reload: the retry budget must refresh again. A movie keeps its `position`, so a second
                // drop before the first tick still knows where to resume.
                self.lastPos = start
                if self.request.isLive { self.position = 0 }
                self.mpv.load(self.request.url, start: start)
            }
        case .giveUp:
            if PlaybackCompatibilityPolicy.shouldTry(isLive: request.isLive, position: position,
                                                       alreadyTried: attemptedCompatibility, error: mpv.lastError) {
                tryCompatibility()
                return
            }
            error = [L("player.error"), mpv.lastError].compactMap { $0 }.joined(separator: ": ")
        }
    }

    /// For "Copy diagnostics" on the error screen: no account, password or token in it.
    var diagnostics: String {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        let base = PlaybackDiagnostics.report(
            kind: request.isLive ? "live" : (request.item?.type.rawValue ?? "video"), url: request.url,
            position: position, duration: duration, retries: retries, error: mpv.lastError,
            appVersion: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?",
            system: "macOS \(v.majorVersion).\(v.minorVersion)")
        let engine = mpv.string("mpv-version") ?? "unknown"
        return base + "\nEngine: \(engine)\nCompatibility: \(compatibilityMode ? "yes" : "no")" +
            (analysis.map { "\nProbe: \($0.summary)" } ?? "")
    }

    private func resetAssist() {
        probeTask?.cancel(); probeTask = nil; analyzing = false; analysis = nil
        attemptedCompatibility = false; compatibilityMode = false; alternateActive = false; awaitingPreferredVLC = false
        mpv.setCompatibilityMode(false)
    }

    func tryCompatibility() {
        guard !closed, !alternateActive, !analyzing, !request.isLive, !attemptedCompatibility, !awaitingPreferredVLC else { return }
        probeTask?.cancel(); probeTask = nil; analyzing = false
        attemptedCompatibility = true; compatibilityMode = true
        loadGen += 1; retryPending = false; error = nil
        let start = position > 0 ? position : request.start
        lastPos = start
        preview.release()
        mpv.setCompatibilityMode(true)
        mpv.load(request.url, start: start)
    }

    /// Probe only after playback has failed, on explicit user request. A
    /// provider that permits one connection must not get a parallel stream.
    func analyzeStream(allowExternalRedirects: Bool = false) {
        guard !closed, !alternateActive, !analyzing, !awaitingPreferredVLC, error != nil else { return }
        analyzing = true; analysis = nil
        saveIfLoaded(background: true)
        preview.release()
        mpv.stop()
        let url = request.url
        let gen = loadGen
        probeTask = Task { [weak self] in
            let result = await StreamProbe.analyze(url, allowExternalRedirects: allowExternalRedirects)
            guard let self, !Task.isCancelled, !self.closed, self.loadGen == gen else { return }
            self.analysis = result; self.analyzing = false; self.probeTask = nil
        }
    }

    /// The experimental secondary engine owns playback exclusively until
    /// its view closes. Never save MPV's stopped position over its progress.
    func beginAlternate() -> Double? {
        guard !closed, !alternateActive, !analyzing, !request.isLive else { return nil }
        probeTask?.cancel(); probeTask = nil; analyzing = false
        loadGen += 1; retryPending = false
        let start = position > 0 ? position : request.start
        saveIfLoaded(background: true)
        alternateActive = true; awaitingPreferredVLC = false
        rememberMPV = false
        preview.release()
        mpv.stop()
        return start
    }

    func alternateProgress(_ time: Double, _ length: Double) {
        guard !closed, alternateActive, time.isFinite, time > 0 else { return }
        position = time; duration = max(0, length.isFinite ? length : 0)
        saveIfLoaded(background: true)
    }

    func confirmAlternate() {
        guard !closed, alternateActive else { return }
        persistEngine(.vlc)
    }
    func endAlternate() {
        alternateActive = false
        awaitingPreferredVLC = true
        error = assistText("VLC closed. Open VLC again or retry with MPV.", "تم إغلاق VLC. افتحه مجددًا أو أعد المحاولة بـ MPV.")
    }


    func selectSubtitle(_ track: Track?) {
        keeper?.subtitleChosen(lang: track?.lang, title: track?.title, off: track == nil)
        mpv.setProperty("sid", track.map { String($0.id) } ?? "no")
    }

    func toggleMute() { mpv.setProperty("mute", mpv.flag("mute") ? "no" : "yes") }
    func changeVolume(up: Bool) {
        mpv.setProperty("mute", "no")
        mpv.setProperty("volume", String(PlayerVolume.stepped(from: mpv.double("volume") ?? 100, up: up)))
    }

    func retry() {
        guard !closed, !alternateActive, !analyzing else { return }
        resetAssist()
        rememberMPV = true; mpvConfirmation = EnginePreference.Confirmation()
        loadGen += 1; retries = 0; retryPending = false; error = nil
        let start = request.isLive ? 0 : (position > 0 ? position : request.start)
        position = 0; lastPos = 0
        mpv.load(request.url, start: start)
    }

    func tick(now: Date = Date()) {
        guard !closed else { return }
        if sleepTimer.expired(now: now) {
            sleepTimer.cancel(); sleepMinutesLeft = nil
            onSleep?()
            return
        }
        let left = sleepTimer.remainingMinutes(now: now)
        if left != sleepMinutesLeft { sleepMinutesLeft = left }
        guard !alternateActive, !awaitingPreferredVLC else { return }
        position = mpv.double("time-pos") ?? position
        if request.isLive {
            if position > lastPos + 0.5 { retries = 0; lastPos = position }   // playing again: the next drop gets fresh retries
            // With keep-open a dropped live stream just stops at EOF (no end-file event): treat it as a failure.
            if mpv.isAtEnd && error == nil { handleFailure() }
        }
        duration = mpv.double("duration") ?? 0
        if !request.isLive {
            if position > lastPos + 0.5 { retries = 0; lastPos = position }   // playing again: the next drop gets fresh retries
            // A connection cut early leaves the player at "end of file" well before the real end: that is a drop, not the end.
            if mpv.isAtEnd && error == nil && position > 0 && duration > 0 && position < duration - 15 { handleFailure() }
            // A connection cut early also sets eof-reached: only the real end of the file starts the next episode.
            let atEnd = mpv.isAtEnd && duration > 0 && position >= duration - 15
            if atEnd != wasAtEnd { wasAtEnd = atEnd; onEndChanged?(atEnd) }
        }
        paused = mpv.flag("pause")
        if rememberMPV && !request.isLive && mpvConfirmation.sample(position: position,
            playing: !paused && !mpv.flag("idle-active") && !mpv.isAtEnd && error == nil) {
            persistEngine(.mpv); rememberMPV = false
        }
        speed = mpv.double("speed") ?? 1
        let q = VideoQuality.label(width: mpv.double("video-params/w") ?? 0, height: mpv.double("video-params/h") ?? 0)
        if q != quality { quality = q }
        ticks += 1
        skip?.update(position: position, duration: duration)
        if ticks % 4 == 0 {
            tracks = mpv.tracks()
            if duration > 0, error == nil, let action = keeper?.subtitleToApply(tracks: tracks.filter { $0.type == "sub" }.map { ($0.id, $0.lang, $0.title) }) {
                switch action { case .off: mpv.setProperty("sid", "no"); case .track(let id): mpv.setProperty("sid", String(id)) }
            }
        }
        if ticks % 20 == 0 { saveIfLoaded(background: true) }   // periodic: must not wait behind a running sync write
    }

    func close() {
        guard !closed else { return }
        closed = true
        probeTask?.cancel(); probeTask = nil
        saveIfLoaded()
        if let a = activity { ProcessInfo.processInfo.endActivity(a); activity = nil }
        timer?.invalidate(); timer = nil
        preview.shutdown()
        mpv.shutdown()
        clearDownloadedSubtitles()
    }
}

import Foundation
import Observation
import IPTVCore
import IPTVPlayer

/// App-owned audio controller. Closing the Quran sheet never stops the audio.
/// There is at most one MPV engine here; the AppModel arbitrates other audio/video.
@MainActor @Observable final class QuranPlayback {
    @ObservationIgnored private var engine: MPVPlayer?
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var downloadTask: Task<Void, Never>?
    @ObservationIgnored private var storage: QuranStorage?
    private var profileID: Int64?
    private var generation = 0
    private var libraryGeneration = 0
    private var queue: [QuranTrack] = []
    private var lastSave = Date.distantPast
    private var deadline: Date?
    private var endOfSurah = false

    private(set) var library = QuranLibraryState()
    private(set) var libraryError = ""
    private(set) var catalog: QuranCatalog?
    private(set) var currentTrack: QuranTrack?
    private(set) var station: QuranStation?
    private(set) var position = 0.0
    private(set) var duration = 0.0
    private(set) var paused = false
    private(set) var connected = false
    private(set) var failed = false
    private(set) var status = ""
    private(set) var downloadingID: String?
    private(set) var downloadStatus = ""
    private(set) var sleepChoice = 0
    private(set) var sleepRemaining: Int?
    private(set) var isActive = false

    var volume = 70.0 { didSet { engine?.setProperty("volume", String(volume)) } }
    var speed = 1.0 { didSet { if currentTrack != nil { engine?.setProperty("speed", String(speed)) } } }
    var title: String? { currentTrack?.title ?? station?.title }
    var subtitle: String { currentTrack.map { "\($0.reciter) · \($0.edition)" } ?? status }
    var hasNext: Bool { queue.count > 1 }
    var hasSelection: Bool { currentTrack != nil || station != nil }

    func configure(profile id: Int64) {
        guard profileID != id else { return }
        stop()
        libraryGeneration += 1
        downloadTask?.cancel(); downloadTask = nil; downloadingID = nil; downloadStatus = ""
        profileID = id; storage = nil; library = QuranLibraryState(); catalog = nil; libraryError = ""
        guard let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            libraryError = assistText("Local storage unavailable.", "التخزين المحلي غير متاح."); return
        }
        let newStorage = QuranStorage(root: support.appendingPathComponent("IPTVMac/QuranCorner", isDirectory: true), profileID: id)
        do { library = try newStorage.readState(); storage = newStorage }
        catch { libraryError = assistText("Cannot read Quran library. Existing files were not changed.", "تعذرت قراءة مكتبة القرآن؛ لم تُغيّر ملفاتك.") }
    }

    func readCachedCatalog(arabic: Bool) {
        if catalog?.arabic != arabic { catalog = storage?.readCatalog(arabic: arabic) }
    }
    func setCatalog(_ value: QuranCatalog, profile id: Int64) {
        guard profileID == id else { return }
        catalog = value
        do { try storage?.saveCatalog(value) }
        catch { libraryError = assistText("Could not save the catalogue for offline browsing.", "تعذر حفظ الفهرس للتصفح دون إنترنت.") }
    }

    private func persist(_ state: QuranLibraryState) -> Bool {
        guard let storage else { return false }
        do { try storage.saveState(state); library = state; libraryError = ""; return true }
        catch { libraryError = assistText("Could not save your Quran library.", "تعذر حفظ مكتبة القرآن."); return false }
    }
    func isFavorite(_ t: QuranTrack) -> Bool { library.favorites.contains { $0.id == t.id } }
    func isDownloaded(_ t: QuranTrack) -> Bool { library.downloads.contains { $0.id == t.id } && storage?.localURL(t) != nil }
    func toggleFavorite(_ t: QuranTrack) {
        guard t.isValid else { return }
        var state = library
        if isFavorite(t) { state.favorites.removeAll { $0.id == t.id } } else { state.favorites.append(t) }
        _ = persist(state)
    }

    func download(_ t: QuranTrack) {
        guard downloadingID == nil, t.isValid, let storage, let destination = storage.destination(t), !isDownloaded(t) else { return }
        let gen = libraryGeneration
        downloadingID = t.id; downloadStatus = assistText("Downloading…", "جاري التحميل…")
        downloadTask = Task { [weak self] in
            do {
                if storage.localURL(t) == nil { try await QuranNetwork.download(t, to: destination) }
                try Task.checkCancellation()
                guard let self, self.libraryGeneration == gen else { return }
                var state = self.library
                state.downloads.removeAll { $0.id == t.id }; state.downloads.append(t)
                if self.persist(state) { self.downloadStatus = assistText("Saved for offline listening.", "تم الحفظ للاستماع دون إنترنت.") }
                else { self.downloadStatus = assistText("File saved, but library could not be updated. Try again.", "حُفظ الملف لكن تعذر تحديث المكتبة؛ حاول مرة أخرى.") }
            } catch {
                guard let self, self.libraryGeneration == gen else { return }
                self.downloadStatus = Task.isCancelled ? assistText("Download cancelled.", "تم إلغاء التحميل.") :
                    assistText("Download failed. Check connection or available space.", "فشل التحميل؛ تحقق من الاتصال والمساحة المتاحة.")
            }
            guard let self, self.libraryGeneration == gen else { return }
            self.downloadingID = nil; self.downloadTask = nil
        }
    }
    func cancelDownload() { downloadTask?.cancel() }

    func removeDownload(_ t: QuranTrack) {
        guard let storage, isDownloaded(t), downloadingID != t.id,
              !(currentTrack?.id == t.id && isActive), let file = storage.localURL(t) else { return }
        do {
            try FileManager.default.removeItem(at: file)
            var state = library; state.downloads.removeAll { $0.id == t.id }
            // Reflect an actual deletion in memory even if the metadata write fails.
            if !persist(state) { library = state }
        } catch { downloadStatus = assistText("Could not delete the download.", "تعذر حذف التحميل.") }
    }

    func play(_ t: QuranTrack, start: Double = 0, following: [QuranTrack] = []) {
        guard t.isValid else { return }
        stop()
        queue = [t] + following.filter { $0.isValid && $0.id != t.id }
        startTrack(t, start: start)
    }

    func play(_ s: QuranStation) {
        guard s.isValid else { return }
        stop()
        station = s
        startEngine(url: s.url, start: 0)
    }

    private func startTrack(_ t: QuranTrack, start: Double) {
        currentTrack = t; station = nil
        startEngine(url: storage?.localURL(t) ?? t.url, start: start)
    }

    private func startEngine(url: URL, start: Double) {
        generation += 1
        let gen = generation
        // New engine per file so stale end events cannot advance a new queue.
        releaseEngine()
        let p = MPVPlayer(subLang: nil, audioLang: nil, audioOnly: true)
        engine = p; isActive = true; failed = false; connected = false; paused = false
        position = 0; duration = 0; lastSave = .distantPast
        status = assistText("Connecting…", "جاري الاتصال…")
        p.setProperty("volume", String(volume))
        if currentTrack != nil { p.setProperty("speed", String(speed)) }
        p.onEndFile = { [weak self] error in
            Task { @MainActor in
                guard let self, self.generation == gen else { return }
                self.ended(error: error)
            }
        }
        let offset = start.isFinite ? min(max(0, start), 86400) : 0
        p.load(url, start: offset)
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    private func releaseEngine() {
        timer?.invalidate(); timer = nil
        engine?.onEndFile = nil; engine?.shutdown(); engine = nil
        isActive = false
    }

    private func ended(error: Bool) {
        if error || station != nil {
            savePosition()
            generation += 1; releaseEngine(); connected = false; paused = false; failed = true; setSleep(0)
            status = assistText("Audio unavailable or stream ended. Select it to retry.", "الصوت غير متاح أو انتهى البث؛ اختره لإعادة المحاولة.")
            return
        }
        if let currentTrack, library.resume?.track.id == currentTrack.id {
            var state = library; state.resume = nil; _ = persist(state)
        }
        if endOfSurah || queue.count <= 1 { stop(save: false); return }
        queue.removeFirst()
        startTrack(queue[0], start: 0)
    }

    func next() {
        guard queue.count > 1 else { return }
        savePosition()
        queue.removeFirst(); startTrack(queue[0], start: 0)
    }

    func togglePause() {
        guard isActive, connected, let engine else { return }
        engine.togglePause(); paused.toggle()
    }
    func seek(_ value: Double) {
        guard connected, currentTrack != nil, duration > 0, value.isFinite else { return }
        engine?.seek(to: min(max(0, value), duration))
    }
    func setSleep(_ minutes: Int) {
        // -1 = finish current surah, 0 = disabled. No end-of-surah timing for live radio.
        sleepChoice = minutes == -1 && currentTrack == nil ? 0 : minutes
        endOfSurah = sleepChoice == -1
        deadline = sleepChoice > 0 ? Date().addingTimeInterval(Double(sleepChoice) * 60) : nil
        sleepRemaining = sleepChoice > 0 ? sleepChoice : nil
    }
    private func tick() {
        if let deadline {
            if Date() >= deadline { stop(); return }
            sleepRemaining = Int(ceil(deadline.timeIntervalSinceNow / 60))
        }
        guard let engine, isActive else { return }
        if let pos = engine.double("time-pos"), pos.isFinite, pos >= 0, !engine.flag("idle-active") {
            position = pos; connected = true
            paused = engine.flag("pause")
            status = paused ? assistText("Paused", "متوقف مؤقتاً") :
                (station != nil ? assistText("Live audio", "بث مباشر") : assistText("Playing", "جاري الاستماع"))
            if currentTrack != nil {
                if let d = engine.double("duration"), d.isFinite, d > 0 { duration = d }
                if Date().timeIntervalSince(lastSave) >= 10 { savePosition(); lastSave = Date() }
            }
        }
    }
    private func savePosition() {
        guard connected, let track = currentTrack, position.isFinite, position > 1 else { return }
        // Never erase an existing resume after a failed connection.
        var state = library; state.resume = QuranResume(track: track, position: position)
        _ = persist(state)
    }

    func stop(save: Bool = true) {
        if save { savePosition() }
        generation += 1; releaseEngine()
        currentTrack = nil; station = nil; queue = []; failed = false; connected = false; paused = false
        status = ""; position = 0; duration = 0; setSleep(0)
    }
    func shutdown() { cancelDownload(); stop() }
}

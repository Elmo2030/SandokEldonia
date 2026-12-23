import SwiftUI
import IPTVCore

private enum QuranSection: String, CaseIterable, Identifiable {
    case live, mushafs, favorites, downloads
    var id: String { rawValue }
    var title: String {
        switch self {
        case .live: return assistText("Radio", "الإذاعات")
        case .mushafs: return assistText("Mushafs", "المصاحف")
        case .favorites: return assistText("Favorites", "المفضلة")
        case .downloads: return assistText("Downloads", "التحميلات")
        }
    }
}

struct QuranCornerView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let profileID: Int64
    @State private var section: QuranSection = .live
    @State private var readerSearch = ""
    @State private var surahSearch = ""
    @State private var radioSearch = ""
    @State private var reciterID: Int?
    @State private var moshafID: Int?
    @State private var stations: [QuranStation] = []
    @State private var cities: [QuranStation] = []
    @State private var catalogLoading = false
    @State private var catalogError = false
    @State private var radiosLoading = false
    @State private var radiosError = false
    @State private var deleteTrack: QuranTrack?

    private var playback: QuranPlayback { model.quranCorner }
    private var arabic: Bool { assistText("en", "ar") == "ar" }
    private var catalog: QuranCatalog? { playback.catalog }
    private var reciters: [QuranReciter] {
        (catalog?.reciters ?? []).filter {
            matches($0.name, readerSearch) || $0.moshaf.contains { matches($0.name, readerSearch) }
        }
    }
    private var selectedReciter: QuranReciter? { catalog?.reciters.first { $0.id == reciterID } }
    private var editions: [QuranMoshaf] {
        var seen = Set<Int>()
        return (selectedReciter?.moshaf ?? []).filter { m in
            m.id > 0 && !m.name.isEmpty && m.numbers.contains { m.recording($0) != nil } && seen.insert(m.id).inserted
        }
    }
    private var selectedMoshaf: QuranMoshaf? { editions.first { $0.id == moshafID } }
    private var tracks: [QuranTrack] {
        guard let catalog, let reciter = selectedReciter, let moshaf = selectedMoshaf else { return [] }
        return catalog.tracks(reciter: reciter, moshaf: moshaf)
    }

    private func matches(_ text: String, _ search: String) -> Bool {
        let key = RadioStation.quranLabel(search)
        return key.isEmpty || RadioStation.quranLabel(text).contains(key)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Picker("", selection: $section) {
                ForEach(QuranSection.allCases) { s in Text(s.title).tag(s) }
            }.pickerStyle(.segmented).padding(16)
            Group {
                switch section {
                case .live: live
                case .mushafs: mushafs
                case .favorites: saved(playback.library.favorites, downloads: false)
                case .downloads: saved(playback.library.downloads, downloads: true)
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
            if let resume = playback.library.resume, !playback.isActive {
                Button {
                    guard model.beginQuranCornerAudio(profileID: profileID) else { return }
                    playback.play(resume.track, start: resume.position)
                } label: {
                    Label(assistText("Continue listening: ", "أكمل الاستماع: ") + resume.track.title + " · " + resume.track.reciter,
                          systemImage: "clock.arrow.circlepath").lineLimit(1)
                }.buttonStyle(.borderless).padding(8)
            }
            if !playback.libraryError.isEmpty {
                Text(playback.libraryError).font(.caption).foregroundStyle(.orange).padding(.horizontal, 16)
            }
            HStack {
                if !playback.downloadStatus.isEmpty { Text(playback.downloadStatus).font(.caption).foregroundStyle(.secondary) }
                Spacer()
                if playback.downloadingID != nil {
                    ProgressView().controlSize(.small)
                    Button(assistText("Cancel download", "إلغاء التحميل")) { playback.cancelDownload() }
                }
            }.padding(.horizontal, 16).padding(.vertical, 4)
            if playback.hasSelection { QuranCornerPlayer(openCorner: nil) }
            else if model.quranRadio.isActive || model.quranRadio.failed { cairoPlayer }
            Text(assistText("Sources: MP3Quran / Qurango · Cairo public radio · Live feeds depend on availability.",
                            "المصادر: MP3Quran / Qurango · إذاعة القاهرة · يعتمد البث على توفر المصدر."))
                .font(.caption2).foregroundStyle(.secondary).padding(10)
        }
        .frame(minWidth: 840, idealWidth: 900, minHeight: 600, idealHeight: 690)
        .background(CinemaTheme.background)
        .task(id: profileID) {
            playback.configure(profile: profileID)
            playback.readCachedCatalog(arabic: arabic)
            if cities.isEmpty { cities = QuranCatalog.holyCities(arabic: arabic) }
            chooseInitialReader()
            if let catalog, Date().timeIntervalSince(catalog.fetchedAt) < 24 * 60 * 60 { return }
            await refreshCatalog()
        }
        .task(id: profileID) { await refreshRadios() }
        .onChange(of: reciterID) { _, _ in moshafID = editions.first?.id; surahSearch = "" }
        .confirmationDialog(assistText("Delete the saved audio?", "حذف التسجيل المحفوظ؟"), isPresented: Binding(
            get: { deleteTrack != nil }, set: { if !$0 { deleteTrack = nil } }
        ), titleVisibility: .visible, presenting: deleteTrack) { track in
            Button(assistText("Delete download", "حذف التحميل"), role: .destructive) { playback.removeDownload(track); deleteTrack = nil }
        } message: { track in Text(track.title + " · " + track.reciter) }
    }

    private var header: some View {
        HStack(spacing: 16) {
            Image(systemName: "book.closed.fill")
                .font(.system(size: 32, weight: .light)).foregroundStyle(WonderPalette.brass)
                .frame(width: 62, height: 62)
                .background(.black.opacity(0.17), in: RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 5) {
                Text(assistText("Quran Corner", "ركن القرآن الكريم")).font(.system(size: 26, weight: .bold, design: .serif))
                Text(assistText("Live radio · Recordings · Your library", "بث مباشر · مصاحف صوتية · مكتبتك"))
                    .font(.callout).foregroundStyle(WonderPalette.cream.opacity(0.85))
            }
            Spacer()
            Button(L("player.close")) { dismiss() }.keyboardShortcut(.cancelAction)
                .buttonStyle(.bordered).tint(WonderPalette.brass)
        }
        .foregroundStyle(WonderPalette.cream).padding(20)
        .background(LinearGradient(colors: [Color(red: 0.07, green: 0.23, blue: 0.18), WonderPalette.deep],
                                   startPoint: .leading, endPoint: .trailing))
        .overlay(alignment: .bottom) { Rectangle().fill(WonderPalette.brass).frame(height: 1) }
    }

    private var cairoPlayer: some View {
        @Bindable var radio = model.quranRadio
        return HStack {
            Label(radio.station?.name ?? assistText("Cairo Quran Radio", "إذاعة القرآن الكريم من القاهرة"), systemImage: "radio.fill")
            Spacer()
            Text(radio.status).font(.caption).foregroundStyle(.secondary)
            if radio.failed { Button(L("player.retry")) { model.toggleQuranRadio() } }
            Button { radio.stop() } label: { Image(systemName: "stop.fill") }.help(assistText("Stop", "إيقاف"))
            Slider(value: $radio.volume, in: 0...100).frame(width: 100).accessibilityLabel(assistText("Volume", "الصوت"))
        }.padding(12).background(CinemaTheme.surface)
    }

    private var live: some View {
        List {
            Section(assistText("Live broadcasters", "البث المباشر")) {
                HStack {
                    Image(systemName: "radio.fill").foregroundStyle(WonderPalette.brass)
                    Text(assistText("Quran Radio · Cairo", "إذاعة القرآن الكريم من القاهرة")).font(.headline)
                    Spacer()
                    Button { model.toggleQuranRadio() } label: {
                        Image(systemName: model.quranRadio.isActive ? "stop.circle.fill" : "play.circle.fill").font(.title2)
                    }.buttonStyle(.borderless).help(assistText("Cairo radio", "إذاعة القاهرة"))
                }.padding(.vertical, 5)
                ForEach(cities.isEmpty ? QuranCatalog.holyCities(arabic: arabic) : cities) { s in stationRow(s) }
            }
            Section(assistText("Continuous reciter stations", "إذاعات القراء المتواصلة")) {
                HStack {
                    TextField(assistText("Search reciter stations", "ابحث عن إذاعة قارئ"), text: $radioSearch)
                        .textFieldStyle(.roundedBorder)
                    Button { Task { await refreshRadios() } } label: { Image(systemName: "arrow.clockwise") }
                        .disabled(radiosLoading).help(assistText("Refresh stations", "تحديث الإذاعات"))
                }
                if radiosLoading { ProgressView().controlSize(.small) }
                if radiosError { Text(assistText("Reciter stations unavailable; try refreshing.", "تعذر تحميل إذاعات القراء؛ حاول التحديث.")).foregroundStyle(.secondary) }
                ForEach(stations.filter { matches($0.title, radioSearch) }) { s in stationRow(s) }
                if !radiosLoading && !radiosError && stations.filter({ matches($0.title, radioSearch) }).isEmpty {
                    Text(assistText("No stations found.", "لا توجد إذاعات.")).foregroundStyle(.secondary)
                }
            }
        }.scrollContentBackground(.hidden)
    }

    private func stationRow(_ s: QuranStation) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "waveform.circle").foregroundStyle(WonderPalette.brass).font(.title2)
            Text(s.kind == .liveTV ? (QuranCatalog.holyCities(arabic: arabic).first { $0.sourceID == s.sourceID }?.title ?? s.title) : s.title)
            Spacer()
            Button {
                if playback.station?.id == s.id && playback.isActive { playback.stop() }
                else if model.beginQuranCornerAudio(profileID: profileID) { playback.play(s) }
            } label: {
                Image(systemName: playback.station?.id == s.id && playback.isActive ? "stop.circle.fill" : "play.circle.fill").font(.title2)
            }.buttonStyle(.borderless).help(assistText("Listen / stop", "استمع / إيقاف"))
        }.padding(.vertical, 5)
    }

    private var mushafs: some View {
        VStack(spacing: 8) {
            HStack {
                if catalogLoading { ProgressView().controlSize(.small) }
                if catalogError { Text(assistText("Catalogue could not refresh. Saved data remains available.", "تعذر تحديث الفهرس؛ البيانات المحفوظة تظل متاحة.")).font(.caption) }
                Spacer()
                Button { Task { await refreshCatalog() } } label: {
                    Label(assistText("Refresh catalogue", "تحديث الفهرس"), systemImage: "arrow.clockwise")
                }.disabled(catalogLoading)
            }.padding(.horizontal, 16)
            if catalog == nil && !catalogLoading && catalogError {
                ContentUnavailableView(assistText("Catalogue unavailable", "الفهرس غير متاح"), systemImage: "wifi.slash")
            } else {
                HStack(spacing: 0) {
                    VStack(spacing: 8) {
                        TextField(assistText("Search reciters or editions", "ابحث عن قارئ أو رواية"), text: $readerSearch)
                            .textFieldStyle(.roundedBorder).padding(.horizontal, 8)
                        List(reciters) { reader in
                            Button {
                                reciterID = reader.id
                            } label: {
                                HStack {
                                    Image(systemName: "person.wave.2").foregroundStyle(WonderPalette.brass)
                                    Text(reader.name).lineLimit(2)
                                    Spacer(minLength: 0)
                                    if reciterID == reader.id { Image(systemName: "checkmark") }
                                }.contentShape(Rectangle())
                            }.buttonStyle(.plain).padding(.vertical, 4)
                        }.scrollContentBackground(.hidden)
                    }.frame(width: 268)
                    Divider()
                    VStack(spacing: 10) {
                        if let reader = selectedReciter, !editions.isEmpty {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(reader.name).font(.title3.bold()).lineLimit(1)
                                    Picker(assistText("Edition", "الرواية"), selection: $moshafID) {
                                        ForEach(editions) { m in Text(m.name).tag(Optional(m.id)) }
                                    }.labelsHidden()
                                }
                                Spacer()
                                Button {
                                    if let first = tracks.first { play(first, following: Array(tracks.dropFirst())) }
                                } label: { Label(assistText("Play in order", "تشغيل بالترتيب"), systemImage: "play.fill") }
                                    .buttonStyle(.borderedProminent).tint(WonderPalette.jade).disabled(tracks.isEmpty)
                            }.padding(.horizontal, 12)
                            TextField(assistText("Search by surah or number", "ابحث عن سورة أو رقم"), text: $surahSearch)
                                .textFieldStyle(.roundedBorder).padding(.horizontal, 12)
                            List(tracks.filter { matches($0.title, surahSearch) || matches(String($0.surah), surahSearch) }) { t in
                                trackRow(t)
                            }.scrollContentBackground(.hidden)
                        } else {
                            ContentUnavailableView(assistText("Choose a reciter", "اختر قارئاً"), systemImage: "book")
                        }
                    }
                }
            }
        }
    }

    private func saved(_ tracks: [QuranTrack], downloads: Bool) -> some View {
        VStack(spacing: 8) {
            if downloads {
                Text(assistText("Saved on this Mac · Play without Internet", "محفوظة على هذا الماك · استماع دون إنترنت"))
                    .font(.caption).foregroundStyle(.secondary)
            }
            if tracks.isEmpty {
                ContentUnavailableView(downloads ? assistText("No downloads yet", "لا توجد تحميلات بعد") : assistText("No favorites yet", "لا توجد مفضلات بعد"),
                                       systemImage: downloads ? "arrow.down.circle" : "heart")
            } else {
                List(tracks) { t in trackRow(t, canDelete: downloads) }.scrollContentBackground(.hidden)
            }
        }
    }

    private func trackRow(_ t: QuranTrack, canDelete: Bool = false) -> some View {
        HStack(spacing: 10) {
            Text(String(t.surah)).font(.caption.monospacedDigit()).foregroundStyle(WonderPalette.brass).frame(width: 28)
            VStack(alignment: .leading, spacing: 3) {
                Text(t.title).font(.headline).lineLimit(1)
                Text(t.reciter + " · " + t.edition).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            Button { playback.toggleFavorite(t) } label: {
                Image(systemName: playback.isFavorite(t) ? "heart.fill" : "heart")
            }.buttonStyle(.borderless).help(assistText("Favorite", "المفضلة"))
            if canDelete {
                Button { deleteTrack = t } label: { Image(systemName: "trash") }
                    .buttonStyle(.borderless).disabled(playback.currentTrack?.id == t.id && playback.isActive)
                    .help(assistText("Delete offline audio", "حذف التسجيل"))
            } else if playback.isDownloaded(t) {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).help(assistText("Saved offline", "محفوظة دون إنترنت"))
            } else {
                Button { playback.download(t) } label: { Image(systemName: "arrow.down.circle") }
                    .buttonStyle(.borderless).disabled(playback.downloadingID != nil).help(assistText("Download", "تحميل"))
            }
            Button { play(t) } label: {
                Image(systemName: playback.currentTrack?.id == t.id && playback.isActive ? "waveform.circle.fill" : "play.circle.fill").font(.title2)
            }.buttonStyle(.borderless).help(assistText("Play surah", "تشغيل السورة"))
        }.padding(.vertical, 4)
    }

    private func play(_ track: QuranTrack, following: [QuranTrack] = []) {
        guard model.beginQuranCornerAudio(profileID: profileID) else { return }
        playback.play(track, following: following)
    }
    private func chooseInitialReader() {
        if selectedReciter == nil { reciterID = catalog?.reciters.first?.id }
        if selectedMoshaf == nil { moshafID = editions.first?.id }
    }
    private func refreshCatalog() async {
        guard !catalogLoading else { return }
        catalogLoading = true; catalogError = false
        defer { catalogLoading = false }
        do {
            let result = try await QuranCatalog.load(arabic: arabic)
            guard !Task.isCancelled else { return }
            playback.setCatalog(result, profile: profileID); chooseInitialReader()
        } catch { if !Task.isCancelled { catalogError = true } }
    }
    private func refreshRadios() async {
        guard !radiosLoading else { return }
        radiosLoading = true; radiosError = false
        defer { radiosLoading = false }
        async let tv = QuranCatalog.stations(kind: .liveTV, arabic: arabic)
        async let radio = QuranCatalog.stations(kind: .reciter, arabic: arabic)
        if let response = try? await tv, !Task.isCancelled {
            let defaults = QuranCatalog.holyCities(arabic: arabic)
            cities = defaults.map { fallback in response.first { $0.sourceID == fallback.sourceID } ?? fallback }
        }
        do { let result = try await radio; if !Task.isCancelled { stations = result } }
        catch { if !Task.isCancelled { radiosError = true } }
    }
}

/// The same controls are used inside the sheet and at the bottom of the app.
/// Audio remains accessible after the sheet is dismissed.
struct QuranCornerPlayer: View {
    @Environment(AppModel.self) private var model
    let openCorner: (() -> Void)?
    private var player: QuranPlayback { model.quranCorner }

    var body: some View {
        @Bindable var p = player
        if player.hasSelection {
            VStack(spacing: 5) {
                if player.currentTrack != nil && player.duration > 0 {
                    HStack {
                        Text(clock(player.position)).font(.caption.monospacedDigit())
                        Slider(value: Binding(get: { min(player.position, player.duration) }, set: { player.seek($0) }),
                               in: 0...max(1, player.duration))
                            .accessibilityLabel(assistText("Seek", "موضع الاستماع"))
                        Text(clock(player.duration)).font(.caption.monospacedDigit())
                    }
                }
                HStack(spacing: 12) {
                    Image(systemName: "waveform").foregroundStyle(WonderPalette.brass).font(.title2)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(player.title ?? "").font(.headline).lineLimit(1)
                        Text(player.status + (player.currentTrack == nil ? "" : " · " + player.subtitle))
                            .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer()
                    if let openCorner { Button(action: openCorner) { Image(systemName: "book.closed") }.help(assistText("Open Quran Corner", "افتح ركن القرآن")) }
                    Button { player.togglePause() } label: { Image(systemName: player.paused ? "play.fill" : "pause.fill") }
                        .disabled(!player.connected).help(assistText("Play / pause", "تشغيل / إيقاف مؤقت"))
                    if player.hasNext {
                        Button { player.next() } label: { Image(systemName: "forward.end.fill") }.help(assistText("Next surah", "السورة التالية"))
                    }
                    Button { player.stop() } label: { Image(systemName: "stop.fill") }.help(assistText("Stop", "إيقاف"))
                    if player.currentTrack != nil {
                        Picker(assistText("Speed", "السرعة"), selection: $p.speed) {
                            Text("1×").tag(1.0); Text("1.25×").tag(1.25); Text("1.5×").tag(1.5)
                        }.labelsHidden().frame(width: 75)
                    }
                    Menu {
                        Button(assistText("Off", "إيقاف المؤقت")) { player.setSleep(0) }
                        if player.currentTrack != nil { Button(assistText("At end of surah", "عند نهاية السورة")) { player.setSleep(-1) } }
                        ForEach([15, 30, 45, 60, 90], id: \.self) { minutes in
                            Button("\(minutes) " + assistText("min", "دقيقة")) { player.setSleep(minutes) }
                        }
                    } label: {
                        Label(player.sleepRemaining.map { "\($0)m" } ?? "", systemImage: player.sleepChoice == 0 ? "moon" : "moon.fill")
                    }.menuStyle(.borderlessButton).frame(width: 70).help(assistText("Sleep timer", "مؤقت النوم"))
                    Slider(value: $p.volume, in: 0...100).frame(width: 90).accessibilityLabel(assistText("Volume", "الصوت"))
                }
            }.padding(12).background(CinemaTheme.surface)
        }
    }
    private func clock(_ time: Double) -> String {
        guard time.isFinite, time >= 0 else { return "0:00" }
        let n = Int(min(time, 86400))
        return String(format: "%d:%02d", n / 60, n % 60)
    }
}

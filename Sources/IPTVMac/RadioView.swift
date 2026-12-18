import SwiftUI
import Observation
import IPTVCore
import IPTVPlayer

@MainActor @Observable final class RadioPlayback {
    private var engine: MPVPlayer?
    private var generation = 0
    private var lookupTask: Task<Void, Never>?
    private(set) var isConnected = false
    var station: RadioStation?
    var status = ""
    var nowPlaying = ""
    private(set) var failed = false
    var isActive: Bool { station != nil && !failed }
    var volume = 70.0 {
        didSet { engine?.setProperty("volume", String(volume)) }
    }

    func playCairoQuran(preferred: RadioStation?) {
        if let preferred { play(preferred); return }
        stop()
        let gen = generation
        station = RadioDirectory.cairoQuran
        status = assistText("Finding Cairo radio…", "جاري البحث عن إذاعة القاهرة…")
        lookupTask = Task { [weak self] in
            let resolved = await QuranShortcutPreference.resolve()
            guard let self, !Task.isCancelled, self.generation == gen else { return }
            self.lookupTask = nil
            self.play(resolved ?? RadioDirectory.cairoQuran)
        }
    }

    func play(_ station: RadioStation) {
        guard let url = station.streamURL else { return }
        stop()
        let gen = generation
        self.station = station; status = assistText("Connecting…", "جاري الاتصال…")
        let player = MPVPlayer(subLang: nil, audioLang: nil, audioOnly: true)
        engine = player
        player.setProperty("volume", String(volume))
        player.onEndFile = { [weak self] _ in
            Task { @MainActor in
                guard let self, self.generation == gen else { return }
                self.failed = true
                self.isConnected = false
                self.nowPlaying = ""
                self.status = assistText("Station unavailable or stream ended. Try again.", "المحطة غير متاحة أو انتهى البث. حاول مرة أخرى.")
            }
        }
        player.load(url, start: 0)
    }

    func update() {
        guard let engine, !failed else { return }
        if let position = engine.double("time-pos"), position.isFinite, position >= 0.5,
           !engine.flag("idle-active") && !engine.isAtEnd {
            isConnected = true
            status = assistText("Live", "مباشر")
            nowPlaying = engine.string("metadata/by-key/icy-title") ?? ""
        }
    }
    func stop() {
        generation += 1
        lookupTask?.cancel(); lookupTask = nil
        isConnected = false
        engine?.onEndFile = nil
        engine?.shutdown(); engine = nil
        station = nil; status = ""; nowPlaying = ""; failed = false
    }
}

struct RadioView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppModel.self) private var model
    @AppStorage("wonderBoxHome") private var wonderBoxHome = true
    let profileID: Int64
    let playback: RadioPlayback
    let beforePlay: () -> Void
    @State private var stations: [RadioStation] = []
    @State private var favorites: [RadioStation] = []
    @State private var name = ""
    @State private var country = ""
    @State private var tag = ""
    @State private var onlyFavorites = false
    @State private var loading = false
    @State private var failed = false
    @State private var queryGeneration = 0
    @State private var offset = 0
    @State private var canLoadMore = false

    private var storageKey: String { "radioFavorites.\(profileID)" }
    private let countries = ["LY", "EG", "SA", "AE", "TN", "MA", "DZ", "JO", "LB", "QA", "GB", "US", "FR", "DE", "TR"]
    private var results: [RadioStation] { onlyFavorites ? favorites : stations }
    private func label(_ station: RadioStation) -> String {
        [station.country, station.codec, station.bitrate.map { "\($0) kbps" }].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }
    private func search(_ append: Bool = false) async {
        guard !onlyFavorites else { return }
        queryGeneration += 1
        let gen = queryGeneration
        if !append { offset = 0; stations = []; canLoadMore = false }
        loading = true; failed = false
        let page = offset
        do {
            let result = try await RadioDirectory.search(name: name, country: country, tag: tag, offset: page)
            guard !Task.isCancelled, gen == queryGeneration else { return }
            let ids = Set(stations.map(\.id))
            stations += result.filter { !ids.contains($0.id) }
            offset = page + 80
            canLoadMore = result.count >= 70
        } catch {
            guard !Task.isCancelled, gen == queryGeneration else { return }
            failed = true
        }
        if gen == queryGeneration { loading = false }
    }
    private func toggleFavorite(_ s: RadioStation) {
        if favorites.contains(where: { $0.id == s.id }) { favorites.removeAll { $0.id == s.id } }
        else { favorites.append(s) }
        if let data = try? JSONEncoder().encode(favorites) { UserDefaults.standard.set(data, forKey: storageKey) }
    }
    var body: some View {
        @Bindable var playback = playback
        VStack(spacing: 0) {
            HStack {
                Label(assistText("Internet radio", "راديو الإنترنت"), systemImage: "radio.fill").font(.title2.bold())
                Spacer()
                Button(L("player.close")) { dismiss() }.keyboardShortcut(.cancelAction)
            }.padding(20)
            if wonderBoxHome { WonderRadioDial(volume: playback.volume).padding(.horizontal, 20).padding(.bottom, 10) }
            HStack(spacing: 12) {
                TextField(assistText("Search stations…", "ابحث عن محطة…"), text: $name)
                    .textFieldStyle(.roundedBorder).onSubmit { Task { await search() } }
                Picker(assistText("Country", "الدولة"), selection: $country) {
                    Text(assistText("Worldwide", "كل العالم")).tag("")
                    ForEach(countries, id: \.self) { c in Text(Locale.current.localizedString(forRegionCode: c) ?? c).tag(c) }
                }.frame(width: 195)
                TextField(assistText("Genre / tag", "التصنيف"), text: $tag).frame(width: 140)
                    .onSubmit { Task { await search() } }
                Button { Task { await search() } } label: { Image(systemName: "magnifyingglass") }
                    .help(assistText("Search", "بحث")).disabled(loading)
            }.padding(.horizontal, 20).disabled(onlyFavorites)
            Picker("", selection: $onlyFavorites) {
                Text(assistText("Discover", "اكتشف")).tag(false)
                Text(assistText("Favorites", "المفضلة")).tag(true)
            }.pickerStyle(.segmented).frame(width: 280).padding(12)
            if loading && results.isEmpty { ProgressView().frame(maxHeight: .infinity) }
            else if failed && results.isEmpty && !onlyFavorites {
                VStack { Text(assistText("Could not load the station directory.", "تعذر تحميل دليل المحطات.")); Button(L("player.retry")) { Task { await search() } } }.frame(maxHeight: .infinity)
            } else if results.isEmpty {
                Text(assistText("No stations found.", "لا توجد محطات.")).foregroundStyle(.secondary).frame(maxHeight: .infinity)
            } else {
                List {
                    ForEach(results) { s in
                        HStack(spacing: 12) {
                            Image(systemName: playback.station?.id == s.id ? "waveform.circle.fill" : "radio")
                                .font(.title2).foregroundStyle(CinemaTheme.accent)
                            VStack(alignment: .leading) {
                                Text(s.name).font(.headline).lineLimit(1)
                                Text(label(s)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer()
                            Button { toggleFavorite(s) } label: {
                                Image(systemName: favorites.contains(where: { $0.id == s.id }) ? "star.fill" : "star")
                            }.buttonStyle(.borderless).help(assistText("Favorite", "المفضلة"))
                            Button { beforePlay(); playback.play(s) } label: { Image(systemName: "play.circle.fill").font(.title2) }
                                .buttonStyle(.borderless).help(assistText("Listen", "استمع"))
                        }.padding(.vertical, 5)
                    }
                    if canLoadMore && !onlyFavorites {
                        Button(assistText("More stations", "محطات أخرى")) { Task { await search(true) } }.disabled(loading)
                    }
                }.scrollContentBackground(.hidden)
            }
            Divider()
            HStack(spacing: 12) {
                Image(systemName: "waveform").font(.largeTitle).foregroundStyle(CinemaTheme.accent)
                VStack(alignment: .leading, spacing: 4) {
                    Text(playback.station?.name ?? assistText("Choose a station", "اختر محطة للاستماع")).font(.headline).lineLimit(1)
                    Text(playback.nowPlaying.isEmpty ? playback.status : playback.nowPlaying).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                if let s = playback.station {
                    Button { beforePlay(); playback.play(s) } label: { Image(systemName: "arrow.clockwise") }.help(L("player.retry"))
                    Button { playback.stop() } label: { Image(systemName: "stop.fill") }.help(assistText("Stop", "إيقاف"))
                }
                Slider(value: $playback.volume, in: 0...100) { Image(systemName: "speaker.wave.2") }.frame(width: 120)
            }.padding(20)
            if let station = playback.station, playback.isActive, station.isQuranShortcutCandidate {
                if model.quranShortcutStation == station {
                    Label(assistText("Linked to the main Quran button", "تم الربط بزر إذاعة القرآن الرئيسي"), systemImage: "checkmark.circle.fill")
                        .font(.caption).foregroundStyle(.green).padding(.bottom, 8)
                } else {
                    Button(assistText("Use this station for the main Quran button", "استخدم هذه المحطة لزر القرآن الرئيسي")) {
                        model.rememberQuranStation(station, connected: playback.isActive, explicit: true)
                    }.padding(.bottom, 8)
                }
            }
            Text(assistText("Stations from the public Radio Browser directory. Availability varies.", "المحطات من دليل Radio Browser العام، وقد يتغير توفرها."))
                .font(.caption2).foregroundStyle(.secondary).padding(.bottom, 12)
        }
        .frame(minWidth: 760, minHeight: 540)
        .background(CinemaTheme.background)
        .task {
            if let data = UserDefaults.standard.data(forKey: storageKey),
               let saved = try? JSONDecoder().decode([RadioStation].self, from: data) { favorites = saved }
            await search()
        }
        .onChange(of: country) { Task { await search() } }
        .onChange(of: onlyFavorites) { _, showing in
            if showing { queryGeneration += 1; loading = false }
            else if stations.isEmpty { Task { await search() } }
        }
        .task {
            while !Task.isCancelled {
                playback.update()
                if let station = playback.station, playback.isConnected {
                    model.rememberQuranStation(station, connected: true)
                }
                try? await Task.sleep(for: .seconds(1))
            }
        }
        .onDisappear { queryGeneration += 1; playback.stop() }
    }
}

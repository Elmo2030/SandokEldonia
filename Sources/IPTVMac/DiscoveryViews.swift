import SwiftUI
import IPTVCore
import IPTVAppKit

private let discoveryKeychainService = "io.github.elmo2030.SandokEldonia.discovery"
private func discoverySecret(_ key: String) throws -> String {
    try SystemKeychain(service: discoveryKeychainService).read(key) ?? ""
}
private func discoveryMessage(_ error: Error) -> String {
    if let known = error as? DiscoveryError { return known.localizedDescription }
    return assistText("Request failed. Check your credentials and connection.", "تعذر الطلب. تحقق من بيانات الخدمة والاتصال.")
}

struct DiscoverySettings: View {
    @State private var tmdb = ""
    @State private var subKey = ""
    @State private var username = ""
    @State private var password = ""
    @State private var message = ""
    var body: some View {
        Form {
            Section("TMDB") {
                SecureField("API Read Access Token", text: $tmdb)
                Link("TMDB API", destination: URL(string: "https://www.themoviedb.org/settings/api")!)
            }
            Section("OpenSubtitles") {
                SecureField("API Key", text: $subKey)
                TextField(assistText("Username", "اسم المستخدم"), text: $username)
                SecureField(assistText("Password", "كلمة المرور"), text: $password)
                Link("OpenSubtitles", destination: URL(string: "https://www.opensubtitles.com")!)
            }
            Text(assistText("Only searches you initiate are sent to these services. Existing IPTV credentials are never used here.", "يتم إرسال البحث الذي تبدأه فقط إلى هذه الخدمات، دون إرسال بيانات اشتراك IPTV."))
                .font(.caption).foregroundStyle(.secondary)
            Button(assistText("Save to Keychain", "حفظ آمن")) {
                let kc = SystemKeychain(service: discoveryKeychainService)
                do {
                    for (key, value) in [("tmdb", tmdb), ("subKey", subKey), ("subUser", username), ("subPassword", password)] {
                        if value.isEmpty { kc.delete(key) } else { try kc.write(value, key: key) }
                    }
                    message = assistText("Saved.", "تم الحفظ.")
                } catch { message = assistText("Keychain could not save the credentials.", "تعذر الحفظ الآمن.") }
            }
            Text(message).font(.caption)
        }.formStyle(.grouped)
        .task {
            do {
                tmdb = try discoverySecret("tmdb"); subKey = try discoverySecret("subKey")
                username = try discoverySecret("subUser"); password = try discoverySecret("subPassword")
            } catch { message = assistText("Keychain access was refused.", "تعذر الوصول إلى Keychain.") }
        }
    }
}

struct TMDBLookupView: View {
    let title: String
    let isSeries: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var results: [TMDBMatch] = []
    @State private var status = ""
    @State private var busy = false
    @State private var searchID = 0
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("TMDB").font(.title2.bold())
                Spacer()
                Button(L("player.close")) { dismiss() }
            }
            HStack {
                TextField(assistText("Title", "العنوان"), text: $query)
                Button(assistText("Search", "بحث")) { searchID += 1 }.disabled(busy || query.isEmpty)
            }
            if busy { ProgressView() }
            Text(status).font(.caption)
            List(results) { item in
                HStack(alignment: .top) {
                    AsyncImage(url: item.posterURL) { image in image.resizable().scaledToFit() } placeholder: { Color.gray.opacity(0.25) }
                        .frame(width: 75, height: 110)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(item.displayTitle + " " + item.year).font(.headline)
                        if let score = item.vote_average { Text(String(format: "★ %.1f", score)) }
                        Text(item.overview ?? "").font(.callout).lineLimit(6)
                        Link("TMDB", destination: URL(string: "https://www.themoviedb.org/\(isSeries ? "tv" : "movie")/\(item.id)")!)
                    }
                }
            }
            Text("This product uses the TMDB API but is not endorsed or certified by TMDB.").font(.caption2)
            Link("The Movie Database", destination: URL(string: "https://www.themoviedb.org")!)
        }.padding().frame(width: 630, height: 550)
        .onAppear { query = title }
        .task(id: searchID) {
            guard searchID > 0 else { return }
            busy = true; status = ""; results = []
            defer { busy = false }
            do {
                let token = try discoverySecret("tmdb")
                results = try await DiscoveryClient().tmdbSearch(title: query, series: isSeries, token: token)
                if results.isEmpty { status = assistText("No matching titles.", "لا توجد نتائج.") }
            } catch { if !Task.isCancelled { status = discoveryMessage(error) } }
        }
    }
}

struct SubtitleLookupView: View {
    let title: String
    let isSeries: Bool
    let onDownload: (Data) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var languages = "ar,en"
    @State private var season = ""
    @State private var episode = ""
    @State private var results: [SubtitleMatch] = []
    @State private var status = ""
    @State private var selection: Int?
    @State private var busy = false
    @State private var searchID = 0
    @State private var downloadID = 0
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("OpenSubtitles").font(.title2.bold())
                Spacer()
                Button(L("player.close")) { dismiss() }
            }
            HStack {
                TextField(assistText("Title", "العنوان"), text: $query)
                Picker(assistText("Language", "اللغة"), selection: $languages) {
                    Text("العربية + English").tag("ar,en")
                    Text("العربية").tag("ar")
                    Text("English").tag("en")
                }.frame(width: 170)
            }
            if isSeries {
                HStack {
                    TextField(assistText("Season", "الموسم"), text: $season)
                    TextField(assistText("Episode", "الحلقة"), text: $episode)
                }
            }
            Button(assistText("Find subtitles", "البحث عن الترجمة")) { searchID += 1 }
                .disabled(busy || query.isEmpty || (isSeries && (Int(season) == nil || Int(episode) == nil)))
            Text(assistText("Confirm the correct release and episode before downloading. UTF-8 SRT only.", "اختَر إصدار الترجمة والحلقة المطابقين قبل التحميل. يدعم SRT بترميز UTF-8.")).font(.caption)
            if busy { ProgressView() }
            Text(status).font(.caption)
            List(results, selection: $selection) { sub in
                VStack(alignment: .leading) {
                    Text(sub.release).lineLimit(2)
                    Text(sub.language + (sub.hearingImpaired ? " · SDH" : "")).font(.caption).foregroundStyle(.secondary)
                }.tag(sub.id)
            }
            Button(assistText("Download and attach", "تحميل وإضافة الترجمة")) { downloadID += 1 }
                .disabled(selection == nil || busy)
        }.padding().frame(width: 620, height: 510)
        .onAppear { query = title }
        .task(id: searchID) {
            guard searchID > 0 else { return }
            busy = true; selection = nil; results = []; status = ""
            defer { busy = false }
            do {
                results = try await DiscoveryClient().subtitleSearch(title: query, languages: languages,
                    season: Int(season), episode: Int(episode), key: discoverySecret("subKey"))
                if results.isEmpty { status = assistText("No results.", "لا توجد ترجمة.") }
            } catch { if !Task.isCancelled { status = discoveryMessage(error) } }
        }
        .task(id: downloadID) {
            guard downloadID > 0, let selection else { return }
            busy = true; status = ""
            defer { busy = false }
            do {
                let data = try await DiscoveryClient().downloadSubtitle(id: selection, key: discoverySecret("subKey"),
                    username: discoverySecret("subUser"), password: discoverySecret("subPassword"))
                guard !Task.isCancelled else { return }
                onDownload(data); dismiss()
            } catch { if !Task.isCancelled { status = discoveryMessage(error) } }
        }
    }
}

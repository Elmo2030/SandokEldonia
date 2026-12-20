import SwiftUI
import AppKit
import UniformTypeIdentifiers
import IPTVCore
import IPTVPlayer

/// One tab per topic; each tab is its own file-level view so the settings can grow without one giant form.
struct SettingsView: View {
    var body: some View {
        TabView {
            GeneralSettings().tabItem { Label(L("settings.tab.general"), systemImage: "gearshape") }
            PlayerSettings().tabItem { Label(L("settings.tab.player"), systemImage: "play.rectangle") }
            DiscoverySettings().tabItem { Label(assistText("Discover", "اكتشف"), systemImage: "magnifyingglass") }
            PlaylistSettings().tabItem { Label(L("settings.tab.playlists"), systemImage: "list.bullet.rectangle") }
        }
        .frame(width: 540, height: 500)
    }
}

struct GeneralSettings: View {
    @Environment(AppModel.self) var model
    #if !APPSTORE
    @AppStorage("sandokAutoCheckUpdates") private var autoCheck = false
    @AppStorage("sandokAutoDownloadUpdates") private var autoInstall = false
    #endif
    @AppStorage("appearance") private var appearance = "system"
    @AppStorage("wonderBoxHome") private var wonderBoxHome = true
    @AppStorage("hiddenCategoryWords") private var hiddenWords = ""
    @AppStorage("sortFavoritesByName") private var sortFavorites = false
    @State private var language = InterfaceLanguage.current

    var body: some View {
        Form {
            Section {
                Picker(L("settings.appearance"), selection: $appearance) {
                    Text(L("settings.system")).tag("system")
                    Text(L("appearance.light")).tag("light")
                    Text(L("appearance.dark")).tag("dark")
                }.onChange(of: appearance) { _, v in Appearance.apply(v) }
                Picker(L("settings.interfaceLanguage"), selection: $language) {
                    Text(L("settings.system")).tag("system")
                    ForEach(InterfaceLanguage.all, id: \.code) { Text($0.name).tag($0.code) }
                }.onChange(of: language) { _, v in InterfaceLanguage.set(v) }
                Text(L("settings.languageRestart")).font(.caption).foregroundStyle(.secondary)
            }
            Section {
                Toggle(assistText("Retro Wonder Box interface", "واجهة صندوق الدنيا القديمة"), isOn: $wonderBoxHome)
                Toggle(assistText("Sort favorites by name", "ترتيب المفضلة حسب الاسم"), isOn: $sortFavorites).onChange(of: sortFavorites) { model.scheduleSearch() }
            }
            Section(L("settings.hideCategories")) {
                TextField(L("settings.hideCategories.words"), text: $hiddenWords, prompt: Text("xxx, adult"))
                    .task(id: hiddenWords) {                   // applied once typing pauses, not on every key
                        try? await Task.sleep(for: .milliseconds(600))
                        if !Task.isCancelled { model.hiddenCategoriesChanged() }
                    }
                Text(L("settings.hideCategories.note")).font(.caption).foregroundStyle(.secondary)
            }
            Section(L("downloads.title")) {
                HStack {
                    Text(model.downloads.folderPath ?? L("downloads.notChosen")).lineLimit(1).truncationMode(.middle).foregroundStyle(.secondary)
                    Spacer()
                    Button(L("downloads.change")) { model.downloads.chooseFolder() }
                }
            }
            Section {
                Text(String(format: L("update.current"), model.currentVersion)).foregroundStyle(.secondary)
                #if !APPSTORE   // the App Store updates the app: no update check, banner or installer in that build
                if AppModel.updatesEnabled {
                Toggle(L("update.auto"), isOn: $autoCheck)
                Toggle(assistText("Automatically download verified updates", "تحميل التحديثات الموقعة تلقائيًا"), isOn: $autoInstall).disabled(!autoCheck)
                HStack {
                    Button(L("update.checkNow")) { Task { await model.checkForUpdates(manual: true) } }
                    switch model.updateStatus {
                    case .upToDate: Label(L("update.upToDate"), systemImage: "checkmark.circle").foregroundStyle(.secondary)
                    case .devBuild: Text(L("update.devBuild")).foregroundStyle(.secondary)
                    case .downloading: ProgressView().controlSize(.small)
                    case .ready: Label(String(format: L("update.ready"), model.update?.version ?? ""), systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                    case .available: Text(String(format: L("update.available"), model.update?.version ?? ""))
                    case .failed(let m): Label(m, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red).lineLimit(2)
                    case .none: EmptyView()
                    }
                }
                } else {
                    Text(assistText("Updates are disabled until the project signing key is configured.", "التحديث التلقائي معطل لحين إعداد مفتاح التوقيع الخاص بالمشروع.")).font(.caption).foregroundStyle(.secondary)
                }
                #endif
            }
        }
        .formStyle(.grouped)
        #if !APPSTORE
        .motion(value: model.updateStatus)
        #endif
    }
}

struct PlayerSettings: View {
    static let seekSteps = [5, 10, 15, 30, 60]
    @AppStorage("prefSubLang") private var subLang = ""
    @AppStorage("prefAudioLang") private var audioLang = ""
    @AppStorage("subScale") private var subScale = 1.0
    @AppStorage("subDelay") private var subDelay = 0.0
    @AppStorage("openFullscreen") private var openFullscreen = true
    @AppStorage("autoNextEpisode") private var autoNext = true
    @AppStorage("seekStep") private var seekStep = 10
    @AppStorage("barsHideSeconds") private var barsHide = 3
    @AppStorage("showClock") private var showClock = false
    @AppStorage("seekPreview") private var seekPreview = false
    @AppStorage("videoScale") private var videoScale = VideoScale.fit
    @AppStorage("bufferSize") private var bufferSize = BufferSize.normal

    var body: some View {
        Form {
            Section {
                Toggle(L("settings.fullscreen"), isOn: $openFullscreen)
                Toggle(L("settings.autoNext"), isOn: $autoNext)
                Toggle(L("settings.clock"), isOn: $showClock)
            }
            Section {
                Picker(L("settings.seekStep"), selection: $seekStep) {
                    ForEach(Self.seekSteps, id: \.self) { Text(String(format: L("unit.seconds"), $0)).tag($0) }
                }
                Picker(L("settings.barsHide"), selection: $barsHide) {
                    ForEach([2, 3, 5, 10], id: \.self) { Text(String(format: L("unit.seconds"), $0)).tag($0) }
                    Text(L("settings.never")).tag(0)
                }
                Toggle(L("settings.seekPreview"), isOn: $seekPreview)
                Text(L("settings.seekPreviewNote")).font(.caption).foregroundStyle(.secondary)
            }
            Section {
                Picker(L("settings.videoScale"), selection: $videoScale) {
                    ForEach(VideoScale.allCases, id: \.self) { Text(L("settings.scale.\($0.rawValue)")).tag($0) }
                }
                Text(L("settings.videoScaleHint")).font(.caption).foregroundStyle(.secondary)
                Picker(L("settings.buffer"), selection: $bufferSize) {
                    ForEach(BufferSize.allCases, id: \.self) { Text(L("settings.buffer.\($0.rawValue)")).tag($0) }
                }
                Text(L("settings.bufferHint")).font(.caption).foregroundStyle(.secondary)
            }
            Section {
                TextField(L("settings.language.sub"), text: $subLang, prompt: Text("he,en"))
                TextField(L("settings.language.audio"), text: $audioLang, prompt: Text("he,en"))
                Slider(value: $subScale, in: 0.5...3) { Text("\(L("settings.subscale")): \(subScale, specifier: "%.1f")") }
                Stepper("\(L("settings.subdelay")): \(subDelay, specifier: "%.1f")", value: $subDelay, in: -30...30, step: 0.5)
            }
        }
        .formStyle(.grouped)
    }
}

struct PlaylistSettings: View {
    @Environment(AppModel.self) var model
    @State private var editing: Account?
    @State private var newPassword = ""
    @State private var inKeychain = UserDefaults.standard.bool(forKey: AppModel.keychainKey)
    @State private var keychainFailed = false
    @AppStorage("refreshHours") private var refreshHours = 0
    @State private var clearing: ClearKind?
    @State private var message: String?

    var body: some View {
        Form {
            Section(L("settings.accounts")) {
                ForEach(model.accounts) { a in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Label(a.name, systemImage: a.kind == .xtream ? "server.rack" : "list.bullet.rectangle")
                            if a.kind == .xtream, let s = model.subscriptions[a.id ?? 0] { SubscriptionLine(info: s).padding(.leading, 26) }
                        }
                        Spacer()
                        if a.kind == .xtream { Button(L("settings.changePassword")) { newPassword = ""; editing = a } }
                        Button(L("settings.delete"), role: .destructive) { model.deleteAccount(a) }
                    }
                }
                Button(L("account.add")) { model.showGuide = true }
                Toggle(assistText("Store passwords in Apple Keychain", "حفظ كلمات المرور في Apple Keychain"), isOn: Binding(get: { inKeychain }, set: { on in
                    let success = model.storePasswordsInKeychain(on)
                    keychainFailed = !success
                    if success { inKeychain = on }
                })).disabled(model.syncing || model.playing != nil)
                Text(keychainFailed ? assistText("Could not change storage. Existing passwords retained.", "تعذر تغيير مكان الحفظ. كلمات المرور الحالية محفوظة.") : assistText("Optional. Unsigned preview builds may prompt for Keychain access.", "اختياري. النسخ التجريبية قد تطلب إذن الوصول إلى Keychain.")).font(.caption).foregroundStyle(keychainFailed ? .red : .secondary)
            }
            .task { for a in model.accounts { await model.refreshSubscription(a) } }
            Section {
                Picker(L("settings.refresh"), selection: $refreshHours) {
                    ForEach([0, 6, 12, 24], id: \.self) { Text(L("settings.refresh.\($0)")).tag($0) }
                }
            }
            Section(L("settings.backup")) {
                HStack {
                    Button(L("backup.export")) { exportBackup() }
                    Button(L("backup.import")) { importBackup() }
                }
                Button(assistText("Create upgrade snapshot", "نسخة احتياطية قبل التحديث")) {
                    do {
                        let url = try model.db.createUpgradeBackup()
                        NSWorkspace.shared.activateFileViewerSelecting([url])
                        message = assistText("Database snapshot created. Keychain credentials remain in Keychain.", "تم إنشاء نسخة قاعدة البيانات. بيانات Keychain تظل محفوظة في Keychain.")
                    } catch {
                        message = assistText("Backup failed. Do not replace the app.", "فشل النسخ الاحتياطي. لا تستبدل التطبيق الآن.")
                    }
                }
                Text(L("backup.warn")).font(.caption).foregroundStyle(.secondary)
            }
            Section(L("settings.clearData")) {
                ForEach(ClearKind.allCases) { k in Button(L("clear.\(k.rawValue)")) { clearing = k } }
            }
            Button(L("settings.guide")) { model.showGuide = true }
        }
        .formStyle(.grouped)
        .confirmationDialog(clearing.map { L("clear.\($0.rawValue)") } ?? "", isPresented: Binding(get: { clearing != nil }, set: { if !$0 { clearing = nil } }),
                            titleVisibility: .visible, presenting: clearing) { kind in
            Button(L("clear.confirm"), role: .destructive) { model.clear(kind) }
        } message: { kind in Text(L("clear.\(kind.rawValue).warn")) }
        .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) { Button(L("player.close")) {} }
        .sheet(item: $editing) { a in
            VStack(alignment: .leading, spacing: 12) {
                Text(a.name).font(.headline)
                SecureField(L("settings.newPassword"), text: $newPassword)
                HStack {
                    Spacer()
                    Button(L("player.close")) { editing = nil }
                    Button(L("onb.save")) {
                        if a.id != nil, !newPassword.isEmpty {
                            Task { await model.savePassword(newPassword, for: a) }
                        }
                        editing = nil
                    }.buttonStyle(.borderedProminent).disabled(newPassword.isEmpty)
                }
            }.padding(24).frame(width: 360)
        }
    }

    private func exportBackup() {
        let p = NSSavePanel()
        p.allowedContentTypes = [.json]; p.nameFieldStringValue = "IPTVMac backup.json"; p.message = L("backup.warn")
        guard p.runModal() == .OK, let url = p.url else { return }
        report("backup.exported") { try await model.exportBackup(to: url) }
    }

    private func importBackup() {
        let p = NSOpenPanel()
        p.allowedContentTypes = [.json]; p.allowsMultipleSelection = false
        guard p.runModal() == .OK, let url = p.url else { return }
        report("backup.imported") { try await model.importBackup(from: url) }
    }

    private func report(_ done: String, _ op: @escaping () async throws -> Void) {
        Task {
            do { try await op(); message = L(done) }
            catch BackupError.tooLarge { message = L("backup.error.tooLarge") }
            catch BackupError.unsupportedVersion { message = L("backup.error.version") }
            catch BackupError.invalid { message = L("backup.error.invalid") }
            catch { message = "\(L("backup.failed")): \(error.localizedDescription)" }
        }
    }
}

/// "Syncing… 42%": the sync status line, with the percentage once the sync reports one.
func syncStatusText(_ progress: Double?) -> String {
    guard let progress else { return L("sync.running") }
    return "\(L("sync.running")) \(progress.formatted(.percent.precision(.fractionLength(0))))"
}

/// "Expires 12 Mar 2027 · Days left: 140": orange within a week, red once it ended. Nothing when the panel gave no date.
struct SubscriptionLine: View {
    let info: SubscriptionInfo
    var body: some View {
        if let end = info.expires {
            let state = info.state()
            let date = end.formatted(date: .abbreviated, time: .omitted)
            Text(state == .expired ? String(format: L("sub.expired"), date)
                                   : "\(String(format: L("sub.expires"), date)) · \(String(format: L("sub.daysLeft"), info.daysLeft() ?? 0))")
                .font(.caption).foregroundStyle(state == .expired ? .red : state == .soon ? .orange : .secondary)
        }
    }
}

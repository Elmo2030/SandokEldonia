import SwiftUI
import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    nonisolated(unsafe) static var onQuit: (() -> Void)?
    nonisolated(unsafe) static var onReopen: (() -> Void)?
    func applicationWillTerminate(_ notification: Notification) { AppDelegate.onQuit?() }
    /// Dock icon clicked (or the app opened again): SwiftUI does not bring a closed window back by itself. `flag` is ignored,
    /// the floating PiP panel counts as a visible window while the main one is gone.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        AppDelegate.onReopen?()
        return false
    }
}

/// Reports the window that hosts the view: the model needs the main window itself, not a guess from NSApp.windows.
private struct WindowReader: NSViewRepresentable {
    let onWindow: (NSWindow) -> Void
    func makeNSView(context: Context) -> NSView { Hook(onWindow) }
    func updateNSView(_ v: NSView, context: Context) {}
    final class Hook: NSView {
        let onWindow: (NSWindow) -> Void
        init(_ f: @escaping (NSWindow) -> Void) { onWindow = f; super.init(frame: .zero) }
        required init?(coder: NSCoder) { fatalError() }
        override func viewDidMoveToWindow() { if let w = window { onWindow(w) } }
    }
}

private struct MainWindow: View {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        RootView().environment(model).frame(minWidth: 960, minHeight: 600)
            .background(WindowReader { model.attach($0) })
            .task {
                model.openMainWindow = { openWindow(id: "main") }
                AppDelegate.onReopen = { [model] in MainActor.assumeIsolated { model.showMainWindow() } }
                AppDelegate.onQuit = { [model] in
                    MainActor.assumeIsolated {
                        model.quranRadio.stop()
                        model.generalRadio.stop()
                        model.quranCorner.shutdown()
                        model.player?.close()                 // saves the resume point and stops mpv/GL cleanly before the process exits
                        #if !APPSTORE
                        model.applyStagedUpdateOnQuit()
                        #endif
                    }
                }
                await model.start()
            }
    }
}

@main
struct IPTVMacApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model: AppModel

    /// Versions up to 0.3.5 used the placeholder bundle id com.example.IPTVMac (it could collide with any other app using it).
    /// Settings (download folder, language preferences, toggles) are copied once from the old preferences domain.
    private static func migrateOldPreferences() {
        let old = "com.example.IPTVMac", d = UserDefaults.standard
        guard Bundle.main.bundleIdentifier != old, d.object(forKey: "migratedFromPlaceholderId") == nil else { return }
        for (k, v) in d.persistentDomain(forName: old) ?? [:] where d.object(forKey: k) == nil { d.set(v, forKey: k) }
        d.set(true, forKey: "migratedFromPlaceholderId")
    }

    init() {
        // Hidden diagnostics for the App Store build (scripts/APPSTORE.md): one JSON line, no window; first, so it changes nothing on disk.
        if CommandLine.arguments.contains("--sandbox-probe") { SandboxProbe.run() }
        if CommandLine.arguments.contains("--selftest-assets") { SelfTest.runAssets() }
        // Every diagnostic exits before touching preferences or the real database.
        if CommandLine.arguments.contains("--selftest") { SelfTest.run() }
        if CommandLine.arguments.contains("--selftest-quran") { SelfTest.runQuranAudio() }
        if CommandLine.arguments.contains("--selftest-vlc") {
            #if SANDOK_VLC && canImport(VLCKit)
            SelfTest.runVLC()
            #else
            print("vlc-selftest: VLC is not bundled in this build"); exit(1)
            #endif
        }
        Self.migrateOldPreferences()
        _model = State(initialValue: AppModel())
        NSApplication.shared.setActivationPolicy(.regular)
        Appearance.apply(UserDefaults.standard.string(forKey: "appearance"))
        NSApplication.shared.activate(ignoringOtherApps: true)
        URLCache.shared = URLCache(memoryCapacity: 64 << 20, diskCapacity: 512 << 20)
    }

    var body: some Scene {
        WindowGroup(id: "main") { MainWindow(model: model) }
        // One window only (a second would fight the first for the single video view): File > Show Window brings it back, even after a close.
        .commands {
            CommandGroup(replacing: .newItem) { Button(L("menu.showWindow")) { model.showMainWindow() }.keyboardShortcut("n") }
            CommandGroup(after: .newItem) {
                Button(L("settings.refresh")) { Task { await model.sync() } }.keyboardShortcut("r").disabled(model.syncing)
            }
            CommandMenu(assistText("Quran", "القرآن الكريم")) {
                Button(assistText("Open Quran Corner", "افتح ركن القرآن")) { model.showMainWindow(); model.showQuranCorner = true }
                if model.quranCorner.hasSelection {
                    Button(assistText("Stop recitation", "إيقاف التلاوة")) { model.quranCorner.stop() }
                }
                Divider()
                Button(model.quranRadio.isActive ? assistText("Stop", "إيقاف البث") : assistText("Listen live from Cairo", "استمع مباشرة من القاهرة")) { model.toggleQuranRadio() }
                Divider()
                Button(assistText("Volume up", "رفع الصوت")) { model.quranRadio.volume = min(100, model.quranRadio.volume + 10) }
                Button(assistText("Volume down", "خفض الصوت")) { model.quranRadio.volume = max(0, model.quranRadio.volume - 10) }
            }
            CommandMenu(L("menu.playback")) {
                Button(L("menu.next")) { model.playAdjacent(1) }.keyboardShortcut("]").disabled(!model.canPlayAdjacent(1))
                Button(L("menu.previous")) { model.playAdjacent(-1) }.keyboardShortcut("[").disabled(!model.canPlayAdjacent(-1))
                Divider()
                Button(L("menu.mute")) { model.player?.toggleMute() }.keyboardShortcut("m", modifiers: [.command, .option]).disabled(model.player == nil)
                Button(L("menu.volumeUp")) { model.player?.changeVolume(up: true) }
                    .keyboardShortcut(.upArrow, modifiers: [.command, .option]).disabled(model.player == nil)
                Button(L("menu.volumeDown")) { model.player?.changeVolume(up: false) }
                    .keyboardShortcut(.downArrow, modifiers: [.command, .option]).disabled(model.player == nil)
            }
            CommandGroup(replacing: .systemServices) {}   // the app menu's "Services" (no text service applies to a video player)
        }
        Settings { SettingsView().environment(model) }
    }
}

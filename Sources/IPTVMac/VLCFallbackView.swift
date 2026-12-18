#if SANDOK_VLC && !canImport(VLCKit)
#error("SANDOK_VLC requires a macOS VLCKit.framework on the Swift framework search path.")
#endif
#if SANDOK_VLC && canImport(VLCKit)
import SwiftUI
import AppKit
import VLCKit
import IPTVCore

/// Experimental secondary engine in the same app. Only instantiated after
/// MPV's stream has stopped. No subprocess, external VLC app or URL logging.
@MainActor
final class VLCFallbackController: ObservableObject {
    private let player = VLCMediaPlayer()
    @Published private(set) var position = 0.0
    @Published private(set) var duration = 0.0
    @Published private(set) var playing = false
    @Published private(set) var failed = false
    private var resume = 0.0
    private var started = false

    func attach(_ drawable: NSView, url: URL, resume: Double) {
        guard !started else { return }
        started = true
        self.resume = resume
        player.drawable = drawable
        player.media = VLCMedia(url: url)
        player.play()
    }

    func poll() {
        let elapsed: VLCTime? = player.time
        let length: VLCTime? = player.media?.length
        position = max(0, Double(elapsed?.intValue ?? 0) / 1000)
        duration = max(0, Double(length?.intValue ?? 0) / 1000)
        playing = player.isPlaying
        failed = player.state == .error
        if resume > 0, duration > 0, playing {
            let target = resume
            resume = 0
            seek(to: target)
            position = min(target, duration)
        }
    }

    func toggle() {
        if player.isPlaying { player.pause() } else { player.play() }
    }

    func seek(to seconds: Double) {
        guard duration > 0, seconds.isFinite else { return }
        player.position = Float(min(max(seconds / duration, 0), 1))
        position = min(max(seconds, 0), duration)
    }

    func stop() {
        guard started else { return }
        player.stop()
        player.drawable = nil
        player.media = nil
        started = false
    }
}

@MainActor
private struct VLCSurface: NSViewRepresentable {
    let controller: VLCFallbackController
    let url: URL
    let resume: Double
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor.black.cgColor
        controller.attach(view, url: url, resume: resume)
        return view
    }
    func updateNSView(_ nsView: NSView, context: Context) {}
}

@MainActor
struct VLCFallbackView: View {
    let request: PlayRequest
    let resume: Double
    let progress: (Double, Double) -> Void
    let confirmed: () -> Void
    @StateObject private var controller = VLCFallbackController()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text("VLC · " + request.title).font(.headline).lineLimit(1)
                Spacer()
                Button(assistText("Close VLC", "إغلاق VLC")) { dismiss() }
            }
            ZStack {
                VLCSurface(controller: controller, url: request.url, resume: resume)
                if controller.failed {
                    Text(assistText("VLC could not open this stream.", "لم يتمكن VLC من فتح هذا الفيديو."))
                        .padding().background(.black.opacity(0.7)).foregroundStyle(.white)
                }
            }
            HStack {
                Button { controller.toggle() } label: {
                    Image(systemName: controller.playing ? "pause.fill" : "play.fill")
                }.disabled(controller.failed)
                Slider(value: Binding(get: { min(controller.position, max(controller.duration, 1)) },
                                      set: { controller.seek(to: $0) }),
                       in: 0...max(controller.duration, 1))
                    .disabled(controller.duration <= 0)
                Text("\(clock(controller.position)) / \(clock(controller.duration))").monospacedDigit()
            }
        }
        .padding()
        .frame(minWidth: 680, idealWidth: 920, minHeight: 440, idealHeight: 600)
        .task {
            var ticks = 0
            var confirmation = EnginePreference.Confirmation()
            var saved = false
            while !Task.isCancelled {
                controller.poll()
                ticks += 1
                if !saved && confirmation.sample(position: controller.position, playing: controller.playing && !controller.failed) {
                    confirmed(); saved = true
                }
                if ticks % 8 == 0 { progress(controller.position, controller.duration) }
                do { try await Task.sleep(for: .milliseconds(250)) } catch { break }
            }
        }
        .onDisappear {
            controller.poll()
            progress(controller.position, controller.duration)
            controller.stop()
        }
    }

    private func clock(_ seconds: Double) -> String {
        let s = Int(max(0, seconds.isFinite ? seconds : 0))
        return String(format: "%02d:%02d:%02d", s / 3600, s / 60 % 60, s % 60)
    }
}
#endif

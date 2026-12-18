import SwiftUI
import IPTVCore

/// Dedicated one-click control, never opens the generic radio directory.
struct QuranRadioButton: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let radio = model.quranRadio
        let title = assistText("Quran Radio", "إذاعة القرآن الكريم")
        let icon = radio.failed ? "exclamationmark.circle" : (radio.isActive ? "stop.circle.fill" : "book.closed.fill")
        Button { model.toggleQuranRadio() } label: {
            Label(title, systemImage: icon)
                .labelStyle(.titleAndIcon)
                .foregroundStyle(radio.failed ? Color.red : (radio.isConnected ? Color.green : (radio.isActive ? Color.orange : Color.primary)))
        }
        .help(radio.status.isEmpty ? assistText("Listen live from Cairo", "استمع مباشرة من القاهرة") : radio.status)
        .accessibilityLabel(title)
        .accessibilityValue(radio.status.isEmpty ? assistText("Stopped", "متوقفة") : radio.status)
    }
}

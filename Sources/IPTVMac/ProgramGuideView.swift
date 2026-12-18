import SwiftUI
import IPTVCore

struct ProgramGuideView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let channels: [Item]
    let profileID: Int64?
    @State private var page = 0
    @State private var rows: [Int64: [EPGEntry]] = [:]
    @State private var loading = false
    @State private var start = Date()
    @State private var refresh = 0
    private let pageSize = 16
    private let horizon = 3.0 * 3600
    private var visible: [Item] { Array(channels.dropFirst(page * pageSize).prefix(pageSize)) }
    private var end: Date { start.addingTimeInterval(horizon) }

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Label(assistText("TV programme guide", "دليل البرامج التلفزيونية"), systemImage: "calendar.badge.clock").font(.title2.bold())
                Spacer()
                if loading { ProgressView().controlSize(.small) }
                Button { refresh += 1 } label: { Image(systemName: "arrow.clockwise") }.help(assistText("Refresh guide", "تحديث الدليل"))
                Button(L("player.close")) { dismiss() }.keyboardShortcut(.cancelAction)
            }
            HStack {
                Text(assistText("Current selection", "القنوات المحددة")).font(.subheadline).foregroundStyle(.secondary)
                Spacer()
                Button { page -= 1 } label: { Image(systemName: "chevron.backward") }.disabled(page == 0)
                Text(channels.isEmpty ? "0" : "\(page * pageSize + 1)–\(min(channels.count, (page + 1) * pageSize)) / \(channels.count)").monospacedDigit()
                Button { page += 1 } label: { Image(systemName: "chevron.forward") }.disabled((page + 1) * pageSize >= channels.count)
            }
            GeometryReader { g in
                HStack(spacing: 0) {
                    Text(assistText("Channel", "القناة")).frame(width: 176, alignment: .leading)
                    let w = max(1, g.size.width - 176)
                    ForEach(0..<3, id: \.self) { i in
                        Text(start.addingTimeInterval(Double(i) * 3600).formatted(date: .omitted, time: .shortened))
                            .font(.caption).frame(width: w/3, alignment: .leading)
                    }
                }
            }.frame(height: 22)
            if visible.isEmpty { ContentUnavailableView(assistText("No live channels", "لا توجد قنوات مباشرة"), systemImage: "tv") }
            else {
                ScrollView {
                    LazyVStack(spacing: 5) {
                        ForEach(visible) { item in
                            HStack(spacing: 0) {
                                Button {
                                    dismiss()
                                    Task { try? await Task.sleep(for: .milliseconds(300)); if model.profile.id == profileID && !model.profileSwitchInProgress { model.play(item) } }
                                } label: {
                                    HStack(spacing: 7) {
                                        Artwork(url: item.iconURL, symbol: "tv").frame(width: 30, height: 30)
                                        Text(verbatim: item.name).lineLimit(2).font(.callout)
                                        Spacer(minLength: 0)
                                        Image(systemName: "play.fill").font(.caption)
                                    }.padding(6).frame(width: 176, alignment: .leading)
                                }.buttonStyle(.plain)
                                timeline(item)
                            }.frame(height: 43)
                        }
                    }
                }
            }
            Text(assistText("Programmes depend on the provider's guide. Select a channel to watch.", "البرامج حسب الدليل المتوفر من المزود. اختر القناة للمشاهدة.")).font(.caption).foregroundStyle(.secondary)
        }
        .padding(18).frame(minWidth: 860, minHeight: 550)
        .background(CinemaTheme.background)
        .task(id: "\(page)-\(refresh)") {
            let p = page, r = refresh
            start = Date(); rows = [:]; loading = true
            for item in visible {
                guard !Task.isCancelled, page == p, refresh == r, model.profile.id == profileID, !model.profileSwitchInProgress else { return }
                let entries = await model.guideEntries(for: item)
                guard !Task.isCancelled, page == p, refresh == r, model.profile.id == profileID, !model.profileSwitchInProgress else { return }
                if let id = item.id { rows[id] = entries }
            }
            if p == page && r == refresh { loading = false }
        }
    }

    private func timeline(_ item: Item) -> some View {
        GeometryReader { geo in
            let entries = rows[item.id ?? -1] ?? []
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 5).fill(CinemaTheme.surface)
                if entries.isEmpty {
                    Text(rows[item.id ?? -1] == nil && loading ? assistText("Loading…", "جاري التحميل…") : assistText("Guide unavailable", "الدليل غير متاح"))
                        .font(.caption).foregroundStyle(.secondary).padding(.leading, 8)
                }
                ForEach(Array(entries.enumerated()), id: \.offset) { _, e in
                    let a = max(start, e.start), b = min(end, e.end)
                    if b > a {
                        let x = CGFloat(a.timeIntervalSince(start) / horizon) * geo.size.width
                        let w = CGFloat(b.timeIntervalSince(a) / horizon) * geo.size.width
                        if w > 3 {
                            Text(verbatim: e.title).font(.caption).lineLimit(2)
                                .padding(.horizontal, 5).frame(width: max(1,w-2), height: 39, alignment: .leading)
                                .background(e.start <= start ? CinemaTheme.accent.opacity(0.25) : CinemaTheme.elevatedSurface, in: RoundedRectangle(cornerRadius: 4))
                                .offset(x: x)
                                .help("\(e.title)  \(e.start.formatted(date: .omitted, time: .shortened))–\(e.end.formatted(date: .omitted, time: .shortened))")
                        }
                    }
                }
            }.clipped().environment(\.layoutDirection, .leftToRight)
        }
    }
}

import SwiftUI
import AppKit
import IPTVCore

// Egyptian hand-painted wood, aged brass and enamel. Kept separate from the video renderer.
enum WonderPalette {
    static let deep = Color(red: 0.19, green: 0.035, blue: 0.028)
    static let red = Color(red: 0.50, green: 0.105, blue: 0.075)
    static let vermilion = Color(red: 0.69, green: 0.19, blue: 0.105)
    static let cream = Color(red: 0.99, green: 0.91, blue: 0.74)
    static let brass = Color(red: 0.84, green: 0.61, blue: 0.26)
    static let darkGold = Color(red: 0.46, green: 0.29, blue: 0.1)
    static let jade = Color(red: 0.12, green: 0.42, blue: 0.37)
    static let lapis = Color(red: 0.16, green: 0.28, blue: 0.41)
    static let saffron = Color(red: 0.93, green: 0.67, blue: 0.24)
    static let enamel = [vermilion, jade, saffron, lapis]
}

private struct WonderWood: View {
    var body: some View {
        LinearGradient(colors: [WonderPalette.red, WonderPalette.deep, WonderPalette.red],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
            .overlay {
                Canvas { context, size in
                    guard size.width > 0, size.height > 0 else { return }
                    // Deterministic, lightweight scratches in the painted grain; no per-frame randomness.
                    for i in 0..<220 {
                        let x = CGFloat((i * 197 + 13) % 997) / 997 * size.width
                        let y = CGFloat((i * 113 + 29) % 991) / 991 * size.height
                        let length = CGFloat(12 + (i * 23) % 94)
                        var line = Path()
                        line.move(to: CGPoint(x: x, y: y))
                        line.addQuadCurve(to: CGPoint(x: min(size.width, x + length), y: y + 1),
                                          control: CGPoint(x: x + length * 0.5, y: y - 1.5))
                        context.stroke(line, with: .color(i.isMultiple(of: 3) ? WonderPalette.cream.opacity(0.08) : .black.opacity(0.12)), lineWidth: 0.6)
                    }
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
    }
}

/// Small painted geometric trim, not text or a bitmap of interface controls.
private struct WonderTrim: View {
    var body: some View {
        Canvas { context, size in
            let w: CGFloat = 18
            guard size.width > 0, size.height > 2 else { return }
            for i in 0..<Int(ceil(size.width / w)) {
                let x = CGFloat(i) * w
                var diamond = Path()
                diamond.move(to: CGPoint(x: x, y: size.height / 2))
                diamond.addLine(to: CGPoint(x: x + w / 2, y: 1))
                diamond.addLine(to: CGPoint(x: x + w, y: size.height / 2))
                diamond.addLine(to: CGPoint(x: x + w / 2, y: size.height - 1))
                diamond.closeSubpath()
                context.fill(diamond, with: .color(WonderPalette.enamel[i % WonderPalette.enamel.count]))
                context.stroke(diamond, with: .color(WonderPalette.brass.opacity(0.8)), lineWidth: 0.8)
            }
        }
        .frame(height: 13)
        .background(WonderPalette.deep)
        .overlay(alignment: .top) { Rectangle().fill(WonderPalette.brass).frame(height: 1) }
        .overlay(alignment: .bottom) { Rectangle().fill(WonderPalette.brass).frame(height: 1) }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

private struct WonderImage: View {
    let asset: String
    let fallback: String
    var body: some View {
        GeometryReader { geo in
            if let ns = AppResources.wonderImage(asset) {
                Image(nsImage: ns).resizable().scaledToFill()
                    .frame(width: geo.size.width, height: geo.size.height).clipped()
            } else {
                ZStack {
                    WonderPalette.deep
                    Image(systemName: fallback).font(.system(size: 44)).foregroundStyle(WonderPalette.brass)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

private struct WonderPortal: View {
    let title: String
    let asset: String
    let symbol: String
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 7) {
                GeometryReader { geo in
                    let side = min(geo.size.width, geo.size.height)
                    let rim = side * 0.085
                    ZStack {
                        Circle().fill(WonderPalette.darkGold).shadow(color: .black.opacity(0.6), radius: 6, y: 4)
                        Circle().fill(WonderPalette.red).padding(3)
                        Canvas { context, size in
                            let center = CGPoint(x: size.width / 2, y: size.height / 2)
                            let r = min(size.width, size.height) * 0.43
                            for i in 0..<24 {
                                let a = Double(i) * .pi / 12
                                let x = center.x + r * CGFloat(cos(a)), y = center.y + r * CGFloat(sin(a))
                                let d = side * 0.034
                                var p = Path()
                                p.move(to: CGPoint(x: x, y: y - d))
                                p.addLine(to: CGPoint(x: x + d, y: y))
                                p.addLine(to: CGPoint(x: x, y: y + d))
                                p.addLine(to: CGPoint(x: x - d, y: y))
                                p.closeSubpath()
                                context.fill(p, with: .color(WonderPalette.enamel[i % 4]))
                                context.stroke(p, with: .color(WonderPalette.brass), lineWidth: 0.7)
                            }
                        }
                        .accessibilityHidden(true)
                        WonderImage(asset: asset, fallback: symbol)
                            .clipShape(Circle())
                            .padding(rim + 1)
                        Circle().strokeBorder(WonderPalette.brass, lineWidth: 2).padding(rim - 1)
                        Circle().strokeBorder(hover ? WonderPalette.cream : WonderPalette.brass, lineWidth: hover ? 3 : 2)
                    }
                    .frame(width: side, height: side)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .aspectRatio(1, contentMode: .fit)
                Text(title).font(.headline.weight(.semibold)).foregroundStyle(WonderPalette.cream)
                    .lineLimit(1).minimumScaleFactor(0.75)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .frame(maxWidth: 178)
        .scaleEffect(hover && !reduce ? 1.045 : 1)
        .zIndex(hover ? 1 : 0)
        .onHover { hover = $0 }
        .animation(reduce ? nil : .easeOut(duration: 0.16), value: hover)
        .accessibilityLabel(title)
        .help(title)
    }
}

/// Custom in-content bar keeps the native macOS window/search/profile controls, but
/// uses the agreed Egyptian branding for destinations. It is not shown over video.
struct WonderNavigationBar: View {
    @Environment(AppModel.self) private var model
    let isHome: Bool
    let onHome: () -> Void
    let onTab: (ItemType) -> Void
    let onRadio: () -> Void
    let onQuran: () -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                quran
                nav(assistText("Quran Corner", "ركن القرآن"), active: false, action: onQuran)
                if !model.profile.kids {
                    nav(assistText("Radio", "راديو"), active: false, action: onRadio)
                }
                nav(L("tab.live"), active: !isHome && model.tab == .live) { onTab(.live) }
                nav(L("tab.series"), active: !isHome && model.tab == .series) { onTab(.series) }
                nav(L("tab.movies"), active: !isHome && model.tab == .movie) { onTab(.movie) }
                nav(assistText("Home", "الرئيسية"), active: isHome, action: onHome)
                Spacer(minLength: 4)
                Button(action: onHome) {
                    HStack(spacing: 7) {
                        Image(systemName: "film.stack.fill").font(.title3).foregroundStyle(WonderPalette.saffron)
                        VStack(alignment: .trailing, spacing: 1) {
                            Text("صندوق الدنيا").font(.system(size: 18, weight: .heavy, design: .serif))
                            Text("SandokEldonia").font(.caption2.weight(.medium))
                        }
                        .foregroundStyle(WonderPalette.cream)
                    }
                }
                .buttonStyle(.plain)
                .help(assistText("Home", "الرئيسية"))
            }
            .padding(.horizontal, 15).padding(.vertical, 9)
            .fixedSize(horizontal: true, vertical: false)
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .environment(\.layoutDirection, .leftToRight)
        .background(WonderWood())
        .overlay(alignment: .bottom) { Rectangle().fill(WonderPalette.brass).frame(height: 1) }
    }

    private func nav(_ title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: 13, weight: .semibold))
                .foregroundStyle(active ? WonderPalette.deep : WonderPalette.cream)
                .padding(.horizontal, 10).padding(.vertical, 8)
                .background(active ? WonderPalette.saffron : Color.clear, in: RoundedRectangle(cornerRadius: 7))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private var quran: some View {
        let station = model.quranRadio
        let title = assistText("Quran Radio", "إذاعة القرآن الكريم")
        return Button { model.toggleQuranRadio() } label: {
            HStack(spacing: 6) {
                Circle().fill(station.failed ? .red : station.isConnected ? .green : station.isActive ? .orange : WonderPalette.brass.opacity(0.5)).frame(width: 7, height: 7)
                Text(title).font(.system(size: 13, weight: .semibold))
                Image(systemName: station.isActive ? "stop.fill" : "book.closed.fill")
            }
            .foregroundStyle(WonderPalette.cream)
            .padding(.horizontal, 10).padding(.vertical, 8)
            .background(WonderPalette.deep, in: RoundedRectangle(cornerRadius: 7))
            .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(WonderPalette.brass.opacity(0.85), lineWidth: 1) }
        }
        .buttonStyle(.plain)
        .help(station.status.isEmpty ? assistText("Listen live from Cairo", "استمع من القاهرة") : station.status)
        .accessibilityLabel(title)
        .accessibilityValue(station.status.isEmpty ? assistText("Stopped", "متوقفة") : station.status)
    }
}

/// A fabric-shaped, non-interactive curtain; it opens briefly when entering Home.
private struct WonderCurtainShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        var p = Path()
        p.move(to: .zero)
        p.addLine(to: CGPoint(x: w, y: 0))
        p.addQuadCurve(to: CGPoint(x: w * 0.55, y: h * 0.60), control: CGPoint(x: w * 0.98, y: h * 0.35))
        p.addQuadCurve(to: CGPoint(x: w * 0.85, y: h), control: CGPoint(x: w * 0.42, y: h * 0.84))
        p.addLine(to: CGPoint(x: 0, y: h))
        p.closeSubpath()
        return p
    }
}

private struct WonderCurtain: View {
    var body: some View {
        GeometryReader { g in
            let shape = WonderCurtainShape()
            ZStack {
                LinearGradient(colors: [WonderPalette.deep, WonderPalette.vermilion, WonderPalette.deep, WonderPalette.red, WonderPalette.deep],
                               startPoint: .leading, endPoint: .trailing)
                Canvas { context, size in
                    for i in 0..<9 {
                        let x = size.width * CGFloat(i) / 8
                        var fold = Path()
                        fold.move(to: CGPoint(x: x, y: 0))
                        fold.addQuadCurve(to: CGPoint(x: x * 0.8, y: size.height),
                                          control: CGPoint(x: x * 0.4, y: size.height * 0.63))
                        context.stroke(fold, with: .color(.black.opacity(0.18)), lineWidth: 1.2)
                    }
                }
                shape.stroke(WonderPalette.brass.opacity(0.9), lineWidth: 1.6)
            }
            .clipShape(shape)
            .frame(width: g.size.width, height: g.size.height)
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct WonderHomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var curtainOpen = false
    let onTab: (ItemType) -> Void
    let onRadio: () -> Void
    let onKids: () -> Void
    let onQuran: () -> Void

    private var featured: Item? { model.continueRow.first ?? model.recentlyAdded.first ?? model.results.first }
    private var movies: [Item] { model.results.filter { $0.type == .movie } }
    private var series: [Item] { model.results.filter { $0.type == .series } }
    private var live: [Item] { model.results.filter { $0.type == .live } }

    var body: some View {
        ScrollView {
            VStack(spacing: 19) {
                hero
                HStack(spacing: 13) {
                    WonderPortal(title: assistText("Quran", "القرآن"), asset: "quran", symbol: "book.closed.fill", action: onQuran)
                    WonderPortal(title: assistText("Kids", "أطفال"), asset: "kids", symbol: "theatermasks.fill", action: onKids)
                    if !model.profile.kids {
                        WonderPortal(title: assistText("Radio", "راديو"), asset: "radio", symbol: "radio.fill", action: onRadio)
                    }
                    WonderPortal(title: assistText("Live TV", "بث مباشر"), asset: "live", symbol: "tv.fill") { onTab(.live) }
                    WonderPortal(title: L("tab.series"), asset: "series", symbol: "tv") { onTab(.series) }
                    WonderPortal(title: L("tab.movies"), asset: "movie", symbol: "film.fill") { onTab(.movie) }
                }
                .padding(.horizontal, 16)
                .environment(\.layoutDirection, .leftToRight)
                WonderTrim()
                if !model.continueRow.isEmpty {
                    shelf(assistText("Continue watching", "كمّل فرجتك"), items: model.continueRow, resume: true)
                }
                if !model.recentlyAdded.isEmpty { shelf(L("recent.title"), items: model.recentlyAdded) }
                if let title = model.similarToTitle, !model.similarItems.isEmpty {
                    shelf(String(format: L("home.similarTo"), title), items: model.similarItems)
                }
                if let title = model.moreFromTitle, !model.moreFromItems.isEmpty {
                    shelf(String(format: L("home.moreFrom"), title), items: model.moreFromItems)
                }
                if !movies.isEmpty { shelf(L("tab.movies"), items: movies) }
                if !series.isEmpty { shelf(L("tab.series"), items: series) }
                if !live.isEmpty { shelf(L("tab.live"), items: live) }
                if featured == nil {
                    Text(model.syncing ? assistText("Loading library…", "جاري تجهيز المكتبة…") :
                         assistText("Choose a category to explore your library.", "اختار عدسة علشان تستكشف مكتبتك."))
                        .foregroundStyle(WonderPalette.cream.opacity(0.85)).padding(20)
                }
            }
            .padding(14)
            .frame(maxWidth: 1500)
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .background(WonderWood())
        .task { model.loadHomeRows() }
        .task {
            if reduceMotion { curtainOpen = true; return }
            try? await Task.sleep(for: .milliseconds(120))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.65)) { curtainOpen = true }
        }
    }

    private var hero: some View {
        ZStack(alignment: .trailing) {
            WonderImage(asset: "hero", fallback: "film.stack.fill")
            LinearGradient(colors: [.clear, .black.opacity(0.18), .black.opacity(0.82)],
                           startPoint: .leading, endPoint: .trailing)
            VStack(alignment: .trailing, spacing: 13) {
                Text(assistText("Tonight’s show", "سهرة الليلة"))
                    .font(.system(size: 35, weight: .heavy, design: .serif))
                    .foregroundStyle(WonderPalette.cream)
                    .lineLimit(1).minimumScaleFactor(0.65)
                if let item = featured {
                    Text(item.name).font(.title3.weight(.medium)).lineLimit(2)
                        .multilineTextAlignment(.trailing).foregroundStyle(WonderPalette.cream)
                    HStack(spacing: 10) {
                        if model.hasInfo(item) {
                            heroButton(assistText("Details", "التفاصيل"), symbol: "info.circle", primary: false) { model.openInfo = item }
                        }
                        heroButton(assistText("Watch now", "شاهد الآن"), symbol: "play.fill", primary: true) { model.play(item) }
                    }
                } else {
                    heroButton(assistText("Explore movies", "اكتشف الأفلام"), symbol: "film.fill", primary: true) { onTab(.movie) }
                }
            }
            .frame(maxWidth: 390, alignment: .trailing)
            .padding(.horizontal, 35)
            .padding(.vertical, 20)
        }
        .frame(height: 252)
        .environment(\.layoutDirection, .leftToRight)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay {
            GeometryReader { geo in
                HStack(spacing: 0) {
                    WonderCurtain().frame(width: curtainOpen ? 33 : geo.size.width * 0.55)
                    Spacer(minLength: 0)
                    WonderCurtain().scaleEffect(x: -1, y: 1).frame(width: curtainOpen ? 33 : geo.size.width * 0.55)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }.clipped().allowsHitTesting(false).accessibilityHidden(true)
        }
        .overlay(alignment: .top) { WonderTrim().padding(.horizontal, 3) }
        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(WonderPalette.brass, lineWidth: 2) }
        .shadow(color: .black.opacity(0.45), radius: 8, y: 4)
    }

    private func heroButton(_ title: String, symbol: String, primary: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol).font(.callout.weight(.bold))
                .foregroundStyle(primary ? WonderPalette.deep : WonderPalette.cream)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(primary ? WonderPalette.saffron : WonderPalette.deep.opacity(0.9), in: RoundedRectangle(cornerRadius: 7))
                .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(WonderPalette.brass, lineWidth: 1) }
        }.buttonStyle(.plain)
    }

    private func shelf(_ title: String, items: [Item], resume: Bool = false) -> some View {
        VStack(alignment: .trailing, spacing: 10) {
            Text(title).font(.title2.bold()).foregroundStyle(WonderPalette.cream)
                .frame(maxWidth: .infinity, alignment: .trailing).padding(.horizontal, 5)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 12) {
                    ForEach(items.prefix(18)) { item in
                        WonderShelfCard(item: item, resume: resume)
                    }
                }
                .padding(.vertical, 3).padding(.horizontal, 4)
            }
            .environment(\.layoutDirection, .rightToLeft)
        }
    }
}

private struct WonderShelfCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduce
    let item: Item
    let resume: Bool
    @State private var hover = false

    var body: some View {
        let wide = resume || item.type == .live
        Button {
            if resume { model.play(item) }
            else if model.hasInfo(item) { model.openInfo = item }
            else { model.play(item) }
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                Artwork(url: item.iconURL, symbol: item.type == .live ? "tv" : "film", fill: true)
                    .frame(width: wide ? 208 : 146, height: wide ? 114 : 200)
                    .clipped()
                    .overlay(alignment: .bottomTrailing) {
                        if model.isFavorite(item) { Image(systemName: "star.fill").foregroundStyle(WonderPalette.saffron).padding(7) }
                    }
                Text(item.name)
                    .font(.callout.weight(.semibold)).foregroundStyle(WonderPalette.cream)
                    .lineLimit(2, reservesSpace: true).padding(.horizontal, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if resume, let fraction = model.continueFraction(item) {
                    ProgressView(value: fraction).progressViewStyle(.linear).tint(WonderPalette.saffron)
                        .labelsHidden().padding(.horizontal, 8).padding(.bottom, 6)
                        .accessibilityLabel(assistText("Resume progress", "نسبة المشاهدة"))
                }
            }
            .padding(.bottom, 5)
            .frame(width: wide ? 208 : 146)
            .background(WonderPalette.deep)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(hover ? WonderPalette.saffron : WonderPalette.brass.opacity(0.45), lineWidth: 1) }
        }
        .buttonStyle(.plain)
        .scaleEffect(hover && !reduce ? 1.025 : 1)
        .onHover { hover = $0 }.animation(reduce ? nil : .easeOut(duration: 0.15), value: hover)
        .contextMenu {
            if model.hasInfo(item) { Button(L("info.details")) { model.openInfo = item } }
            if resume { Button(assistText("Remove from Continue watching", "إزالة من متابعة المشاهدة")) { model.hideFromContinueWatching(item) } }
            Button(model.isFavorite(item) ? L("fav.remove") : L("fav.add")) { model.toggleFavorite(item) }
            Button(model.isOnWatchlist(item) ? L("watch.remove") : L("watch.add")) { model.toggleWatchlist(item) }
        }
        .accessibilityLabel(item.name)
    }
}

/// Vintage radio decoration with a truthful needle driven by the actual volume.
struct WonderRadioDial: View {
    let volume: Double
    var body: some View {
        HStack(spacing: 14) {
            WonderImage(asset: "radio", fallback: "radio.fill")
                .frame(width: 98, height: 58).clipShape(RoundedRectangle(cornerRadius: 7))
            VStack(alignment: .leading, spacing: 5) {
                Text(assistText("Volume", "مستوى الصوت") + "  " + String(Int(volume)) + "%")
                    .font(.caption.weight(.semibold)).foregroundStyle(WonderPalette.cream)
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 3).fill(WonderPalette.darkGold)
                        Canvas { context, size in
                            for i in 0...20 {
                                let x = CGFloat(i) / 20 * size.width
                                var p = Path()
                                p.move(to: CGPoint(x: x, y: size.height - 3))
                                p.addLine(to: CGPoint(x: x, y: i.isMultiple(of: 5) ? 4 : 10))
                                context.stroke(p, with: .color(WonderPalette.cream.opacity(0.8)), lineWidth: i.isMultiple(of: 5) ? 1.6 : 0.7)
                            }
                        }
                        Rectangle().fill(WonderPalette.saffron).frame(width: 3)
                            .offset(x: min(max(0, geo.size.width - 3), max(0, (geo.size.width - 3) * CGFloat(volume / 100))))
                    }
                }
                .frame(height: 24)
            }
        }
        .padding(9)
        .background(WonderPalette.deep, in: RoundedRectangle(cornerRadius: 9))
        .overlay { RoundedRectangle(cornerRadius: 9).strokeBorder(WonderPalette.brass, lineWidth: 1) }
        .accessibilityHidden(true) // the existing accessible volume slider controls this value
    }
}

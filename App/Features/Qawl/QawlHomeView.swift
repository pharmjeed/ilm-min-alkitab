import SwiftUI

/// /qawl — arranged like the names and sunan homes (owner 2026-12-01): the hero (lead line, search, «تصفّح الأحوال» /
/// «اسأل عن موقفك»), then «بماذا تشعر الآن؟» — the feeling categories as a swipeable rail of numbered cards whose state
/// chips open the state directly — with «أو ابدأ من موقفك»: the moment / place categories as tiles, then the method.
struct QawlHomeView: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let t = Theme(scheme)
        QawlLoader(key: "index", load: qawlIndex) { ix in
            QawlHomeContent(ix: ix)
        }
        .sunanScreen(QawlText.title, t)
    }
}

extension QawlText {
    /// Categories that name a moment, a place or a kind of speech rather than a feeling (في يومي وليلتي، في عبادتي،
    /// مع الناس، أدعو إلى الله وأحاور، لا تقل…): shown as the «أو ابدأ من موقفك» tiles; every other one is a feeling card.
    static func isTopic(_ title: String) -> Bool {
        ["في ", "مع ", "لا تقل", "أدعو إلى الله"].contains { title.hasPrefix($0) }
    }
}

private struct QawlHomeContent: View {
    @Environment(\.colorScheme) private var scheme
    let ix: QawlIndexData

    var body: some View {
        let t = Theme(scheme)
        let feel = ix.cats.filter { !QawlText.isTopic($0.title) }
        let topics = ix.cats.filter { QawlText.isTopic($0.title) }
        ScrollViewReader { proxy in
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HiddenSectionEntry(section: .qawl, bottom: 16)   // the super admin only
                QawlHero(stats: ix.index.stats)
                QawlFeelEntry(ix: ix, feel: feel, topics: topics).padding(.top, 24).id("feel")
                QawlLink(.method) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline) {
                            Text("المنهج والحدود").font(AppFont.serif(20)).foregroundStyle(t.gold)
                            Spacer(minLength: 8)
                            Text("←").font(AppFont.sans(12)).foregroundStyle(t.gold)
                        }
                        Text("كيف جُمعت هذه الأقوال، وما الذي يدخل فيها وما لا يدخل.")
                            .font(AppFont.sans(14)).foregroundStyle(t.muted).lineSpacing(7)
                    }
                    .multilineTextAlignment(.leading)
                    .sunanRow(t, h: 20, v: 16)
                }
                .padding(.top, 32)
            }
            .padding(16).padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.immediately)
        .task {
            // CI `qawlfeel`: the home at «بماذا تشعر الآن؟»
            guard Route.arg == "qawlfeel" else { return }
            try? await Task.sleep(nanoseconds: 700_000_000)
            proxy.scrollTo("feel", anchor: .top)
        }
        }
    }
}

/// The section's hero, as the sunan / names one: mark, lead line, the count, the search with its glass, two gold buttons,
/// the large faint mark behind.
private struct QawlHero: View {
    @Environment(\.colorScheme) private var scheme
    @EnvironmentObject private var nav: AppNav
    let stats: QawlStats
    @State private var query = ""

    var body: some View {
        let t = Theme(scheme)
        VStack(spacing: 0) {
            Image(systemName: "text.bubble").font(.system(size: 40, weight: .light)).foregroundStyle(t.gold)
                .padding(.bottom, 20)
            Text(QawlText.lead).font(AppFont.serif(24)).foregroundStyle(t.cream).lineSpacing(6)
                .fixedSize(horizontal: false, vertical: true)
            Text("\(QawlText.count(stats.cards, QawlText.sayings)) في \(QawlText.count(stats.states, Arabic.situations))")
                .font(AppFont.sans(14)).foregroundStyle(t.muted)
                .padding(.top, 10)
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(t.muted)
                TextField("", text: $query, prompt: Text("ابحث عن حال أو موقف: خوف، سفر، مسجد…").foregroundColor(t.muted))
                    .font(AppFont.sans(16)).foregroundStyle(t.cream)
                    .submitLabel(.search)
                    .onSubmit { nav.openQawl(.all(query: trimmed)) }
                    .onChange(of: query) { _, v in if v.count > 120 { query = String(v.prefix(120)) } }
            }
            .padding(.horizontal, 16).frame(minHeight: 52)
            .background(t.bg.opacity(0.4), in: Capsule())
            .overlay(Capsule().stroke(t.line, lineWidth: 1))
            .padding(.top, 28)
            HStack(spacing: 12) {
                Button { nav.openQawl(.all(query: trimmed)) } label: { Text("تصفّح الأحوال") }.buttonStyle(PrimaryPill())
                Button { nav.openQawl(.ask(question: trimmed)) } label: { Text("اسأل عن موقفك") }.buttonStyle(PrimaryPill())
            }
            .padding(.top, 24)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 20).padding(.vertical, 44)
        .frame(maxWidth: .infinity)
        .background(alignment: .topTrailing) {
            BrandMark(color: t.gold)
                .frame(width: 420, height: 420)
                .opacity(0.06)
                .offset(x: 120, y: -120)
        }
        .clipped()
        .background(t.surface, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(t.line, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private var trimmed: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
}

/// «بماذا تشعر الآن؟» the way «ماذا تشعر الآن؟» / «ماذا تحتاج الآن؟» are shown: the question in a card, the feeling
/// categories as a rail to swipe sideways with dots under it, then «أو ابدأ من موقفك» and the topic tiles.
private struct QawlFeelEntry: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.horizontalSizeClass) private var hSize
    let ix: QawlIndexData
    let feel: [QawlCat]
    let topics: [QawlCat]
    @State private var active: Int?

    var body: some View {
        let t = Theme(scheme)
        VStack(spacing: 0) {
            Text("بماذا تشعر الآن؟")
                .font(AppFont.serif(32)).foregroundStyle(t.cream)
                .multilineTextAlignment(.center)
            Text("اختر حالك، ونصل بك إلى ما تقوله فيها من الكتاب والسنة")
                .font(AppFont.sans(14)).foregroundStyle(t.muted)
                .multilineTextAlignment(.center).padding(.top, 8)
            if !feel.isEmpty {
                VStack(spacing: 16) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .top, spacing: 12) {
                            ForEach(Array(feel.enumerated()), id: \.element.id) { i, c in
                                QawlCatCard(ix: ix, cat: c, n: i + 1)
                                    .containerRelativeFrame(.horizontal) { w, _ in carouselCardWidth(w, regular: hSize == .regular) }
                                    .frame(maxHeight: .infinity)
                                    .rtlRailItem()
                                    .id(c.id)
                            }
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        .scrollTargetLayout()
                        .padding(.vertical, 4)
                    }
                    .scrollTargetBehavior(.viewAligned)
                    .scrollPosition(id: $active)
                    .padding(.horizontal, -20)
                    .contentMargins(.horizontal, 20, for: .scrollContent)
                    .rtlRail()

                    HStack(spacing: 6) {
                        ForEach(feel) { c in
                            let on = (active ?? feel.first?.id) == c.id
                            Capsule()
                                .fill(on ? t.gold : t.line)
                                .frame(width: on ? 20 : 6, height: 6)
                                .onTapGesture { withAnimation { active = c.id } }
                        }
                    }
                    .animation(.easeOut(duration: 0.2), value: active)
                }
                .padding(.top, 24)
            }
            if !topics.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 12) {
                        Rectangle().fill(t.line).frame(height: 1)
                        Text("أو ابدأ من موقفك").font(AppFont.sans(12.5)).foregroundStyle(t.muted).fixedSize()
                        Rectangle().fill(t.line).frame(height: 1)
                    }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 280), spacing: 12, alignment: .top)], spacing: 12) {
                        ForEach(topics) { c in
                            QawlLink(.cat(c.id)) { QawlTopicTile(ix: ix, cat: c) }
                        }
                    }
                    .padding(.top, 12)
                }
                .padding(.top, 28)
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 28)
        .frame(maxWidth: .infinity)
        .background(t.surface, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(t.line, lineWidth: 1))
    }
}

/// One feeling category: its number, title, its first states as chips (each opens the state), «N حالات · افتح ←»
/// (like a door of «ماذا تشعر الآن؟», with the gold edge at its end). The card itself opens the category.
private struct QawlCatCard: View {
    @Environment(\.colorScheme) private var scheme
    @EnvironmentObject private var nav: AppNav
    let ix: QawlIndexData
    let cat: QawlCat
    let n: Int

    private static let chips = 3

    var body: some View {
        let t = Theme(scheme)
        let states = ix.states(of: cat)
        let more = states.count - Self.chips
        VStack(alignment: .leading, spacing: 12) {
            Text("\(n)").font(AppFont.sans(16)).foregroundStyle(t.gold)
                .frame(width: 36, height: 36)
                .overlay(Circle().stroke(t.line, lineWidth: 1))
            Text(cat.title).font(AppFont.serif(26)).foregroundStyle(t.cream).lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
            FlowLayout(spacing: 6, lineSpacing: 6) {
                ForEach(states.prefix(Self.chips)) { s in
                    Button { nav.openQawl(.state(s.id)) } label: {
                        Text(s.title)
                            .font(AppFont.sans(13)).foregroundStyle(t.gold.opacity(0.9))
                            .multilineTextAlignment(.leading)
                            .padding(.horizontal, 10).padding(.vertical, 4)
                            .background(t.gold.opacity(0.05), in: Capsule())
                            .overlay(Capsule().stroke(t.gold.opacity(0.3), lineWidth: 1))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
                if more > 0 {
                    Text("+\(Num.fmt(more))").font(AppFont.sans(13)).foregroundStyle(t.muted)
                        .padding(.vertical, 4)
                }
            }
            Spacer(minLength: 0)
            VStack(spacing: 12) {
                Rectangle().fill(t.line).frame(height: 1)
                HStack {
                    Text(QawlText.count(states.count, Arabic.situations))
                    Spacer()
                    Text("افتح ←")
                }
                .font(AppFont.sans(14)).foregroundStyle(t.gold)
            }
        }
        .multilineTextAlignment(.leading)
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(t.surface, in: RoundedRectangle(cornerRadius: 16))
        .overlay(alignment: .trailing) {
            LinearGradient(colors: [t.gold, t.gold.opacity(0)], startPoint: .top, endPoint: .bottom)
                .frame(width: 3)
                .clipShape(RoundedRectangle(cornerRadius: 1.5))
        }
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(t.gold.opacity(0.35), lineWidth: 1))
        .contentShape(RoundedRectangle(cornerRadius: 16))
        .onTapGesture { nav.openQawl(.cat(cat.id)) }
        .accessibilityAddTraits(.isButton)
    }
}

/// One «أو ابدأ من موقفك» tile (like «ما بأنفسهم»): the category, its first states, its counts.
private struct QawlTopicTile: View {
    @Environment(\.colorScheme) private var scheme
    let ix: QawlIndexData
    let cat: QawlCat

    var body: some View {
        let t = Theme(scheme)
        let states = ix.states(of: cat)
        let cards = states.reduce(0) { $0 + $1.counts.cards }
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(cat.title).font(AppFont.serif(22)).foregroundStyle(t.gold)
                    .lineLimit(1).minimumScaleFactor(0.75)
                Spacer(minLength: 8)
                Text("افتح ←").font(AppFont.sans(12.5)).foregroundStyle(t.gold).fixedSize()
            }
            Text(states.prefix(3).map(\.title).joined(separator: " · "))
                .font(AppFont.sans(14)).foregroundStyle(t.cream.opacity(0.9)).lineSpacing(5)
                .lineLimit(2, reservesSpace: true)
            Text("\(QawlText.count(states.count, Arabic.situations)) · \(QawlText.count(cards, QawlText.sayings))")
                .font(AppFont.sans(12.5)).foregroundStyle(t.muted)
                .padding(.top, 2)
        }
        .multilineTextAlignment(.leading)
        .padding(.horizontal, 20).padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(t.gold.opacity(0.05), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(t.gold.opacity(0.45), lineWidth: 1))
        .contentShape(RoundedRectangle(cornerRadius: 12))
    }
}

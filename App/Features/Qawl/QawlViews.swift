import SwiftUI

// Screens of «ماذا أقول؟» — ports of the website's app/qawl/** and components/qawl/QawlParts.tsx,
// in the style of the sunan screens. No read-aloud here: the phone's speech must never read the Quran.

// MARK: - Loading

/// Loads a value (downloading what is missing), then shows the content; a calm wait meanwhile and,
/// on failure, the reason in Arabic with «حاول مرة أخرى».
struct QawlLoader<Value, Inner: View>: View {
    @Environment(\.colorScheme) private var scheme
    let key: String
    let load: () async throws -> Value
    let content: (Value) -> Inner
    @State private var value: Value?
    @State private var loadedKey: String?
    @State private var error: QawlError?
    @State private var attempt = 0

    init(key: String, load: @escaping () async throws -> Value, @ViewBuilder content: @escaping (Value) -> Inner) {
        self.key = key
        self.load = load
        self.content = content
    }

    var body: some View {
        let t = Theme(scheme)
        Group {
            if let value, loadedKey == key {
                content(value)
            } else if let error {
                VStack(spacing: 14) {
                    Image(systemName: error.canRetry ? "wifi.exclamationmark" : "exclamationmark.circle")
                        .font(.system(size: 28)).foregroundStyle(t.gold)
                    Text(error.message).font(AppFont.sans(16)).foregroundStyle(t.cream.opacity(0.9))
                        .multilineTextAlignment(.center).lineSpacing(6)
                    if error.canRetry {
                        Button("حاول مرة أخرى") {
                            self.error = nil
                            attempt += 1
                        }
                        .buttonStyle(PrimaryPill(compact: true))
                    }
                }
                .padding(24)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ProgressView { Text("جارٍ تحميل الأقوال…").font(AppFont.sans(15)).foregroundStyle(t.muted) }
                    .tint(t.gold)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .task(id: "\(key)#\(attempt)") {
            if loadedKey == key, value != nil { return }
            do {
                let v = try await load()
                value = v
                loadedKey = key
                error = nil
            } catch is CancellationError {
                // the page went away
            } catch {
                self.error = (error as? QawlError) ?? .network
            }
        }
    }
}

private func qawlIndex() async throws -> QawlIndexData { try await QawlStore.shared.index() }

// MARK: - Parts (components/qawl/QawlParts.tsx)

/// «النص كاملاً» verbatim; the saying itself (red in the workbook) in gold. Quran text between ﴿ ﴾, hadith between « » (owner 2026-11-29, as elsewhere in the app).
struct QawlSayingText: View {
    @Environment(\.colorScheme) private var scheme
    let item: QawlItem
    var size: CGFloat = 20
    var body: some View {
        let t = Theme(scheme)
        let segs = item.text.map { QawlText.wordAlignedSegs($0) } ?? [.saying(item.say)]
        var all = AttributedString()
        all += AttributedString(item.isQuran ? "﴿" : "«")
        for s in segs {
            var a = AttributedString(s.text)
            if s.isSaying { a.foregroundColor = t.gold }
            all += a
        }
        all += AttributedString(item.isQuran ? "﴾" : "»")
        return Text(all)
            .font(AppFont.amiri(size))
            .foregroundStyle(t.cream)
            .lineSpacing(size * 0.55)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct QawlLegend: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let t = Theme(scheme)
        var a = AttributedString("القول بالذهبي")
        a.foregroundColor = t.gold
        return Text(AttributedString("في النص الكامل: ") + a)
            .font(AppFont.sans(12)).foregroundStyle(t.muted)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Labelled small facts of a saying: when, its fruit.
struct QawlFacts: View {
    @Environment(\.colorScheme) private var scheme
    let item: QawlItem
    var size: CGFloat = 14
    var body: some View {
        let t = Theme(scheme)
        let when = item.when.flatMap { $0.isEmpty ? nil : $0 }
        let fruit = item.fruit.flatMap { $0.isEmpty ? nil : $0 }
        let why = item.why.flatMap { $0.isEmpty ? nil : $0 }
        // a forbidden saying («نهي عن قول») has a consequence, not a fruit (owner 2026-11-29)
        let forbidden = item.kind?.hasPrefix("نهي") ?? false
        if when != nil || fruit != nil || why != nil {
            VStack(alignment: .leading, spacing: 4) {
                if let why { row(t, "لماذا يُقال:", why, t.cream.opacity(0.9)) }
                if let when { row(t, "متى يُقال:", when, t.cream.opacity(0.9)) }
                if let fruit { row(t, forbidden ? "عاقبته:" : "ثمرته:", fruit, forbidden ? t.neg : t.result) }
            }
            .padding(.top, 8)
        }
    }

    private func row(_ t: Theme, _ k: String, _ v: String, _ color: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(k).foregroundStyle(t.muted).fixedSize()
            Text(v).foregroundStyle(color).frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(AppFont.sans(size)).lineSpacing(6)
        .multilineTextAlignment(.leading)
    }
}

/// One saying in a state's list: the words to say, when, its fruit, its source.
struct QawlCardView: View {
    @Environment(\.colorScheme) private var scheme
    let item: QawlItem
    let n: Int
    var body: some View {
        let t = Theme(scheme)
        let similar = item.similar?.count ?? 0
        VStack(alignment: .leading, spacing: 0) {
            Text("\(n)").font(AppFont.sans(12)).foregroundStyle(t.muted).padding(.bottom, 4)
            Text(QawlText.shown(item)).font(AppFont.amiri(21)).foregroundStyle(t.gold).lineSpacing(10)
                .frame(maxWidth: .infinity, alignment: .leading)
            QawlFacts(item: item)
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(QawlText.sourceLine(item)).foregroundStyle(t.muted)
                Spacer(minLength: 0)
                if similar > 0 { Text("+\(Num.fmt(similar)) بمعناه").foregroundStyle(t.gold).fixedSize() }
            }
            .font(AppFont.sans(12))
            .padding(.top, 8)
        }
        .multilineTextAlignment(.leading)
        .sunanRow(t, h: 16, v: 16)
        .hiddenMark(HiddenStore.shared.isHidden(saying: item.fp))   // the super admin's mark
    }
}

/// Where the text comes from, and how it was read.
struct QawlSourceBlock: View {
    @Environment(\.colorScheme) private var scheme
    let item: QawlItem
    var body: some View {
        let t = Theme(scheme)
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(QawlText.sourceRows(item).enumerated()), id: \.offset) { _, r in
                row(t, r.0) { Text(r.1).foregroundStyle(t.cream.opacity(0.9)) }
            }
            if let s = item.link, let url = URL(string: s) {
                row(t, "في الدرر السنية") {
                    Link(destination: url) {
                        Text("افتح الحديث \(SunanText.outArrow)").foregroundStyle(t.gold).underline(color: t.gold.opacity(0.4))
                    }
                }
            }
        }
        .font(AppFont.sans(14)).lineSpacing(5)
        .multilineTextAlignment(.leading)
        .padding(.top, 12)
    }

    private func row<V: View>(_ t: Theme, _ k: String, @ViewBuilder _ v: () -> V) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(k).foregroundStyle(t.muted)
            v().frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - /qawl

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

private struct QawlHomeContent: View {
    @Environment(\.colorScheme) private var scheme
    let ix: QawlIndexData
    var body: some View {
        let t = Theme(scheme)
        let st = ix.index.stats
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HiddenSectionEntry(section: .qawl)   // the super admin only
                // the screen title already says «ماذا أقول؟»: one lead line and the count (owner 2026-11-30: no repeats)
                VStack(spacing: 6) {
                    Text(QawlText.lead).font(AppFont.sans(16)).foregroundStyle(t.cream.opacity(0.9)).lineSpacing(7)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("\(QawlText.count(st.cards, QawlText.sayings)) في \(QawlText.count(st.cats, SunanText.categories))")
                        .font(AppFont.sans(14)).foregroundStyle(t.muted)
                    QawlLink(.method) {
                        Text("كيف جُمعت هذه الأقوال وحدودها ←").font(AppFont.sans(14)).foregroundStyle(t.gold)
                    }
                    .padding(.top, 6)
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .sunanHeader(t, padding: 22)

                HStack(spacing: 0) {
                    Text("بماذا تشعر؟ وما حالك؟").font(AppFont.serif(24)).foregroundStyle(t.cream)
                    Spacer(minLength: 0)
                }
                .padding(.top, 4)
                LazyVStack(spacing: 12) {
                    ForEach(ix.cats) { c in
                        catBox(t, c)
                    }
                }
            }
            .padding(16).padding(.bottom, 24)
        }
    }

    /// A main category only (owner 2026-11-29): its states open on the category screen.
    private func catBox(_ t: Theme, _ c: QawlCat) -> some View {
        let cards = ix.states(of: c).reduce(0) { $0 + $1.counts.cards }
        return QawlLink(.cat(c.id)) {
            VStack(alignment: .leading, spacing: 12) {
                // an HStack with a Spacer takes the screen's width; a bare long title inside a link would widen the page
                HStack(spacing: 0) {
                    Text(c.title).font(AppFont.serif(24)).foregroundStyle(t.cream).lineSpacing(4)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                Rectangle().fill(t.line).frame(height: 1)
                HStack(spacing: 8) {
                    Text("\(QawlText.count(c.stateIds.count, Arabic.situations)) · \(QawlText.count(cards, QawlText.sayings))")
                        .font(AppFont.sans(14)).foregroundStyle(t.gold)
                    Spacer(minLength: 4)
                    Text("افتح ←").font(AppFont.sans(14)).foregroundStyle(t.gold)
                }
            }
            .multilineTextAlignment(.leading)
            .padding(.horizontal, 20).padding(.vertical, 18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(t.surface, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(t.gold.opacity(0.35), lineWidth: 1))
            .contentShape(Rectangle())
        }
    }
}

// MARK: - /qawl/<cat>

struct QawlCatView: View {
    @Environment(\.colorScheme) private var scheme
    let catId: Int
    var body: some View {
        let t = Theme(scheme)
        QawlLoader(key: "index", load: qawlIndex) { ix in
            if let cat = ix.cat(catId) {
                QawlCatContent(ix: ix, cat: cat)
            }
        }
        .sunanScreen(QawlText.title, t)
    }
}

private struct QawlCatContent: View {
    @Environment(\.colorScheme) private var scheme
    let ix: QawlIndexData
    let cat: QawlCat
    var body: some View {
        let t = Theme(scheme)
        let states = ix.states(of: cat)
        let total = states.reduce(0) { $0 + $1.counts.cards }
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(QawlText.title).font(AppFont.sans(14)).foregroundStyle(t.gold)
                    Text(cat.title).font(AppFont.serif(30)).foregroundStyle(t.cream).lineSpacing(4)
                    Text("\(QawlText.count(total, QawlText.sayings)) في \(QawlText.count(states.count, Arabic.situations)). اختر حالك:")
                        .font(AppFont.sans(16)).foregroundStyle(t.cream.opacity(0.9))
                        .padding(.top, 8)
                }
                .multilineTextAlignment(.leading)
                .sunanHeader(t, gold: true)

                LazyVStack(spacing: 8) {
                    ForEach(states) { s in
                        QawlLink(.state(s.id)) {
                            HStack(alignment: .firstTextBaseline, spacing: 12) {
                                Text(s.title).font(AppFont.serif(20, .medium)).foregroundStyle(t.cream).lineSpacing(4)
                                Spacer(minLength: 4)
                                Text("\(QawlText.count(s.counts.cards, QawlText.sayings)) ←").font(AppFont.sans(14)).foregroundStyle(t.gold).fixedSize()
                            }
                            .multilineTextAlignment(.leading)
                            .sunanRow(t, v: 16)
                        }
                    }
                }
                .padding(.top, 16)
            }
            .padding(16).padding(.bottom, 24)
        }
    }
}

// MARK: - /qawl/<cat>/<state>

struct QawlStateView: View {
    @Environment(\.colorScheme) private var scheme
    let stateId: Int
    var body: some View {
        let t = Theme(scheme)
        QawlLoader(key: "state-\(stateId)", load: { try await QawlStore.shared.stateData(stateId) }) { d in
            QawlStateContent(data: d)
        }
        .sunanScreen(QawlText.title, t)
    }
}

private struct QawlStateContent: View {
    @Environment(\.colorScheme) private var scheme
    @EnvironmentObject private var nav: AppNav
    @State private var ix: QawlIndexData?
    let data: QawlStateData

    var body: some View {
        let t = Theme(scheme)
        let state = data.state
        let cat = ix?.cat(state.catId)
        let cards = data.cards.filter { !HiddenStore.shared.conceals(saying: $0.fp) }   // hidden by the owner
        let quran = cards.filter(\.isQuran)
        let sunnah = cards.filter { !$0.isQuran }
        let parts = [quran.isEmpty ? nil : "\(Num.fmt(quran.count)) من القرآن", sunnah.isEmpty ? nil : "\(Num.fmt(sunnah.count)) من السنة"]
            .compactMap { $0 }
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let cat {
                    CrumbsView(trail: [.qawlHome, Crumb.qawl(cat.title, .cat(cat.id))], current: state.title)
                        .padding(.bottom, 16)
                }
                VStack(alignment: .leading, spacing: 4) {
                    if let cat { Text(cat.title).font(AppFont.sans(14)).foregroundStyle(t.gold) }
                    Text(state.title).font(AppFont.serif(30)).foregroundStyle(t.cream).lineSpacing(4)
                    Text("\(QawlText.count(state.counts.cards, QawlText.sayings))\(parts.count > 1 ? " (\(parts.joined(separator: " و")))" : ""). القول المكرر بروايات متقاربة جُمع في بطاقة واحدة، ورواياته داخلها.")
                        .font(AppFont.sans(16)).foregroundStyle(t.cream.opacity(0.9)).lineSpacing(6)
                        .padding(.top, 8)
                }
                .multilineTextAlignment(.leading)
                .sunanHeader(t, gold: true)

                if !quran.isEmpty { group(t, "من القرآن", quran, first: 1) }
                if !sunnah.isEmpty { group(t, "من السنة", sunnah, first: quran.count + 1) }

                if let cat {
                    SunanBackLink(text: "→ بقية الأحوال في «\(cat.title)»") { nav.openQawl(.cat(cat.id)) }
                        .padding(.top, 32)
                }
            }
            .padding(16).padding(.bottom, 24)
        }
        .task { ix = try? await QawlStore.shared.index() }
    }

    private func group(_ t: Theme, _ title: String, _ list: [QawlItem], first: Int) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SunanHeading(text: title, size: 24)
            LazyVStack(spacing: 12) {
                ForEach(Array(list.enumerated()), id: \.element.id) { i, it in
                    QawlLink(.say(fp: it.fp, stateId: it.stateId)) { QawlCardView(item: it, n: first + i) }
                }
            }
        }
        .padding(.top, 24)
    }
}

// MARK: - /qawl/say/<fp>

struct QawlSayingView: View {
    @Environment(\.colorScheme) private var scheme
    let fp: String
    let stateId: Int
    var body: some View {
        let t = Theme(scheme)
        Group {
            if HiddenStore.shared.conceals(saying: fp) {
                HiddenNotice()   // hidden from everyone by the owner
            } else {
                QawlLoader(key: "say-\(fp)", load: { try await QawlStore.shared.saying(fp: fp, stateId: stateId) }) { v in
                    QawlSayingContent(view: v)
                }
            }
        }
        .sunanScreen(QawlText.title, t)
    }
}

private struct QawlSayingContent: View {
    @Environment(\.colorScheme) private var scheme
    @EnvironmentObject private var nav: AppNav
    @State private var ix: QawlIndexData?
    let view: QawlSayingData

    var body: some View {
        let t = Theme(scheme)
        let item = view.item
        let state = view.state
        let cat = ix?.cat(state.catId)
        let members = view.members.filter { !HiddenStore.shared.conceals(saying: $0.fp) }
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if let cat {
                        CrumbsView(trail: [.qawlHome, Crumb.qawl(cat.title, .cat(cat.id)), Crumb.qawl(state.title, .state(state.id))],
                                   current: "القول")
                            .padding(.bottom, 16)
                    }
                    HiddenBanner(hidden: HiddenStore.shared.isHidden(saying: item.fp))

                    if let rep = view.rep, !HiddenStore.shared.conceals(saying: rep.fp) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("هذه رواية من روايات قولٍ واحد جُمعت في بطاقة:").foregroundStyle(t.cream.opacity(0.9))
                            QawlLink(.say(fp: rep.fp, stateId: rep.stateId)) {
                                Text("افتح البطاقة الجامعة ←").foregroundStyle(t.gold).underline(color: t.gold.opacity(0.4))
                            }
                        }
                        .font(AppFont.sans(14)).lineSpacing(6)
                        .multilineTextAlignment(.leading)
                        .sunanRow(t)
                        .padding(.bottom, 12)
                    }

                    VStack(alignment: .leading, spacing: 0) {
                        Text(state.title).font(AppFont.sans(14)).foregroundStyle(t.gold)
                        Text(QawlText.shown(item)).font(AppFont.amiri(26)).foregroundStyle(t.gold).lineSpacing(13)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, 8)
                        QawlFacts(item: item, size: 15)

                        SunanHeading(text: item.isQuran ? "الآية" : "نص الحديث", size: 21).padding(.top, 24)
                        QawlSayingText(item: item).padding(.top, 8)
                        QawlLegend().padding(.top, 6)
                        QawlSourceBlock(item: item)
                        // super admin only: hide this saying from everyone, or show it again (he stays on the page)
                        HidePill(section: .qawl, key: item.fp, label: QawlText.shown(item), hint: state.id).padding(.top, 12)
                    }
                    .multilineTextAlignment(.leading)
                    .sunanHeader(t, gold: true)

                    if !members.isEmpty {
                        SunanHeading(text: "رواياته الأخرى بمعناه (\(Num.fmt(members.count)))", size: 22)
                            .padding(.top, 32).id("members")
                        Text("القول نفسه في نصوص أخرى، وقد تذكر ثمرة أو مناسبة غير المذكورة أعلاه.")
                            .font(AppFont.sans(14)).foregroundStyle(t.muted).lineSpacing(6)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, 4)
                        LazyVStack(spacing: 12) {
                            ForEach(members) { m in QawlMemberRow(item: m, open: Route.qawlOpenMembers) }
                        }
                        .padding(.top, 12)
                    }

                    SunanBackLink(text: "→ بقية أقوال «\(state.title)»") { nav.openQawl(.state(state.id)) }
                        .padding(.top, 32)
                }
                .padding(16).padding(.bottom, 24)
            }
            .task {
                ix = try? await QawlStore.shared.index()
                guard Route.qawlOpenMembers, !members.isEmpty else { return }
                try? await Task.sleep(nanoseconds: 700_000_000)
                proxy.scrollTo("members", anchor: .top)
            }
        }
    }
}

/// One «بمعناه» member: the saying and its facts; the full text and its source when opened.
private struct QawlMemberRow: View {
    @Environment(\.colorScheme) private var scheme
    let item: QawlItem
    @State private var open: Bool

    init(item: QawlItem, open: Bool = false) {
        self.item = item
        _open = State(initialValue: open)
    }

    var body: some View {
        let t = Theme(scheme)
        VStack(alignment: .leading, spacing: 0) {
            Button { withAnimation(.easeInOut(duration: 0.2)) { open.toggle() } } label: {
                VStack(alignment: .leading, spacing: 0) {
                    Text(QawlText.shown(item)).font(AppFont.amiri(20)).foregroundStyle(t.gold).lineSpacing(9)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    QawlFacts(item: item)
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text([item.ref, item.grade].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                            .foregroundStyle(t.muted)
                        Spacer(minLength: 0)
                        if !open { Text("النص كاملًا ▾").foregroundStyle(t.gold).fixedSize() }
                    }
                    .font(AppFont.sans(12))
                    .padding(.top, 6)
                }
                .multilineTextAlignment(.leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if open {
                VStack(alignment: .leading, spacing: 0) {
                    Rectangle().fill(t.line).frame(height: 1).padding(.bottom, 12)
                    QawlSayingText(item: item)
                    QawlSourceBlock(item: item)
                }
                .padding(.top, 12)
            }
        }
        .sunanRow(t, border: open ? t.gold.opacity(0.5) : t.line, h: 16, v: 16)
        .hiddenMark(HiddenStore.shared.isHidden(saying: item.fp))   // the super admin's mark
    }
}

// MARK: - /qawl/method

struct QawlMethodView: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let t = Theme(scheme)
        QawlLoader(key: "index", load: qawlIndex) { ix in
            QawlMethodContent(lines: Array(ix.index.guide.dropFirst(2)))   // the first two: the workbook's title and subtitle
        }
        .sunanScreen("المنهج والحدود", t)
    }
}

private struct QawlMethodContent: View {
    @Environment(\.colorScheme) private var scheme
    let lines: [String]
    var body: some View {
        let t = Theme(scheme)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("المنهج والحدود").font(AppFont.sans(14)).foregroundStyle(t.gold)
                    Text("كيف جُمعت هذه الأقوال").font(AppFont.serif(30)).foregroundStyle(t.cream).lineSpacing(4)
                }
                .multilineTextAlignment(.leading)
                .sunanHeader(t)

                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { i, line in
                        if QawlText.isHeading(line) {
                            SunanHeading(text: line, size: 22, color: t.gold).padding(.top, i == 0 ? 0 : 24)
                        } else {
                            Text(line).font(AppFont.sans(16)).foregroundStyle(t.cream.opacity(0.9)).lineSpacing(8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.top, 12)
                        }
                    }
                }
                .multilineTextAlignment(.leading)
                .sunanHeader(t)
                .padding(.top, 16)
            }
            .padding(16).padding(.bottom, 24)
        }
    }
}

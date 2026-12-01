import SwiftUI

// «كل الأحوال» of «ماذا أقول؟» (like «كل السنن» / «كل الأسماء»): every state under its numbered category, and the
// in-section word search over the state and category titles.

extension QawlIndexData {
    private func hay(_ s: QawlState) -> (title: String, cat: String) {
        (Arabic.normalize(s.title), Arabic.normalize(cat(s.catId)?.title ?? ""))
    }

    /// A word matches with or without its article («الخوف» finds «خوف»).
    private static func has(_ h: String, _ w: String) -> Bool {
        if h.range(of: w, options: .literal) != nil { return true }
        if w.hasPrefix("ال"), w.count > 4 { return h.range(of: String(w.dropFirst(2)), options: .literal) != nil }
        return false
    }

    /// States whose title (or category title) contains every word of the query; title hits first, then sheet order.
    func search(_ q: String) -> [QawlState] {
        let words = SunanRepo.searchWords(q)
        guard !words.isEmpty else { return [] }
        var hits: [(QawlState, Int, Int)] = []
        for (i, s) in index.states.enumerated() {
            let h = hay(s)
            guard words.allSatisfy({ Self.has(h.title, $0) || Self.has(h.cat, $0) }) else { continue }
            hits.append((s, words.filter { Self.has(h.title, $0) }.count, i))
        }
        return hits.sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.2 < $1.2 }.map(\.0)
    }

    private static let stop: Set<String> = ["انا", "اني", "عندي", "علي", "الى", "الي", "على", "من", "في", "عن", "او", "ما", "ماذا",
                                            "اقول", "اريد", "ابي", "كيف", "هل", "لما", "اذا", "حين", "عند", "مع", "لا", "قد"]

    /// The closest one or two states by shared words — the app's stand-in when the platform cannot be asked
    /// (as the platform's own fallback without the model).
    func closest(_ q: String) -> [QawlState] {
        let words = SunanRepo.searchWords(q).filter { !Self.stop.contains($0) && $0.count >= 3 }
        guard !words.isEmpty else { return [] }
        var scored: [(QawlState, Int, Int)] = []
        for (i, s) in index.states.enumerated() {
            let h = hay(s)
            let score = words.reduce(0) { $0 + (Self.has(h.title, $1) ? 2 : 0) + (Self.has(h.cat, $1) ? 1 : 0) }
            if score > 0 { scored.append((s, score, i)) }
        }
        let ranked = scored.sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.2 < $1.2 }
        guard let best = ranked.first?.1 else { return [] }
        return ranked.prefix(2).filter { $0.1 * 2 >= best }.map(\.0)
    }
}

struct QawlAllView: View {
    @Environment(\.colorScheme) private var scheme
    let initialQuery: String
    var body: some View {
        let t = Theme(scheme)
        QawlLoader(key: "index", load: qawlIndex) { ix in
            QawlAllContent(ix: ix, initialQuery: initialQuery)
        }
        .sunanScreen("كل الأحوال", t)
    }
}

private struct QawlAllContent: View {
    @Environment(\.colorScheme) private var scheme
    let ix: QawlIndexData
    @State private var q: String

    init(ix: QawlIndexData, initialQuery: String) {
        self.ix = ix
        _q = State(initialValue: String(initialQuery.prefix(120)))
    }

    private let columns = [GridItem(.adaptive(minimum: 320), spacing: 8, alignment: .top)]

    var body: some View {
        let t = Theme(scheme)
        let st = ix.index.stats
        let searching = !SunanRepo.searchWords(q).isEmpty
        let hits = searching ? ix.search(q) : []
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(QawlText.title).font(AppFont.sans(14)).foregroundStyle(t.gold)
                Text("كل الأحوال").font(AppFont.serif(30)).foregroundStyle(t.cream)
                Text("\(QawlText.count(st.states, Arabic.situations)) في \(QawlText.count(st.cats, SunanText.categories))")
                    .font(AppFont.sans(14)).foregroundStyle(t.muted).padding(.top, 2)

                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(t.muted)
                    TextField("", text: $q, prompt: Text("بحث في الأحوال (كلمة أو أكثر)…").foregroundColor(t.muted))
                        .font(AppFont.sans(15)).foregroundStyle(t.cream)
                        .submitLabel(.search)
                        .onChange(of: q) { _, v in if v.count > 120 { q = String(v.prefix(120)) } }
                    if !q.isEmpty {
                        Button { q = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(t.muted) }
                            .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16).frame(minHeight: 44)
                .background(t.surface, in: Capsule())
                .overlay(Capsule().stroke(t.line, lineWidth: 1))
                .padding(.top, 20)

                if searching {
                    if hits.isEmpty {
                        VStack(spacing: 8) {
                            Text("لا أحوال تطابق «\(q)».").font(AppFont.sans(16)).foregroundStyle(t.cream)
                            Text("جرّب كلمة أقصر أو أعمّ، أو اسأل عن موقفك بكلامك.").font(AppFont.sans(14)).foregroundStyle(t.muted)
                            QawlLink(.ask(question: q)) {
                                Text("اسأل عن موقفك").font(AppFont.sans(15, .medium)).foregroundStyle(t.bg)
                                    .padding(.horizontal, 14).frame(minHeight: 40)
                                    .background(t.gold, in: Capsule())
                            }
                            .padding(.top, 8)
                        }
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .sunanRow(t, h: 24, v: 24)
                        .padding(.top, 16)
                    } else {
                        Text("\(QawlText.count(hits.count, Arabic.situations)) تطابق بحثك")
                            .font(AppFont.sans(14)).foregroundStyle(t.muted).padding(.top, 16)
                        LazyVGrid(columns: columns, spacing: 8) {
                            ForEach(hits) { s in
                                QawlLink(.state(s.id)) { QawlStateRow(state: s, cat: ix.cat(s.catId)?.title) }
                            }
                        }
                        .padding(.top, 8)
                    }
                } else {
                    ForEach(Array(ix.cats.enumerated()), id: \.element.id) { i, c in
                        catSection(t, c, n: i + 1).padding(.top, i == 0 ? 24 : 32)
                    }
                }
            }
            .multilineTextAlignment(.leading)
            .padding(16).padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.immediately)
    }

    private func catSection(_ t: Theme, _ c: QawlCat, n: Int) -> some View {
        let states = ix.states(of: c)
        return VStack(alignment: .leading, spacing: 12) {
            QawlLink(.cat(c.id)) {
                HStack(alignment: .center, spacing: 12) {
                    Text("\(n)").font(AppFont.sans(14)).foregroundStyle(t.gold)
                        .frame(width: 36, height: 36)
                        .overlay(Circle().stroke(t.gold.opacity(0.6), lineWidth: 1))
                    Text(c.title).font(AppFont.serif(22)).foregroundStyle(t.cream)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    Text("\(QawlText.count(states.count, Arabic.situations)) ←").font(AppFont.sans(12)).foregroundStyle(t.gold).fixedSize()
                }
                .contentShape(Rectangle())
            }
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(states) { s in
                    QawlLink(.state(s.id)) { QawlStateRow(state: s, cat: nil) }
                }
            }
        }
    }
}

/// A state in a list: its title (its category under it in search results), how many sayings.
struct QawlStateRow: View {
    @Environment(\.colorScheme) private var scheme
    let state: QawlState
    let cat: String?
    var body: some View {
        let t = Theme(scheme)
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(state.title).font(AppFont.sans(16)).foregroundStyle(t.cream)
                    .fixedSize(horizontal: false, vertical: true)
                if let cat { Text(cat).font(AppFont.sans(12)).foregroundStyle(t.muted) }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 4)
            Text("\(QawlText.count(state.counts.cards, QawlText.sayings)) ←").font(AppFont.sans(12)).foregroundStyle(t.gold).fixedSize()
        }
        .sunanRow(t)
    }
}

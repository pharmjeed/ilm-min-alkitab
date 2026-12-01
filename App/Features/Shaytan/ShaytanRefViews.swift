import SwiftUI

// The pages of «الشيطان (العدو الأوحد)» built on the workbook's other sheets: «بماذا تستعيذ؟», «سليمان والشياطين»,
// «المنهج والحدود», «المراجع والإحصاءات» and one sheet — ports of app/shaytan/{names,solomon,method,refs}
// and components/shaytan/RefTable.tsx. Dorar ids are never shown (Latin letters): a linked one reads «الحديث».

// MARK: - a cell

/// A cell: coloured text as scripture (Amiri), a list of verse refs / hadith ids as links, a web link as «افتح ↗»,
/// else text with its markers.
struct ShaytanRefCell: View {
    @Environment(\.colorScheme) private var scheme
    @EnvironmentObject private var nav: AppNav
    let ix: ShaytanIndexData
    let cell: ShaytanCell
    var scripture = false
    /// "ayah" / "hadith": a plain-text column holding a verse / a hadith text.
    var text: String? = nil
    var size: CGFloat = 14

    var body: some View {
        let t = Theme(scheme)
        switch cell {
        case .empty:
            EmptyView()
        case .segs(let segs):
            ShaytanSegText(segs: segs, quran: scripture, size: 19)
        case .text(let s):
            if let text {
                ShaytanSegText(segs: [.plain(s)], quran: text == "ayah", size: 18)
            } else if s.hasPrefix("http"), let url = URL(string: s) {
                Link(destination: url) {
                    Text("افتح \(SunanText.outArrow)").font(AppFont.sans(size)).foregroundStyle(t.gold)
                }
            } else if let parts = ShaytanText.linkParts(ix, s) {
                let ids = parts.filter(\.isId).count
                FlowLayout(spacing: 0, lineSpacing: 4) {
                    ForEach(Array(parts.enumerated()), id: \.offset) { i, p in
                        let n = parts[...i].filter(\.isId).count
                        let label = p.isId ? (ids == 1 ? "الحديث" : "حديث \(n)") + Self.tail(p.text) : p.text
                        HStack(spacing: 0) {
                            if let fp = p.fp {
                                Button { nav.openShaytan(.item(fp)) } label: {
                                    Text(label).foregroundStyle(t.gold).underline(color: t.gold.opacity(0.4))
                                }
                                .buttonStyle(.plain)
                            } else {
                                Text(p.isId ? label : ShaytanText.withoutLatin(label)).foregroundStyle(t.cream.opacity(0.9))
                            }
                            if !p.sep.isEmpty { Text(p.sep).foregroundStyle(t.muted) }
                        }
                        .font(AppFont.sans(size))
                    }
                }
            } else {
                ShaytanMarked(text: ShaytanText.withoutLatin(s), size: size)
            }
        }
    }

    /// What follows a hadith id in its cell («SSMTGhx6 — صحيح» → « — صحيح»).
    private static func tail(_ s: String) -> String {
        guard let r = s.range(of: " — ") else { return "" }
        return String(s[r.lowerBound...])
    }
}

// MARK: - a sheet

/// A reference sheet as written. With a header row: one card per row (header above its value); without one (the board):
/// headings and paragraphs. Verse cells are shown as scripture.
struct ShaytanRefTable: View {
    @Environment(\.colorScheme) private var scheme
    let ix: ShaytanIndexData
    let table: ShaytanTable

    private static let ayahCols: Set<String> = ["نص الآية"]
    private static let hadithCols: Set<String> = ["نص المعتمد (مختصر)", "نص الرواية المحذوفة", "المقطع الشاهد", "السياق"]

    var body: some View {
        let t = Theme(scheme)
        let hasHead = !table.head.isEmpty
        LazyVStack(alignment: .leading, spacing: 12) {
            ForEach(Array(table.rows.enumerated()), id: \.offset) { i, r in
                switch r {
                case .heading(let h):
                    SunanHeading(text: ShaytanText.withoutLatin(h), size: 21, color: t.gold).padding(.top, i == 0 ? 0 : 12)
                case .cells(let cells):
                    if hasHead {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(Array(cells.enumerated()), id: \.offset) { j, c in
                                if c.string?.isEmpty == false {
                                    let h = j < table.head.count ? table.head[j] : ""
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(h.isEmpty ? "—" : h).font(AppFont.sans(12.5)).foregroundStyle(t.muted)
                                        ShaytanRefCell(ix: ix, cell: c,
                                                       scripture: Self.ayahCols.contains(h) || { if case .segs = c { return true } else { return false } }(),
                                                       text: Self.ayahCols.contains(h) ? "ayah" : Self.hadithCols.contains(h) ? "hadith" : nil)
                                    }
                                }
                            }
                        }
                        .multilineTextAlignment(.leading)
                        .sunanRow(t)
                    } else {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(Array(cells.enumerated()), id: \.offset) { j, c in
                                if c.string?.isEmpty == false {
                                    ShaytanRefCell(ix: ix, cell: c, scripture: { if case .segs = c { return true } else { return false } }(),
                                                   size: j == 0 ? 15 : 13.5)
                                        .opacity(j == 0 ? 1 : 0.8)
                                }
                            }
                        }
                        .multilineTextAlignment(.leading)
                        .sunanRow(t)
                    }
                }
            }
        }
    }
}

// MARK: - /shaytan/refs

struct ShaytanRefsView: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let t = Theme(scheme)
        ShaytanLoader(key: "index", load: shaytanIndex) { ix in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ShaytanPageHeader(kicker: ShaytanText.title, title: "المراجع والإحصاءات",
                                      lead: "بقية أوراق الملف كما كُتبت، للمراجعة والتحقق. كل آية أو حديث مذكورٍ فيها رابطٌ إلى صفحته.")
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 8, alignment: .top)], spacing: 8) {
                        ForEach(ix.index.refs) { r in
                            ShaytanLink(.ref(r.id)) {
                                HStack(alignment: .firstTextBaseline, spacing: 12) {
                                    Text(r.title).font(AppFont.sans(17)).foregroundStyle(t.cream)
                                        .fixedSize(horizontal: false, vertical: true)
                                    Spacer(minLength: 4)
                                    Text("\(Num.fmt(r.rows)) صف ←").font(AppFont.sans(12)).foregroundStyle(t.gold).fixedSize()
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
        .sunanScreen("المراجع والإحصاءات", t)
    }
}

/// /shaytan/refs/<id>
struct ShaytanRefView: View {
    @Environment(\.colorScheme) private var scheme
    let refId: Int
    var body: some View {
        let t = Theme(scheme)
        ShaytanLoader(key: "ref-\(refId)", load: { () async throws -> (ShaytanIndexData, ShaytanTable) in
            (try await ShaytanStore.shared.index(), try await ShaytanStore.shared.table(refId))
        }) { v in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    CrumbsView(trail: [.shaytanHome, .shaytan("المراجع والإحصاءات", .refs)], current: v.1.title).padding(.bottom, 16)
                    ShaytanPageHeader(kicker: "ورقة من الملف", title: v.1.title,
                                      lead: "\(Num.fmt(v.1.rows.filter { if case .cells = $0 { return true } else { return false } }.count)) صف")
                    ShaytanRefTable(ix: v.0, table: v.1).padding(.top, 16)
                }
                .padding(16).padding(.bottom, 24)
            }
        }
        .sunanScreen("المراجع والإحصاءات", t)
    }
}

/// The header box of these pages.
struct ShaytanPageHeader: View {
    @Environment(\.colorScheme) private var scheme
    let kicker: String
    let title: String
    var lead: String? = nil
    var gold = false
    var body: some View {
        let t = Theme(scheme)
        VStack(alignment: .leading, spacing: 4) {
            Text(kicker).font(AppFont.sans(14)).foregroundStyle(t.gold)
            Text(title).font(AppFont.serif(28)).foregroundStyle(t.cream).lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
            if let lead {
                Text(lead).font(AppFont.sans(16)).foregroundStyle(t.cream.opacity(0.9)).lineSpacing(7).padding(.top, 8)
            }
        }
        .multilineTextAlignment(.leading)
        .sunanHeader(t, gold: gold)
    }
}

// MARK: - /shaytan/method

struct ShaytanMethodView: View {
    @Environment(\.colorScheme) private var scheme
    @EnvironmentObject private var nav: AppNav
    var body: some View {
        let t = Theme(scheme)
        ShaytanLoader(key: "method", load: { () async throws -> (ShaytanIndexData, ShaytanTable?) in
            (try await ShaytanStore.shared.index(), try await ShaytanStore.shared.table(titled: ShaytanText.refBoard))
        }) { v in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("المنهج والحدود").font(AppFont.sans(14)).foregroundStyle(t.gold)
                        Text("كيف جُمع هذا القسم").font(AppFont.serif(28)).foregroundStyle(t.cream)
                        Text(legend(t)).font(AppFont.sans(14)).foregroundStyle(t.muted).lineSpacing(6).padding(.top, 8)
                        if !v.0.index.refs.isEmpty {
                            Button { nav.openShaytan(.refs) } label: {
                                Text("كل أوراق الملف: المراجع والإحصاءات ←").font(AppFont.sans(14)).foregroundStyle(t.gold)
                                    .underline(color: t.gold.opacity(0.4))
                            }
                            .buttonStyle(.plain)
                            .padding(.top, 6)
                        }
                    }
                    .multilineTextAlignment(.leading)
                    .sunanHeader(t)

                    if let board = v.1 {
                        ShaytanRefTable(ix: v.0, table: board).padding(.top, 16)
                    } else {
                        Text("ورقة «\(ShaytanText.refBoard)» غير موجودة في الملف المنشور.").font(AppFont.sans(15)).foregroundStyle(t.muted)
                            .padding(.top, 16)
                    }
                }
                .padding(16).padding(.bottom, 24)
            }
        }
        .sunanScreen("المنهج والحدود", t)
    }

    private func legend(_ t: Theme) -> AttributedString {
        var a = AttributedString("الوسوم في النصوص: ")
        let marks = [("ق", "من القرآن"), ("ح", "من الحديث"), ("ت", "تدبّر"), ("ف", "فرضية"), ("خ", "تحفّظ"), ("ق-عدّي", "إحصاء")]
        a += AttributedString(marks.map { "[\($0.0)] \($0.1)" }.joined(separator: "، "))
        a += AttributedString(". وفي النصوص: ")
        var s = AttributedString("لفظ الشيطان")
        s.foregroundColor = t.neg
        s.font = AppFont.sans(14, .bold)
        var g = AttributedString("أسماء الله الحسنى")
        g.foregroundColor = t.gold
        return a + s + AttributedString("، و") + g + AttributedString(".")
    }
}

// MARK: - /shaytan/solomon

struct ShaytanSolomonView: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let t = Theme(scheme)
        ShaytanLoader(key: "solomon", load: { () async throws -> (ShaytanIndexData, ShaytanTable) in
            let ix = try await ShaytanStore.shared.index()
            guard let tb = try await ShaytanStore.shared.table(titled: ShaytanText.refSolomon) else { throw ShaytanError.unknown }
            return (ix, tb)
        }) { v in
            ShaytanSolomonContent(ix: v.0, table: v.1)
        }
        .sunanScreen("سليمان والشياطين", t)
    }
}

private struct ShaytanSolomonContent: View {
    @Environment(\.colorScheme) private var scheme
    @EnvironmentObject private var nav: AppNav
    let ix: ShaytanIndexData
    let table: ShaytanTable

    var body: some View {
        let t = Theme(scheme)
        let cSrc = table.col("المصدر"), cPlace = table.col("الموضع"), cText = table.col("النص"),
            cFace = table.col("وجه الصلة"), cTag = table.col("الوسم")
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ShaytanPageHeader(kicker: ShaytanText.title, title: "سليمان والشياطين",
                                  lead: "ما سُخّر لسليمان عليه السلام من الشياطين والجن، وحدود علمهم وسلطانهم، كما في القرآن والسنة.")
                LazyVStack(alignment: .leading, spacing: 12) {
                    ForEach(Array(table.rows.enumerated()), id: \.offset) { _, r in
                        switch r {
                        case .heading(let h):
                            SunanHeading(text: h, size: 21, color: t.gold).padding(.top, 12)
                        case .cells(let cells):
                            let get = { (c: Int?) -> ShaytanCell in c.flatMap { $0 < cells.count ? cells[$0] : nil } ?? .empty }
                            let src = get(cSrc).string ?? ""
                            let place = get(cPlace).string ?? ""
                            let quran = src == "القرآن"
                            let key = place.components(separatedBy: " — ").first?.trimmingCharacters(in: .whitespaces) ?? ""
                            let fp = place.isEmpty ? nil : quran ? ix.quranRefFp(place) : ix.hadithFp(key)
                            let placeLabel = ShaytanText.isHadithId(key) ? "الحديث" + place.dropFirst(key.count) : place
                            VStack(alignment: .leading, spacing: 6) {
                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                    Text(src).foregroundStyle(t.muted)
                                    if !placeLabel.isEmpty {
                                        Text("·").foregroundStyle(t.muted)
                                        if let fp {
                                            Button { nav.openShaytan(.item(fp)) } label: {
                                                Text(placeLabel).foregroundStyle(t.gold).underline(color: t.gold.opacity(0.4))
                                            }
                                            .buttonStyle(.plain)
                                        } else {
                                            Text(placeLabel).foregroundStyle(t.muted)
                                        }
                                    }
                                    Spacer(minLength: 0)
                                    if let tag = get(cTag).string, !tag.isEmpty {
                                        ShaytanMarked(text: tag, size: 12, color: t.muted).fixedSize()
                                    }
                                }
                                .font(AppFont.sans(12.5))
                                switch get(cText) {
                                case .text(let s) where src == "ملاحظة":
                                    ShaytanMarked(text: ShaytanText.withoutLatin(s), size: 15)
                                case .text(let s):
                                    ShaytanSegText(segs: [.plain(s)], quran: quran, size: 19)
                                case .segs(let segs):
                                    ShaytanSegText(segs: segs, quran: quran, size: 19)
                                case .empty:
                                    EmptyView()
                                }
                                if case .text(let f) = get(cFace), !f.isEmpty {
                                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                                        Text("وجه الصلة:").font(AppFont.sans(13)).foregroundStyle(t.muted).fixedSize()
                                        ShaytanRefCell(ix: ix, cell: .text(f))
                                    }
                                }
                            }
                            .multilineTextAlignment(.leading)
                            .sunanRow(t)
                        }
                    }
                }
                .padding(.top, 16)
            }
            .padding(16).padding(.bottom, 24)
        }
    }
}

// MARK: - /shaytan/names «بماذا تستعيذ؟»

struct ShaytanNamesView: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let t = Theme(scheme)
        ShaytanLoader(key: "names", load: { () async throws -> (ShaytanIndexData, ShaytanTable?, ShaytanTable?) in
            let s = ShaytanStore.shared
            return (try await s.index(), try await s.table(titled: ShaytanText.refQuranNames), try await s.table(titled: ShaytanText.refSunnahNames))
        }) { v in
            ShaytanNamesContent(ix: v.0, quran: v.1, sunnah: v.2)
        }
        .sunanScreen("بماذا تستعيذ؟", t)
    }
}

private struct ShaytanNamesContent: View {
    @Environment(\.colorScheme) private var scheme
    @EnvironmentObject private var nav: AppNav
    let ix: ShaytanIndexData
    let quran: ShaytanTable?
    let sunnah: ShaytanTable?

    /// «الرب» ↔ «رب»: the names section writes some names without «ال».
    private static func key(_ s: String) -> String {
        let n = Arabic.normalize(s)
        return n.hasPrefix("ال") ? String(n.dropFirst(2)) : n
    }

    /// Name (as the sheet writes it, maybe with a note in brackets) → its page in the names section, when one matches.
    private static let nameIds: [String: Int] = {
        var m: [String: Int] = [:]
        for n in NamesRepo.shared.names where m[key(n.name)] == nil { m[key(n.name)] = n.id }
        return m
    }()

    private static func nameId(_ name: String) -> Int? {
        let clean = name.components(separatedBy: " (").first?.trimmingCharacters(in: .whitespaces) ?? name
        return nameIds[key(clean)]
    }

    private struct Rows {
        var rows: [[ShaytanCell]] = []
        var tail: [(String, [[ShaytanCell]])] = []
    }

    private static func rows(_ t: ShaytanTable?) -> Rows {
        var out = Rows()
        for r in t?.rows ?? [] {
            switch r {
            case .heading(let h): out.tail.append((h, []))
            case .cells(let c):
                if out.tail.isEmpty { out.rows.append(c) } else { out.tail[out.tail.count - 1].1.append(c) }
            }
        }
        return out
    }

    var body: some View {
        let t = Theme(scheme)
        let q = Self.rows(quran)
        let s = Self.rows(sunnah)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ShaytanPageHeader(kicker: ShaytanText.title, title: "بماذا تستعيذ؟",
                                  lead: "أسماء الله الحسنى التي جاءت في آيات الشيطان وأحاديثه: بها يُستعاذ منه، وإليها يُردّ أمره. اضغط الاسم لتعرفه في قسم الأسماء، واضغط الآية لتقرأها في موضعها.",
                                  gold: true)

                if let quran {
                    SunanHeading(text: "في القرآن", size: 24).padding(.top, 24)
                    LazyVStack(spacing: 12) {
                        ForEach(Array(q.rows.enumerated()), id: \.offset) { _, r in quranRow(t, quran, r) }
                    }
                    .padding(.top, 12)
                    ForEach(Array(q.tail.enumerated()), id: \.offset) { _, sec in
                        SunanHeading(text: sec.0, size: 20).padding(.top, 24)
                        VStack(spacing: 8) {
                            ForEach(Array(sec.1.enumerated()), id: \.offset) { _, r in
                                let last = quran.col("مواضعه في آيات الأصل").flatMap { $0 < r.count ? r[$0] : nil } ?? r.last ?? .empty
                                HStack(alignment: .firstTextBaseline, spacing: 12) {
                                    Text(r.first?.string ?? "").font(AppFont.sans(14)).foregroundStyle(t.gold)
                                    Spacer(minLength: 4)
                                    ShaytanRefCell(ix: ix, cell: last)
                                }
                                .multilineTextAlignment(.leading)
                                .sunanRow(t)
                            }
                        }
                        .padding(.top, 8)
                    }
                }

                if let sunnah {
                    SunanHeading(text: "في السنة", size: 24).padding(.top, 32)
                    Text("عدد الأحاديث التي جاء فيها الاسم في جملة الشيطان نفسها (أ)، وفي أي موضعٍ من المتن.")
                        .font(AppFont.sans(14)).foregroundStyle(t.muted).lineSpacing(6).padding(.top, 4)
                    LazyVStack(spacing: 8) {
                        ForEach(Array(s.rows.enumerated()), id: \.offset) { _, r in sunnahRow(t, sunnah, r) }
                    }
                    .padding(.top, 12)
                }
            }
            .padding(16).padding(.bottom, 24)
        }
    }

    @ViewBuilder
    private func nameLink(_ t: Theme, _ name: String, size: CGFloat) -> some View {
        if let id = Self.nameId(name) {
            Button { nav.open(.name(id)) } label: {
                Text(name).font(AppFont.serif(size)).foregroundStyle(t.gold).underline(color: t.gold.opacity(0.35))
            }
            .buttonStyle(.plain)
        } else {
            Text(name).font(AppFont.serif(size)).foregroundStyle(t.gold)
        }
    }

    private func quranRow(_ t: Theme, _ tb: ShaytanTable, _ r: [ShaytanCell]) -> some View {
        let cell = { (h: String) -> ShaytanCell in tb.col(h).flatMap { $0 < r.count ? r[$0] : nil } ?? .empty }
        let name = cell("الاسم").string ?? ""
        let main = cell("آيات الأصل").string ?? ""
        let app = cell("آيات الملحق").string ?? ""
        let counts = [main.isEmpty || main == "0" ? nil : "\(main) في آيات الشيطان", app.isEmpty || app == "0" ? nil : "\(app) في الحقل القريب"]
            .compactMap { $0 }.joined(separator: " · ")
        let facts: [(String, ShaytanCell)] = [
            ("مواضعه في آيات الشيطان", cell("مواضعه في آيات الأصل")),
            ("مواضعه في الحقل القريب", cell("مواضعه في الملحق")),
            ("في فاصلة الآية", cell("في الفاصلة (الأصل)")),
            ("منها في جملة الشيطان نفسها (أ)", cell("منها في آيات (أ)")),
            ("منها في جملةٍ أخرى من الآية (ب)", cell("منها في آيات (ب)")),
        ].filter { let v = $0.1.string ?? ""; return !v.isEmpty && v != "—" && v != "0" }
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                nameLink(t, name, size: 22)
                Spacer(minLength: 4)
                Text(counts).font(AppFont.sans(12)).foregroundStyle(t.muted).multilineTextAlignment(.trailing)
            }
            ForEach(Array(facts.enumerated()), id: \.offset) { _, f in
                VStack(alignment: .leading, spacing: 2) {
                    Text(f.0).font(AppFont.sans(12.5)).foregroundStyle(t.muted)
                    ShaytanRefCell(ix: ix, cell: f.1)
                }
            }
        }
        .multilineTextAlignment(.leading)
        .sunanRow(t, v: 16)
    }

    private func sunnahRow(_ t: Theme, _ tb: ShaytanTable, _ r: [ShaytanCell]) -> some View {
        let at = { (i: Int?) -> ShaytanCell in i.flatMap { $0 < r.count ? r[$0] : nil } ?? .empty }
        let name = at(tb.col("الاسم")).string ?? ""
        let a = at(1).string ?? ""
        let all = at(2).string ?? ""
        let kinds = at(tb.col("أنواع الاتصال في (أ)")).string ?? ""
        let ex = at(tb.col("أمثلة من (أ) — المعرّفات"))
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                nameLink(t, name, size: 20)
                Spacer(minLength: 4)
                Text("\(a.isEmpty || a == "0" ? "" : "\(a) في جملة الشيطان · ")\(all) حديثًا فيها الاسم")
                    .font(AppFont.sans(12)).foregroundStyle(t.muted).multilineTextAlignment(.trailing)
            }
            if !kinds.isEmpty, kinds != "—" {
                Text(kinds).font(AppFont.sans(14)).foregroundStyle(t.cream.opacity(0.9)).lineSpacing(6)
            }
            if ex.string?.isEmpty == false {
                VStack(alignment: .leading, spacing: 2) {
                    Text("أمثلة:").font(AppFont.sans(12.5)).foregroundStyle(t.muted)
                    ShaytanRefCell(ix: ix, cell: ex)
                }
            }
        }
        .multilineTextAlignment(.leading)
        .sunanRow(t)
    }
}

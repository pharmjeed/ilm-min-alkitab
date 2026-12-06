import Foundation

/// Wording and pure helpers of «الشيطان (العدو الأوحد)» — ports of the website's `lib/shaytan/view.ts`.
enum ShaytanText {
    static let title = "الشيطان (العدو الأوحد)"
    static let lead = "اعرف عدوك كما عرّفه القرآن والسنة: أصله، وكيف يأتيك، وحدود سلطانه، وكيف تتحصّن منه."
    static let icon = "shield.lefthalf.filled"

    /// Reference sheets the dedicated pages read (by title).
    static let refBoard = "اللوحة"
    static let refSolomon = "سليمان والشياطين"
    static let refQuranNames = "القرآن — الأسماء الحسنى"
    static let refSunnahNames = "السنة — الأسماء الحسنى"
    static let refDups = "السنة — المكرر المحذوف"

    /// Families 5, 6, 7: how to guard yourself («حصّن نفسك»).
    static let guardFamilyIds = [5, 6, 7]

    static let axes = Arabic.CountForms(one: "محور واحد", two: "محوران", few: "محاور", many: "محورًا")
    static let families = Arabic.CountForms(one: "أسرة واحدة", two: "أسرتان", few: "أسر", many: "أسرة")

    static func count(_ n: Int, _ f: Arabic.CountForms) -> String { Arabic.count(n, f) }

    /// «9 آيات · 5 أحاديث» (lib/arabic/count.ts supportLabel).
    static func support(_ quran: Int, _ sunnah: Int) -> String {
        [quran > 0 ? Arabic.count(quran, Arabic.verses) : nil, sunnah > 0 ? Arabic.count(sunnah, Arabic.hadiths) : nil]
            .compactMap { $0 }.joined(separator: " · ")
    }

    /// «البقرة 102».
    static func ayahRef(_ it: ShaytanItem) -> String {
        guard let s = it.surah, let a = it.ayah else { return "" }
        return "\(s) \(a)"
    }

    /// «صحيح · صحيح مسلم (81) · الراوي: أبو هريرة».
    static func hadithSourceLine(_ it: ShaytanItem) -> String {
        let src = it.source.map { s in it.page.map { "\(s) (\($0))" } ?? s }
        return [it.grade, src, it.narrator.map { "الراوي: \($0)" }].compactMap { $0 }.filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    /// The whole text verbatim: the ayah between ﴿ ﴾, the hadith between « ».
    static func fullText(_ it: ShaytanItem) -> String {
        let s = it.plainText.trimmingCharacters(in: .whitespacesAndNewlines)
        if it.isQuran { return s.hasPrefix("﴿") ? s : "﴿\(s)﴾" }
        return ShareCard.quoted(s)
    }

    /// «سورة البقرة، الآية 102» or the hadith's source line.
    static func sourceText(_ it: ShaytanItem) -> String {
        it.isQuran ? "سورة \(it.surah ?? "")، الآية \(it.ayah ?? 0)" : hadithSourceLine(it)
    }

    /// A short label of an item for lists: «البقرة 102», or the start of the hadith's witness part.
    static func label(_ it: ShaytanItem) -> String {
        it.isQuran ? ayahRef(it) : clip(it.snippet ?? it.plainText, 120)
    }

    static func itemURL(_ fp: String) -> URL { Site.url("/shaytan/item/\(fp)") }

    /// What «نسخ» copies: the whole text, its source and the page's link.
    static func copyText(_ it: ShaytanItem) -> String {
        "\(fullText(it)) (\(sourceText(it)))\n\(itemURL(it.fp).absoluteString)"
    }

    /// The designed card «مشاركة» shows: the axis, the whole text, its source, then why it is mentioned.
    static func shareCard(_ it: ShaytanItem, axis: ShaytanAxis?) -> ShareCard {
        let faceTitle = it.isQuran ? "وجه الاتصال بالشيطان" : it.isAppendix ? "وجه الصلة بالشيطان" : "وجه الذكر"
        return ShareCard(kicker: axis?.title ?? title, scripture: fullText(it), source: sourceText(it),
                         notes: ShareCard.notes([("لماذا ذُكر هنا", it.`func`), (faceTitle, it.face)]))
    }

    /// The [ق] / [ت] … markers of the workbook's analysis texts.
    static let marks: [(String, String)] = [
        ("ق-عدّي", "إحصاء"), ("ق", "من القرآن"), ("ح", "من الحديث"), ("ت", "تدبّر"), ("ف", "فرضية"), ("خ", "تحفّظ"),
    ]

    enum Part { case text(String), mark(String) }

    /// "[ق] … [ت] …" → text parts and marker labels.
    static func splitMarks(_ text: String) -> [Part] {
        var out: [Part] = []
        var rest = Substring(text)
        var buf = ""
        while !rest.isEmpty {
            if rest.first == "[", let hit = marks.first(where: { rest.hasPrefix("[\($0.0)]") }) {
                if !buf.isEmpty { out.append(.text(buf)); buf = "" }
                out.append(.mark(hit.1))
                rest = rest.dropFirst(hit.0.count + 2)
            } else {
                buf.append(rest.removeFirst())
            }
        }
        if !buf.isEmpty { out.append(.text(buf)) }
        return out
    }

    /// The note without its leading «[خ]».
    static func noteText(_ note: String) -> String {
        guard note.hasPrefix("["), let close = note.firstIndex(of: "]") else { return note }
        return String(note[note.index(after: close)...]).trimmingCharacters(in: .whitespaces)
    }

    static func clip(_ s: String, _ n: Int) -> String { s.count > n ? String(s.prefix(n)) + "…" : s }

    // MARK: Latin letters

    /// A dorar id («SRLHNcMH»): letters and digits only, 4–16 long, at least one Latin letter.
    static func isHadithId(_ s: String) -> Bool {
        (4...16).contains(s.count) && s.allSatisfy { ($0.isASCII && ($0.isLetter || $0.isNumber)) || $0 == "_" }
            && s.contains { $0.isASCII && $0.isLetter }
    }

    static func hasLatin(_ s: String) -> Bool { s.contains { $0.isASCII && $0.isLetter } }

    /// Workbook notes on its own making mention file names («quran.docx»): no Latin letters are shown in the app,
    /// so a file name reads «ملف» and any other Latin word is left out. Never used on scripture.
    static func withoutLatin(_ s: String) -> String {
        guard hasLatin(s) else { return s }
        var out = ""
        var word = ""
        func flush() {
            guard !word.isEmpty else { return }
            if hasLatin(word) {
                if word.contains(".") { out += "ملف" }
                else if let last = out.last, last == " " { out.removeLast() }
            } else {
                out += word
            }
            word = ""
        }
        for ch in s {
            if (ch.isASCII && (ch.isLetter || ch.isNumber)) || ((ch == "." || ch == "_" || ch == "-") && !word.isEmpty) {
                word.append(ch)
            } else {
                flush()
                out.append(ch)
            }
        }
        flush()
        return out
    }

    // MARK: lists of verse refs / hadith ids

    struct LinkPart {
        let text: String
        let fp: String?
        let sep: String
        /// A hadith id (shown as «حديث N», not its Latin id).
        let isId: Bool
    }

    /// A cell that is a list of verse refs / hadith ids («البقرة 34؛ الأعراف 11», «SRLHNcMH، AqZDWxo4»,
    /// «SSMTGhx6 — صحيح»): its parts, each with the item it names. Nil when no part names an item and none is an id.
    static func linkParts(_ ix: ShaytanIndexData, _ text: String) -> [LinkPart]? {
        guard text.count <= 600 else { return nil }
        var parts: [(String, String)] = []
        var cur = ""
        var sep = ""
        var inSep = false
        for ch in text {
            let isSepChar = ch == "؛" || ch == "،"
            if isSepChar || (inSep && ch == " ") {
                if !inSep {
                    // the spaces before the separator belong to it
                    while cur.last == " " { cur.removeLast(); sep.append(" ") }
                }
                inSep = true
                sep.append(ch)
            } else {
                if inSep { parts.append((cur, sep)); cur = ""; sep = ""; inSep = false }
                cur.append(ch)
            }
        }
        parts.append((cur, sep))
        var out: [LinkPart] = []
        var any = false
        for (t, s) in parts {
            var key = t.trimmingCharacters(in: .whitespaces)
            if let r = key.range(of: " — ") { key = String(key[..<r.lowerBound]) }
            if key.hasSuffix("…") { key = String(key.dropLast()).trimmingCharacters(in: .whitespaces) }
            let isId = isHadithId(key)
            let fp = isId ? ix.hadithFp(key) : ix.quranRefFp(key)
            if fp != nil || isId { any = true }
            out.append(LinkPart(text: t, fp: fp, sep: s, isId: isId))
        }
        return any ? out : nil
    }
}

extension ShaytanIndexData {
    private static func has(_ h: String, _ w: String) -> Bool { h.range(of: w, options: .literal) != nil }

    /// Axes whose title (or «وجه الذكر») contains every query word (lib/shaytan/view.ts searchShaytan, axes part).
    func searchAxes(_ q: String) -> [ShaytanAxis] {
        let words = SunanRepo.searchWords(q)
        guard !words.isEmpty else { return [] }
        return index.axes.filter { a in
            let t = Arabic.normalize("\(a.title) \(a.face ?? "")")
            return words.allSatisfy { Self.has(t, $0) }
        }
    }

    /// Items whose words contain every query word (as a word start), best first: more whole-word matches, then section order.
    static func searchItems(_ rows: [ShaytanSearchRow], _ q: String, limit: Int = 60) -> (hits: [ShaytanSearchRow], total: Int) {
        let words = SunanRepo.searchWords(q)
        guard !words.isEmpty else { return ([], 0) }
        var hits: [(ShaytanSearchRow, Int, Int)] = []
        for (i, r) in rows.enumerated() {
            let hay = " " + r.words + " "
            var score = 0
            var ok = true
            for w in words {
                if hay.range(of: " " + w + " ", options: .literal) != nil { score += 2 }
                else if hay.range(of: " " + w, options: .literal) != nil { score += 1 }
                else { ok = false; break }
            }
            if ok { hits.append((r, score, i)) }
        }
        hits.sort { $0.1 != $1.1 ? $0.1 > $1.1 : $0.2 < $1.2 }
        return (hits.prefix(limit).map(\.0), hits.count)
    }

    private static let stop: Set<String> = ["انا", "اني", "عندي", "علي", "الى", "الي", "على", "من", "في", "عن", "او", "ما", "ماذا",
                                            "اريد", "ابي", "كيف", "هل", "لما", "اذا", "حين", "عند", "مع", "لا", "قد", "الشيطان", "شيطان"]

    /// Without the platform: axes whose title shares the visitor's words, else the axes holding the most matching items
    /// (lib/shaytan/ask.ts matchShaytanByWords), the best one or two.
    func closest(_ q: String, rows: [ShaytanSearchRow]?) -> [ShaytanAxis] {
        let words = SunanRepo.searchWords(q).filter { $0.count >= 3 && !Self.stop.contains($0) }
        guard !words.isEmpty else { return [] }
        var score: [Int: Int] = [:]
        for a in index.axes {
            let t = Arabic.normalize("\(a.title) \(a.face ?? "")")
            let n = words.filter { Self.has(t, $0) }.count
            if n > 0 { score[a.id] = n * 10 }
        }
        if let rows {
            for w in words { for r in Self.searchItems(rows, w, limit: 400).hits { score[r.axisId, default: 0] += 1 } }
        }
        return score.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
            .prefix(2).compactMap { axis($0.key) }
    }
}

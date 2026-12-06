import Foundation

/// Wording and pure helpers of «ماذا أقول؟» — ports of the website's `lib/qawl/view.ts`.
/// Text work is done on Unicode scalars (the website indexes UTF-16 units; every Arabic letter and mark is one BMP scalar).
enum QawlText {
    static let title = "ماذا أقول؟"
    static let lead = "الأقوال التي أرشدنا الله ورسوله ﷺ إلى قولها، مرتّبة من شعورك وحالك إلى ما تقول."
    static let kicker = "من شعورك وحالك إلى ما تقول"

    static let sayings = Arabic.CountForms(one: "قول واحد", two: "قولان", few: "أقوال", many: "قولًا")

    static func count(_ n: Int, _ f: Arabic.CountForms) -> String { Arabic.count(n, f) }

    /// JavaScript `\s` (what the website's regexes and `trim()` treat as space).
    static func isSpace(_ s: Unicode.Scalar) -> Bool {
        switch s.value {
        case 0x09...0x0D, 0x20, 0xA0, 0x1680, 0x2000...0x200A, 0x2028, 0x2029, 0x202F, 0x205F, 0x3000, 0xFEFF: return true
        default: return false
        }
    }

    private static func str(_ a: ArraySlice<Unicode.Scalar>) -> String { String(String.UnicodeScalarView(a)) }
    private static func str(_ a: [Unicode.Scalar]) -> String { String(String.UnicodeScalarView(a)) }

    /// JavaScript `String.prototype.trim()`.
    static func trim(_ s: String) -> String {
        let a = Array(s.unicodeScalars)
        var lo = 0, hi = a.count
        while lo < hi, isSpace(a[lo]) { lo += 1 }
        while hi > lo, isSpace(a[hi - 1]) { hi -= 1 }
        return str(a[lo..<hi])
    }

    /// «القرآن الكريم · البقرة 249» / «صحيح مسلم (2705) · مسلم — صحيح», without repeats.
    static func sourceLine(_ it: QawlItem) -> String {
        let parts = [it.isQuran ? "القرآن الكريم" : nil, it.ref, it.grade].compactMap { $0 }.filter { !trim($0).isEmpty }
        var seen = Set<String>()
        return parts.filter { seen.insert($0).inserted }.joined(separator: " · ")
    }

    private struct Seg { var t: [Unicode.Scalar]; let saying: Bool }

    /// The marked saying widened to whole words (lib/qawl/view.ts wordAlignedSegs): the workbook sometimes ends (or
    /// starts) the red run inside a word. Characters of the cut word are moved from the neighbouring plain segments
    /// into the marked one, so nothing is added or removed — only the marking moves.
    static func wordAlignedSegs(_ segs: [QawlSeg]) -> [QawlSeg] {
        var out = segs.map { Seg(t: Array($0.text.unicodeScalars), saying: $0.isSaying) }
        for i in out.indices where out[i].saying {
            if i > 0, !out[i - 1].saying, let last = out[i - 1].t.last, !isSpace(last),
               let first = out[i].t.first, !isSpace(first) {
                let prev = out[i - 1].t
                var k = prev.count
                while k > 0, !isSpace(prev[k - 1]) { k -= 1 }
                out[i].t = Array(prev[k...]) + out[i].t
                out[i - 1].t = Array(prev[..<k])
            }
            if i + 1 < out.count, !out[i + 1].saying, let first = out[i + 1].t.first, !isSpace(first),
               let last = out[i].t.last, !isSpace(last) {
                let next = out[i + 1].t
                var k = 0
                while k < next.count, !isSpace(next[k]) { k += 1 }
                // an ayah number «(250)» glued to the text is not part of the word
                let word = stripAyahNumber(Array(next[..<k]))
                out[i + 1].t = Array(next[word.count...])
                out[i].t += word
            }
        }
        return out.filter { !$0.t.isEmpty }.map { $0.saying ? .saying(str($0.t)) : .plain(str($0.t)) }
    }

    /// `word.replace(/\(\d+\)$/, "")` (ASCII digits, as JavaScript's `\d`).
    private static func stripAyahNumber(_ w: [Unicode.Scalar]) -> [Unicode.Scalar] {
        guard w.last?.value == 0x29 else { return w }
        var k = w.count - 1
        var digits = 0
        while k > 0, (0x30...0x39).contains(w[k - 1].value) { k -= 1; digits += 1 }
        guard digits > 0, k > 0, w[k - 1].value == 0x28 else { return w }
        return Array(w[..<(k - 1)])
    }

    /// The words shown on a card (lib/qawl/view.ts cardSaying): Quran rows show the marked part of the ayah
    /// (word-aligned), else «القول».
    static func cardSaying(_ it: QawlItem) -> String {
        guard it.isQuran, let text = it.text else { return it.say }
        let marked = wordAlignedSegs(text).filter(\.isSaying)
        return marked.isEmpty ? it.say : marked.map { trim($0.text) }.joined(separator: " … ")
    }

    /// The saying as a card or the page title shows it: Quran between ﴿ ﴾.
    static func shown(_ it: QawlItem) -> String { it.isQuran ? "﴿\(cardSaying(it))﴾" : "«\(it.say)»" }

    /// The whole text verbatim: the ayah between ﴿ ﴾, the hadith between « ».
    static func fullText(_ it: QawlItem) -> String {
        let s = trim(it.text.map { $0.map(\.text).joined() } ?? it.say)
        return it.isQuran ? "﴿\(s)﴾" : ShareCard.quoted(s)
    }

    static func sayingURL(_ fp: String) -> URL { Site.url("/qawl/say/\(fp)") }

    static func savedKey(_ it: QawlItem) -> SavedKey { .saying(fp: it.fp, stateId: it.stateId) }

    /// What «نسخ» copies: the saying, its source and the page's link.
    static func copyText(_ it: QawlItem) -> String {
        "\(shown(it)) (\(sourceLine(it)))\n\(sayingURL(it.fp).absoluteString)"
    }

    /// The designed card «مشاركة» shows: the state, the whole text, its source, then why / when / its fruit.
    static func shareCard(_ it: QawlItem, state: QawlState) -> ShareCard {
        let forbidden = it.kind?.hasPrefix("نهي") ?? false
        return ShareCard(kicker: state.title, scripture: fullText(it), source: sourceLine(it),
                         notes: ShareCard.notes([("لماذا يُقال", it.why), ("متى يُقال", it.when),
                                                 (forbidden ? "عاقبته" : "ثمرته", it.fruit)]))
    }

    /// A guide line is a heading when it is short and is not a bullet / numbered line (app/qawl/method/page.tsx).
    static func isHeading(_ t: String) -> Bool {
        guard t.utf16.count <= 40 else { return false }
        guard let f = t.unicodeScalars.first else { return true }
        return !(f == "•" || (0x30...0x39).contains(f.value) || (0x661...0x669).contains(f.value))
    }

    /// The source rows of a saying (app/qawl/say/[fp]/page.tsx SourceBlock), empty ones left out.
    static func sourceRows(_ it: QawlItem) -> [(String, String)] {
        let rows: [(String, String?)] = [
            ("المرجع", it.isQuran ? it.ref.flatMap { $0.isEmpty ? nil : "سورة \($0)" } : it.ref),
            ("القائل / الراوي", it.by),
            ("المحدّث والحكم", it.grade),
            ("نوع الإرشاد", it.kind),
            ("دلالة النص", it.dalala),
            ("المراجعة", it.review),
        ]
        return rows.compactMap { k, v in
            guard let v, !v.isEmpty else { return nil }
            return (k, v)
        }
    }
}

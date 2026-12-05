import Foundation

// Swift mirror of the «الشيطان (العدو الأوحد)» part of the pack contract (platform `lib/app-packs/types.ts`:
// ShaytanIndex, ShaytanFamily, ShaytanAxis, ShaytanItem, ShaytanChunk, ShaytanSearchFile, ShaytanTableFile; PACK_SCHEMA = 1).
// Only the fields the app reads are declared. Like «ماذا أقول؟» the section is NOT bundled: `ShaytanStore` downloads it.

// MARK: - index (shaytan/index.json)

struct ShaytanIndex: Decodable {
    let version: String
    let generatedAt: String?
    let stats: ShaytanStats
    let families: [ShaytanFamily]
    let axes: [ShaytanAxis]
    /// Surah name as written in the workbook → its number.
    let surahs: [ShaytanSurah]
    let chunks: [ShaytanChunkRef]
    /// search.json and the reference tables (ref-01.json …), keyed "search", "ref-01" …
    let extras: [String: PackFileRef]
    let refs: [ShaytanRefInfo]
}

struct ShaytanStats: Decodable {
    let families: Int
    let axes: Int
    let quran: Int
    let quranAppendix: Int
    let sunnah: Int
    let sunnahAppendix: Int
    let items: Int
}

/// `[name, number]`
struct ShaytanSurah: Decodable {
    let name: String
    let number: Int
    init(from decoder: Decoder) throws {
        var c = try decoder.unkeyedContainer()
        name = try c.decode(String.self)
        number = try c.decode(Int.self)
    }
}

struct ShaytanFamily: Decodable, Identifiable {
    let id: Int
    let title: String
    let appendix: Bool?
    let axisIds: [Int]
    var isAppendix: Bool { appendix == true }
}

struct ShaytanAxis: Decodable, Identifiable {
    struct Counts: Decodable {
        let quran: Int
        let quranAppendix: Int
        let sunnah: Int
        let sunnahAppendix: Int
    }
    let id: Int
    let code: String
    let familyId: Int
    let title: String
    /// «وجه الذكر في السنة»
    let face: String?
    let counts: Counts
    /// Quran (main, then appendix), then hadiths (main, then appendix), sheet order.
    let itemIds: [String]
    let chunks: [String]

    var quranTotal: Int { counts.quran + counts.quranAppendix }
    var sunnahTotal: Int { counts.sunnah + counts.sunnahAppendix }
}

struct ShaytanChunkRef: Decodable {
    let file: String
    let bytes: Int64
    let sha256: String
    let axisIds: [Int]
}

struct ShaytanRefInfo: Decodable, Identifiable {
    let id: Int
    let title: String
    let file: String
    let rows: Int
}

// MARK: - segments

/// Text segment: plain, or `[text, 1]` the Shaytan word (dark red in the workbook), `[text, 2]` a divine name (green).
enum ShaytanSeg: Decodable, Equatable {
    case plain(String)
    case shaytan(String)
    case name(String)

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let s = try? c.decode(String.self) {
            self = .plain(s)
            return
        }
        var u = try decoder.unkeyedContainer()
        let s = try u.decode(String.self)
        let k = (try? u.decode(Int.self)) ?? 0
        self = k == 1 ? .shaytan(s) : k == 2 ? .name(s) : .plain(s)
    }

    var text: String {
        switch self {
        case .plain(let s), .shaytan(let s), .name(let s): return s
        }
    }
}

// MARK: - items (shaytan/part-NN.json)

struct ShaytanChunk: Decodable {
    let version: String
    let axisIds: [Int]
    let items: [ShaytanItem]
}

struct ShaytanItem: Decodable, Identifiable {
    /// "q-<surah>-<ayah>" / "qa-…" / "h-<dorar id>" / "ha-…" — stable across versions.
    let fp: String
    let axisId: Int
    /// "quran" | "sunnah"
    let src: String
    let appendix: Bool?
    let m: Int
    let text: [ShaytanSeg]
    let surah: String?
    let surahNo: Int?
    let ayah: Int?
    let prev: String?
    let next: String?
    let hid: String?
    let snippet: String?
    let grade: String?
    let muhaddith: String?
    let source: String?
    let page: String?
    let narrator: String?
    let link: String?
    let `func`: String?
    let why: String?
    let face: String?
    let act: String?
    let names: [String]?
    let cls: String?
    let otherAxes: [Int]?
    let otherRaw: String?
    let ayat: [String]?
    let witnesses: [String]?
    let quotedBy: [String]?
    let merged: [String]?
    /// Folded under another hadith of the same meaning: the representative's fp.
    let repOf: String?
    /// Representative: fps of the hadiths of the same meaning folded under it.
    let same: [String]?
    let note: String?
    let flag: Bool?
    /// Every other column with a value, verbatim, in sheet order: [header, value].
    let more: [[String]]

    var id: String { fp }
    var isQuran: Bool { src == "quran" }
    var isAppendix: Bool { appendix == true }
    var isFlagged: Bool { flag == true }
    var plainText: String { text.map(\.text).joined() }
}

// MARK: - search.json

/// `[fp, axisId, normalised words]`
struct ShaytanSearchRow: Decodable {
    let fp: String
    let axisId: Int
    let words: String
    init(from decoder: Decoder) throws {
        var c = try decoder.unkeyedContainer()
        fp = try c.decode(String.self)
        axisId = try c.decode(Int.self)
        words = try c.decode(String.self)
    }
}

struct ShaytanSearchFile: Decodable {
    let version: String
    let rows: [ShaytanSearchRow]
}

// MARK: - reference tables (ref-NN.json)

/// A cell: plain text, or segments when it has coloured runs, or empty.
enum ShaytanCell: Decodable {
    case text(String)
    case segs([ShaytanSeg])
    case empty

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .empty; return }
        if let s = try? c.decode(String.self) { self = .text(s); return }
        if let n = try? c.decode(Double.self) {
            self = .text(n == n.rounded() && abs(n) < 1e15 ? String(Int(n)) : String(n))
            return
        }
        self = .segs(try c.decode([ShaytanSeg].self))
    }

    var isSegs: Bool { if case .segs = self { return true } else { return false } }

    var string: String? {
        switch self {
        case .text(let s): return s
        case .segs(let a): return a.map(\.text).joined()
        case .empty: return nil
        }
    }
}

/// A table row: cells, or a heading `{ h }`.
enum ShaytanRow: Decodable {
    case cells([ShaytanCell])
    case heading(String)

    private struct H: Decodable { let h: String }

    init(from decoder: Decoder) throws {
        if let h = try? H(from: decoder) { self = .heading(h.h); return }
        self = .cells(try [ShaytanCell](from: decoder))
    }
}

struct ShaytanTable: Decodable {
    let version: String
    let title: String
    let head: [String]
    let rows: [ShaytanRow]

    func col(_ h: String) -> Int? { head.firstIndex(of: h) }

    /// Rows that are not headings.
    var dataRowCount: Int { rows.reduce(0) { n, r in if case .cells = r { return n + 1 } else { return n } } }
}

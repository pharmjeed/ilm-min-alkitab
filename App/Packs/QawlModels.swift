import Foundation

// Swift mirror of the «ماذا أقول؟» part of the pack contract (platform `lib/app-packs/types.ts`: QawlIndex, QawlCat,
// QawlState, QawlItem, QawlSeg, QawlChunk; PACK_SCHEMA = 1). Only the fields the app reads are declared.
// Unlike names / sunan this section is NOT bundled: `QawlStore` downloads it on demand.

// MARK: - index (qawl/index.json)

struct QawlIndex: Decodable {
    let version: String
    let generatedAt: String?
    let stats: QawlStats
    let cats: [QawlCat]
    let states: [QawlState]
    /// Chunk files: whole states in sheet order (a large state may span several files).
    let chunks: [QawlChunkRef]
    /// «دليل القارئ» lines as written (the first two are the workbook's title and subtitle).
    let guide: [String]
}

struct QawlStats: Decodable {
    let cats: Int
    let states: Int
    let items: Int
    let cards: Int
    let quranCards: Int
    let sunnahCards: Int
}

struct QawlCat: Decodable, Identifiable {
    let id: Int
    let title: String
    let stateIds: [Int]
}

struct QawlState: Decodable, Identifiable {
    struct Counts: Decodable {
        let items: Int
        let cards: Int
        let quran: Int
        let sunnah: Int
    }
    let id: Int
    let catId: Int
    let title: String
    let counts: Counts
    /// Visible cards (representatives) in sheet order, Quran first.
    let itemIds: [String]
    /// Chunk file(s) holding the state's items.
    let chunks: [String]
}

struct QawlChunkRef: Decodable {
    let file: String
    let bytes: Int64
    let sha256: String
    let stateIds: [Int]
}

// MARK: - chunk (qawl/part-NN.json)

struct QawlChunk: Decodable {
    let version: String
    let stateIds: [Int]
    let items: [QawlItem]
}

/// «النص كاملاً»: plain text, or `[text, 1]` for the saying itself (red in the workbook).
enum QawlSeg: Decodable, Equatable {
    case plain(String)
    case saying(String)

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let s = try? c.decode(String.self) {
            self = .plain(s)
            return
        }
        var u = try decoder.unkeyedContainer()
        self = .saying(try u.decode(String.self))
    }

    var text: String {
        switch self {
        case .plain(let s), .saying(let s): return s
        }
    }
    var isSaying: Bool { if case .saying = self { return true } else { return false } }
}

struct QawlItem: Decodable, Identifiable {
    /// "<stateId>-<م>" (unique inside a version)
    let id: String
    /// Stable across versions.
    let fp: String
    let stateId: Int
    let m: Int
    /// "quran" | "sunnah"
    let src: String
    /// «نوع الإرشاد»
    let kind: String?
    /// «القول»
    let say: String
    /// «متى يُقال»
    let when: String?
    /// «الثمرة (إن ذُكرت)»
    let fruit: String?
    /// «لماذا يُقال»: one plain sentence on what the saying is for, from its own text
    let why: String?
    /// «النص كاملاً (القول بالأحمر)»
    let text: [QawlSeg]?
    /// «المرجع»
    let ref: String?
    /// «القائل / الراوي»
    let by: String?
    /// «المحدّث والحكم»
    let grade: String?
    /// «دلالة النص»
    let dalala: String?
    /// «المراجعة»
    let review: String?
    /// «الرابط» (dorar.net)
    let link: String?
    /// Member of a «بمعناه» group: the representative's id.
    let repOf: String?
    /// Representative: member ids in sheet order.
    let similar: [String]?

    var isQuran: Bool { src == "quran" }
}

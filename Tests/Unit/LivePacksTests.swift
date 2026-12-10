import SwiftUI
import XCTest
@testable import IlmMinAlKitab

/// The content as it is published NOW on the platform (`/api/app/v1/manifest`), read with the app's own models and
/// drawn with the app's own text code. A publish that the app cannot read, or a text that crashes the long-text
/// cutter (TestFlight reports 2026-12-06: iPad, iOS 17), fails here before any build reaches TestFlight.
final class LivePacksTests: XCTestCase {
    struct Manifest: Decodable {
        struct Section: Decodable {
            struct File: Decodable { let file: String }
            let version: String
            let files: [File]
        }
        let sections: [String: Section]
    }

    static func get(_ path: String) async throws -> Data {
        var lastError: Error = URLError(.unknown)
        for attempt in 0..<4 {
            do {
                let (data, response) = try await URLSession.shared.data(from: Site.url(path))
                let code = (response as? HTTPURLResponse)?.statusCode ?? 0
                if code == 200 { return data }
                lastError = URLError(.badServerResponse, userInfo: [NSLocalizedDescriptionKey: "\(path): HTTP \(code)"])
            } catch {
                lastError = error
            }
            try await Task.sleep(nanoseconds: UInt64(attempt + 1) * 2_000_000_000)
        }
        throw lastError
    }

    static func files(_ section: String) async throws -> [(name: String, data: Data)] {
        let m = try JSONDecoder().decode(Manifest.self, from: try await get("/api/app/v1/manifest"))
        guard let s = m.sections[section] else { throw URLError(.fileDoesNotExist) }
        var out: [(String, Data)] = []
        for f in s.files {
            out.append((f.file, try await get("/api/app/v1/packs/\(section)/\(s.version)/\(f.file)")))
        }
        return out
    }

    func decode<T: Decodable>(_ type: T.Type, _ file: (name: String, data: Data), _ section: String) throws -> T {
        do {
            return try JSONDecoder().decode(T.self, from: file.data)
        } catch {
            XCTFail("القسم \(section): الملف \(file.name) لا يقرؤه التطبيق — \(error)")
            throw error
        }
    }

    let theme = Theme(.dark)

    /// Cuts a text the way `LongTextView` does and checks that nothing is lost or changed.
    func cut(_ text: AttributedString, _ label: String) {
        let pieces = LongText.split(text)
        let joined = pieces.reduce(into: AttributedString()) { $0 += $1 }
        XCTAssertEqual(String(joined.characters), String(text.characters), "النص تغيّر بعد التقطيع: \(label)")
        XCTAssertEqual(LongText.colours(joined), LongText.colours(text), "الألوان تغيّرت بعد التقطيع: \(label)")
        for p in pieces { _ = LongText.drawn(p) }
    }

    func testNames() async throws {
        var details = 0
        for f in try await Self.files("names") {
            if f.name == "index.json" {
                let ix = try decode(NamesIndex.self, f, "الأسماء")
                XCTAssertFalse(ix.names.isEmpty, "الأسماء: الفهرس بلا أسماء")
                continue
            }
            let chunk = try decode(NamesChunk.self, f, "الأسماء")
            for d in chunk.names {
                details += 1
                let terms = Arabic.nameTerms(d.name)
                cut(Arabic.rich(d.meaning, size: 19), "معنى \(d.name)")
                for v in d.verses {
                    cut(AttributedString("﴿") + Arabic.highlighted(v.text, terms: terms, mark: theme.gold) + AttributedString("﴾"),
                        "آية \(v.surah) \(v.a) في \(d.name)")
                }
                for h in d.hadiths {
                    let marked = Arabic.highlighted(h.text, terms: Arabic.nameTerms(h.nameForm ?? d.name), mark: theme.gold)
                    cut(AttributedString("«") + marked + AttributedString("»"), "حديث في \(d.name)")
                }
            }
        }
        XCTAssertGreaterThan(details, 0)
    }

    func testSunan() async throws {
        var items = 0
        for f in try await Self.files("sunan") {
            switch f.name {
            case "index.json":
                let ix = try decode(SunanIndex.self, f, "السنن")
                XCTAssertFalse(ix.domains.isEmpty, "السنن: الفهرس بلا مجالات")
            case "day.json":
                _ = try decode(SunanDayFile.self, f, "السنن")
            case "deeds.json":
                _ = try decode(SunanDeedsFile.self, f, "السنن")
            default:
                let chunk = try decode(SunanChunk.self, f, "السنن")
                for it in chunk.items {
                    items += 1
                    if let segs = it.text { cut(SunanText.attr(SunanText.segRuns(segs), theme), "سنّة \(it.id)") }
                    if let q = it.quran { cut(SunanText.withQuran(q.text, size: 20), "آية سنّة \(it.id)") }
                    _ = SunanText.easy(it.easy, theme)
                }
            }
        }
        XCTAssertGreaterThan(items, 0)
    }

    func testQawl() async throws {
        var items = 0
        for f in try await Self.files("qawl") {
            switch f.name {
            case "index.json":
                let ix = try decode(QawlIndex.self, f, "ماذا أقول؟")
                XCTAssertFalse(ix.states.isEmpty, "ماذا أقول؟: الفهرس بلا حالات")
            case "search.json":
                XCTAssertNoThrow(try JSONSerialization.jsonObject(with: f.data), "ماذا أقول؟: ملف البحث تالف")
            default:
                let chunk = try decode(QawlChunk.self, f, "ماذا أقول؟")
                for it in chunk.items {
                    items += 1
                    // as QawlSayingText draws it
                    let segs = it.text.map { QawlText.wordAlignedSegs($0) } ?? [.saying(it.say)]
                    var all = AttributedString(it.isQuran ? "﴿" : "«")
                    for s in segs {
                        var a = AttributedString(s.text)
                        if s.isSaying { a.foregroundColor = theme.gold }
                        all += a
                    }
                    all += AttributedString(it.isQuran ? "﴾" : "»")
                    cut(all, "قول \(it.fp)")
                    _ = QawlText.cardSaying(it)
                }
            }
        }
        XCTAssertGreaterThan(items, 0)
    }

    func testShaytan() async throws {
        var items = 0
        for f in try await Self.files("shaytan") {
            if f.name == "index.json" {
                let ix = try decode(ShaytanIndex.self, f, "الشيطان")
                XCTAssertFalse(ix.families.isEmpty, "الشيطان: الفهرس بلا أبواب")
            } else if f.name == "search.json" {
                _ = try decode(ShaytanSearchFile.self, f, "الشيطان")
            } else if f.name.hasPrefix("ref-") {
                _ = try decode(ShaytanTable.self, f, "الشيطان")
            } else {
                let chunk = try decode(ShaytanChunk.self, f, "الشيطان")
                for it in chunk.items {
                    items += 1
                    // as ShaytanSegText draws it
                    let quran = it.src == "quran"
                    var all = AttributedString(quran ? "﴿" : "«")
                    for s in it.text {
                        var a = AttributedString(s.text)
                        switch s {
                        case .shaytan: a.foregroundColor = theme.neg; a.font = AppFont.amiri(21, bold: true)
                        case .name: a.foregroundColor = theme.gold
                        case .plain: break
                        }
                        all += a
                    }
                    all += AttributedString(quran ? "﴾" : "»")
                    cut(all, "دليل \(it.fp)")
                }
            }
        }
        XCTAssertGreaterThan(items, 0)
    }
}

import SwiftUI
import UserNotifications
import XCTest
@testable import IlmMinAlKitab

/// The content packs that ship inside the app (read when there is no internet): every file decodes.
final class BundledPacksTests: XCTestCase {
    func files(_ section: String) throws -> [URL] {
        let root = try XCTUnwrap(PackStore.bundleRoot, "مجلد الحزم ليس في التطبيق")
        let dir = root.appendingPathComponent(section)
        let all = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
        return all.filter { $0.pathExtension == "pack" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    func testNamesPackDecodes() throws {
        let urls = try files("names")
        XCTAssertFalse(urls.isEmpty)
        for u in urls {
            let data = try Data(contentsOf: u)
            if u.lastPathComponent == "index.pack" {
                XCTAssertNoThrow(try JSONDecoder().decode(NamesIndex.self, from: data), u.lastPathComponent)
            } else {
                XCTAssertNoThrow(try JSONDecoder().decode(NamesChunk.self, from: data), u.lastPathComponent)
            }
        }
    }

    func testSunanPackDecodes() throws {
        let urls = try files("sunan")
        XCTAssertFalse(urls.isEmpty)
        for u in urls {
            let data = try Data(contentsOf: u)
            switch u.lastPathComponent {
            case "index.pack": XCTAssertNoThrow(try JSONDecoder().decode(SunanIndex.self, from: data))
            case "day.pack": XCTAssertNoThrow(try JSONDecoder().decode(SunanDayFile.self, from: data))
            case "deeds.pack": XCTAssertNoThrow(try JSONDecoder().decode(SunanDeedsFile.self, from: data))
            default: XCTAssertNoThrow(try JSONDecoder().decode(SunanChunk.self, from: data), u.lastPathComponent)
            }
        }
    }

    /// «ماذا أقول؟» and «الشيطان» ship whole too (owner 2026-12-18: «ابغاه يشتغل حتى بدون انترنت»): every file their
    /// index names is in the app and decodes, so no page of theirs needs the network.
    func testQawlPackIsCompleteInTheApp() throws {
        let ixURL = try XCTUnwrap(SectionFiles.bundled("qawl", "index.json"), "«ماذا أقول؟» ليس في التطبيق")
        let ix = try JSONDecoder().decode(QawlIndex.self, from: Data(contentsOf: ixURL))
        XCTAssertEqual(SectionFiles.bundledVersion("qawl"), ix.version)
        XCTAssertFalse(ix.states.isEmpty)
        for c in ix.chunks {
            let u = try XCTUnwrap(SectionFiles.bundled("qawl", c.file), c.file)
            let chunk = try JSONDecoder().decode(QawlChunk.self, from: Data(contentsOf: u))
            XCTAssertEqual(chunk.version, ix.version, c.file)
        }
        for st in ix.states { for f in st.chunks { XCTAssertNotNil(SectionFiles.bundled("qawl", f), f) } }
    }

    func testShaytanPackIsCompleteInTheApp() throws {
        let ixURL = try XCTUnwrap(SectionFiles.bundled("shaytan", "index.json"), "«الشيطان» ليس في التطبيق")
        let ix = try JSONDecoder().decode(ShaytanIndex.self, from: Data(contentsOf: ixURL))
        XCTAssertEqual(SectionFiles.bundledVersion("shaytan"), ix.version)
        for c in ix.chunks {
            let u = try XCTUnwrap(SectionFiles.bundled("shaytan", c.file), c.file)
            let chunk = try JSONDecoder().decode(ShaytanChunk.self, from: Data(contentsOf: u))
            XCTAssertEqual(chunk.version, ix.version, c.file)
        }
        for (_, ref) in ix.extras { XCTAssertNotNil(SectionFiles.bundled("shaytan", ref.file), ref.file) }
    }

    func testRepositoriesLoad() {
        XCTAssertNotNil(NamesRepo.shared.index, "فهرس الأسماء لم يُقرأ")
        XCTAssertNotNil(SunanRepo.shared.index, "فهرس السنن لم يُقرأ")
        XCTAssertNotNil(NamesRepo.shared.nameOfDay(), "اسم اليوم غير موجود")
    }

    func testEveryNameDetailOpens() async throws {
        for card in NamesRepo.shared.names {
            _ = try await NameDetails.shared.detail(card.id)
        }
    }
}

/// `LongText`: long texts drawn in pieces. Hand-made hard cases (the generated ones are in `LivePacksTests`).
final class LongTextTests: XCTestCase {
    func roundTrip(_ text: AttributedString, bounded: Bool = true, file: StaticString = #filePath, line: UInt = #line) {
        let pieces = LongText.split(text)
        let joined = pieces.reduce(into: AttributedString()) { $0 += $1 }
        XCTAssertEqual(String(joined.characters), String(text.characters), "النص تغيّر بعد التقطيع", file: file, line: line)
        XCTAssertEqual(LongText.colours(joined), LongText.colours(text), "الألوان تغيّرت بعد التقطيع", file: file, line: line)
        for p in pieces {
            if bounded { XCTAssertLessThanOrEqual(p.characters.count, LongText.limit * 2, file: file, line: line) }
            _ = LongText.drawn(p)
        }
    }

    func testShortTextIsOnePiece() {
        XCTAssertEqual(LongText.split(AttributedString("بسم الله")).count, 1)
    }

    func testLongPlainText() {
        let sentence = "قالَ رسولُ اللهِ صلَّى اللهُ عليه وسلَّم: إنَّما الأعمالُ بالنِّيَّاتِ، وإنَّما لكلِّ امرئٍ ما نوى. "
        roundTrip(AttributedString(String(repeating: sentence, count: 60)))
    }

    /// The crash of 2026-12-06 (iOS 17): a coloured run that starts at a combining mark (a haraka).
    func testColouredRunStartingAtAHaraka() {
        var all = AttributedString()
        for i in 0..<400 {
            all += AttributedString("ب")
            var mark = AttributedString("\u{0650}سمِ اللهِ ")
            if i % 2 == 0 { mark.foregroundColor = .red }
            all += mark
        }
        roundTrip(all)
    }

    func testOneVeryLongWord() {
        // never cut inside a word: one piece, whatever its length
        roundTrip(AttributedString(String(repeating: "ا", count: 3000)), bounded: false)
    }

    func testLineBreaksAndBlankLines() {
        roundTrip(AttributedString(String(repeating: "سطر من النص المقدس\n\n", count: 300)))
    }

    func testEmojiAndMixedScripts() {
        roundTrip(AttributedString(String(repeating: "نص عربي ﴿آية﴾ «حديث» (1) — 👍🏽 Latin text. ", count: 120)))
    }
}

/// Notification taps: where they lead, and the completion handler on the main thread.
final class NotificationTests: XCTestCase {
    func testTargets() {
        XCTAssertEqual(NotificationRouter.target(["route": "name", "nameId": 20]), .name(20))
        XCTAssertEqual(NotificationRouter.target(["route": "name", "nameId": NSNumber(value: 7)]), .name(7))
        XCTAssertEqual(NotificationRouter.target(["route": "sunnah", "fp": "abc", "stateId": 3]), .sunnah(fp: "abc", stateId: 3))
        XCTAssertNil(NotificationRouter.target([:]))
        XCTAssertNil(NotificationRouter.target(["route": "name"]))
        XCTAssertNil(NotificationRouter.target(["route": "sunnah", "fp": "abc"]))
    }

    /// The crash of 2026-12-06..10: the completion ran on a background thread and UIKit aborted the app.
    func testCompletionRunsOnTheMainThread() {
        for action in [UNNotificationDefaultActionIdentifier, "unknown-action"] {
            let done = expectation(description: action)
            DispatchQueue.global().async {
                NotificationRouter.shared.respond(action: action, info: ["route": "name", "nameId": 20]) {
                    XCTAssertTrue(Thread.isMainThread, "إنهاء معالجة الإشعار ليس على المسار الرئيسي")
                    done.fulfill()
                }
            }
            wait(for: [done], timeout: 10)
        }
    }

    func testTapOpensTheName() {
        let done = expectation(description: "tap")
        NotificationRouter.shared.respond(action: UNNotificationDefaultActionIdentifier, info: ["route": "name", "nameId": 20]) {
            done.fulfill()
        }
        wait(for: [done], timeout: 10)
        let opened = expectation(description: "pending")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            XCTAssertEqual(NotificationRouter.shared.pending?.target, .name(20))
            opened.fulfill()
        }
        wait(for: [opened], timeout: 5)
    }
}

/// Arabic matching: the same rules as the website.
final class ArabicTests: XCTestCase {
    func testNormalizeIgnoresHarakatAndHamzaForms() {
        XCTAssertEqual(Arabic.normalize("الرَّحْمَٰنُ"), Arabic.normalize("الرحمن"))
        XCTAssertEqual(Arabic.normalize("أَحَد"), Arabic.normalize("احد"))
        XCTAssertEqual(Arabic.normalize("هُدى"), Arabic.normalize("هدي"))
        XCTAssertEqual(Arabic.normalize("رَحْمَة"), Arabic.normalize("رحمه"))
        XCTAssertEqual(Arabic.normalize("  بسم   الله  "), "بسم الله")
    }

    func testTheNameIsFoundInAVerseWithHarakat() {
        let verse = "إِنَّ ٱللَّهَ غَفُورٞ رَّحِيمٞ"
        let ranges = Arabic.highlightRanges(Array(verse.unicodeScalars), Arabic.nameTerms("الرحيم"))
        XCTAssertFalse(ranges.isEmpty, "اسم «الرحيم» لم يُلوَّن في الآية")
    }

    func testCounts() {
        XCTAssertEqual(Arabic.positionsBadge(1), "1 موضع")
        XCTAssertEqual(Arabic.positionsBadge(2), "2 موضعان")
        XCTAssertEqual(Arabic.positionsBadge(5), "5 مواضع")
        XCTAssertEqual(Arabic.positionsBadge(11), "11 موضعًا")
    }
}

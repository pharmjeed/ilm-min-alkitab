import XCTest
@testable import IlmMinAlKitab

/// «نداء الإيمان»: the bundled content, the Umm al-Qura times, when calls ring, and the notifications' share of 64.
@MainActor
final class NidaTests: XCTestCase {
    private func utc(_ s: String) -> Date {
        let f = ISO8601DateFormatter()
        return f.date(from: s)!
    }

    private func assertNear(_ d: Date, _ expected: String, _ tz: TimeZone, file: StaticString = #filePath, line: UInt = #line) {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = tz
        let x = c.dateComponents([.hour, .minute], from: d)
        let got = (x.hour ?? 0) * 60 + (x.minute ?? 0)
        let p = expected.split(separator: ":").compactMap { Int($0) }
        let want = p[0] * 60 + p[1]
        XCTAssertLessThanOrEqual(abs(got - want), 2, "\(got / 60):\(got % 60) ≠ \(expected)", file: file, line: line)
    }

    // MARK: content

    func testContentDecodesWithEvidence() throws {
        let data = try XCTUnwrap(NidaStore.shared.data, "ملف النداءات غير موجود أو لا يُقرأ")
        XCTAssertGreaterThanOrEqual(data.calls.count, 40)
        XCTAssertEqual(Set(data.calls.map(\.id)).count, data.calls.count, "رقم نداء مكرر")
        var keys = Set<String>()
        for c in data.calls {
            XCTAssertFalse(c.rules.isEmpty, c.id)
            XCTAssertTrue(["day", "week", "month", "year"].contains(c.group), c.id)
            for a in c.acts {
                XCTAssertFalse(a.evidence.isEmpty, "عبادة بلا دليل: \(a.title)")
                XCTAssertTrue(a.key.range(of: "^n-[0-9a-f]{10}$", options: .regularExpression) != nil, a.key)
                keys.insert(a.key)
                for e in a.evidence { XCTAssertFalse(e.text.isEmpty, a.title) }
            }
            for v in c.quran { XCTAssertFalse(v.text.isEmpty, "\(c.id) \(v.s):\(v.a)") }
        }
        XCTAssertGreaterThan(keys.count, 150)
        XCTAssertFalse(data.atEveryPrayer.acts.isEmpty)
        // the five prayers list the acts of every prayer too
        let fajr = try XCTUnwrap(NidaStore.shared.call("fajr"))
        XCTAssertTrue(fajr.isPrayer)
        XCTAssertEqual(NidaStore.shared.acts(of: fajr).count, fajr.acts.count + data.atEveryPrayer.acts.count)
        // an act is found back from its key (the admin's list of hidden items opens its call)
        if let a = data.calls.first(where: { !$0.acts.isEmpty }) {
            XCTAssertEqual(NidaStore.shared.callId(ofKey: a.acts[0].key), a.id)
        }
    }

    func testSoundsAreBundled() {
        for s in NidaSound.allCases {
            XCTAssertNotNil(Bundle.main.url(forResource: "nida-\(s.rawValue)", withExtension: "wav"), s.rawValue)
        }
    }

    // MARK: prayer times (Umm al-Qura)

    func testMakkahTimes() throws {
        let tz = TimeZone(identifier: "Asia/Riyadh")!
        let p = try XCTUnwrap(PrayerTimes.day(year: 2024, month: 1, day: 1, lat: 21.4225, lng: 39.8262))
        assertNear(p.fajr, "05:37", tz)
        assertNear(p.sunrise, "06:58", tz)
        assertNear(p.dhuhr, "12:24", tz)
        assertNear(p.asr, "15:29", tz)
        assertNear(p.maghrib, "17:51", tz)
        assertNear(p.isha, "19:21", tz)
    }

    func testRiyadhSummerAndRamadanIsha() throws {
        let tz = TimeZone(identifier: "Asia/Riyadh")!
        let p = try XCTUnwrap(PrayerTimes.day(year: 2025, month: 6, day: 21, lat: 24.7136, lng: 46.6753))
        assertNear(p.fajr, "03:33", tz)
        assertNear(p.maghrib, "18:45", tz)
        XCTAssertEqual(p.isha.timeIntervalSince(p.maghrib), 90 * 60, accuracy: 1)
        let r = try XCTUnwrap(PrayerTimes.day(year: 2025, month: 6, day: 21, lat: 24.7136, lng: 46.6753, ramadan: true))
        XCTAssertEqual(r.isha.timeIntervalSince(r.maghrib), 120 * 60, accuracy: 1)
    }

    // MARK: when calls ring

    private var planner: NidaPlanner { NidaPlanner(place: .makkah, bedtime: 22 * 60 + 30, waking: 5 * 60) }

    func testDailyCallRingsEveryDay() throws {
        let call = try XCTUnwrap(NidaStore.shared.call("fajr"))
        let from = utc("2026-12-19T00:00:00Z")   // 3:00 Makkah
        let times = planner.occurrences(call, from: from, days: 7)
        XCTAssertEqual(times.count, 7)
        assertNear(times[0], "05:31", NidaPlace.makkah.timeZone)
        // the reader's shift moves it
        let later = planner.occurrences(call, shift: 10, from: from, days: 1)
        XCTAssertEqual(later[0].timeIntervalSince(times[0]), 600, accuracy: 1)
    }

    func testMondayFastRingsSundayEvening() throws {
        let call = try XCTUnwrap(NidaStore.shared.call("monday"))
        let times = planner.occurrences(call, from: utc("2026-12-19T00:00:00Z"), days: 14)
        XCTAssertEqual(times.count, 2)
        var c = Calendar(identifier: .gregorian)
        c.timeZone = NidaPlace.makkah.timeZone
        for t in times { XCTAssertEqual(c.component(.weekday, from: t), 1, "ليس مساء الأحد") }
    }

    func testArafahFastRingsOnTheEighth() throws {
        let call = try XCTUnwrap(NidaStore.shared.call("arafah-fast"))
        let next = try XCTUnwrap(planner.next(call, after: utc("2026-12-19T00:00:00Z")))
        XCTAssertEqual(planner.hijri(next).month, 12)
        XCTAssertEqual(planner.hijri(next).day, 8)
    }

    func testLastThirdIsBeforeFajr() throws {
        let call = try XCTUnwrap(NidaStore.shared.call("qiyam"))
        let day = utc("2026-12-19T00:00:00Z")
        let t = try XCTUnwrap(planner.anchorTime(.lastThird, on: day))
        let fajr = try XCTUnwrap(planner.anchorTime(.fajr, on: day))
        XCTAssertLessThan(t, fajr)
        XCTAssertGreaterThan(fajr.timeIntervalSince(t), 2.5 * 3600)
        XCTAssertLessThan(fajr.timeIntervalSince(t), 4.5 * 3600)
        XCTAssertFalse(planner.occurrences(call, from: day, days: 2).isEmpty)
    }

    func testEveryCallHasANextTime() {
        for c in NidaStore.shared.calls {
            XCTAssertNotNil(planner.next(c, after: utc("2026-12-19T00:00:00Z")), c.id)
        }
    }

    // MARK: words

    func testTexts() {
        XCTAssertEqual(NidaText.moment(NidaRule(anchor: .fajr, offset: 0), shift: 0), "عند أذان الفجر")
        XCTAssertEqual(NidaText.moment(NidaRule(anchor: .dhuhr, offset: -60), shift: 0), "قبل الظهر بساعة")
        XCTAssertEqual(NidaText.moment(NidaRule(anchor: .asr, offset: 30), shift: 0), "بعد العصر بـ30 دقيقة")
        XCTAssertEqual(NidaText.days(NidaRule(anchor: .isha, offset: 30, weekdays: [2], eve: true)), "مساء الأحد (الليلة التي قبله)")
        XCTAssertEqual(NidaText.days(NidaRule(anchor: .isha, offset: 30, hijriDays: [13, 14, 15], eve: true)),
                       "في الليلة التي قبل 13 و14 و15 من كل شهر هجري")
    }

    func testRouterOpensACall() {
        XCTAssertEqual(NotificationRouter.target(["route": "nida", "call": "sabah"]), .nida("sabah"))
    }
}

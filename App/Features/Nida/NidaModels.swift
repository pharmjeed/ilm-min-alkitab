import Foundation

/// «نداء الإيمان» (owner 2026-12-19): every act of worship the Quran and the sunnah tie to a time, grouped in «نداءات»
/// (a moment of the day, the week, the month or the year). The reader turns each call off, to a silent notification or
/// to a notification with one of the natural sounds. Content: Resources/Nida/nida.json, built by tools/nida/build.py
/// from the owner's clean hadith collection (every text verbatim) and the platform's Quran text. Works offline.
struct NidaData: Decodable {
    let schema: Int
    let title: String
    let source: String
    /// Answering the adhan and the dhikr after the prayer: shown inside each of the five prayers' calls.
    let atEveryPrayer: NidaBlock
    let calls: [NidaCall]
}

struct NidaBlock: Decodable {
    let acts: [NidaAct]
    let cautions: [NidaCaution]
}

struct NidaCall: Decodable, Identifiable, Hashable {
    let id: String
    let title: String
    /// day · week · month · year
    let group: String
    let rules: [NidaRule]
    let quran: [NidaVerse]
    let acts: [NidaAct]
    let cautions: [NidaCaution]

    static func == (a: NidaCall, b: NidaCall) -> Bool { a.id == b.id }
    func hash(into h: inout Hasher) { h.combine(id) }

    /// One of the five daily prayers (their call also lists `atEveryPrayer`).
    var isPrayer: Bool { NidaAnchor(rawValue: id)?.isPrayer == true }
}

/// When a call rings: `anchor` + `offset` minutes, on the days the filters allow. `eve`: the filters name the day
/// of the act (e.g. Monday's fast, the 9th of Dhul-Hijjah) and the call rings the day before it.
struct NidaRule: Decodable, Hashable {
    let anchor: NidaAnchor
    let offset: Int
    /// 1 = Sunday … 7 = Saturday (Calendar's numbering)
    var weekdays: [Int]? = nil
    /// Umm al-Qura months (1 = Muharram … 12 = Dhul-Hijjah)
    var hijriMonths: [Int]? = nil
    var hijriDays: [Int]? = nil
    var eve: Bool? = nil
}

enum NidaAnchor: String, Decodable, CaseIterable {
    case fajr, sunrise, dhuhr, asr, maghrib, isha
    /// The last third of the night that ends at this day's fajr.
    case lastThird
    /// Times the reader sets (bed, waking up).
    case bedtime, waking

    var isPrayer: Bool { [.fajr, .dhuhr, .asr, .maghrib, .isha].contains(self) }

    var label: String {
        switch self {
        case .fajr: return "الفجر"
        case .sunrise: return "الشروق"
        case .dhuhr: return "الظهر"
        case .asr: return "العصر"
        case .maghrib: return "المغرب"
        case .isha: return "العشاء"
        case .lastThird: return "الثلث الأخير من الليل"
        case .bedtime: return "وقت النوم"
        case .waking: return "وقت الاستيقاظ"
        }
    }
}

struct NidaVerse: Decodable, Hashable {
    let s: Int
    let a: Int
    let sura: String
    let text: String
}

struct NidaAct: Decodable, Identifiable, Hashable {
    /// "n-" + 10 hex: the key the super admin hides it by (platform section «nida»).
    let key: String
    let title: String
    let when: String
    let kind: String
    let evidence: [NidaEvidence]
    /// How many times (100 for «مائة مرة»): the page shows a counter.
    var count: Int? = nil
    /// The evidence is a Companion's practice, not a saying of the Prophet ﷺ (shown with a mark, owner's choice).
    var sahaba: Bool? = nil
    /// The readers' remark on its authenticity: the super admin only, for his review (not content).
    var review: String? = nil
    var id: String { key }
}

struct NidaCaution: Decodable, Identifiable, Hashable {
    let key: String
    let title: String
    let when: String
    let evidence: [NidaEvidence]
    var id: String { key }
}

struct NidaEvidence: Decodable, Hashable, Identifiable {
    /// The dorar.net id of the hadith in the collection.
    let id: String
    let text: String
    let narrator: String?
    let source: String?
    let num: String?
    let grade: String?
    let verdict: String?

    /// «صحيح مسلم (725) · صحيح»
    var reference: String {
        var s = source ?? ""
        if let num, !num.isEmpty { s += " (\(num))" }
        if let grade, !grade.isEmpty { s += s.isEmpty ? grade : " · \(grade)" }
        return s
    }
}

/// The bundled content, read once (immutable after: read from any thread, the scheduler included).
final class NidaStore: @unchecked Sendable {
    static let shared = NidaStore()
    let data: NidaData?

    private init() {
        if let url = Bundle.main.url(forResource: "nida", withExtension: "json"),
           let d = try? Data(contentsOf: url) {
            data = try? JSONDecoder().decode(NidaData.self, from: d)
        } else {
            data = nil
        }
    }

    var calls: [NidaCall] { data?.calls ?? [] }
    func call(_ id: String) -> NidaCall? { calls.first { $0.id == id } }

    /// The call an act or caution belongs to (the admin's list of hidden items opens it there).
    func callId(ofKey key: String) -> String? {
        if let d = data, d.atEveryPrayer.acts.contains(where: { $0.key == key }) || d.atEveryPrayer.cautions.contains(where: { $0.key == key }) {
            return "fajr"
        }
        return calls.first { c in c.acts.contains { $0.key == key } || c.cautions.contains { $0.key == key } }?.id
    }

    /// The acts the page lists for a call: the call's own, then (for the five prayers) those of every prayer.
    func acts(of c: NidaCall) -> [NidaAct] {
        c.isPrayer ? c.acts + (data?.atEveryPrayer.acts ?? []) : c.acts
    }

    func cautions(of c: NidaCall) -> [NidaCaution] {
        c.isPrayer ? c.cautions + (data?.atEveryPrayer.cautions ?? []) : c.cautions
    }
}

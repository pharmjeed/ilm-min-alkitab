import Foundation
import UserNotifications

/// How a call reaches the reader (owner 2026-12-19: every call is off until the reader turns it on).
enum NidaMode: String, Codable, CaseIterable, Identifiable {
    case off, notify, sound
    var id: String { rawValue }
    var label: String {
        switch self {
        case .off: return "مطفأ"
        case .notify: return "إشعار"
        case .sound: return "إشعار بصوت"
        }
    }
    var icon: String {
        switch self {
        case .off: return "bell.slash"
        case .notify: return "bell"
        case .sound: return "speaker.wave.2"
        }
    }
}

/// The natural sounds (owner: «أصوات طبيعية»), made for the app — Resources/Sounds/nida-*.wav, under 30 seconds as iOS
/// requires of a notification sound.
enum NidaSound: String, Codable, CaseIterable, Identifiable {
    case rain, stream, waves, wind, birds
    var id: String { rawValue }
    var label: String {
        switch self {
        case .rain: return "مطر"
        case .stream: return "جدول ماء"
        case .waves: return "موج البحر"
        case .wind: return "ريح"
        case .birds: return "عصافير"
        }
    }
    var icon: String {
        switch self {
        case .rain: return "cloud.rain"
        case .stream: return "drop"
        case .waves: return "water.waves"
        case .wind: return "wind"
        case .birds: return "bird"
        }
    }
    var file: String { "nida-\(rawValue).wav" }
}

/// The reader's choice for one call.
struct NidaCallSetting: Codable, Equatable {
    var mode: NidaMode = .off
    var sound: NidaSound = .rain
    /// Minutes added to the call's own time (earlier < 0 < later).
    var shift: Int = 0
}

/// The reader's choices, kept on the device (UserDefaults: readable from any thread).
enum NidaSettings {
    private static var d: UserDefaults { .standard }
    private static let callsKey = "nida.calls"
    private static let placeKey = "nida.place"
    private static let mineKey = "nida.mine.hidden"

    static func setting(_ id: String) -> NidaCallSetting { all()[id] ?? NidaCallSetting() }

    static func all() -> [String: NidaCallSetting] {
        guard let data = d.data(forKey: callsKey),
              let m = try? JSONDecoder().decode([String: NidaCallSetting].self, from: data) else { return [:] }
        return m
    }

    static func set(_ id: String, _ s: NidaCallSetting) {
        var m = all()
        m[id] = s
        d.set(try? JSONEncoder().encode(m), forKey: callsKey)
    }

    /// The city or position the times are computed for; nil until the reader picks one (Makkah meanwhile).
    static var place: NidaPlace? {
        get { d.data(forKey: placeKey).flatMap { try? JSONDecoder().decode(NidaPlace.self, from: $0) } }
        set { d.set(newValue.flatMap { try? JSONEncoder().encode($0) }, forKey: placeKey) }
    }
    static var placeOrDefault: NidaPlace { place ?? .makkah }

    /// Bed and waking-up times (minutes after midnight).
    static var bedtime: Int {
        get { d.object(forKey: "nida.bedtime") == nil ? 22 * 60 + 30 : d.integer(forKey: "nida.bedtime") }
        set { d.set(newValue, forKey: "nida.bedtime") }
    }
    static var waking: Int {
        get { d.object(forKey: "nida.waking") == nil ? 5 * 60 + 30 : d.integer(forKey: "nida.waking") }
        set { d.set(newValue, forKey: "nida.waking") }
    }

    /// Acts the reader removed from his own calls (not the admin's hiding: only on this device).
    static var mine: Set<String> {
        get { Set(d.stringArray(forKey: mineKey) ?? []) }
        set { d.set(Array(newValue), forKey: mineKey) }
    }
}

/// Times of calls: the next occurrences of a call from its rules, the place and the reader's shift.
struct NidaPlanner {
    let place: NidaPlace
    var bedtime = NidaSettings.bedtime
    var waking = NidaSettings.waking

    private var cal: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = place.timeZone
        return c
    }

    private var hijriCal: Calendar {
        var c = Calendar(identifier: .islamicUmmAlQura)
        c.timeZone = place.timeZone
        return c
    }

    /// (month, day) of the Umm al-Qura date of a civil day.
    func hijri(_ day: Date) -> (month: Int, day: Int) {
        let noon = cal.date(bySettingHour: 12, minute: 0, second: 0, of: day) ?? day
        let c = hijriCal.dateComponents([.month, .day], from: noon)
        return (c.month ?? 0, c.day ?? 0)
    }

    func prayers(_ day: Date) -> PrayerDay? {
        let c = cal.dateComponents([.year, .month, .day], from: day)
        guard let y = c.year, let m = c.month, let d = c.day else { return nil }
        return PrayerTimes.day(year: y, month: m, day: d, lat: place.lat, lng: place.lng, ramadan: hijri(day).month == 9)
    }

    /// The anchor's moment on a civil day.
    func anchorTime(_ a: NidaAnchor, on day: Date) -> Date? {
        switch a {
        case .bedtime, .waking:
            let m = a == .bedtime ? bedtime : waking
            return cal.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: day)
        case .lastThird:
            // the night from the previous day's maghrib to this day's fajr; its last third begins at 2/3
            guard let prev = cal.date(byAdding: .day, value: -1, to: day),
                  let p0 = prayers(prev), let p1 = prayers(day) else { return nil }
            let night = p1.fajr.timeIntervalSince(p0.maghrib)
            return p0.maghrib.addingTimeInterval(night * 2 / 3)
        default:
            return prayers(day)?.time(a)
        }
    }

    /// Whether a rule rings on a civil day (its filters read on the act's day: the next one for `eve`).
    func matches(_ r: NidaRule, _ day: Date) -> Bool {
        let target = r.eve == true ? (cal.date(byAdding: .day, value: 1, to: day) ?? day) : day
        if let w = r.weekdays, !w.contains(cal.component(.weekday, from: target)) { return false }
        if r.hijriMonths != nil || r.hijriDays != nil {
            let h = hijri(target)
            if let ms = r.hijriMonths, !ms.contains(h.month) { return false }
            if let ds = r.hijriDays, !ds.contains(h.day) { return false }
        }
        return true
    }

    /// The call's moments from `from` over `days` civil days, in order.
    func occurrences(_ call: NidaCall, shift: Int = 0, from: Date, days: Int) -> [Date] {
        let start = cal.startOfDay(for: from)
        var out: [Date] = []
        for i in 0..<days {
            guard let day = cal.date(byAdding: .day, value: i, to: start) else { continue }
            for r in call.rules where matches(r, day) {
                guard let t = anchorTime(r.anchor, on: day) else { continue }
                let fire = t.addingTimeInterval(TimeInterval((r.offset + shift) * 60))
                if fire > from { out.append(fire) }
            }
        }
        return out.sorted()
    }

    /// The next moment of a call within a year (the seasons come once a year).
    func next(_ call: NidaCall, shift: Int = 0, after: Date = Date()) -> Date? {
        let horizon = call.group == "day" ? 2 : call.group == "week" ? 8 : call.group == "month" ? 32 : 356
        return occurrences(call, shift: shift, from: after, days: horizon).first
    }
}

/// The notifications of the calls the reader turned on, for `ReminderScheduler` (which shares iOS's 64 among all).
enum NidaReminder {
    static let idPrefix = "nida-"
    /// Days ahead to plan; the scheduler keeps the earliest of all reminders.
    static let windowDays = 14

    struct Planned {
        let id: String
        let fire: Date
        let call: NidaCall
        let setting: NidaCallSetting
        var title: String { "نداء الإيمان · \(call.title)" }
        var userInfo: [AnyHashable: Any] { ["route": "nida", "call": call.id] }
    }

    /// One line under the title: the call's first verse, else its first acts.
    static func body(_ call: NidaCall) -> String {
        if let v = call.quran.first { return NotificationText.body("﴿\(v.text)﴾") }
        let names = NidaStore.shared.acts(of: call).prefix(2).map(\.title)
        return NotificationText.body(names.joined(separator: " · "))
    }

    static func plan(from now: Date = Date()) -> [Planned] {
        let settings = NidaSettings.all()
        let planner = NidaPlanner(place: NidaSettings.placeOrDefault)
        var out: [Planned] = []
        for call in NidaStore.shared.calls {
            guard let s = settings[call.id], s.mode != .off else { continue }
            for fire in planner.occurrences(call, shift: s.shift, from: now, days: windowDays) {
                out.append(Planned(id: idPrefix + call.id + "-" + String(Int(fire.timeIntervalSince1970)), fire: fire, call: call, setting: s))
            }
        }
        return out.sorted { $0.fire < $1.fire }
    }

    static func sound(_ s: NidaCallSetting) -> UNNotificationSound? {
        switch s.mode {
        case .off, .notify: return nil
        case .sound: return UNNotificationSound(named: UNNotificationSoundName(s.sound.file))
        }
    }
}

import Foundation

/// The words of «نداء الإيمان» (owner 2026-12-19) and how its times read.
enum NidaText {
    static let title = "نداء الإيمان"
    static let lead = "كل عبادة جاء لها وقت في القرآن والسنة: اختر ما يُنبّهك إليه، وكيف."
    static let icon = "bell.and.waves.left.and.right"

    static let groups: [(id: String, title: String)] = [
        ("day", "كل يوم"), ("week", "كل أسبوع"), ("month", "كل شهر"), ("year", "في السنة"),
    ]

    static let weekdays = ["الأحد", "الاثنين", "الثلاثاء", "الأربعاء", "الخميس", "الجمعة", "السبت"]
    static let hijriMonths = ["محرم", "صفر", "ربيع الأول", "ربيع الآخر", "جمادى الأولى", "جمادى الآخرة",
                              "رجب", "شعبان", "رمضان", "شوال", "ذو القعدة", "ذو الحجة"]
    static let months = ["يناير", "فبراير", "مارس", "أبريل", "مايو", "يونيو",
                         "يوليو", "أغسطس", "سبتمبر", "أكتوبر", "نوفمبر", "ديسمبر"]

    static func minutes(_ n: Int) -> String {
        let n = abs(n)
        if n == 1 { return "دقيقة" }
        if n == 2 { return "دقيقتين" }
        if n % 60 == 0 && n >= 60 {
            let h = n / 60
            return h == 1 ? "ساعة" : h == 2 ? "ساعتين" : "\(h) ساعات"
        }
        return n <= 10 ? "\(n) دقائق" : "\(n) دقيقة"
    }

    /// «بـ30 دقيقة» · «بساعة» (the joining mark only before a digit)
    static func by(_ m: Int) -> String {
        let w = minutes(m)
        return (w.first?.isNumber == true ? "بـ" : "ب") + w
    }

    /// «عند أذان الفجر» · «بعد الفجر بـ30 دقيقة» · «قبل الظهر بساعة» · «وقت نومك (10:30 م)».
    static func moment(_ r: NidaRule, shift: Int, bedtime: Int = NidaSettings.bedtime, waking: Int = NidaSettings.waking) -> String {
        let m = r.offset + shift
        switch r.anchor {
        case .bedtime, .waking:
            let base = r.anchor == .bedtime ? bedtime : waking
            let total = ((base + m) % 1440 + 1440) % 1440
            let what = r.anchor == .bedtime ? "وقت نومك" : "وقت استيقاظك"
            return "\(what) (\(clock(total / 60, total % 60)))"
        case .lastThird:
            if m == 0 { return "أول الثلث الأخير من الليل" }
            return m > 0 ? "بعد دخول الثلث الأخير من الليل \(by(m))" : "قبل الثلث الأخير من الليل \(by(m))"
        case .sunrise:
            if m == 0 { return "عند الشروق" }
            return m > 0 ? "بعد الشروق \(by(m))" : "قبل الشروق \(by(m))"
        default:
            if m == 0 { return "عند أذان \(r.anchor.label)" }
            return m > 0 ? "بعد \(r.anchor.label) \(by(m))" : "قبل \(r.anchor.label) \(by(m))"
        }
    }

    /// The days a rule names: «كل يوم» · «يوم الجمعة» · «مساء الأحد» · «13 و14 و15 من كل شهر هجري» · «9 ذو الحجة».
    static func days(_ r: NidaRule) -> String {
        let eve = r.eve == true
        if let w = r.weekdays, !w.isEmpty {
            if eve { return "مساء " + w.map { weekdays[($0 + 5) % 7] }.joined(separator: " و") + " (الليلة التي قبله)" }
            return "يوم " + w.map { weekdays[$0 - 1] }.joined(separator: " و")
        }
        let ds = r.hijriDays.map(list) ?? ""
        var s: String
        if let ms = r.hijriMonths {
            let mn = ms.map { hijriMonths[$0 - 1] }.joined(separator: " و")
            s = r.hijriDays == nil ? "كل يوم من \(mn)" : (ms.count > 1 ? "\(ds) من \(mn)" : "\(ds) \(mn)")
        } else if r.hijriDays != nil {
            s = "\(ds) من كل شهر هجري"
        } else {
            return "كل يوم"
        }
        return eve ? "في الليلة التي قبل \(s)" : s
    }

    /// «9 و10» · «21 إلى 30»
    private static func list(_ d: [Int]) -> String {
        if d.count > 3, let a = d.first, let b = d.last, b - a == d.count - 1 { return "\(a) إلى \(b)" }
        return d.map(String.init).joined(separator: " و")
    }

    static func clock(_ h: Int, _ m: Int) -> String {
        let h12 = h % 12 == 0 ? 12 : h % 12
        return String(format: "%d:%02d", h12, m) + (h < 12 ? " ص" : " م")
    }

    static func time(_ d: Date, _ tz: TimeZone) -> String {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = tz
        let x = c.dateComponents([.hour, .minute], from: d)
        return clock(x.hour ?? 0, x.minute ?? 0)
    }

    /// «اليوم 5:12 ص» · «غدًا 9:00 م» · «الجمعة 8:15 ص» · «بعد 43 يومًا · 9 ذو الحجة»
    static func when(_ d: Date, _ tz: TimeZone, now: Date = Date()) -> String {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = tz
        let t = time(d, tz)
        let days = c.dateComponents([.day], from: c.startOfDay(for: now), to: c.startOfDay(for: d)).day ?? 0
        if days == 0 { return "اليوم \(t)" }
        if days == 1 { return "غدًا \(t)" }
        if days < 7 { return "\(weekdays[c.component(.weekday, from: d) - 1]) \(t)" }
        let n = days <= 10 ? "\(days) أيام" : "\(days) يومًا"
        return "بعد \(n) · \(hijri(d, tz))"
    }

    /// «9 ذو الحجة 1448»
    static func hijri(_ d: Date, _ tz: TimeZone, year: Bool = false) -> String {
        var c = Calendar(identifier: .islamicUmmAlQura)
        c.timeZone = tz
        let x = c.dateComponents([.year, .month, .day], from: d)
        let s = "\(x.day ?? 1) \(hijriMonths[((x.month ?? 1) - 1 + 12) % 12])"
        return year ? "\(s) \(x.year ?? 0)" : s
    }

    /// «الجمعة 25 ديسمبر»
    static func gregorian(_ d: Date, _ tz: TimeZone) -> String {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = tz
        let x = c.dateComponents([.weekday, .day, .month], from: d)
        return "\(weekdays[(x.weekday ?? 1) - 1]) \(x.day ?? 1) \(months[((x.month ?? 1) - 1 + 12) % 12])"
    }
}

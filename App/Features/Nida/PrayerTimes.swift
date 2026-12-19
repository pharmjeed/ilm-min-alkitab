import Foundation

/// Prayer times by the Umm al-Qura method (owner 2026-12-19): fajr at the sun 18.5° below the horizon, sunrise and
/// sunset at 0.833°, asr when a shadow is its object's length plus the noon shadow, isha 90 minutes after maghrib
/// (120 in Ramadan). The standard astronomical formulas (as in PrayTimes.org), two passes. Pure, testable, offline.
struct PrayerDay: Equatable {
    let fajr: Date
    let sunrise: Date
    let dhuhr: Date
    let asr: Date
    let maghrib: Date
    let isha: Date

    func time(_ a: NidaAnchor) -> Date? {
        switch a {
        case .fajr: return fajr
        case .sunrise: return sunrise
        case .dhuhr: return dhuhr
        case .asr: return asr
        case .maghrib: return maghrib
        case .isha: return isha
        default: return nil
        }
    }
}

enum PrayerTimes {
    static let fajrAngle = 18.5
    static let ishaMinutes = 90.0
    static let ishaMinutesRamadan = 120.0

    /// The times of the civil day `y-m-d` at the place (its own time zone decides nothing: dates are absolute).
    static func day(year y: Int, month m: Int, day d: Int, lat: Double, lng: Double, ramadan: Bool = false) -> PrayerDay? {
        let jd = julian(y, m, d) - lng / (15 * 24)
        // first pass from rough times, second from the first pass (hours, local solar time)
        var t = (fajr: 5.0, sunrise: 6.0, dhuhr: 12.0, asr: 13.0, sunset: 18.0)
        for _ in 0..<2 {
            let f = sunAngleTime(fajrAngle, t.fajr / 24, jd, lat, ccw: true)
            let r = sunAngleTime(0.833, t.sunrise / 24, jd, lat, ccw: true)
            let z = midDay(t.dhuhr / 24, jd)
            let a = asrTime(1, t.asr / 24, jd, lat)
            let s = sunAngleTime(0.833, t.sunset / 24, jd, lat, ccw: false)
            guard let r, let s, let a else { return nil }   // polar day / night: no times
            // high latitudes where the sun never reaches 18.5°: a seventh of the night before sunrise
            let night = 24 - (s - r)
            t = (f ?? (r - night / 7), r, z, a, s)
        }
        let isha = t.sunset + (ramadan ? ishaMinutesRamadan : ishaMinutes) / 60
        // local solar hours → UTC hours of that date
        let base = utcMidnight(y, m, d)
        func at(_ h: Double) -> Date { base.addingTimeInterval(((h - lng / 15) * 3600).rounded()) }
        return PrayerDay(fajr: at(t.fajr), sunrise: at(t.sunrise), dhuhr: at(t.dhuhr), asr: at(t.asr),
                         maghrib: at(t.sunset), isha: at(isha))
    }

    // MARK: astronomy

    private static func rad(_ d: Double) -> Double { d * .pi / 180 }
    private static func deg(_ r: Double) -> Double { r * 180 / .pi }
    private static func fix(_ a: Double, _ b: Double) -> Double { let x = a - b * floor(a / b); return x < 0 ? x + b : x }

    static func julian(_ y: Int, _ m: Int, _ d: Int) -> Double {
        var y = y, m = m
        if m <= 2 { y -= 1; m += 12 }
        let a = floor(Double(y) / 100)
        let b = 2 - a + floor(a / 4)
        return floor(365.25 * Double(y + 4716)) + floor(30.6001 * Double(m + 1)) + Double(d) + b - 1524.5
    }

    /// Declination (degrees) and equation of time (hours).
    private static func sun(_ jd: Double) -> (decl: Double, eqt: Double) {
        let D = jd - 2451545.0
        let g = fix(357.529 + 0.98560028 * D, 360)
        let q = fix(280.459 + 0.98564736 * D, 360)
        let L = fix(q + 1.915 * sin(rad(g)) + 0.020 * sin(rad(2 * g)), 360)
        let e = 23.439 - 0.00000036 * D
        let ra = fix(deg(atan2(cos(rad(e)) * sin(rad(L)), cos(rad(L)))) / 15, 24)
        let eqt = q / 15 - ra
        let decl = deg(asin(sin(rad(e)) * sin(rad(L))))
        return (decl, eqt)
    }

    private static func midDay(_ t: Double, _ jd: Double) -> Double {
        fix(12 - sun(jd + t).eqt, 24)
    }

    /// The time the sun is `angle` degrees below the horizon, before (ccw) or after noon; nil when it never is.
    private static func sunAngleTime(_ angle: Double, _ t: Double, _ jd: Double, _ lat: Double, ccw: Bool) -> Double? {
        let decl = sun(jd + t).decl
        let noon = midDay(t, jd)
        let c = (-sin(rad(angle)) - sin(rad(decl)) * sin(rad(lat))) / (cos(rad(decl)) * cos(rad(lat)))
        guard c >= -1, c <= 1 else { return nil }
        let h = deg(acos(c)) / 15
        return noon + (ccw ? -h : h)
    }

    private static func asrTime(_ factor: Double, _ t: Double, _ jd: Double, _ lat: Double) -> Double? {
        let decl = sun(jd + t).decl
        let angle = -deg(atan(1 / (factor + tan(rad(abs(lat - decl))))))
        return sunAngleTime(angle, t, jd, lat, ccw: false)
    }

    private static func utcMidnight(_ y: Int, _ m: Int, _ d: Int) -> Date {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c.date(from: DateComponents(year: y, month: m, day: d)) ?? Date(timeIntervalSince1970: 0)
    }
}

/// Where the times are computed: a city from the list, or the reader's own position.
struct NidaPlace: Codable, Equatable, Hashable, Identifiable {
    let name: String
    let lat: Double
    let lng: Double
    /// The place's clock (the device's own one for «موقعي الحالي»).
    let tz: String
    var id: String { name }
    var timeZone: TimeZone { TimeZone(identifier: tz) ?? .current }

    static let makkah = NidaPlace(name: "مكة المكرمة", lat: 21.4225, lng: 39.8262, tz: "Asia/Riyadh")

    /// The cities offered when the reader does not share his position.
    static let cities: [NidaPlace] = [
        makkah,
        NidaPlace(name: "المدينة المنورة", lat: 24.4672, lng: 39.6111, tz: "Asia/Riyadh"),
        NidaPlace(name: "الرياض", lat: 24.7136, lng: 46.6753, tz: "Asia/Riyadh"),
        NidaPlace(name: "جدة", lat: 21.4858, lng: 39.1925, tz: "Asia/Riyadh"),
        NidaPlace(name: "الدمام", lat: 26.4207, lng: 50.0888, tz: "Asia/Riyadh"),
        NidaPlace(name: "الخبر", lat: 26.2172, lng: 50.1971, tz: "Asia/Riyadh"),
        NidaPlace(name: "الأحساء", lat: 25.3647, lng: 49.5856, tz: "Asia/Riyadh"),
        NidaPlace(name: "الجبيل", lat: 27.0046, lng: 49.6460, tz: "Asia/Riyadh"),
        NidaPlace(name: "حفر الباطن", lat: 28.4342, lng: 45.9636, tz: "Asia/Riyadh"),
        NidaPlace(name: "بريدة", lat: 26.3260, lng: 43.9750, tz: "Asia/Riyadh"),
        NidaPlace(name: "عنيزة", lat: 26.0843, lng: 43.9935, tz: "Asia/Riyadh"),
        NidaPlace(name: "حائل", lat: 27.5114, lng: 41.7208, tz: "Asia/Riyadh"),
        NidaPlace(name: "الطائف", lat: 21.2703, lng: 40.4158, tz: "Asia/Riyadh"),
        NidaPlace(name: "ينبع", lat: 24.0895, lng: 38.0618, tz: "Asia/Riyadh"),
        NidaPlace(name: "تبوك", lat: 28.3838, lng: 36.5550, tz: "Asia/Riyadh"),
        NidaPlace(name: "سكاكا", lat: 29.9697, lng: 40.2064, tz: "Asia/Riyadh"),
        NidaPlace(name: "عرعر", lat: 30.9753, lng: 41.0381, tz: "Asia/Riyadh"),
        NidaPlace(name: "الباحة", lat: 20.0129, lng: 41.4677, tz: "Asia/Riyadh"),
        NidaPlace(name: "أبها", lat: 18.2164, lng: 42.5053, tz: "Asia/Riyadh"),
        NidaPlace(name: "خميس مشيط", lat: 18.3000, lng: 42.7333, tz: "Asia/Riyadh"),
        NidaPlace(name: "جازان", lat: 16.8892, lng: 42.5511, tz: "Asia/Riyadh"),
        NidaPlace(name: "نجران", lat: 17.4924, lng: 44.1277, tz: "Asia/Riyadh"),
        NidaPlace(name: "الكويت", lat: 29.3759, lng: 47.9774, tz: "Asia/Kuwait"),
        NidaPlace(name: "المنامة", lat: 26.2285, lng: 50.5860, tz: "Asia/Bahrain"),
        NidaPlace(name: "الدوحة", lat: 25.2854, lng: 51.5310, tz: "Asia/Qatar"),
        NidaPlace(name: "أبوظبي", lat: 24.4539, lng: 54.3773, tz: "Asia/Dubai"),
        NidaPlace(name: "دبي", lat: 25.2048, lng: 55.2708, tz: "Asia/Dubai"),
        NidaPlace(name: "مسقط", lat: 23.5880, lng: 58.3829, tz: "Asia/Muscat"),
        NidaPlace(name: "صنعاء", lat: 15.3694, lng: 44.1910, tz: "Asia/Aden"),
        NidaPlace(name: "عمّان", lat: 31.9454, lng: 35.9284, tz: "Asia/Amman"),
        NidaPlace(name: "القدس", lat: 31.7683, lng: 35.2137, tz: "Asia/Jerusalem"),
        NidaPlace(name: "دمشق", lat: 33.5138, lng: 36.2765, tz: "Asia/Damascus"),
        NidaPlace(name: "بيروت", lat: 33.8938, lng: 35.5018, tz: "Asia/Beirut"),
        NidaPlace(name: "بغداد", lat: 33.3152, lng: 44.3661, tz: "Asia/Baghdad"),
        NidaPlace(name: "القاهرة", lat: 30.0444, lng: 31.2357, tz: "Africa/Cairo"),
        NidaPlace(name: "الخرطوم", lat: 15.5007, lng: 32.5599, tz: "Africa/Khartoum"),
        NidaPlace(name: "طرابلس", lat: 32.8872, lng: 13.1913, tz: "Africa/Tripoli"),
        NidaPlace(name: "تونس", lat: 36.8065, lng: 10.1815, tz: "Africa/Tunis"),
        NidaPlace(name: "الجزائر", lat: 36.7538, lng: 3.0588, tz: "Africa/Algiers"),
        NidaPlace(name: "الرباط", lat: 34.0209, lng: -6.8416, tz: "Africa/Casablanca"),
        NidaPlace(name: "إسطنبول", lat: 41.0082, lng: 28.9784, tz: "Europe/Istanbul"),
        NidaPlace(name: "لندن", lat: 51.5074, lng: -0.1278, tz: "Europe/London"),
        NidaPlace(name: "باريس", lat: 48.8566, lng: 2.3522, tz: "Europe/Paris"),
        NidaPlace(name: "نيويورك", lat: 40.7128, lng: -74.0060, tz: "America/New_York"),
        NidaPlace(name: "كوالالمبور", lat: 3.1390, lng: 101.6869, tz: "Asia/Kuala_Lumpur"),
        NidaPlace(name: "جاكرتا", lat: -6.2088, lng: 106.8456, tz: "Asia/Jakarta"),
    ]
}

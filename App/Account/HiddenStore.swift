import Foundation
import Observation

/// The kinds of item the super admin can hide from everyone (platform `lib/hidden/items.ts`).
enum HiddenSection: String, Codable, CaseIterable {
    case names, sunan, qawl, shaytan, nida

    /// How the admin page names the kind.
    var label: String {
        switch self {
        case .names: return "موضع اسم"
        case .sunan: return "سنّة"
        case .qawl: return "قول"
        case .shaytan: return "آية أو حديث من «الشيطان»"
        case .nida: return "عبادة من «نداء الإيمان»"
        }
    }

    /// A Quran position of a name: "<nameId>:<surah>:<ayah>".
    static func positionKey(name: Int, surah: Int, ayah: Int) -> String { "\(name):\(surah):\(ayah)" }
}

/// One row of the admin page's list.
struct HiddenEntry: Identifiable, Decodable, Hashable {
    let section: HiddenSection
    let key: String
    let label: String?
    let created_at: String?
    var id: String { "\(section.rawValue)|\(key)" }

    var date: Date? {
        guard let s = created_at else { return nil }
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: s) { return d }
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: s)
    }
}

/// Items the owner (super admin) hid from everyone, from the platform's public list `/api/app/v1/hidden`.
/// Read at launch and whenever the app comes to the front; the last list is kept on the device so hidden
/// items stay hidden offline. Hidden items are filtered for everyone except the super admin, who keeps seeing
/// them in place with a «مخفي عن الجميع» mark (owner 2026-11-30) and shows them again from the item itself,
/// from each section's «المخفيات» list, or from «لوحة المدير العام». Counts in the packs are not rewritten.
@MainActor @Observable
final class HiddenStore {
    static let shared = HiddenStore()

    private(set) var names: Set<String> = []
    private(set) var sunan: Set<String> = []
    private(set) var qawl: Set<String> = []
    private(set) var shaytan: Set<String> = []
    /// «نداء الإيمان»: act / caution keys ("n-" + 10 hex) of Resources/Nida/nida.json
    private(set) var nida: Set<String> = []
    /// Names that have at least one hidden position (so untouched names are passed through as they are).
    private(set) var namesWithHidden: Set<Int> = []
    /// From `/api/app/v1/me/role`; false when signed out. Admin controls show only when true.
    private(set) var isSuperAdmin = false

    private static let cacheKey = "hidden.cache.v1"
    /// Where to open an item hidden from this device (the verse number of a position, the state of a saying):
    /// the keys alone do not carry it. "<section>|<key>" → hint.
    private(set) var hints: [String: Int] = [:]
    private static let hintsKey = "hidden.hints.v1"
    private var loading = false

    private struct Lists: Codable {
        var names: [String]
        var sunan: [String]
        var qawl: [String]
        /// Absent from lists saved before the section existed.
        var shaytan: [String]
        var nida: [String]

        init(names: [String], sunan: [String], qawl: [String], shaytan: [String], nida: [String]) {
            self.names = names
            self.sunan = sunan
            self.qawl = qawl
            self.shaytan = shaytan
            self.nida = nida
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            names = try c.decode([String].self, forKey: .names)
            sunan = try c.decode([String].self, forKey: .sunan)
            qawl = try c.decodeIfPresent([String].self, forKey: .qawl) ?? []
            shaytan = try c.decodeIfPresent([String].self, forKey: .shaytan) ?? []
            nida = try c.decodeIfPresent([String].self, forKey: .nida) ?? []
        }
    }

    private init() {
        if let d = UserDefaults.standard.data(forKey: Self.cacheKey), let l = try? JSONDecoder().decode(Lists.self, from: d) {
            apply(l)
        }
        if let h = UserDefaults.standard.dictionary(forKey: Self.hintsKey) as? [String: Int] { hints = h }
    }

    // MARK: lookups

    func isHidden(_ section: HiddenSection, _ key: String) -> Bool {
        switch section {
        case .names: return names.contains(key)
        case .sunan: return sunan.contains(key)
        case .qawl: return qawl.contains(key)
        case .shaytan: return shaytan.contains(key)
        case .nida: return nida.contains(key)
        }
    }

    func isHidden(name: Int, surah: Int, ayah: Int) -> Bool {
        namesWithHidden.contains(name) && names.contains(HiddenSection.positionKey(name: name, surah: surah, ayah: ayah))
    }

    func count(_ section: HiddenSection) -> Int {
        switch section {
        case .names: return names.count
        case .sunan: return sunan.count
        case .qawl: return qawl.count
        case .shaytan: return shaytan.count
        case .nida: return nida.count
        }
    }

    func hint(_ section: HiddenSection, _ key: String) -> Int? { hints["\(section.rawValue)|\(key)"] }

    func isHidden(sunnah fp: String) -> Bool { sunan.contains(fp) }
    func isHidden(saying fp: String) -> Bool { qawl.contains(fp) }
    func isHidden(shaytan fp: String) -> Bool { shaytan.contains(fp) }

    /// A saved item that points at a hidden position or sunnah.
    func isHidden(_ k: SavedKey) -> Bool {
        switch k {
        case .position(let n, let s, let a): return isHidden(name: n, surah: s, ayah: a)
        case .sunnah(let fp): return isHidden(sunnah: fp)
        case .saying(let fp, _): return isHidden(saying: fp)
        case .shaytan(let fp): return isHidden(shaytan: fp)
        default: return false
        }
    }

    // MARK: filtering — hidden from everyone but the super admin (he sees them in place, marked)

    func conceals(sunnah fp: String) -> Bool { !isSuperAdmin && isHidden(sunnah: fp) }
    func conceals(saying fp: String) -> Bool { !isSuperAdmin && isHidden(saying: fp) }
    func conceals(shaytan fp: String) -> Bool { !isSuperAdmin && isHidden(shaytan: fp) }
    func conceals(nida key: String) -> Bool { !isSuperAdmin && nida.contains(key) }
    func conceals(_ k: SavedKey) -> Bool { !isSuperAdmin && isHidden(k) }

    // MARK: loading

    /// Reads the public list. `fresh` bypasses the CDN's short cache (after the admin's own change).
    func refresh(fresh: Bool = false) async {
        if loading && !fresh { return }
        loading = true
        defer { loading = false }
        var path = "/api/app/v1/hidden"
        if fresh { path += "?t=\(Int(Date().timeIntervalSince1970))" }
        var req = URLRequest(url: Site.url(path))
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.timeoutInterval = 20
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let l = try? JSONDecoder().decode(Lists.self, from: data) else { return }   // offline: keep the last list
        apply(l)
        if let d = try? JSONEncoder().encode(l) { UserDefaults.standard.set(d, forKey: Self.cacheKey) }
    }

    /// Asks the platform whether the signed-in account is the super admin.
    func refreshRole() async {
        guard let token = await Account.shared.accessToken() else { isSuperAdmin = false; return }
        var req = URLRequest(url: Site.url("/api/app/v1/me/role"))
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        struct Role: Decodable { let superAdmin: Bool }
        guard let (data, resp) = try? await URLSession.shared.data(for: req) else { return }   // offline: keep it
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if code == 200, let r = try? JSONDecoder().decode(Role.self, from: data) {
            isSuperAdmin = r.superAdmin
        } else if code == 401 || code == 403 || code == 404 {
            isSuperAdmin = false
        }
    }

    /// Signed out: no admin controls.
    func signedOut() { isSuperAdmin = false }

    // MARK: admin

    /// Hides an item from everyone (or shows it again). The change shows at once on this device.
    func set(_ section: HiddenSection, key: String, hidden: Bool, label: String?, hint: Int? = nil) async -> Bool {
        guard isSuperAdmin, let token = await Account.shared.accessToken() else { return false }
        var req = URLRequest(url: Site.url("/api/app/v1/admin/hidden"))
        req.httpMethod = "POST"
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        var body: [String: Any] = ["section": section.rawValue, "key": key, "hidden": hidden]
        if let label, !label.isEmpty { body["label"] = String(label.prefix(300)) }
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        guard let (_, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200 else { return false }
        var l = Lists(names: Array(names), sunan: Array(sunan), qawl: Array(qawl), shaytan: Array(shaytan), nida: Array(nida))
        func edit(_ a: inout [String]) {
            a.removeAll { $0 == key }
            if hidden { a.append(key) }
        }
        switch section {
        case .names: edit(&l.names)
        case .sunan: edit(&l.sunan)
        case .qawl: edit(&l.qawl)
        case .shaytan: edit(&l.shaytan)
        case .nida: edit(&l.nida)
        }
        apply(l)
        if let d = try? JSONEncoder().encode(l) { UserDefaults.standard.set(d, forKey: Self.cacheKey) }
        let hk = "\(section.rawValue)|\(key)"
        if hidden, let hint { hints[hk] = hint } else if !hidden { hints[hk] = nil }
        UserDefaults.standard.set(hints, forKey: Self.hintsKey)
        await refresh(fresh: true)
        return true
    }

    /// The admin page's list, newest first as the platform gives it; nil when it could not be read.
    func adminList() async -> [HiddenEntry]? {
        guard let token = await Account.shared.accessToken() else { return nil }
        var req = URLRequest(url: Site.url("/api/app/v1/admin/hidden"))
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        struct Body: Decodable { let items: [Row] }
        struct Row: Decodable {
            let section: String
            let key: String
            let label: String?
            let created_at: String?
        }
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let b = try? JSONDecoder().decode(Body.self, from: data) else { return nil }
        return b.items.compactMap { r in
            HiddenSection(rawValue: r.section).map { HiddenEntry(section: $0, key: r.key, label: r.label, created_at: r.created_at) }
        }
    }

    private func apply(_ l: Lists) {
        names = Set(l.names)
        sunan = Set(l.sunan)
        qawl = Set(l.qawl)
        shaytan = Set(l.shaytan)
        nida = Set(l.nida)
        namesWithHidden = Set(l.names.compactMap { k in k.split(separator: ":").first.flatMap { Int($0) } })
    }
}

extension NameDetail {
    /// The same detail without its hidden positions (numbering `i` / `of` kept as published).
    /// The super admin keeps them (marked on their cards).
    @MainActor
    func withoutHiddenPositions() -> NameDetail {
        let store = HiddenStore.shared
        guard !store.isSuperAdmin, store.namesWithHidden.contains(id) else { return self }
        let kept = verses.filter { !store.isHidden(name: id, surah: $0.s, ayah: $0.a) }
        if kept.count == verses.count { return self }
        return NameDetail(id: id, name: name, compound: compound, meaning: meaning, teaches: teaches,
                          whenRecall: whenRecall, whenPray: whenPray, summary: summary, verses: kept,
                          hadiths: hadiths, sunnah: sunnah, situations: situations)
    }
}

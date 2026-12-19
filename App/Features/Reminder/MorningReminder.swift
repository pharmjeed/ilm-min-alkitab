import Foundation
import UserNotifications

/// «تذكير الصباح»: a rolling window of local notifications, one a day at the chosen time (default 07:00), each naming
/// that day's «اسم اليوم» — the website's rule evaluated at the moment it fires — and opening its page.
/// Rescheduled at launch / return to the app, when the time or the switch changes, and after a content update.
enum MorningReminder {
    static let idPrefix = "morning-"
    static let windowDays = 30

    private static var d: UserDefaults { .standard }
    static var enabled: Bool { d.object(forKey: "reminder.enabled") == nil ? true : d.bool(forKey: "reminder.enabled") }
    static var hour: Int { d.object(forKey: "reminder.hour") == nil ? 7 : d.integer(forKey: "reminder.hour") }
    static var minute: Int { d.object(forKey: "reminder.minute") == nil ? 0 : d.integer(forKey: "reminder.minute") }

    static func allowed(_ s: UNAuthorizationStatus) -> Bool {
        switch s {
        case .authorized, .provisional, .ephemeral: return true
        default: return false
        }
    }

    struct Planned {
        let id: String
        let fire: Date
        let card: NameCard
        var title: String { "اسم اليوم: \(card.name)" }
        var body: String { NotificationText.body(card.excerpt) }
        var userInfo: [AnyHashable: Any] { ["route": "name", "nameId": card.id] }
    }

    /// The next `windowDays` mornings after `now`.
    static func plan(from now: Date = Date(), calendar: Calendar = .current) -> [Planned] {
        var out: [Planned] = []
        let today = calendar.startOfDay(for: now)
        let g = Calendar(identifier: .gregorian)
        for offset in 0...windowDays {
            guard out.count < windowDays,
                  let day = calendar.date(byAdding: .day, value: offset, to: today),
                  let fire = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day),
                  fire > now,
                  let card = NamesRepo.shared.nameOfDay(fire) else { continue }
            let c = g.dateComponents(in: calendar.timeZone, from: fire)
            let id = idPrefix + String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
            out.append(Planned(id: id, fire: fire, card: card))
        }
        return out
    }
}

/// «تذكير المساء» (owner 2026-11-26: «إشعار هادئ مرة أو مرتين في اليوم»): «سنّة اليوم» of «برنامج اليوم والليلة» — the
/// same sunnah as the home widget — at the chosen time (default 21:00), opening its page.
enum EveningReminder {
    static let idPrefix = "evening-"

    private static var d: UserDefaults { .standard }
    static var enabled: Bool { d.object(forKey: "evening.enabled") == nil ? true : d.bool(forKey: "evening.enabled") }
    static var hour: Int { d.object(forKey: "evening.hour") == nil ? 21 : d.integer(forKey: "evening.hour") }
    static var minute: Int { d.object(forKey: "evening.minute") == nil ? 0 : d.integer(forKey: "evening.minute") }

    struct Planned {
        let id: String
        let fire: Date
        let sunnah: Today.Sunnah
        var title: String { "سنّة اليوم · \(sunnah.time)" }
        var body: String { sunnah.fruit.map { "\(sunnah.todo) ← \($0)" } ?? sunnah.todo }
        var userInfo: [AnyHashable: Any] { ["route": "sunnah", "fp": sunnah.fp, "stateId": sunnah.stateId] }
    }

    /// The next `MorningReminder.windowDays` evenings after `now`.
    static func plan(from now: Date = Date(), calendar: Calendar = .current) -> [Planned] {
        let content = Today.Content.app
        var out: [Planned] = []
        let today = calendar.startOfDay(for: now)
        let g = Calendar(identifier: .gregorian)
        for offset in 0...MorningReminder.windowDays {
            guard out.count < MorningReminder.windowDays,
                  let day = calendar.date(byAdding: .day, value: offset, to: today),
                  let fire = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day),
                  fire > now,
                  let s = content.sunnah(fire) else { continue }
            let c = g.dateComponents(in: calendar.timeZone, from: fire)
            let id = idPrefix + String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
            out.append(Planned(id: id, fire: fire, sunnah: s))
        }
        return out
    }
}

/// Serialises rescheduling (each run removes the window and adds it again).
@MainActor
final class ReminderScheduler {
    static let shared = ReminderScheduler()
    private var last: Task<Int, Never>?

    /// Returns the number of morning notifications now pending.
    @discardableResult
    func reschedule() -> Task<Int, Never> {
        let previous = last
        let task: Task<Int, Never> = Task {
            _ = await previous?.value
            return await ReminderScheduler.apply()
        }
        last = task
        return task
    }

    /// iOS keeps 64 pending notifications per app; a few stay free for the buttons' instant ones («اسم آخر»).
    static let maxPending = 60

    /// One notification to add.
    private struct Pending {
        let id: String
        let title: String
        let body: String
        let info: [AnyHashable: Any]
        let fire: Date
        let thread: String
        let category: String?
        let sound: UNNotificationSound?
    }

    nonisolated private static func apply() async -> Int {
        let center = UNUserNotificationCenter.current()
        let old = await center.pendingNotificationRequests().map(\.identifier)
            .filter { $0.hasPrefix(MorningReminder.idPrefix) || $0.hasPrefix(EveningReminder.idPrefix) || $0.hasPrefix(NidaReminder.idPrefix) }
        center.removePendingNotificationRequests(withIdentifiers: old)
        let status = await center.notificationSettings().authorizationStatus
        guard MorningReminder.allowed(status) else { return 0 }
        // every reminder of every kind, then the earliest `maxPending` of them (the calls of «نداء الإيمان» can be
        // several a day; the morning and evening ones are planned 30 days ahead and simply wait their turn)
        var all: [Pending] = []
        if MorningReminder.enabled {
            for p in MorningReminder.plan() {
                all.append(Pending(id: p.id, title: p.title, body: p.body, info: p.userInfo, fire: p.fire, thread: "morning",
                                   category: NotificationActions.nameCategory, sound: .default))
            }
        }
        if EveningReminder.enabled {
            for p in EveningReminder.plan() {
                all.append(Pending(id: p.id, title: p.title, body: p.body, info: p.userInfo, fire: p.fire, thread: "evening",
                                   category: NotificationActions.sunnahCategory, sound: .default))
            }
        }
        for p in NidaReminder.plan() {
            all.append(Pending(id: p.id, title: p.title, body: NidaReminder.body(p.call), info: p.userInfo, fire: p.fire,
                               thread: "nida-" + p.call.id, category: nil, sound: NidaReminder.sound(p.setting)))
        }
        all.sort { $0.fire < $1.fire }
        var n = 0
        for p in all.prefix(maxPending) {
            let content = UNMutableNotificationContent()
            content.title = p.title
            content.body = p.body
            if let sound = p.sound { content.sound = sound }   // «إشعار» of «نداء الإيمان»: silent
            content.threadIdentifier = p.thread
            content.userInfo = p.info
            // its buttons: «اسم آخر» on a name, «تمّت» and «سنّة أخرى» on a sunnah
            if let c = p.category { content.categoryIdentifier = c }
            let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: p.fire)
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            do {
                try await center.add(UNNotificationRequest(identifier: p.id, content: content, trigger: trigger))
                n += 1
            } catch {}
        }
        return n
    }
}

// NotificationText (the shortened excerpt) lives in Shared/Today.swift — the widget uses it too.

/// The notifications' buttons (owner 2026-11-27), shown when the reader presses on a notification: on a name «اسم آخر»
/// (another name arrives at once), on a sunnah «تمّت» (ends the day's card on the lock screen) and «سنّة أخرى». They
/// run in the background, without opening the app.
enum NotificationActions {
    static let nameCategory = "name"
    static let sunnahCategory = "sunnah"
    static let anotherName = "another-name"
    static let anotherSunnah = "another-sunnah"
    static let done = "done"
    /// Sent by the buttons; not touched by the morning / evening rescheduling.
    static let extraPrefix = "extra-"

    static func register() {
        let another = UNNotificationAction(identifier: anotherName, title: "اسم آخر", options: [],
                                           icon: UNNotificationActionIcon(systemImageName: "arrow.triangle.2.circlepath"))
        let finished = UNNotificationAction(identifier: done, title: "تمّت", options: [],
                                            icon: UNNotificationActionIcon(systemImageName: "checkmark.circle"))
        let otherSunnah = UNNotificationAction(identifier: anotherSunnah, title: "سنّة أخرى", options: [],
                                               icon: UNNotificationActionIcon(systemImageName: "arrow.triangle.2.circlepath"))
        UNUserNotificationCenter.current().setNotificationCategories([
            UNNotificationCategory(identifier: nameCategory, actions: [another], intentIdentifiers: []),
            UNNotificationCategory(identifier: sunnahCategory, actions: [finished, otherSunnah], intentIdentifiers: []),
        ])
    }

    /// Runs a button; false when the response is a plain tap (the page opens).
    static func handle(_ action: String) async -> Bool {
        switch action {
        case anotherName: await sendRandomName(); return true
        case anotherSunnah: await sendRandomSunnah(); return true
        case done: await LiveToday.finishToday(); return true
        default: return false
        }
    }

    private static func sendRandomName() async {
        let c = await MainActor.run { Today.Content.app }
        guard let id = c.names?.names.randomElement()?.id, let n = c.name(id: id) else { return }
        await send(title: "اسم من أسماء الله: \(n.name)", body: NotificationText.body(n.excerpt),
                   info: ["route": "name", "nameId": n.id], category: nameCategory, thread: "morning")
    }

    private static func sendRandomSunnah() async {
        guard let s = await SiriText.randomSunnah() else { return }
        await send(title: "سنّة · \(s.time)", body: s.fruit.map { "\(s.todo) ← \($0)" } ?? s.todo,
                   info: ["route": "sunnah", "fp": s.fp, "stateId": s.stateId], category: sunnahCategory, thread: "evening")
    }

    private static func send(title: String, body: String, info: [AnyHashable: Any], category: String, thread: String) async {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.threadIdentifier = thread
        content.userInfo = info
        content.categoryIdentifier = category
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        try? await UNUserNotificationCenter.current()
            .add(UNNotificationRequest(identifier: extraPrefix + UUID().uuidString, content: content, trigger: trigger))
    }
}

/// Notification taps → the name or sunnah page (cold start included: the request waits until the tab shell consumes it).
final class NotificationRouter: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationRouter()

    struct Open: Equatable {
        let token = UUID()
        let target: Target
    }

    /// Where a tap leads: the name page (morning), the sunnah page (evening).
    enum Target: Equatable {
        case name(Int)
        case sunnah(fp: String, stateId: Int)
        /// A call of «نداء الإيمان»
        case nida(String)
    }

    @Published var pending: Open?

    private static func int(_ v: Any?) -> Int? { (v as? Int) ?? (v as? NSNumber)?.intValue }

    static func nameId(_ info: [AnyHashable: Any]) -> Int? {
        guard (info["route"] as? String) == "name" else { return nil }
        return int(info["nameId"])
    }

    static func target(_ info: [AnyHashable: Any]) -> Target? {
        if let id = nameId(info) { return .name(id) }
        if (info["route"] as? String) == "nida", let id = info["call"] as? String { return .nida(id) }
        if (info["route"] as? String) == "sunnah", let fp = info["fp"] as? String, let st = int(info["stateId"]) {
            return .sunnah(fp: fp, stateId: st)
        }
        return nil
    }

    func open(userInfo: [AnyHashable: Any]) {
        guard let t = Self.target(userInfo) else { return }
        Task { @MainActor in self.pending = Open(target: t) }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        respond(action: response.actionIdentifier, info: response.notification.request.content.userInfo,
                completion: completionHandler)
    }

    /// A tap or a button of a notification. The completion runs on the main actor: it makes UIKit update the app
    /// snapshot, which must happen on the main thread — called from a background task it aborted the app on every tap
    /// (TestFlight reports 2026-12-06..10). Tests: `NotificationTests`, `NotificationTapUITests`.
    func respond(action: String, info: [AnyHashable: Any], completion: @escaping () -> Void) {
        Task { @MainActor in
            // a button of the notification (NotificationActions), else a tap: the page
            if await !NotificationActions.handle(action) { self.open(userInfo: info) }
            completion()
        }
    }

    /// The morning notification also shows while the app is open.
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }
}

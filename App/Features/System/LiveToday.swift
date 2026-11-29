import ActivityKit
import Foundation

/// «العرض الكبير على شاشة القفل» (owner 2026-11-26), on by default and switched in «المزيد»: starts the day's card (a Live Activity)
/// when the app comes to the front — once a day, so a card the reader swiped away or ended with «تمّت» does not come
/// back until the next day. iOS only lets an app start one while it is in front (or by a push from a server), keeps
/// it active for about 8 hours and removes it from the lock screen 4 hours later.
@MainActor
enum LiveToday {
    static let key = "live.enabled"
    /// On unless switched off in «المزيد» (owner 2026-11-26: everything is enabled from the first launch, and changed
    /// afterwards in the app's settings).
    static var isOn: Bool { UserDefaults.standard.object(forKey: key) as? Bool ?? true }
    private static let shownKey = "live.shown.day"

    /// «تمّت» on the card runs inside the app: call once at launch.
    nonisolated static func prepare() {
        TodayActivityHook.done = { await LiveToday.end() }
    }

    /// Marks a link opened from the card itself: opening it ends the card like «تمّت» (owner 2026-11-29).
    static let fromCard = "?from=live"

    /// What the card shows: the day's sunnah with its result; the day's name when there is no sunnah.
    static func state(_ c: Today.Content, _ now: Date) -> TodayActivityAttributes.ContentState? {
        if let s = c.sunnah(now) {
            return TodayActivityAttributes.ContentState(header: "سنّة اليوم", title: s.todo, serif: false,
                                                        line: s.fruit.map { "← \($0)" }, green: true,
                                                        link: Today.link(s).absoluteString + fromCard)
        }
        if let n = c.name(now) {
            return TodayActivityAttributes.ContentState(header: "اسم اليوم", title: n.name, serif: true,
                                                        line: NotificationText.body(n.excerpt, max: 90), green: false,
                                                        link: Today.link(n).absoluteString + fromCard)
        }
        return nil
    }

    /// The app came to the front, or the switch changed (`byUser`: start it even if it was shown today).
    static func refresh(byUser: Bool = false, now: Date = Date()) async {
        let d = UserDefaults.standard
        let day = Today.dayNumber(now)
        let running = Activity<TodayActivityAttributes>.activities
        guard isOn, ActivityAuthorizationInfo().areActivitiesEnabled, let s = state(.app, now) else {
            for a in running { await a.end(nil, dismissalPolicy: .immediate) }
            return
        }
        let content = ActivityContent(state: s, staleDate: nil)
        if let a = running.first(where: { $0.attributes.day == day && $0.activityState == .active }) {
            if a.content.state != s { await a.update(content) }
            return
        }
        // yesterday's card
        for a in running { await a.end(nil, dismissalPolicy: .immediate) }
        let shownToday = d.object(forKey: shownKey) != nil && d.integer(forKey: shownKey) == day
        guard byUser || !shownToday else { return }
        if (try? Activity<TodayActivityAttributes>.request(attributes: TodayActivityAttributes(day: day), content: content, pushType: nil)) != nil {
            d.set(day, forKey: shownKey)
        }
    }

    /// «تمّت» on the evening notification (owner 2026-11-27): the card ends, and does not start again today.
    static func finishToday(now: Date = Date()) async {
        UserDefaults.standard.set(Today.dayNumber(now), forKey: shownKey)
        await end()
    }

    static func end() async {
        for a in Activity<TodayActivityAttributes>.activities { await a.end(nil, dismissalPolicy: .immediate) }
    }
}

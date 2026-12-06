import SwiftUI

/// Pages of the sunan section — one per website route under `/sunan` (see ARCHITECTURE.md).
/// The section home `/sunan` itself is `HomeDestination.sunan`.
enum SunanRoute: Hashable {
    /// /sunan/<domain>
    case domain(Int)
    /// /sunan/<domain>/<need>
    case need(Int)
    /// /sunan/<domain>/<need>/<state>
    case state(Int)
    /// /sunan/item/<fp> — `stateId` is a lookup hint (every list knows it); nil ⇒ found through the fp map.
    case item(fp: String, stateId: Int? = nil)
    /// /sunan/search?q=…
    case search(query: String = "")
    /// «كل السنن» — the domains as category cards, like «كل الأسماء» (owner 2026-11-25); app only
    case all
    /// «اسأل عن موقفك» — the AI points at the closest state (platform /api/sunan/ask); app only
    case ask(question: String = "")
    /// /sunan/macro — the categories of «السنن الكبرى» (owner 2026-11-25)
    case macro
    /// One category of «السنن الكبرى» and its rules — app only
    case macroDomain(String)
    /// /sunan/pairs
    case pairs
    /// /sunan/method
    case method
    /// /sunan/day — the three main categories only (owner 2026-11-24: category → sub-category → sunan)
    case day
    /// One main category («أولاً: اليوم والليلة») and its sub-categories (by period id) — app only
    case dayPeriod(Int)
    /// /sunan/day/<slug> (by time id)
    case dayTime(Int)
    /// /sunan/deeds — with «التصنيف»: the two main categories only
    case deeds
    /// Good deeds («good») or sins («sin»): their sub-categories — app only
    case deedKind(String)
    /// One sub-category («الأخلاق»…): its deeds — app only
    case deedCategory(String)
    /// /sunan/deeds/<slug> (by deed id)
    case deed(Int)
}

struct SunanRouteView: View {
    let route: SunanRoute
    var body: some View {
        // every text of the section's pages can be selected and copied (owner 2026-12-06)
        Group {
            switch route {
            case .domain(let id): SunanDomainView(domainId: id)
            case .need(let id): SunanNeedView(needId: id)
            case .state(let id): SunanStateView(stateId: id)
            case .item(let fp, let stateId): SunanItemPageView(fp: fp, stateId: stateId)
            case .search(let q): SunanSearchView(initialQuery: q)
            case .ask(let q): SunanAskView(initialQuestion: q)
            case .all: SunanAllView()
            case .macro: SunanMacroView()
            case .macroDomain(let d): SunanMacroDomainView(domain: d)
            case .pairs: SunanPairsView()
            case .method: SunanMethodView()
            case .day: SunanDayView()
            case .dayPeriod(let id): SunanDayPeriodView(periodId: id)
            case .dayTime(let id): SunanDayTimeView(timeId: id)
            case .deeds: SunanDeedsView()
            case .deedKind(let kind): SunanDeedKindView(kind: kind)
            case .deedCategory(let name): SunanDeedCategoryView(name: name)
            case .deed(let id): SunanDeedView(deedId: id)
            }
        }
        .textSelection(.enabled)
    }
}

/// `NavigationLink(value:)` to a sunan page.
struct SunanLink<Label: View>: View {
    let route: SunanRoute
    let label: Label
    init(_ route: SunanRoute, @ViewBuilder label: () -> Label) {
        self.route = route
        self.label = label()
    }
    var body: some View {
        // a long press on a card must not compete with opening it: its text is copied from its own page
        NavigationLink(value: HomeDestination.s(route)) { label.textSelection(.disabled) }
            .buttonStyle(.plain)
    }
}

/// Crumb of the section home («السنن والأسباب» → /sunan).
extension Crumb {
    static var sunanHome: Crumb { Crumb(SunanText.title, dest: .sunan) }
}

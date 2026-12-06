import SwiftUI

/// Pages of the names section — one per website route (see ARCHITECTURE.md «Names section = the website»).
enum NamesRoute: Hashable {
    /// /feel
    case feel
    /// /feel/<door>
    case door(Int)
    /// /feel/<door>/<situation>
    case situation(Int)
    /// /feel/<door>/<situation>/<id>
    case nameInSituation(name: Int, situation: Int)
    /// /names/<id>?tab=…#p<focus>
    case name(Int, tab: NameTab? = nil, focus: Int? = nil)
    /// one position of a name alone (app only): the hidden lists open a hidden position on itself
    case position(name: Int, surah: Int, ayah: Int)
    /// /names — with «الفئة» in the pack: the main categories (a search shows the matching names)
    case allNames(query: String = "")
    /// one main category of «كل الأسماء» and its names (app only)
    case nameCategory(String)
    /// one sub-group of a category: its sub-category, or the names of one form (app only)
    case nameGroup(category: String, group: String)
    /// /feel/anfus#<type>
    case anfus(focus: String? = nil)
    /// one sub-category of «ما بأنفسهم» (app only: the site lists them all on /feel/anfus)
    case anfusGroup(String)
    /// /ask?q=…
    case ask(question: String = "")
}

/// Tabs of the name page, in the website's order (components/names/NamePageContent.tsx).
enum NameTab: String, Hashable, CaseIterable {
    case verses, sunnah, teaches, recall, pray, summary
}

struct NamesRouteView: View {
    let route: NamesRoute
    var body: some View {
        // every text of the section's pages can be selected and copied (owner 2026-12-06)
        Group {
            switch route {
            case .feel: FeelView()
            case .door(let id): DoorView(doorId: id)
            case .situation(let id): SituationView(situationId: id)
            case .nameInSituation(let name, let situation): NameInSituationView(nameId: name, situationId: situation)
            case .name(let id, let tab, let focus): NamePageView(nameId: id, tab: tab, focus: focus)
            case .position(let name, let surah, let ayah): NamePositionView(nameId: name, surah: surah, ayah: ayah)
            case .allNames(let query): AllNamesView(initialQuery: query)
            case .nameCategory(let title): NameCategoryView(title: title)
            case .nameGroup(let category, let group): NameGroupView(category: category, group: group)
            case .anfus(let focus): AnfusView(focus: focus)
            case .anfusGroup(let slug): AnfusGroupView(slug: slug)
            case .ask(let question): AskView(initialQuestion: question)
            }
        }
        .textSelection(.enabled)
    }
}

/// `NavigationLink(value:)` to a names page.
struct NamesLink<Label: View>: View {
    let route: NamesRoute
    let label: Label
    init(_ route: NamesRoute, @ViewBuilder label: () -> Label) {
        self.route = route
        self.label = label()
    }
    var body: some View {
        // a long press on a card must not compete with opening it: its text is copied from its own page
        NavigationLink(value: HomeDestination.n(route)) { label.textSelection(.disabled) }
            .buttonStyle(.plain)
    }
}

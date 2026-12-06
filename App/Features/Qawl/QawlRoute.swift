import SwiftUI

/// Pages of «ماذا أقول؟» — one per website route under `/qawl`. The section home `/qawl` itself is `HomeDestination.qawl`.
/// Routes live only in memory (no deep links or saved items), so a saying always carries its state.
enum QawlRoute: Hashable {
    /// /qawl/<cat>
    case cat(Int)
    /// /qawl/<cat>/<state>
    case state(Int)
    /// /qawl/say/<fp>
    case say(fp: String, stateId: Int)
    /// /qawl/method
    case method
    /// «كل الأحوال» — every state under its category, with the in-section word search; app only
    case all(query: String = "")
    /// «اسأل عن موقفك» — the AI points at the closest state (platform POST /api/qawl/ask); app only
    case ask(question: String = "")
}

struct QawlRouteView: View {
    let route: QawlRoute
    var body: some View {
        // every text of the section's pages can be selected and copied (owner 2026-12-06)
        Group {
            switch route {
            case .cat(let id): QawlCatView(catId: id)
            case .state(let id): QawlStateView(stateId: id)
            case .say(let fp, let stateId): QawlSayingView(fp: fp, stateId: stateId)
            case .method: QawlMethodView()
            case .all(let q): QawlAllView(initialQuery: q)
            case .ask(let q): QawlAskView(initialQuestion: q)
            }
        }
        .textSelection(.enabled)
    }
}

/// `NavigationLink(value:)` to a page of the section.
struct QawlLink<Label: View>: View {
    let route: QawlRoute
    let label: Label
    init(_ route: QawlRoute, @ViewBuilder label: () -> Label) {
        self.route = route
        self.label = label()
    }
    var body: some View {
        // a long press on a card must not compete with opening it: its text is copied from its own page
        NavigationLink(value: HomeDestination.q(route)) { label.textSelection(.disabled) }
            .buttonStyle(.plain)
    }
}

extension Crumb {
    /// A page of the section (not an `init` overload: `.state` would become ambiguous with the sunan routes).
    static func qawl(_ label: String, _ route: QawlRoute) -> Crumb { Crumb(label, dest: .q(route)) }
    /// Crumb of the section home («ماذا أقول؟» → /qawl).
    static var qawlHome: Crumb { Crumb(QawlText.title, dest: .qawl) }
}

extension AppNav {
    /// Not an `open(_:)` overload: `.state` / `.cat` would become ambiguous with the other sections' routes.
    func openQawl(_ route: QawlRoute) { open(dest: .q(route)) }
}

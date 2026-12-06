import SwiftUI

/// Pages of «الشيطان (العدو الأوحد)» — one per website route under `/shaytan`. The section home is `HomeDestination.shaytan`.
enum ShaytanRoute: Hashable {
    /// /shaytan/<family>
    case family(Int)
    /// /shaytan/<family>/<axis>
    case axis(Int)
    /// /shaytan/item/<fp>
    case item(String)
    /// «كل المحاور» with the section search (/shaytan/search); app only as a page of its own
    case all(query: String = "")
    /// «اسأل عن موقفك» — the platform points at the closest axis (POST /api/shaytan/ask)
    case ask(question: String = "")
    /// /shaytan/names «بماذا تستعيذ؟»
    case names
    /// /shaytan/solomon
    case solomon
    /// /shaytan/method
    case method
    /// /shaytan/refs
    case refs
    /// /shaytan/refs/<id>
    case ref(Int)
}

struct ShaytanRouteView: View {
    let route: ShaytanRoute
    var body: some View {
        // every text of the section's pages can be selected and copied (owner 2026-12-06)
        Group {
            switch route {
            case .family(let id): ShaytanFamilyView(familyId: id)
            case .axis(let id): ShaytanAxisView(axisId: id)
            case .item(let fp): ShaytanItemView(fp: fp)
            case .all(let q): ShaytanAllView(initialQuery: q)
            case .ask(let q): ShaytanAskView(initialQuestion: q)
            case .names: ShaytanNamesView()
            case .solomon: ShaytanSolomonView()
            case .method: ShaytanMethodView()
            case .refs: ShaytanRefsView()
            case .ref(let id): ShaytanRefView(refId: id)
            }
        }
        .textSelection(.enabled)
    }
}

/// `NavigationLink(value:)` to a page of the section.
struct ShaytanLink<Label: View>: View {
    let route: ShaytanRoute
    let label: Label
    init(_ route: ShaytanRoute, @ViewBuilder label: () -> Label) {
        self.route = route
        self.label = label()
    }
    var body: some View {
        // a long press on a card must not compete with opening it: its text is copied from its own page
        NavigationLink(value: HomeDestination.sh(route)) { label.textSelection(.disabled) }
            .buttonStyle(.plain)
    }
}

extension Crumb {
    static func shaytan(_ label: String, _ route: ShaytanRoute) -> Crumb { Crumb(label, dest: .sh(route)) }
    static var shaytanHome: Crumb { Crumb(ShaytanText.title, dest: .shaytan) }
}

extension AppNav {
    func openShaytan(_ route: ShaytanRoute) { open(dest: .sh(route)) }
}

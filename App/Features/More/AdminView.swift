import SwiftUI

// «لوحة المدير العام» (owner 2026-11-30): the super admin hides any position, sunnah or saying from everyone,
// and shows it again from here. Nobody else ever sees these controls.

/// «إخفاء» with a confirmation, or «إظهار» on an item already hidden — shown only to the super admin.
/// The admin stays on the screen; the item keeps its place with a «مخفي عن الجميع» mark (owner 2026-11-30).
struct HidePill: View {
    let section: HiddenSection
    let key: String
    /// Short human text for the admin list (the name + surah:ayah, or the sunnah / saying text).
    let label: String
    /// Where to open the item from the lists of hidden items (a position's verse number, a saying's state).
    var hint: Int? = nil
    @State private var confirm = false
    @State private var busy = false
    @State private var failed = false
    @State private var failedText = ""

    var body: some View {
        let store = HiddenStore.shared
        if store.isSuperAdmin {
            let hidden = store.isHidden(section, key)
            Button {
                if hidden { Task { await change(false) } } else { confirm = true }
            } label: {
                ActionPill(on: hidden) {
                    Label {
                        Text(busy ? "…" : (hidden ? "إظهار" : "إخفاء"))
                    } icon: {
                        Image(systemName: hidden ? "eye" : "eye.slash")
                    }
                }
            }
            .buttonStyle(.plain)
            .disabled(busy)
            .confirmationDialog("إخفاء هذا عن الجميع؟", isPresented: $confirm, titleVisibility: .visible) {
                Button("إخفاء", role: .destructive) { Task { await change(true) } }
                Button("إلغاء", role: .cancel) {}
            } message: {
                Text("يختفي من الموقع والتطبيق عند الجميع، ويبقى عندك في مكانه وعليه علامة، وتُظهره متى شئت.")
            }
            .alert(failedText, isPresented: $failed) {
                Button("حسنًا", role: .cancel) {}
            }
        }
    }

    private func change(_ hide: Bool) async {
        busy = true
        let ok = await HiddenStore.shared.set(section, key: key, hidden: hide, label: label, hint: hint)
        busy = false
        if !ok {
            failedText = hide ? "تعذّر الإخفاء. تحقّق من الاتصال وحاول مرة أخرى." : "تعذّر الإظهار. تحقّق من الاتصال وحاول مرة أخرى."
            failed = true
        }
    }
}

/// The super admin's mark on a hidden item that stays in its place: a small «مخفي عن الجميع» strip above it,
/// and the item itself faded. Nothing changes for anyone else (they never get the item).
extension View {
    /// Marks the item for the super admin when it is hidden from everyone (read in the caller's body,
    /// so the mark follows the store).
    @MainActor @ViewBuilder
    func hiddenMark(_ hidden: Bool) -> some View {
        if hidden && HiddenStore.shared.isSuperAdmin {
            VStack(alignment: .leading, spacing: 6) {
                HiddenBadge()
                self.opacity(0.55)
            }
        } else {
            self
        }
    }
}

/// «مخفي عن الجميع» in the error colour, subtle.
struct HiddenBadge: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let t = Theme(scheme)
        Label {
            Text("مخفي عن الجميع")
        } icon: {
            Image(systemName: "eye.slash")
        }
        .font(AppFont.sans(12, .medium))
        .foregroundStyle(t.neg)
        .padding(.horizontal, 10).padding(.vertical, 4)
        .background(t.neg.opacity(0.1), in: Capsule())
        .overlay(Capsule().stroke(t.neg.opacity(0.45), lineWidth: 1))
    }
}

/// On a hidden item's own page, for the super admin: the mark and a line that nobody else sees it.
struct HiddenBanner: View {
    @Environment(\.colorScheme) private var scheme
    let hidden: Bool
    var body: some View {
        if hidden && HiddenStore.shared.isSuperAdmin {
            let t = Theme(scheme)
            HStack(alignment: .center, spacing: 10) {
                HiddenBadge()
                Text("لا يراه غيرك، وتُظهره بزر «إظهار».")
                    .font(AppFont.sans(13)).foregroundStyle(t.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .multilineTextAlignment(.leading)
            .padding(.bottom, 12)
        }
    }
}

/// The top of a section's first screen, for the super admin only: «المخفيات (N)» → that section's hidden items.
struct HiddenSectionEntry: View {
    @Environment(\.colorScheme) private var scheme
    let section: HiddenSection
    var bottom: CGFloat = 0
    var body: some View {
        let store = HiddenStore.shared
        if store.isSuperAdmin {
            let t = Theme(scheme)
            let n = store.count(section)
            NavigationLink(value: HomeDestination.hidden(section)) {
                HStack(spacing: 10) {
                    Image(systemName: "eye.slash").foregroundStyle(n > 0 ? t.neg : t.muted)
                    Text(n > 0 ? "المخفيات (\(Num.fmt(n)))" : "المخفيات: لا شيء مخفي")
                        .font(AppFont.sans(15, .medium)).foregroundStyle(t.cream)
                    Spacer(minLength: 0)
                    Text("للمدير العام").font(AppFont.sans(12)).foregroundStyle(t.muted)
                    Image(systemName: "chevron.left").font(.system(size: 12)).foregroundStyle(t.muted)
                }
                .padding(.horizontal, 14).frame(minHeight: 44)
                .background(t.surface, in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(n > 0 ? t.neg.opacity(0.45) : t.line, lineWidth: 1))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.bottom, bottom)
        }
    }
}

extension HiddenSection {
    /// Title of the section's list of hidden items.
    var listTitle: String {
        switch self {
        case .names: return "المخفيات من مواضع الأسماء"
        case .sunan: return "المخفيات من السنن"
        case .qawl: return "المخفيات من «ماذا أقول؟»"
        case .shaytan: return "المخفيات من «الشيطان (العدو الأوحد)»"
        case .nida: return "المخفيات من «نداء الإيمان»"
        }
    }

    /// The page an item opens on, in «الرئيسية»; nil when it cannot be found from its key alone.
    func destination(_ key: String, hint: Int?) -> [HomeDestination]? {
        switch self {
        case .names:
            let parts = key.split(separator: ":").compactMap { Int($0) }
            if parts.count == 3 {   // "<nameId>:<surah>:<ayah>": that position itself
                return [.names, .n(.position(name: parts[0], surah: parts[1], ayah: parts[2]))]
            }
            guard let id = parts.first else { return nil }
            return [.names, .n(.name(id, tab: .verses, focus: hint))]
        case .sunan:
            return [.sunan, .s(.item(fp: key, stateId: hint))]
        case .qawl:
            guard let hint else { return nil }
            return [.qawl, .q(.say(fp: key, stateId: hint))]
        case .shaytan:
            return [.shaytan, .sh(.item(key))]
        case .nida:
            return NidaStore.shared.callId(ofKey: key).map { [.nida, .nidaCall($0)] }
        }
    }
}

/// Shown instead of an item that was hidden (opened from a link, a notification or «محفوظاتي»).
struct HiddenNotice: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let t = Theme(scheme)
        VStack(spacing: 12) {
            Image(systemName: "eye.slash").font(.system(size: 28)).foregroundStyle(t.gold)
            Text("هذا العنصر مخفي").font(AppFont.serif(22)).foregroundStyle(t.cream)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// «لوحة المدير العام»: what is hidden, with «إظهار» per row; and a way to the website's admin panel.
/// With `only`, one section's list (opened from the top of that section, inside «الرئيسية»).
struct AdminHiddenView: View {
    @Environment(\.colorScheme) private var scheme
    @EnvironmentObject private var nav: AppNav
    var only: HiddenSection? = nil
    @State private var items: [HiddenEntry]?
    @State private var failed = false
    @State private var showing: Set<String> = []
    @State private var showFailed = false

    private static let panel = Site.url("/admin")

    var body: some View {
        let t = Theme(scheme)
        let store = HiddenStore.shared
        List {
            if store.isSuperAdmin && only == nil {
                Section {
                    Text("ما تخفيه يختفي عن الجميع في الموقع والتطبيق، ولا تتغيّر الملفات نفسها. وتُظهره من هنا متى شئت.")
                        .font(AppFont.sans(15)).foregroundStyle(t.cream).lineSpacing(5)
                    Link(destination: Self.panel) {
                        Label {
                            Text("افتح لوحة المدير في المتصفح").font(AppFont.sans(17)).foregroundStyle(t.cream)
                        } icon: {
                            Image(systemName: "safari").foregroundStyle(t.gold)
                        }
                    }
                }
                .listRowBackground(t.surface)
            }
            if store.isSuperAdmin {
                Section {
                    if let items {
                        if items.isEmpty {
                            Text("لا شيء مخفي الآن.").font(AppFont.sans(15)).foregroundStyle(t.muted)
                        }
                        ForEach(items) { e in row(t, e) }
                    } else if failed {
                        Text("تعذّر تحميل القائمة. اسحب إلى الأسفل لتحاول مرة أخرى.")
                            .font(AppFont.sans(15)).foregroundStyle(t.muted)
                    } else {
                        ProgressView().tint(t.gold).frame(maxWidth: .infinity)
                    }
                } header: {
                    Text(items.map { "المخفيات (\(Num.fmt($0.count)))" } ?? "المخفيات")
                        .font(AppFont.sans(14, .medium)).foregroundStyle(t.gold)
                }
                .listRowBackground(t.surface)
            } else {
                Section {
                    Text("هذه الصفحة للمدير العام فقط.").font(AppFont.sans(15)).foregroundStyle(t.muted)
                }
                .listRowBackground(t.surface)
            }
        }
        .font(AppFont.sans(17))
        .scrollContentBackground(.hidden)
        .background(t.bg.ignoresSafeArea())
        .navigationTitle(only?.listTitle ?? "لوحة المدير العام")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await load() }
        .task { await load() }
        .alert("تعذّر الإظهار. تحقّق من الاتصال وحاول مرة أخرى.", isPresented: $showFailed) {
            Button("حسنًا", role: .cancel) {}
        }
    }

    private func row(_ t: Theme, _ e: HiddenEntry) -> some View {
        let path = e.section.destination(e.key, hint: HiddenStore.shared.hint(e.section, e.key))
        return HStack(alignment: .center, spacing: 12) {
            Button {
                guard let path else { return }
                if only != nil, let last = path.last {
                    nav.homePath.append(last)   // inside the section: on top of this list
                } else {
                    nav.openPath(path)          // from «المزيد»: in «الرئيسية»
                }
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(e.label?.isEmpty == false ? e.label! : e.key)
                        .font(AppFont.sans(16)).foregroundStyle(t.cream)
                        .lineLimit(3).multilineTextAlignment(.leading)
                    Text([only == nil ? e.section.label : nil, e.date.map(Self.dateText), path == nil ? nil : "افتحه ←"]
                        .compactMap { $0 }.joined(separator: " · "))
                        .font(AppFont.sans(13)).foregroundStyle(t.gold)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(path == nil)
            Button {
                Task { await show(e) }
            } label: {
                ActionPill(on: true) { Text(showing.contains(e.id) ? "…" : "إظهار") }
            }
            .buttonStyle(.plain)
            .disabled(showing.contains(e.id))
        }
        .padding(.vertical, 4)
    }

    private static func dateText(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ar@numbers=latn")
        f.dateStyle = .medium
        f.timeStyle = .none
        return f.string(from: d)
    }

    private func load() async {
        let store = HiddenStore.shared
        if Account.shared.isSignedIn { await store.refreshRole() }
        guard store.isSuperAdmin else { return }
        if let list = await store.adminList() {
            items = only.map { o in list.filter { $0.section == o } } ?? list
            failed = false
        } else if items == nil {
            failed = true
        }
    }

    private func show(_ e: HiddenEntry) async {
        showing.insert(e.id)
        let ok = await HiddenStore.shared.set(e.section, key: e.key, hidden: false, label: e.label)
        showing.remove(e.id)
        if ok {
            items?.removeAll { $0.id == e.id }
        } else {
            showFailed = true
        }
    }
}

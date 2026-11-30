import SwiftUI

// «لوحة المدير العام» (owner 2026-11-30): the super admin hides any position, sunnah or saying from everyone,
// and shows it again from here. Nobody else ever sees these controls.

/// «إخفاء» with a confirmation — shown only to the super admin.
struct HidePill: View {
    let section: HiddenSection
    let key: String
    /// Short human text for the admin list (the name + surah:ayah, or the sunnah / saying text).
    let label: String
    var onHidden: (() -> Void)? = nil
    @State private var confirm = false
    @State private var busy = false
    @State private var failed = false

    var body: some View {
        if HiddenStore.shared.isSuperAdmin {
            Button { confirm = true } label: {
                ActionPill {
                    Label { Text(busy ? "جارٍ الإخفاء…" : "إخفاء") } icon: { Image(systemName: "eye.slash") }
                }
            }
            .buttonStyle(.plain)
            .disabled(busy)
            .confirmationDialog("إخفاء هذا عن الجميع؟", isPresented: $confirm, titleVisibility: .visible) {
                Button("إخفاء", role: .destructive) {
                    Task {
                        busy = true
                        let ok = await HiddenStore.shared.set(section, key: key, hidden: true, label: label)
                        busy = false
                        if ok { onHidden?() } else { failed = true }
                    }
                }
                Button("إلغاء", role: .cancel) {}
            } message: {
                Text("يختفي من الموقع والتطبيق عند الجميع، وتُظهره متى شئت من «لوحة المدير العام».")
            }
            .alert("تعذّر الإخفاء. تحقّق من الاتصال وحاول مرة أخرى.", isPresented: $failed) {
                Button("حسنًا", role: .cancel) {}
            }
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
struct AdminHiddenView: View {
    @Environment(\.colorScheme) private var scheme
    @State private var items: [HiddenEntry]?
    @State private var failed = false
    @State private var showing: Set<String> = []
    @State private var showFailed = false

    private static let panel = Site.url("/admin")

    var body: some View {
        let t = Theme(scheme)
        let store = HiddenStore.shared
        List {
            if store.isSuperAdmin {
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
        .navigationTitle("لوحة المدير العام")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await load() }
        .task { await load() }
        .alert("تعذّر الإظهار. تحقّق من الاتصال وحاول مرة أخرى.", isPresented: $showFailed) {
            Button("حسنًا", role: .cancel) {}
        }
    }

    private func row(_ t: Theme, _ e: HiddenEntry) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(e.label?.isEmpty == false ? e.label! : e.key)
                    .font(AppFont.sans(16)).foregroundStyle(t.cream)
                    .lineLimit(3).multilineTextAlignment(.leading)
                Text([e.section.label, e.date.map(Self.dateText)].compactMap { $0 }.joined(separator: " · "))
                    .font(AppFont.sans(13)).foregroundStyle(t.gold)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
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
            items = list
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

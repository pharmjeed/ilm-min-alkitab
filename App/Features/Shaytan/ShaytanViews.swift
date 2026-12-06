import SwiftUI

// Pages of «الشيطان (العدو الأوحد)»: a family, an axis, an item — ports of the website's app/shaytan/[family],
// app/shaytan/[family]/[axis] and app/shaytan/item/[fp], in the style of the «ماذا أقول؟» screens.

// MARK: - /shaytan/<family>

struct ShaytanFamilyView: View {
    @Environment(\.colorScheme) private var scheme
    let familyId: Int
    var body: some View {
        let t = Theme(scheme)
        ShaytanLoader(key: "index", load: shaytanIndex) { ix in
            if let f = ix.family(familyId) { ShaytanFamilyContent(ix: ix, family: f) }
        }
        .sunanScreen(ShaytanText.title, t)
    }
}

private struct ShaytanFamilyContent: View {
    @Environment(\.colorScheme) private var scheme
    let ix: ShaytanIndexData
    let family: ShaytanFamily
    private let columns = [GridItem(.adaptive(minimum: 340), spacing: 8, alignment: .top)]

    var body: some View {
        let t = Theme(scheme)
        let axes = ix.axes(of: family)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(ShaytanText.title).font(AppFont.sans(14)).foregroundStyle(t.gold)
                    Text(family.title).font(AppFont.serif(28)).foregroundStyle(t.cream).lineSpacing(4)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("\(ShaytanText.count(axes.count, ShaytanText.axes)). اختر محورًا:")
                        .font(AppFont.sans(16)).foregroundStyle(t.cream.opacity(0.9))
                        .padding(.top, 8)
                    if family.isAppendix {
                        Text("أحاديث من الحقل القريب من الشيطان (القرين والغول والعفريت والخبائث)، لم يرد فيها لفظ «الشيطان» نفسه؛ أُلحقت ليكتمل الباب.")
                            .font(AppFont.sans(14)).foregroundStyle(t.muted).lineSpacing(6)
                            .padding(.top, 4)
                    }
                }
                .multilineTextAlignment(.leading)
                .sunanHeader(t, gold: true)

                LazyVGrid(columns: columns, spacing: 8) {
                    ForEach(axes) { a in
                        ShaytanLink(.axis(a.id)) { ShaytanAxisRow(axis: a, showFace: true) }
                    }
                }
                .padding(.top, 16)
            }
            .padding(16).padding(.bottom, 24)
        }
    }
}

// MARK: - /shaytan/<family>/<axis>

struct ShaytanAxisView: View {
    @Environment(\.colorScheme) private var scheme
    let axisId: Int
    var body: some View {
        let t = Theme(scheme)
        ShaytanLoader(key: "axis-\(axisId)", load: { () async throws -> (ShaytanIndexData, ShaytanAxisData) in
            let ix = try await ShaytanStore.shared.index()
            return (ix, try await ShaytanStore.shared.axisData(axisId))
        }) { v in
            ShaytanAxisContent(ix: v.0, data: v.1)
        }
        .sunanScreen(ShaytanText.title, t)
    }
}

private struct ShaytanAxisContent: View {
    @Environment(\.colorScheme) private var scheme
    @EnvironmentObject private var nav: AppNav
    let ix: ShaytanIndexData
    let data: ShaytanAxisData

    var body: some View {
        let t = Theme(scheme)
        let axis = data.axis
        let family = ix.family(axis.familyId)
        let items = data.items.filter { !HiddenStore.shared.conceals(shaytan: $0.fp) }   // hidden by the owner
        let verses = items.filter(\.isQuran)
        // verses with the same wording are folded under their representative too
        let verseFps = Set(verses.map(\.fp))
        let quran = verses.filter { $0.repOf == nil || !verseFps.contains($0.repOf!) }
        let sameVerses = Dictionary(grouping: verses.filter { $0.repOf != nil && verseFps.contains($0.repOf!) }, by: { $0.repOf! })
        let hadiths = items.filter { !$0.isQuran }
        // hadiths of the same meaning are folded under their representative (when it is shown here)
        let shownFps = Set(hadiths.map(\.fp))
        let sunnah = hadiths.filter { $0.repOf == nil || !shownFps.contains($0.repOf!) }
        let sameOf = Dictionary(grouping: hadiths.filter { $0.repOf != nil && shownFps.contains($0.repOf!) }, by: { $0.repOf! })
        let pos = family?.axisIds.firstIndex(of: axis.id)
        let prev = pos.flatMap { $0 > 0 ? ix.axis(family!.axisIds[$0 - 1]) : nil }
        let next = pos.flatMap { $0 + 1 < family!.axisIds.count ? ix.axis(family!.axisIds[$0 + 1]) : nil }
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let family {
                    CrumbsView(trail: [.shaytanHome, .shaytan(family.title, .family(family.id))], current: axis.title)
                        .padding(.bottom, 16)
                }
                VStack(alignment: .leading, spacing: 4) {
                    if let family { Text(family.title).font(AppFont.sans(14)).foregroundStyle(t.gold) }
                    Text(axis.title).font(AppFont.serif(28)).foregroundStyle(t.cream).lineSpacing(4)
                        .fixedSize(horizontal: false, vertical: true)
                    if let f = axis.face, !f.isEmpty {
                        (Text("وجه الذكر: ").font(AppFont.sans(14)).foregroundColor(t.muted) + Text(f))
                            .font(AppFont.sans(16)).foregroundStyle(t.cream.opacity(0.9)).lineSpacing(7)
                            .padding(.top, 8)
                    }
                    Text(ShaytanText.support(quran.count, sunnah.count))
                        .font(AppFont.sans(14)).foregroundStyle(t.gold).padding(.top, 6)
                }
                .multilineTextAlignment(.leading)
                .sunanHeader(t, gold: true)

                FavoritePill(key: .axis(axis.id), item: axis.title)
                    .padding(.top, 12)

                if !quran.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        SunanHeading(text: "من القرآن", size: 24)
                        ShaytanLegend()
                        LazyVStack(spacing: 12) {
                            ForEach(Array(quran.enumerated()), id: \.element.fp) { i, it in
                                VStack(alignment: .leading, spacing: 6) {
                                    ShaytanCard(item: it, n: i + 1)
                                    if let same = sameVerses[it.fp] { ShaytanSameList(items: same) }
                                }
                            }
                        }
                    }
                    .padding(.top, 24)
                }

                if !sunnah.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            SunanHeading(text: "من السنة", size: 24)
                            Text("المقطع الشاهد من كل حديث، والنص كاملًا في صفحته.")
                                .font(AppFont.sans(14)).foregroundStyle(t.muted)
                        }
                        LazyVStack(spacing: 12) {
                            ForEach(Array(sunnah.enumerated()), id: \.element.fp) { i, it in
                                VStack(alignment: .leading, spacing: 4) {
                                    ShaytanCard(item: it, n: quran.count + i + 1, axisFace: axis.face)
                                    if let same = sameOf[it.fp] { ShaytanSameList(items: same) }
                                }
                            }
                        }
                    }
                    .padding(.top, 24)
                }

                if items.isEmpty {
                    Text("لا شواهد ظاهرة في هذا المحور الآن.").font(AppFont.sans(16)).foregroundStyle(t.muted)
                        .frame(maxWidth: .infinity)
                        .sunanRow(t, h: 24, v: 24)
                        .padding(.top, 24)
                }

                FlowLayout(spacing: 8, lineSpacing: 8) {
                    if let prev { SunanBackLink(text: "→ \(prev.title)") { nav.openShaytan(.axis(prev.id)) } }
                    if let next { SunanBackLink(text: "\(next.title) ←") { nav.openShaytan(.axis(next.id)) } }
                    if let family {
                        SunanBackLink(text: "بقية محاور «\(family.title)»") { nav.openShaytan(.family(family.id)) }
                    }
                }
                .padding(.top, 32)
            }
            .padding(16).padding(.bottom, 24)
        }
    }
}

// MARK: - /shaytan/item/<fp>

struct ShaytanItemPage {
    let ix: ShaytanIndexData
    let item: ShaytanItem
    let witnesses: [ShaytanItem]
    let quotedBy: [ShaytanItem]
    /// Hadiths of the same meaning folded under this one, and the one this hadith is folded under.
    var same: [ShaytanItem] = []
    var rep: ShaytanItem? = nil
}

struct ShaytanItemView: View {
    @Environment(\.colorScheme) private var scheme
    let fp: String
    var body: some View {
        let t = Theme(scheme)
        Group {
            if HiddenStore.shared.conceals(shaytan: fp) {
                HiddenNotice()   // hidden from everyone by the owner
            } else {
                ShaytanLoader(key: "item-\(fp)", load: { try await Self.load(fp) }) { p in
                    ShaytanItemContent(page: p)
                }
            }
        }
        .sunanScreen(ShaytanText.title, t)
    }

    static func load(_ fp: String) async throws -> ShaytanItemPage {
        let store = ShaytanStore.shared
        let ix = try await store.index()
        let item = try await store.item(fp)
        let w = item.witnesses ?? []
        let q = (item.quotedBy ?? []).filter { !w.contains($0) }
        let s = (item.same ?? []) + (item.repOf.map { [$0] } ?? [])
        let rel = (w + q + s).isEmpty ? [:] : ((try? await store.items(w + q + s)) ?? [:])
        return ShaytanItemPage(ix: ix, item: item, witnesses: w.compactMap { rel[$0] }, quotedBy: q.compactMap { rel[$0] },
                               same: (item.same ?? []).compactMap { rel[$0] }, rep: item.repOf.flatMap { rel[$0] })
    }
}

private struct ShaytanItemContent: View {
    @Environment(\.colorScheme) private var scheme
    @EnvironmentObject private var nav: AppNav
    let page: ShaytanItemPage

    var body: some View {
        let t = Theme(scheme)
        let ix = page.ix
        let item = page.item
        let axis = ix.axis(item.axisId)
        let family = axis.flatMap { ix.family($0.familyId) }
        let quran = item.isQuran
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if let axis, let family {
                        CrumbsView(trail: [.shaytanHome, .shaytan(family.title, .family(family.id)), .shaytan(axis.title, .axis(axis.id))],
                                   current: quran ? "الآية" : "الحديث")
                            .padding(.bottom, 16)
                    }
                    HiddenBanner(hidden: HiddenStore.shared.isHidden(shaytan: item.fp))

                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 8) {
                            if let axis { Text(axis.title).font(AppFont.sans(14)).foregroundStyle(t.gold) }
                            if item.isAppendix { ShaytanAppendixChip() }
                        }
                        Text(quran ? "سورة \(item.surah ?? "")، الآية \(item.ayah ?? 0)" : "نص الحديث")
                            .font(AppFont.serif(24)).foregroundStyle(t.cream).padding(.top, 6)

                        if quran, let p = item.prev, !p.isEmpty {
                            Text(verbatim: "﴿" + p + "﴾").font(AppFont.amiri(17)).foregroundStyle(t.muted).lineSpacing(8)
                                .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 12)
                        }
                        ShaytanSegText(segs: item.text, quran: quran, size: quran ? 25 : 21, anchor: "fulltext")
                            .padding(.top, 8)
                        if quran, let n = item.next, !n.isEmpty {
                            Text(verbatim: "﴿" + n + "﴾").font(AppFont.amiri(17)).foregroundStyle(t.muted).lineSpacing(8)
                                .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 4)
                        }
                        ShaytanLegend(appendix: item.isAppendix).padding(.top, 6)

                        if item.isFlagged, let note = item.note { ShaytanFlagNote(note: note) }

                        if let s = item.snippet, !s.isEmpty {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("المقطع الشاهد").font(AppFont.sans(13)).foregroundStyle(t.muted)
                                Text(verbatim: "«" + s + "»").font(AppFont.amiri(19)).foregroundStyle(t.cream).lineSpacing(8)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .padding(.horizontal, 12).padding(.vertical, 8)
                            .background(t.bg.opacity(0.4), in: RoundedRectangle(cornerRadius: 8))
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(t.line, lineWidth: 1))
                            .padding(.top, 16)
                        }

                        ShaytanItemFacts(ix: ix, item: item, axis: axis, family: family).padding(.top, 16).id("facts")

                        // «احفظ» · «نسخ» · «مشاركة» as on every position of the other sections (owner 2026-12-06)
                        FlowLayout(spacing: 8, lineSpacing: 8) {
                            FavoritePill(key: .shaytan(item.fp), item: ShaytanText.label(item))
                            CopyPill(label: quran ? "نسخ الآية" : "نسخ الحديث", text: ShaytanText.copyText(item))
                            SharePill(title: "\(axis?.title ?? "") — \(ShaytanText.title)",
                                      text: "\(ShaytanText.fullText(item)) (\(ShaytanText.sourceText(item)))",
                                      url: ShaytanText.itemURL(item.fp), card: ShaytanText.shareCard(item, axis: axis),
                                      ci: "shitemhshare")
                            // super admin only: hide this verse / hadith from everyone, or show it again
                            HidePill(section: .shaytan, key: item.fp, label: ShaytanText.label(item))
                        }
                        .padding(.top, 16)
                    }
                    .multilineTextAlignment(.leading)
                    .sunanHeader(t, gold: true)

                    ShaytanMiniList(title: quran ? "آيات مثلها" : "أحاديث بمعناه", hint: quran ? "الجملة نفسها في موضع آخر من القرآن، جُمعت تحت هذه الآية حتى لا تتكرر في المحور." : "روايات أخرى للمعنى نفسه، جُمعت تحت هذا الحديث حتى لا يتكرر في المحور.", items: page.same)
                    ShaytanMiniList(title: quran ? "هذه الآية مثل" : "هذا الحديث بمعنى", hint: quran ? "تظهر في المحور تحت هذه الآية لأن لفظهما واحد." : "يظهر في المحور تحت هذا الحديث لأن معناهما واحد.", items: page.rep.map { [$0] } ?? [])
                    ShaytanMiniList(title: "أحاديث شاهدة لهذه الآية", hint: "من عمود «شواهد السنة» في الملف.", items: page.witnesses)
                    ShaytanMiniList(title: "أحاديث تستشهد بهذه الآية في متونها", hint: nil, items: page.quotedBy)

                    if let merged = item.merged, !merged.isEmpty {
                        ShaytanMergedList(item: item, count: merged.count)
                    }

                    if let axis {
                        SunanBackLink(text: "→ بقية «\(axis.title)»") { nav.openShaytan(.axis(axis.id)) }
                            .padding(.top, 32)
                    }
                }
                .padding(16).padding(.bottom, 24)
            }
            .task {
                // CI `shitemfacts`: the item page at its details
                guard Route.arg == "shitemfacts" else { return }
                try? await Task.sleep(nanoseconds: 700_000_000)
                proxy.scrollTo("facts", anchor: .top)
            }
        }
    }
}

/// The labelled details of an item (the site's <dl>), each on its own line: label above, value under it.
private struct ShaytanItemFacts: View {
    @Environment(\.colorScheme) private var scheme
    @EnvironmentObject private var nav: AppNav
    let ix: ShaytanIndexData
    let item: ShaytanItem
    let axis: ShaytanAxis?
    let family: ShaytanFamily?

    var body: some View {
        let t = Theme(scheme)
        let quran = item.isQuran
        VStack(alignment: .leading, spacing: 10) {
            if let family {
                row(t, "الأسرة") { goldLink(t, family.title) { nav.openShaytan(.family(family.id)) } }
            }
            if let axis {
                row(t, "المحور (سبب الذكر)") { goldLink(t, axis.title) { nav.openShaytan(.axis(axis.id)) } }
            }
            if let f = item.`func`, !f.isEmpty { textRow(t, "لماذا ذُكر هنا (وظيفة الذكر)", f) }
            if let f = item.face, !f.isEmpty {
                textRow(t, quran ? "وجه الاتصال بالشيطان" : item.isAppendix ? "وجه الصلة بالشيطان" : "وجه الذكر", f)
            }
            if let w = item.why, !w.isEmpty { row(t, "سبب الذكر وسياقه") { ShaytanMarked(text: w) } }
            if let a = item.act, !a.isEmpty { textRow(t, "فعل الشيطان في الآية", a) }
            if let names = item.names, !names.isEmpty { row(t, "أسماء الله في النص") { ShaytanNameChips(names: names) } }
            if let c = item.cls, !c.isEmpty { textRow(t, "التصنيف بالأسماء", c) }
            if !quran, let g = item.grade, !g.isEmpty { textRow(t, "الدرجة", g) }
            if let m = item.muhaddith, !m.isEmpty { textRow(t, "المحدّث", m) }
            if let s = item.source, !s.isEmpty { textRow(t, "المصدر", item.page.map { "\(s) — \($0)" } ?? s) }
            if let n = item.narrator, !n.isEmpty { textRow(t, "الراوي", n) }
            if let other = item.otherAxes?.compactMap({ ix.axis($0) }), !other.isEmpty {
                row(t, "محاور أخرى منطبقة") {
                    FlowLayout(spacing: 6, lineSpacing: 6) {
                        ForEach(other) { a in
                            Button { nav.openShaytan(.axis(a.id)) } label: {
                                Text(a.title).font(AppFont.sans(14)).foregroundStyle(t.cream.opacity(0.9))
                                    .multilineTextAlignment(.leading)
                                    .padding(.horizontal, 10).padding(.vertical, 3)
                                    .overlay(Capsule().stroke(t.line, lineWidth: 1))
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            if let r = item.otherRaw, !r.isEmpty { textRow(t, "محاور أخرى (كما كُتبت)", ShaytanText.withoutLatin(r)) }
            if let ayat = item.ayat, !ayat.isEmpty {
                row(t, "آيات مستشهد بها") {
                    FlowLayout(spacing: 6, lineSpacing: 6) {
                        ForEach(ayat, id: \.self) { r in
                            if let fp = ix.quranRefFp(r) {
                                Button { nav.openShaytan(.item(fp)) } label: {
                                    Text(r).font(AppFont.sans(14)).foregroundStyle(t.gold)
                                        .padding(.horizontal, 10).padding(.vertical, 3)
                                        .overlay(Capsule().stroke(t.gold.opacity(0.4), lineWidth: 1))
                                        .contentShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            } else {
                                Text(r).font(AppFont.sans(14)).foregroundStyle(t.cream.opacity(0.9))
                                    .padding(.horizontal, 10).padding(.vertical, 3)
                                    .overlay(Capsule().stroke(t.line, lineWidth: 1))
                            }
                        }
                    }
                }
            }
            ForEach(Array(item.more.enumerated()), id: \.offset) { _, kv in
                if kv.count >= 2, !kv[1].isEmpty {
                    row(t, kv[0]) { ShaytanMarked(text: ShaytanText.withoutLatin(kv[1])) }
                }
            }
            if let note = item.note, !note.isEmpty {
                if item.isFlagged {
                    textRow(t, "تنبيه", ShaytanText.noteText(note))
                } else {
                    row(t, "ملاحظة") { ShaytanMarked(text: ShaytanText.withoutLatin(note)) }
                }
            }
            if let s = item.link, let url = URL(string: s) {
                row(t, "في الدرر السنية") {
                    Link(destination: url) {
                        Text("افتح الحديث \(SunanText.outArrow)").foregroundStyle(t.gold).underline(color: t.gold.opacity(0.4))
                    }
                }
            }
        }
        .font(AppFont.sans(14)).lineSpacing(5)
        .multilineTextAlignment(.leading)
    }

    private func row<V: View>(_ t: Theme, _ k: String, @ViewBuilder _ v: () -> V) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(k).font(AppFont.sans(13)).foregroundStyle(t.muted)
            v().frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func textRow(_ t: Theme, _ k: String, _ v: String) -> some View {
        row(t, k) { Text(v).foregroundStyle(t.cream.opacity(0.9)) }
    }

    private func goldLink(_ t: Theme, _ s: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(s).foregroundStyle(t.gold).underline(color: t.gold.opacity(0.4))
                .multilineTextAlignment(.leading)
        }
        .buttonStyle(.plain)
    }
}

/// «ومعه N بمعناه»: the hadiths of the same meaning folded under a card of the axis; opens to their list.
private struct ShaytanSameList: View {
    @Environment(\.colorScheme) private var scheme
    let items: [ShaytanItem]
    @State private var open = false

    var body: some View {
        let t = Theme(scheme)
        let verses = items.first?.isQuran == true
        let label = verses
            ? (items.count == 1 ? "ومثلها آية أخرى" : items.count == 2 ? "ومثلها آيتان أخريان" : "ومثلها \(Num.fmt(items.count)) آيات أخرى")
            : (items.count == 1 ? "ومعه حديث بمعناه" : items.count == 2 ? "ومعه حديثان بمعناه" : "ومعه \(Num.fmt(items.count)) بمعناه")
        VStack(alignment: .leading, spacing: 8) {
            Button { withAnimation(.easeInOut(duration: 0.2)) { open.toggle() } } label: {
                HStack(spacing: 6) {
                    Text(label).font(AppFont.sans(13)).foregroundStyle(t.gold)
                    Image(systemName: open ? "chevron.up" : "chevron.down").font(.system(size: 10, weight: .semibold)).foregroundStyle(t.gold)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if open {
                ForEach(items) { h in
                    ShaytanLink(.item(h.fp)) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(verbatim: h.isQuran ? "﴿" + h.plainText + "﴾" : "«" + ShaytanText.clip(h.snippet ?? h.plainText, 200) + "»")
                                .font(AppFont.amiri(17)).foregroundStyle(t.cream).lineSpacing(8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Text(h.isQuran ? ShaytanText.ayahRef(h) : ShaytanText.hadithSourceLine(h)).font(AppFont.sans(12)).foregroundStyle(t.muted)
                        }
                        .multilineTextAlignment(.leading)
                    }
                    if h.fp != items.last?.fp { Divider().overlay(t.line) }
                }
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .background(t.surface.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(t.line, lineWidth: 1))
    }
}

/// Witnesses / hadiths quoting the verse: the passage clipped, its source; each opens its page.
private struct ShaytanMiniList: View {
    @Environment(\.colorScheme) private var scheme
    let title: String
    let hint: String?
    let items: [ShaytanItem]

    var body: some View {
        let t = Theme(scheme)
        let shown = items.filter { !HiddenStore.shared.conceals(shaytan: $0.fp) }
        if !shown.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                SunanHeading(text: "\(title) (\(Num.fmt(shown.count)))", size: 21)
                if let hint { Text(hint).font(AppFont.sans(14)).foregroundStyle(t.muted) }
                LazyVStack(spacing: 8) {
                    ForEach(shown) { h in
                        ShaytanLink(.item(h.fp)) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(h.isQuran ? "﴿\(ShaytanText.clip(h.plainText, 220))﴾" : "«\(ShaytanText.clip(h.snippet ?? h.plainText, 220))»")
                                    .font(AppFont.amiri(18)).foregroundStyle(t.cream).lineSpacing(8)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                Text(h.isQuran ? ShaytanText.ayahRef(h) : ShaytanText.hadithSourceLine(h))
                                    .font(AppFont.sans(12)).foregroundStyle(t.muted)
                            }
                            .multilineTextAlignment(.leading)
                            .sunanRow(t)
                        }
                    }
                }
            }
            .padding(.top, 24)
        }
    }
}

/// «روايات مكررة دُمجت فيه»: the narrations folded into this hadith, from the sheet «السنة — المكرر المحذوف»
/// (downloaded when the page opens). Dorar ids are not shown (Latin letters); each narration's link opens dorar.
private struct ShaytanMergedList: View {
    @Environment(\.colorScheme) private var scheme
    let item: ShaytanItem
    let count: Int
    @State private var rows: [[(String, String)]]?

    private static let skip: Set<String> = ["م", "الحديث المعتمد (الباقي)", "الدرجة المعتمدة", "نص المعتمد (مختصر)", "المعرّف المحذوف"]

    var body: some View {
        let t = Theme(scheme)
        VStack(alignment: .leading, spacing: 8) {
            SunanHeading(text: "روايات مكررة دُمجت فيه (\(Num.fmt(count)))", size: 21)
            Text("الحديث الواحد برواياته يُعدّ شاهدًا واحدًا؛ هذه رواياته الأخرى كما في ورقة «المكرر المحذوف».")
                .font(AppFont.sans(14)).foregroundStyle(t.muted).lineSpacing(6)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let rows {
                LazyVStack(spacing: 8) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { _, cells in
                        ShaytanMergedRow(cells: cells)
                    }
                }
            } else {
                ProgressView().tint(t.gold).frame(maxWidth: .infinity)
            }
        }
        .multilineTextAlignment(.leading)
        .padding(.top, 24)
        .task {
            guard rows == nil, let hid = item.hid else { return }
            guard let table = try? await ShaytanStore.shared.table(titled: ShaytanText.refDups),
                  let col = table.col("الحديث المعتمد (الباقي)") else { rows = []; return }
            var out: [[(String, String)]] = []
            for r in table.rows {
                guard case .cells(let cells) = r, col < cells.count, cells[col].string == hid else { continue }
                var kv: [(String, String)] = []
                for (i, c) in cells.enumerated() {
                    let h = i < table.head.count ? table.head[i] : ""
                    guard let v = c.string, !v.isEmpty, !Self.skip.contains(h) else { continue }
                    kv.append((h, v))
                }
                out.append(kv)
            }
            rows = out
        }
    }
}

private struct ShaytanMergedRow: View {
    @Environment(\.colorScheme) private var scheme
    let cells: [(String, String)]
    @State private var open = Route.arg == "shitemmerged"

    var body: some View {
        let t = Theme(scheme)
        let text = cells.first { $0.0 == "نص الرواية المحذوفة" }?.1
        VStack(alignment: .leading, spacing: 0) {
            Button { withAnimation(.easeInOut(duration: 0.2)) { open.toggle() } } label: {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(text.map { "«\(ShaytanText.clip($0, 160))»" } ?? "رواية").font(AppFont.amiri(17)).foregroundStyle(t.cream)
                        .lineSpacing(7).frame(maxWidth: .infinity, alignment: .leading)
                    if !open { Text("التفاصيل ▾").font(AppFont.sans(12)).foregroundStyle(t.gold).fixedSize() }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if open {
                VStack(alignment: .leading, spacing: 8) {
                    Rectangle().fill(t.line).frame(height: 1)
                    ForEach(Array(cells.enumerated()), id: \.offset) { _, kv in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(kv.0).font(AppFont.sans(13)).foregroundStyle(t.muted)
                            if kv.1.hasPrefix("http"), let url = URL(string: kv.1) {
                                Link(destination: url) {
                                    Text("افتح \(SunanText.outArrow)").font(AppFont.sans(14)).foregroundStyle(t.gold)
                                }
                            } else if kv.0 == "نص الرواية المحذوفة" {
                                LongTextView(AttributedString("«" + kv.1 + "»"), spacing: 8).font(AppFont.amiri(18)).foregroundStyle(t.cream).lineSpacing(8)
                            } else {
                                Text(ShaytanText.withoutLatin(kv.1)).font(AppFont.sans(14)).foregroundStyle(t.cream.opacity(0.9))
                            }
                        }
                    }
                }
                .padding(.top, 12)
            }
        }
        .multilineTextAlignment(.leading)
        .sunanRow(t, border: open ? t.gold.opacity(0.5) : t.line, v: 14)
    }
}

import SwiftUI

/// /shaytan — arranged like the names / sunan / «ماذا أقول؟» homes: the hero (lead line, count, search, «تصفّح المحاور» /
/// «اسأل عن موقفك»), the highlighted «حصّن نفسك» (families 5, 6, 7 with their axes), the families as a swipeable rail of
/// numbered cards whose axis chips open the axis directly, then the section's other pages.
struct ShaytanHomeView: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let t = Theme(scheme)
        ShaytanLoader(key: "index", load: shaytanIndex) { ix in
            ShaytanHomeContent(ix: ix)
        }
        .sunanScreen(ShaytanText.title, t)
    }
}

private struct ShaytanHomeContent: View {
    @Environment(\.colorScheme) private var scheme
    let ix: ShaytanIndexData

    var body: some View {
        let t = Theme(scheme)
        let guardFamilies = ShaytanText.guardFamilyIds.compactMap { ix.family($0) }
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HiddenSectionEntry(section: .shaytan, bottom: 16)   // the super admin only
                    ShaytanHero(stats: ix.index.stats)
                    if !guardFamilies.isEmpty {
                        ShaytanGuard(ix: ix, families: guardFamilies).padding(.top, 24).id("guard")
                    }
                    ShaytanFamiliesRail(ix: ix).padding(.top, 24).id("families")
                    ShaytanPagesLinks(ix: ix).padding(.top, 24)
                }
                .padding(16).padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.immediately)
            .task {
                // CI `shfamilies` / `shguard`: the home at the families rail / at «حصّن نفسك»
                let anchor = Route.arg == "shfamilies" ? "families" : Route.arg == "shguard" ? "guard" : nil
                guard let anchor else { return }
                try? await Task.sleep(nanoseconds: 700_000_000)
                proxy.scrollTo(anchor, anchor: .top)
            }
        }
    }
}

/// The section's hero, as the «ماذا أقول؟» one.
private struct ShaytanHero: View {
    @Environment(\.colorScheme) private var scheme
    @EnvironmentObject private var nav: AppNav
    let stats: ShaytanStats
    @State private var query = ""

    var body: some View {
        let t = Theme(scheme)
        VStack(spacing: 0) {
            Image(systemName: ShaytanText.icon).font(.system(size: 40, weight: .light)).foregroundStyle(t.gold)
                .padding(.bottom, 20)
            Text(ShaytanText.lead).font(AppFont.serif(24)).foregroundStyle(t.cream).lineSpacing(6)
                .fixedSize(horizontal: false, vertical: true)
            Text("\(Arabic.count(stats.quran + stats.quranAppendix, Arabic.verses)) و\(Arabic.count(stats.sunnah + stats.sunnahAppendix, Arabic.hadiths)) في \(ShaytanText.count(stats.axes, ShaytanText.axes))")
                .font(AppFont.sans(14)).foregroundStyle(t.muted)
                .padding(.top, 10)
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(t.muted)
                TextField("", text: $query, prompt: Text("صِف ما يحدث لك أو ابحث بكلمة: وسوسة في الصلاة، كوابيس، غضب…").foregroundColor(t.muted))
                    .font(AppFont.sans(16)).foregroundStyle(t.cream)
                    .submitLabel(.search)
                    .onSubmit { nav.openShaytan(.all(query: trimmed)) }
                    .onChange(of: query) { _, v in if v.count > 120 { query = String(v.prefix(120)) } }
            }
            .padding(.horizontal, 16).frame(minHeight: 52)
            .background(t.bg.opacity(0.4), in: Capsule())
            .overlay(Capsule().stroke(t.line, lineWidth: 1))
            .padding(.top, 28)
            HStack(spacing: 12) {
                Button { nav.openShaytan(.all(query: trimmed)) } label: { Text("تصفّح المحاور") }.buttonStyle(PrimaryPill())
                Button { nav.openShaytan(.ask(question: trimmed)) } label: { Text("اسأل عن موقفك") }.buttonStyle(PrimaryPill())
            }
            .padding(.top, 24)
            Text("اسأل عن موقفك: صِف ما يحدث لك، فيدلّك على أقرب ما ورد فيه.")
                .font(AppFont.sans(12.5)).foregroundStyle(t.muted)
                .padding(.top, 12)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 20).padding(.vertical, 44)
        .frame(maxWidth: .infinity)
        .background(alignment: .topTrailing) {
            BrandMark(color: t.gold)
                .frame(width: 420, height: 420)
                .opacity(0.06)
                .offset(x: 120, y: -120)
        }
        .clipped()
        .background(t.surface, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(t.line, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private var trimmed: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
}

/// «حصّن نفسك»: the families of protection (5, 6, 7) in a gold-edged box, each with its axes as chips.
private struct ShaytanGuard: View {
    @Environment(\.colorScheme) private var scheme
    let ix: ShaytanIndexData
    let families: [ShaytanFamily]

    var body: some View {
        let t = Theme(scheme)
        VStack(alignment: .leading, spacing: 0) {
            Text("الوقاية").font(AppFont.sans(12.5)).foregroundStyle(t.gold)
            Text("حصّن نفسك").font(AppFont.serif(28)).foregroundStyle(t.cream).padding(.top, 2)
            Text("ما يحفظك منه: الاستعاذة والذكر، وفي عباداتك، وفي عاداتك وآدابك اليومية.")
                .font(AppFont.sans(14)).foregroundStyle(t.muted).lineSpacing(6).padding(.top, 4)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 12, alignment: .top)], spacing: 12) {
                ForEach(families) { f in
                    VStack(alignment: .leading, spacing: 10) {
                        ShaytanLink(.family(f.id)) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(f.title).font(AppFont.serif(20)).foregroundStyle(t.cream).lineSpacing(4)
                                    .fixedSize(horizontal: false, vertical: true)
                                Spacer(minLength: 8)
                                Text("←").font(AppFont.sans(14)).foregroundStyle(t.gold)
                            }
                            .contentShape(Rectangle())
                        }
                        FlowLayout(spacing: 6, lineSpacing: 6) {
                            ForEach(ix.axes(of: f)) { a in ShaytanAxisChip(axis: a) }
                        }
                    }
                    .multilineTextAlignment(.leading)
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .background(t.bg.opacity(0.4), in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(t.gold.opacity(0.4), lineWidth: 1))
                }
            }
            .padding(.top, 16)
        }
        .multilineTextAlignment(.leading)
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(t.surface, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(t.gold, lineWidth: 1.5))
    }
}

/// «محاور القسم»: every family as a numbered card in a rail swiped sideways (like «بماذا تشعر الآن؟»), dots under it.
private struct ShaytanFamiliesRail: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.horizontalSizeClass) private var hSize
    let ix: ShaytanIndexData
    @State private var active: Int?

    var body: some View {
        let t = Theme(scheme)
        let families = ix.families
        VStack(spacing: 0) {
            Text("محاور القسم")
                .font(AppFont.serif(32)).foregroundStyle(t.cream)
                .multilineTextAlignment(.center)
            Text("كل أسرةٍ ومحاورها: سبب ذكر الشيطان في الآية أو الحديث.")
                .font(AppFont.sans(14)).foregroundStyle(t.muted)
                .multilineTextAlignment(.center).padding(.top, 8)
            VStack(spacing: 16) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 12) {
                        ForEach(families) { f in
                            ShaytanFamilyCard(ix: ix, family: f)
                                .containerRelativeFrame(.horizontal) { w, _ in carouselCardWidth(w, regular: hSize == .regular) }
                                .frame(maxHeight: .infinity)
                                .rtlRailItem()
                                .id(f.id)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .scrollTargetLayout()
                    .padding(.vertical, 4)
                }
                .scrollTargetBehavior(.viewAligned)
                .scrollPosition(id: $active)
                .padding(.horizontal, -20)
                .contentMargins(.horizontal, 20, for: .scrollContent)
                .rtlRail()

                HStack(spacing: 6) {
                    ForEach(families) { f in
                        let on = (active ?? families.first?.id) == f.id
                        Capsule()
                            .fill(on ? t.gold : t.line)
                            .frame(width: on ? 20 : 6, height: 6)
                            .onTapGesture { withAnimation { active = f.id } }
                    }
                }
                .animation(.easeOut(duration: 0.2), value: active)
            }
            .padding(.top, 24)
        }
        .padding(.horizontal, 20).padding(.vertical, 28)
        .frame(maxWidth: .infinity)
        .background(t.surface, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(t.line, lineWidth: 1))
    }
}

/// One family: its number, title, first axes as chips (each opens the axis), «N محاور · افتح ←»; the card opens the family.
private struct ShaytanFamilyCard: View {
    @Environment(\.colorScheme) private var scheme
    @EnvironmentObject private var nav: AppNav
    let ix: ShaytanIndexData
    let family: ShaytanFamily

    private static let chips = 3

    var body: some View {
        let t = Theme(scheme)
        let axes = ix.axes(of: family)
        let more = axes.count - Self.chips
        let tot = ix.totals(family)
        VStack(alignment: .leading, spacing: 12) {
            Group {
                if family.isAppendix {
                    Text("ملحق").font(AppFont.sans(13)).foregroundStyle(t.gold)
                        .padding(.horizontal, 10).frame(height: 36)
                        .overlay(Capsule().stroke(t.line, lineWidth: 1))
                } else {
                    Text("\(family.id)").font(AppFont.sans(16)).foregroundStyle(t.gold)
                        .frame(width: 36, height: 36)
                        .overlay(Circle().stroke(t.line, lineWidth: 1))
                }
            }
            Text(family.title).font(AppFont.serif(24)).foregroundStyle(t.cream).lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
            FlowLayout(spacing: 6, lineSpacing: 6) {
                ForEach(axes.prefix(Self.chips)) { a in ShaytanAxisChip(axis: a) }
                if more > 0 {
                    Text("+\(Num.fmt(more))").font(AppFont.sans(13)).foregroundStyle(t.muted)
                        .padding(.vertical, 4)
                }
            }
            Spacer(minLength: 0)
            VStack(spacing: 12) {
                Rectangle().fill(t.line).frame(height: 1)
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(ShaytanText.count(axes.count, ShaytanText.axes))
                        Text(ShaytanText.support(tot.quran, tot.sunnah)).font(AppFont.sans(12)).foregroundStyle(t.muted)
                    }
                    Spacer()
                    Text("افتح ←")
                }
                .font(AppFont.sans(14)).foregroundStyle(t.gold)
            }
        }
        .multilineTextAlignment(.leading)
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(t.surface, in: RoundedRectangle(cornerRadius: 16))
        .overlay(alignment: .trailing) {
            LinearGradient(colors: [t.gold, t.gold.opacity(0)], startPoint: .top, endPoint: .bottom)
                .frame(width: 3)
                .clipShape(RoundedRectangle(cornerRadius: 1.5))
        }
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(t.gold.opacity(family.isAppendix ? 0.2 : 0.35), lineWidth: 1))
        .contentShape(RoundedRectangle(cornerRadius: 16))
        .onTapGesture { nav.openShaytan(.family(family.id)) }
        .accessibilityAddTraits(.isButton)
    }
}

/// «بماذا تستعيذ؟» · «سليمان والشياطين» · «المنهج والحدود» · «المراجع والإحصاءات» — those whose sheets are in the pack.
private struct ShaytanPagesLinks: View {
    @Environment(\.colorScheme) private var scheme
    let ix: ShaytanIndexData

    var body: some View {
        let t = Theme(scheme)
        let pages = Self.pages(ix)
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 12, alignment: .top)], spacing: 12) {
            ForEach(pages, id: \.1) { p in
                ShaytanLink(p.0) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(p.1).font(AppFont.serif(20)).foregroundStyle(t.gold)
                            Spacer(minLength: 8)
                            Text("←").font(AppFont.sans(12)).foregroundStyle(t.gold)
                        }
                        Text(p.2).font(AppFont.sans(14)).foregroundStyle(t.muted).lineSpacing(6)
                            .lineLimit(2, reservesSpace: true)
                    }
                    .multilineTextAlignment(.leading)
                    .sunanRow(t, h: 20, v: 16)
                }
            }
        }
    }

    private static func pages(_ ix: ShaytanIndexData) -> [(ShaytanRoute, String, String)] {
        var out: [(ShaytanRoute, String, String)] = []
        if ix.ref(titled: ShaytanText.refQuranNames) != nil || ix.ref(titled: ShaytanText.refSunnahNames) != nil {
            out.append((.names, "بماذا تستعيذ؟", "أسماء الله الحسنى التي جاءت في آيات الشيطان وأحاديثه: بها يُستعاذ منه."))
        }
        if ix.ref(titled: ShaytanText.refSolomon) != nil {
            out.append((.solomon, "سليمان والشياطين", "ما سُخّر لسليمان عليه السلام من الشياطين والجن، وحدود علمهم وسلطانهم."))
        }
        out.append((.method, "المنهج والحدود", "كيف جُمعت آيات الشيطان وأحاديثه، وكيف صُنّفت، وحدود العمل."))
        if !ix.index.refs.isEmpty {
            out.append((.refs, "المراجع والإحصاءات", "بقية أوراق الملف كما كُتبت، للمراجعة والتحقق."))
        }
        return out
    }
}

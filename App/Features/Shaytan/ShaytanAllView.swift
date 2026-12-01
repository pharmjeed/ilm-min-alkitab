import SwiftUI

// «كل المحاور» of «الشيطان (العدو الأوحد)» with the section search (the website's /shaytan/search): every axis under its
// numbered family; with words typed, the axes whose title holds them and the verses / hadiths whose words hold them
// (search.json, downloaded the first time a search is made).

struct ShaytanAllView: View {
    @Environment(\.colorScheme) private var scheme
    let initialQuery: String
    var body: some View {
        let t = Theme(scheme)
        ShaytanLoader(key: "index", load: shaytanIndex) { ix in
            ShaytanAllContent(ix: ix, initialQuery: initialQuery)
        }
        .sunanScreen("كل المحاور", t)
    }
}

private struct ShaytanAllContent: View {
    @Environment(\.colorScheme) private var scheme
    let ix: ShaytanIndexData
    @State private var q: String
    @State private var found: (q: String, items: [ShaytanItem], total: Int)?
    @State private var searchFailed = false

    init(ix: ShaytanIndexData, initialQuery: String) {
        self.ix = ix
        _q = State(initialValue: String(initialQuery.prefix(120)))
    }

    private let columns = [GridItem(.adaptive(minimum: 320), spacing: 8, alignment: .top)]

    var body: some View {
        let t = Theme(scheme)
        let st = ix.index.stats
        let searching = !SunanRepo.searchWords(q).isEmpty
        let axes = searching ? ix.searchAxes(q) : []
        let items = (found?.q == q ? found?.items : nil)?.filter { !HiddenStore.shared.conceals(shaytan: $0.fp) }
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(ShaytanText.title).font(AppFont.sans(14)).foregroundStyle(t.gold)
                Text("كل المحاور").font(AppFont.serif(30)).foregroundStyle(t.cream)
                Text("\(ShaytanText.count(st.axes, ShaytanText.axes)) في \(ShaytanText.count(st.families, ShaytanText.families))")
                    .font(AppFont.sans(14)).foregroundStyle(t.muted).padding(.top, 2)

                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(t.muted)
                    TextField("", text: $q, prompt: Text("ابحث في الآيات والأحاديث والمحاور…").foregroundColor(t.muted))
                        .font(AppFont.sans(15)).foregroundStyle(t.cream)
                        .submitLabel(.search)
                        .onChange(of: q) { _, v in if v.count > 120 { q = String(v.prefix(120)) } }
                    if !q.isEmpty {
                        Button { q = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(t.muted) }
                            .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16).frame(minHeight: 44)
                .background(t.surface, in: Capsule())
                .overlay(Capsule().stroke(t.line, lineWidth: 1))
                .padding(.top, 20)
                if searching {
                    Text("يبحث في نصوص الآيات والأحاديث ووجه الذكر وأسماء المحاور — بلا تشكيل وبأي رسم للهمزة.")
                        .font(AppFont.sans(12.5)).foregroundStyle(t.muted).padding(.top, 8)
                }

                if searching {
                    results(t, axes: axes, items: items)
                } else {
                    ForEach(ix.families) { f in
                        familySection(t, f).padding(.top, f.id == ix.families.first?.id ? 24 : 32)
                    }
                }
            }
            .multilineTextAlignment(.leading)
            .padding(16).padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.immediately)
        .task(id: q) {
            guard !SunanRepo.searchWords(q).isEmpty else { return }
            try? await Task.sleep(nanoseconds: 250_000_000)   // typing
            let query = q
            do {
                let rows = try await ShaytanStore.shared.searchRows()
                let res = ShaytanIndexData.searchItems(rows, query, limit: 40)
                let byFp = try await ShaytanStore.shared.items(res.hits.map(\.fp))
                guard !Task.isCancelled else { return }
                found = (query, res.hits.compactMap { byFp[$0.fp] }, res.total)
                searchFailed = false
            } catch is CancellationError {
            } catch {
                if !Task.isCancelled { searchFailed = true }
            }
        }
    }

    @ViewBuilder
    private func results(_ t: Theme, axes: [ShaytanAxis], items: [ShaytanItem]?) -> some View {
        if !axes.isEmpty {
            SunanHeading(text: "محاور فيها «\(q)»", size: 21).padding(.top, 20)
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(axes) { a in
                    ShaytanLink(.axis(a.id)) { ShaytanAxisRow(axis: a, family: ix.family(a.familyId)?.title) }
                }
            }
            .padding(.top, 8)
        }
        if let items {
            if !items.isEmpty {
                SunanHeading(text: "آيات وأحاديث فيها «\(q)» (\(Num.fmt(found?.total ?? items.count)))", size: 21).padding(.top, 24)
                if let total = found?.total, total > items.count {
                    Text("أقرب \(Num.fmt(items.count)) منها؛ زِد كلمة لتضييق البحث.").font(AppFont.sans(13)).foregroundStyle(t.muted)
                        .padding(.top, 4)
                }
                LazyVStack(alignment: .leading, spacing: 12) {
                    ForEach(Array(items.enumerated()), id: \.element.fp) { i, it in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(ix.axis(it.axisId)?.title ?? "").font(AppFont.sans(12)).foregroundStyle(t.muted)
                            ShaytanCard(item: it, n: i + 1)
                        }
                    }
                }
                .padding(.top, 12)
            } else if axes.isEmpty {
                VStack(spacing: 8) {
                    Text("لا شيء فيه كلمات «\(q)».").font(AppFont.sans(16)).foregroundStyle(t.cream)
                    Text("صِف ما يحدث لك بكلمات أخرى، أو اسأل عن موقفك بكلامك.").font(AppFont.sans(14)).foregroundStyle(t.muted)
                    ShaytanLink(.ask(question: q)) {
                        Text("اسأل عن موقفك").font(AppFont.sans(15, .medium)).foregroundStyle(t.bg)
                            .padding(.horizontal, 14).frame(minHeight: 40)
                            .background(t.gold, in: Capsule())
                    }
                    .padding(.top, 8)
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .sunanRow(t, h: 24, v: 24)
                .padding(.top, 16)
            }
        } else if searchFailed {
            Text("تعذّر البحث في النصوص الآن. تحقّق من اتصالك بالإنترنت.").font(AppFont.sans(14)).foregroundStyle(t.muted)
                .padding(.top, 16)
        } else {
            ProgressView().tint(t.gold).frame(maxWidth: .infinity).padding(.top, 24)
        }
    }

    private func familySection(_ t: Theme, _ f: ShaytanFamily) -> some View {
        let axes = ix.axes(of: f)
        return VStack(alignment: .leading, spacing: 12) {
            ShaytanLink(.family(f.id)) {
                HStack(alignment: .center, spacing: 12) {
                    Text(f.isAppendix ? "ملحق" : "\(f.id)").font(AppFont.sans(f.isAppendix ? 12 : 14)).foregroundStyle(t.gold)
                        .frame(minWidth: 36, minHeight: 36)
                        .padding(.horizontal, f.isAppendix ? 6 : 0)
                        .overlay(Capsule().stroke(t.gold.opacity(0.6), lineWidth: 1))
                    Text(f.title).font(AppFont.serif(21)).foregroundStyle(t.cream)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    Text("\(ShaytanText.count(axes.count, ShaytanText.axes)) ←").font(AppFont.sans(12)).foregroundStyle(t.gold).fixedSize()
                }
                .contentShape(Rectangle())
            }
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(axes) { a in
                    ShaytanLink(.axis(a.id)) { ShaytanAxisRow(axis: a) }
                }
            }
        }
    }
}

import SwiftUI

/// «اسأل عن موقفك» of «الشيطان (العدو الأوحد)» — the twin of the «ماذا أقول؟» one: the visitor describes what happens to
/// them in their own words, the platform (POST /api/shaytan/ask) points at the closest of the workbook's axes, one or
/// two to choose from. When the platform cannot be reached the section's own word match stands in.
struct ShaytanAskView: View {
    @Environment(\.colorScheme) private var scheme
    @State private var q = ""
    @State private var items: [ShaytanExchange] = []
    @State private var busy = false
    @State private var ix: ShaytanIndexData?
    @FocusState private var focused: Bool
    private let initial: String

    static let suggested = ["وسوسة في الصلاة", "أرى كوابيس", "أغضب بسرعة", "كيف أتحصّن؟"]

    init(initialQuestion: String = "") {
        initial = String(initialQuestion.trimmingCharacters(in: .whitespacesAndNewlines).prefix(600))
    }

    var body: some View {
        let t = Theme(scheme)
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(ShaytanText.title).font(AppFont.sans(14)).foregroundStyle(t.gold)
                    Text("اسأل عن موقفك").font(AppFont.serif(30)).foregroundStyle(t.cream)
                    Text("صِف ما يحدث لك أو ما تسأل عنه بلغتك، ونوصلك إلى أقرب محور، وفيه ما ورد من الآيات والأحاديث.")
                        .font(AppFont.sans(16)).foregroundStyle(t.muted).lineSpacing(6).padding(.top, 4)

                    if items.isEmpty {
                        Text("أمثلة:").font(AppFont.sans(14)).foregroundStyle(t.muted).padding(.top, 24)
                        FlowLayout(spacing: 8, lineSpacing: 8) {
                            ForEach(Self.suggested, id: \.self) { s in
                                Button { ask(s) } label: {
                                    Text(s).font(AppFont.sans(14)).foregroundStyle(t.cream)
                                        .padding(.horizontal, 12).padding(.vertical, 6)
                                        .overlay(Capsule().stroke(t.line, lineWidth: 1))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.top, 8)
                    }

                    VStack(spacing: 24) {
                        ForEach(items) { it in
                            ShaytanExchangeView(item: it).id(it.id)
                        }
                    }
                    .padding(.top, 24)
                }
                .multilineTextAlignment(.leading)
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: items) { _, list in
                if let last = list.last { withAnimation { proxy.scrollTo(last.id, anchor: .top) } }
            }
            .safeAreaInset(edge: .bottom) { inputBar(t) }
        }
        .task {
            if ix == nil { ix = try? await ShaytanStore.shared.index() }
            if items.isEmpty, initial.count >= 3 { ask(initial) }
        }
        .sunanScreen("اسأل عن موقفك", t)
    }

    private func inputBar(_ t: Theme) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("", text: $q, prompt: Text(items.isEmpty ? "صِف ما يحدث لك: مثلًا «وسوسة في الوضوء»" : "صِف موقفًا آخر…").foregroundColor(t.muted),
                      axis: .vertical)
                .font(AppFont.sans(16)).foregroundStyle(t.cream)
                .lineLimit(2...5)
                .focused($focused)
                .disabled(busy)
                .onChange(of: q) { _, v in if v.count > 600 { q = String(v.prefix(600)) } }
                .padding(.horizontal, 8).padding(.vertical, 4)
            HStack {
                Spacer()
                Button { ask(q) } label: { Text(busy ? "جارٍ البحث…" : "اسأل") }
                    .buttonStyle(PrimaryPill(compact: true))
                    .disabled(busy || q.trimmingCharacters(in: .whitespacesAndNewlines).count < 3)
                    .opacity(busy || q.trimmingCharacters(in: .whitespacesAndNewlines).count < 3 ? 0.5 : 1)
            }
        }
        .padding(12)
        .background(t.surface, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(t.line, lineWidth: 1))
        .shadow(color: .black.opacity(0.25), radius: 10, y: 4)
        .padding(.horizontal, 12).padding(.bottom, 8)
    }

    private func ask(_ question: String) {
        let text = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count >= 3, !busy else { return }
        busy = true
        focused = false
        let ex = ShaytanExchange(q: text)
        items.append(ex)
        Task { @MainActor in
            if ix == nil { ix = try? await ShaytanStore.shared.index() }
            let result = await ShaytanAsk.ask(text, index: ix)
            if let i = items.firstIndex(where: { $0.id == ex.id }) {
                items[i].status = .done
                items[i].matches = result.matches
                items[i].error = result.error
            }
            busy = false
            q = ""
        }
    }
}

struct ShaytanExchange: Identifiable, Equatable {
    enum Status { case loading, done }
    let id = UUID()
    let q: String
    var status: Status = .loading
    var matches: [ShaytanAskMatch] = []
    var error: String?
}

/// One axis the platform pointed at (platform `app/api/shaytan/ask/route.ts`).
struct ShaytanAskMatch: Decodable, Hashable {
    let axisId: Int
    let familyId: Int
    let title: String
    let family: String
    let quran: Int
    let sunnah: Int
}

/// POST {site}/api/shaytan/ask { question } → { matches, how } or { error } (429 = the visitor's limit, 400 = length).
enum ShaytanAsk {
    private struct Response: Decodable {
        let matches: [ShaytanAskMatch]?
        let error: String?
    }

    static func ask(_ question: String, index ix: ShaytanIndexData?) async -> (matches: [ShaytanAskMatch], error: String?) {
        var req = URLRequest(url: Site.url("/api/shaytan/ask"))
        req.httpMethod = "POST"
        req.timeoutInterval = 35
        req.setValue("application/json", forHTTPHeaderField: "content-type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["question": question])
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            let status = (resp as? HTTPURLResponse)?.statusCode ?? 500
            let body = try? JSONDecoder().decode(Response.self, from: data)
            if status == 429 || status == 400 { return ([], body?.error) }
            guard status < 400, let matches = body?.matches else { return (await local(question, ix), nil) }
            guard let ix else { return (matches, nil) }
            let known = matches.filter { ix.axis($0.axisId) != nil }
            return (known.isEmpty ? await local(question, ix) : known, nil)
        } catch {
            return (await local(question, ix), nil)
        }
    }

    private static func local(_ question: String, _ ix: ShaytanIndexData?) async -> [ShaytanAskMatch] {
        guard let ix else { return [] }
        let rows = try? await ShaytanStore.shared.searchRows()
        return ix.closest(question, rows: rows).map { a in
            ShaytanAskMatch(axisId: a.id, familyId: a.familyId, title: a.title, family: ix.family(a.familyId)?.title ?? "",
                            quran: a.quranTotal, sunnah: a.sunnahTotal)
        }
    }
}

/// One question and where it leads.
private struct ShaytanExchangeView: View {
    @Environment(\.colorScheme) private var scheme
    @EnvironmentObject private var nav: AppNav
    let item: ShaytanExchange

    var body: some View {
        let t = Theme(scheme)
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Spacer(minLength: 32)
                Text(item.q).font(AppFont.sans(16)).foregroundStyle(t.cream)
                    .padding(.horizontal, 16).padding(.vertical, 12)
                    .background(t.surface2, in: UnevenRoundedRectangle(topLeadingRadius: 4, bottomLeadingRadius: 16, bottomTrailingRadius: 16, topTrailingRadius: 16))
                    .overlay(UnevenRoundedRectangle(topLeadingRadius: 4, bottomLeadingRadius: 16, bottomTrailingRadius: 16, topTrailingRadius: 16).stroke(t.line, lineWidth: 1))
            }
            VStack(alignment: .leading, spacing: 0) {
                if item.status == .loading {
                    Text("جارٍ البحث عن أقرب محور…").font(AppFont.sans(16)).foregroundStyle(t.muted)
                } else if !item.matches.isEmpty {
                    ShaytanAskCard(matches: item.matches)
                } else {
                    Text(item.error ?? "لم أجد بين المحاور ما يطابق «\(item.q)».")
                        .font(AppFont.sans(16)).foregroundStyle(t.cream)
                    if item.error == nil {
                        Text("صِف ما يحدث لك بكلمات أخرى، أو ابدأ من المحاور.").font(AppFont.sans(14)).foregroundStyle(t.muted).padding(.top, 4)
                    }
                    FlowLayout(spacing: 8, lineSpacing: 8) {
                        Button { nav.openShaytan(.all()) } label: { Text("تصفّح المحاور") }
                            .buttonStyle(SecondaryPill(compact: true))
                    }
                    .padding(.top, 12)
                }
            }
            .multilineTextAlignment(.leading)
            .padding(.horizontal, 16).padding(.vertical, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(t.surface, in: UnevenRoundedRectangle(topLeadingRadius: 16, bottomLeadingRadius: 16, bottomTrailingRadius: 16, topTrailingRadius: 4))
            .overlay(UnevenRoundedRectangle(topLeadingRadius: 16, bottomLeadingRadius: 16, bottomTrailingRadius: 16, topTrailingRadius: 4).stroke(t.gold.opacity(0.35), lineWidth: 1))
        }
    }
}

private struct ShaytanAskCard: View {
    @Environment(\.colorScheme) private var scheme
    @EnvironmentObject private var nav: AppNav
    let matches: [ShaytanAskMatch]

    var body: some View {
        let t = Theme(scheme)
        VStack(alignment: .leading, spacing: 12) {
            Text(matches.count > 1 ? "لعلّ ما تسأل عنه في أحد هذين — اختر الأقرب:" : "أقرب ما ورد لما وصفت:")
                .font(AppFont.sans(16)).foregroundStyle(t.cream)
            ForEach(matches, id: \.axisId) { m in
                ShaytanLink(.axis(m.axisId)) {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            if !m.family.isEmpty {
                                Text(m.family).font(AppFont.sans(12.5)).foregroundStyle(t.gold)
                            }
                            Text(m.title).font(AppFont.sans(18)).foregroundStyle(t.cream).lineSpacing(6)
                        }
                        Spacer(minLength: 4)
                        Text("\(ShaytanText.support(m.quran, m.sunnah)) ←").font(AppFont.sans(13)).foregroundStyle(t.gold)
                            .multilineTextAlignment(.trailing)
                    }
                    .multilineTextAlignment(.leading)
                    .padding(16)
                    .background(t.bg.opacity(0.4), in: RoundedRectangle(cornerRadius: 16))
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(t.gold.opacity(0.4), lineWidth: 1))
                    .contentShape(RoundedRectangle(cornerRadius: 16))
                }
            }
            HStack(spacing: 4) {
                Text("ليس ما تقصد؟ صِفه بكلمات أخرى، أو")
                Button { nav.openShaytan(.all()) } label: { Text("تصفّح المحاور").foregroundStyle(t.gold) }
                    .buttonStyle(.plain)
            }
            .font(AppFont.sans(14)).foregroundStyle(t.muted)
        }
    }
}

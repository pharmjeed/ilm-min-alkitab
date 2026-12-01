import SwiftUI

/// «اسأل عن موقفك» of «ماذا أقول؟» (owner 2026-12-01) — the twin of the sunan one: the visitor describes their state in
/// their own words, the platform (POST /api/qawl/ask) points at the closest of the owner's states, one or two to choose
/// from. When the platform cannot be reached the section's own word match stands in.
struct QawlAskView: View {
    @Environment(\.colorScheme) private var scheme
    @State private var q = ""
    @State private var items: [QawlExchange] = []
    @State private var busy = false
    @State private var ix: QawlIndexData?
    @FocusState private var focused: Bool
    private let initial: String

    static let suggested = ["أنا خائف من المستقبل", "مات لي قريب", "غضبت من أحد", "سأسافر غدًا"]

    init(initialQuestion: String = "") {
        initial = String(initialQuestion.trimmingCharacters(in: .whitespacesAndNewlines).prefix(600))
    }

    var body: some View {
        let t = Theme(scheme)
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(QawlText.title).font(AppFont.sans(14)).foregroundStyle(t.gold)
                    Text("اسأل عن موقفك").font(AppFont.serif(30)).foregroundStyle(t.cream)
                    Text("اكتب ما تمرّ به أو الموقف الذي أنت فيه بلغتك، ونوصلك إلى أقرب حال، وفيها ما تقوله من الكتاب والسنة.")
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
                            QawlExchangeView(item: it).id(it.id)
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
            if ix == nil { ix = try? await QawlStore.shared.index() }
            // the words typed in the section's search box come with «اسأل عن موقفك»
            if items.isEmpty, initial.count >= 3 { ask(initial) }
        }
        .sunanScreen("اسأل عن موقفك", t)
    }

    private func inputBar(_ t: Theme) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("", text: $q, prompt: Text(items.isEmpty ? "اكتب ما تمرّ به بلغتك: مثلًا «أخاف من الامتحان»" : "صِف حالًا أخرى…").foregroundColor(t.muted),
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
        let ex = QawlExchange(q: text)
        items.append(ex)
        Task { @MainActor in
            if ix == nil { ix = try? await QawlStore.shared.index() }
            let result = await QawlAsk.ask(text, index: ix)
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

struct QawlExchange: Identifiable, Equatable {
    enum Status { case loading, done }
    let id = UUID()
    let q: String
    var status: Status = .loading
    var matches: [QawlAskMatch] = []
    /// Shown as-is (e.g. the hourly limit). Absent on a plain failure.
    var error: String?
}

/// One state the platform pointed at (platform `app/api/qawl/ask/route.ts`).
struct QawlAskMatch: Decodable, Hashable {
    let stateId: Int
    let catId: Int
    let title: String
    let cat: String
    let href: String
    let cards: Int
}

/// POST {site}/api/qawl/ask { question } → { matches, how } or { error } (429 = the visitor's limit, 400 = length).
enum QawlAsk {
    private struct Response: Decodable {
        let matches: [QawlAskMatch]?
        let error: String?
    }

    static func ask(_ question: String, index ix: QawlIndexData?) async -> (matches: [QawlAskMatch], error: String?) {
        var req = URLRequest(url: Site.url("/api/qawl/ask"))
        req.httpMethod = "POST"
        req.timeoutInterval = 35
        req.setValue("application/json", forHTTPHeaderField: "content-type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["question": question])
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            let status = (resp as? HTTPURLResponse)?.statusCode ?? 500
            let body = try? JSONDecoder().decode(Response.self, from: data)
            if status == 429 || status == 400 { return ([], body?.error) }
            guard status < 400, let matches = body?.matches else { return (local(question, ix), nil) }
            // the downloaded index must know the state (a newer server version may have states this copy lacks)
            guard let ix else { return (matches, nil) }
            let known = matches.filter { ix.state($0.stateId) != nil }
            // nothing pointed at: the section's own word match still gets a say (it needs shared words with a state title)
            return (known.isEmpty ? local(question, ix) : known, nil)
        } catch {
            // offline or unreachable: no technical error — the section's own word match stands in
            return (local(question, ix), nil)
        }
    }

    private static func local(_ question: String, _ ix: QawlIndexData?) -> [QawlAskMatch] {
        guard let ix else { return [] }
        return ix.closest(question).map { s in
            QawlAskMatch(stateId: s.id, catId: s.catId, title: s.title, cat: ix.cat(s.catId)?.title ?? "",
                         href: "", cards: s.counts.cards)
        }
    }
}

/// One question and where it leads.
private struct QawlExchangeView: View {
    @Environment(\.colorScheme) private var scheme
    @EnvironmentObject private var nav: AppNav
    let item: QawlExchange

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
                    Text("جارٍ البحث عن أقرب حال…").font(AppFont.sans(16)).foregroundStyle(t.muted)
                } else if !item.matches.isEmpty {
                    QawlAskCard(matches: item.matches)
                } else {
                    Text(item.error ?? "لم أجد بين الأحوال ما يطابق كلامك.")
                        .font(AppFont.sans(16)).foregroundStyle(t.cream)
                    if item.error == nil {
                        Text("صِف حالك بكلمات أخرى، أو:").font(AppFont.sans(14)).foregroundStyle(t.muted).padding(.top, 4)
                    }
                    FlowLayout(spacing: 8, lineSpacing: 8) {
                        Button { nav.open(dest: .qawl) } label: { Text("بماذا تشعر الآن؟") }
                            .buttonStyle(SecondaryPill(compact: true))
                        Button { nav.openQawl(.all()) } label: { Text("كل الأحوال") }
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

private struct QawlAskCard: View {
    @Environment(\.colorScheme) private var scheme
    @EnvironmentObject private var nav: AppNav
    let matches: [QawlAskMatch]

    var body: some View {
        let t = Theme(scheme)
        VStack(alignment: .leading, spacing: 12) {
            Text(matches.count > 1 ? "لعلّ حالك إحدى هاتين — اختر الأقرب:" : "أقرب حالٍ لما وصفت:")
                .font(AppFont.sans(16)).foregroundStyle(t.cream)
            ForEach(matches, id: \.stateId) { m in
                QawlLink(.state(m.stateId)) {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            if !m.cat.isEmpty {
                                Text(m.cat).font(AppFont.sans(12.5)).foregroundStyle(t.gold)
                            }
                            Text(m.title).font(AppFont.sans(18)).foregroundStyle(t.cream).lineSpacing(6)
                        }
                        Spacer(minLength: 4)
                        Text("\(QawlText.count(m.cards, QawlText.sayings)) ←").font(AppFont.sans(14)).foregroundStyle(t.gold).fixedSize()
                    }
                    .multilineTextAlignment(.leading)
                    .padding(16)
                    .background(t.bg.opacity(0.4), in: RoundedRectangle(cornerRadius: 16))
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(t.gold.opacity(0.4), lineWidth: 1))
                    .contentShape(RoundedRectangle(cornerRadius: 16))
                }
            }
            HStack(spacing: 4) {
                Text("ليست حالك؟ صِفها بكلمات أخرى، أو")
                Button { nav.openQawl(.all()) } label: { Text("تصفّح الأحوال").foregroundStyle(t.gold) }
                    .buttonStyle(.plain)
            }
            .font(AppFont.sans(14)).foregroundStyle(t.muted)
        }
    }
}

import SwiftUI

// Building blocks of «الشيطان (العدو الأوحد)» — ports of the website's components/shaytan/ShaytanParts.tsx.
// No read-aloud here: the phone's speech must never read the Quran.

// MARK: - Loading

/// Loads a value (downloading what is missing), then shows the content; a calm wait meanwhile and, on failure,
/// the reason in Arabic with «حاول مرة أخرى».
struct ShaytanLoader<Value, Inner: View>: View {
    @Environment(\.colorScheme) private var scheme
    let key: String
    let load: () async throws -> Value
    let content: (Value) -> Inner
    @State private var value: Value?
    @State private var loadedKey: String?
    @State private var error: ShaytanError?
    @State private var attempt = 0

    init(key: String, load: @escaping () async throws -> Value, @ViewBuilder content: @escaping (Value) -> Inner) {
        self.key = key
        self.load = load
        self.content = content
    }

    var body: some View {
        let t = Theme(scheme)
        Group {
            if let value, loadedKey == key {
                content(value)
            } else if let error {
                VStack(spacing: 14) {
                    Image(systemName: error.canRetry ? "wifi.exclamationmark" : "exclamationmark.circle")
                        .font(.system(size: 28)).foregroundStyle(t.gold)
                    Text(error.message).font(AppFont.sans(16)).foregroundStyle(t.cream.opacity(0.9))
                        .multilineTextAlignment(.center).lineSpacing(6)
                    if error.canRetry {
                        Button("حاول مرة أخرى") {
                            self.error = nil
                            attempt += 1
                        }
                        .buttonStyle(PrimaryPill(compact: true))
                    }
                }
                .padding(24)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ProgressView { Text("جارٍ تحميل القسم…").font(AppFont.sans(15)).foregroundStyle(t.muted) }
                    .tint(t.gold)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .task(id: "\(key)#\(attempt)") {
            if loadedKey == key, value != nil { return }
            do {
                let v = try await load()
                value = v
                loadedKey = key
                error = nil
            } catch is CancellationError {
                // the page went away
            } catch {
                self.error = (error as? ShaytanError) ?? .network
            }
        }
    }
}

func shaytanIndex() async throws -> ShaytanIndexData { try await ShaytanStore.shared.index() }

// MARK: - Texts

/// Verse / hadith text verbatim: the Shaytan word in the warning colour (bold), divine names in gold.
/// Quran between ﴿ ﴾, hadith between « ». Long texts are drawn in pieces (`LongTextView`).
struct ShaytanSegText: View {
    @Environment(\.colorScheme) private var scheme
    let segs: [ShaytanSeg]
    let quran: Bool
    var size: CGFloat = 21
    var lineLimit: Int? = nil
    var anchor: String? = nil

    var body: some View {
        let t = Theme(scheme)
        var all = AttributedString(quran ? "﴿" : "«")
        for s in segs {
            var a = AttributedString(s.text)
            switch s {
            case .shaytan:
                a.foregroundColor = t.neg
                a.font = AppFont.amiri(size, bold: true)
            case .name:
                a.foregroundColor = t.gold
            case .plain:
                break
            }
            all += a
        }
        all += AttributedString(quran ? "﴾" : "»")
        return LongTextView(all, spacing: size * 0.55, lineLimit: lineLimit, anchor: anchor)
            .font(AppFont.amiri(size))
            .foregroundStyle(t.cream)
            .lineSpacing(size * 0.55)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// «لفظ الشيطان · أسماء الله الحسنى» in their colours.
struct ShaytanLegend: View {
    @Environment(\.colorScheme) private var scheme
    var appendix = false
    var body: some View {
        let t = Theme(scheme)
        var a = AttributedString(appendix ? "اللفظ الدال على الشيطان" : "لفظ الشيطان")
        a.foregroundColor = t.neg
        a.font = AppFont.sans(12, .bold)
        var b = AttributedString("أسماء الله الحسنى")
        b.foregroundColor = t.gold
        return Text(a + AttributedString(" · ") + b)
            .font(AppFont.sans(12)).foregroundStyle(t.muted)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// An analysis text of the workbook with its [ق] / [ت] … markers shown as small gold labels.
struct ShaytanMarked: View {
    @Environment(\.colorScheme) private var scheme
    let text: String
    var size: CGFloat = 14
    var color: Color? = nil
    var body: some View {
        let t = Theme(scheme)
        var all = AttributedString()
        for p in ShaytanText.splitMarks(text) {
            switch p {
            case .text(let s):
                all += AttributedString(s)
            case .mark(let label):
                var a = AttributedString("[\(label)]")
                a.foregroundColor = t.gold
                a.font = AppFont.sans(size - 2, .medium)
                all += a
            }
        }
        return LongTextView(all, spacing: size * 0.4)
            .font(AppFont.sans(size)).foregroundStyle(color ?? t.cream.opacity(0.9))
            .lineSpacing(size * 0.4)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// «تنبيه»: a note marked [خ] (a reservation on this narration), always visible.
struct ShaytanFlagNote: View {
    @Environment(\.colorScheme) private var scheme
    let note: String
    var body: some View {
        let t = Theme(scheme)
        var k = AttributedString("تنبيه: ")
        k.foregroundColor = t.neg
        k.font = AppFont.sans(14, .bold)
        return Text(k + AttributedString(ShaytanText.noteText(note)))
            .font(AppFont.sans(14)).foregroundStyle(t.cream).lineSpacing(6)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(t.neg.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(t.neg.opacity(0.5), lineWidth: 1))
            .padding(.top, 8)
    }
}

/// Divine names of the text as small gold chips.
struct ShaytanNameChips: View {
    @Environment(\.colorScheme) private var scheme
    let names: [String]
    var body: some View {
        let t = Theme(scheme)
        if !names.isEmpty {
            FlowLayout(spacing: 6, lineSpacing: 6) {
                ForEach(names, id: \.self) { n in
                    Text(n).font(AppFont.sans(12)).foregroundStyle(t.gold)
                        .padding(.horizontal, 8).padding(.vertical, 2)
                        .overlay(Capsule().stroke(t.gold.opacity(0.4), lineWidth: 1))
                }
            }
        }
    }
}

/// «من الحقل القريب» chip.
struct ShaytanAppendixChip: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let t = Theme(scheme)
        Text("من الحقل القريب").font(AppFont.sans(12)).foregroundStyle(t.muted)
            .padding(.horizontal, 8).padding(.vertical, 2)
            .overlay(Capsule().stroke(t.line, lineWidth: 1))
            .fixedSize()
    }
}

/// «label: value» on a card.
struct ShaytanFact: View {
    @Environment(\.colorScheme) private var scheme
    let label: String
    let value: String
    var body: some View {
        let t = Theme(scheme)
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("\(label):").foregroundStyle(t.muted).fixedSize()
            Text(value).foregroundStyle(t.cream.opacity(0.9)).frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(AppFont.sans(14)).lineSpacing(6)
        .multilineTextAlignment(.leading)
    }
}

// MARK: - Cards

/// A verse of an axis: the ayah, why it is mentioned here, what the Shaytan does, the divine names.
struct ShaytanQuranCard: View {
    @Environment(\.colorScheme) private var scheme
    let item: ShaytanItem
    let n: Int
    var body: some View {
        let t = Theme(scheme)
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("\(n) · \(ShaytanText.ayahRef(item))").font(AppFont.sans(12)).foregroundStyle(t.muted)
                Spacer(minLength: 4)
                if item.isAppendix { ShaytanAppendixChip() }
            }
            .padding(.bottom, 6)
            ShaytanSegText(segs: item.text, quran: true, size: 22)
            VStack(alignment: .leading, spacing: 4) {
                if let f = item.`func`, !f.isEmpty { ShaytanFact(label: "لماذا ذُكر هنا", value: f) }
                if let f = item.face, !f.isEmpty { ShaytanFact(label: "وجه الاتصال بالشيطان", value: f) }
                if let a = item.act, !a.isEmpty, a != "—" { ShaytanFact(label: "فعل الشيطان", value: a) }
            }
            .padding(.top, 8)
            if let names = item.names, !names.isEmpty { ShaytanNameChips(names: names).padding(.top, 8) }
            if item.isFlagged, let note = item.note { ShaytanFlagNote(note: note) }
            Text("التفاصيل ←").font(AppFont.sans(12)).foregroundStyle(t.gold)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.top, 8)
        }
        .multilineTextAlignment(.leading)
        .sunanRow(t, h: 16, v: 16)
        .hiddenMark(HiddenStore.shared.isHidden(shaytan: item.fp))   // the super admin's mark
    }
}

/// A hadith of an axis: the witness passage, how the Shaytan is mentioned, grade · source · narrator.
struct ShaytanHadithCard: View {
    @Environment(\.colorScheme) private var scheme
    let item: ShaytanItem
    let n: Int
    var axisFace: String? = nil
    var body: some View {
        let t = Theme(scheme)
        let face = item.face.flatMap { $0.isEmpty || $0 == axisFace ? nil : $0 }
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("\(n)").font(AppFont.sans(12)).foregroundStyle(t.muted)
                Spacer(minLength: 4)
                if item.isAppendix { ShaytanAppendixChip() }
            }
            .padding(.bottom, 6)
            if let s = item.snippet, !s.isEmpty {
                Text(verbatim: "«" + s + "…»").font(AppFont.amiri(20)).foregroundStyle(t.cream).lineSpacing(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                ShaytanSegText(segs: item.text, quran: false, size: 19, lineLimit: 4)
            }
            if let face {
                ShaytanFact(label: item.isAppendix ? "وجه الصلة بالشيطان" : "وجه الذكر", value: face).padding(.top, 8)
            }
            if item.isFlagged, let note = item.note { ShaytanFlagNote(note: note) }
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(ShaytanText.hadithSourceLine(item)).foregroundStyle(t.muted)
                Spacer(minLength: 0)
                Text("النص كاملًا ←").foregroundStyle(t.gold).fixedSize()
            }
            .font(AppFont.sans(12))
            .padding(.top, 8)
        }
        .multilineTextAlignment(.leading)
        .sunanRow(t, h: 16, v: 16)
        .hiddenMark(HiddenStore.shared.isHidden(shaytan: item.fp))
    }
}

/// The right card for an item, opening its page.
struct ShaytanCard: View {
    let item: ShaytanItem
    let n: Int
    var axisFace: String? = nil
    var body: some View {
        ShaytanLink(.item(item.fp)) {
            if item.isQuran { ShaytanQuranCard(item: item, n: n) } else { ShaytanHadithCard(item: item, n: n, axisFace: axisFace) }
        }
    }
}

/// A row in a list of axes: title (its family under it when asked), counts, «وجه الذكر».
struct ShaytanAxisRow: View {
    @Environment(\.colorScheme) private var scheme
    let axis: ShaytanAxis
    var family: String? = nil
    var showFace = false
    var body: some View {
        let t = Theme(scheme)
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(axis.title).font(AppFont.serif(19, .medium)).foregroundStyle(t.cream).lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                Text("\(ShaytanText.support(axis.quranTotal, axis.sunnahTotal)) ←")
                    .font(AppFont.sans(13)).foregroundStyle(t.gold).fixedSize()
            }
            if let family { Text(family).font(AppFont.sans(12)).foregroundStyle(t.muted) }
            if showFace, let f = axis.face, !f.isEmpty {
                Text(f).font(AppFont.sans(14)).foregroundStyle(t.muted).lineSpacing(6)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .multilineTextAlignment(.leading)
        .sunanRow(t, v: 14)
    }
}

/// An axis as a small gold chip that opens it.
struct ShaytanAxisChip: View {
    @Environment(\.colorScheme) private var scheme
    @EnvironmentObject private var nav: AppNav
    let axis: ShaytanAxis
    var body: some View {
        let t = Theme(scheme)
        Button { nav.openShaytan(.axis(axis.id)) } label: {
            Text(axis.title)
                .font(AppFont.sans(13)).foregroundStyle(t.gold.opacity(0.9))
                .multilineTextAlignment(.leading)
                .padding(.horizontal, 10).padding(.vertical, 4)
                .background(t.gold.opacity(0.05), in: Capsule())
                .overlay(Capsule().stroke(t.gold.opacity(0.3), lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

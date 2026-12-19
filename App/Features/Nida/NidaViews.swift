import AVFoundation
import SwiftUI
import UIKit
import UserNotifications

/// Changes to the reader's choices (the pages re-read the settings when it moves).
@MainActor @Observable
final class NidaState {
    static let shared = NidaState()
    private(set) var revision = 0
    var authorization: UNAuthorizationStatus = .notDetermined

    func changed() {
        revision += 1
        ReminderScheduler.shared.reschedule()
    }

    func refreshAuthorization() async {
        authorization = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    /// Turning a call on asks for notifications the first time.
    func ensureAuthorization() async {
        await refreshAuthorization()
        if authorization == .notDetermined {
            _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
            await refreshAuthorization()
            ReminderScheduler.shared.reschedule()
        }
    }
}

// MARK: - Home

/// «نداء الإيمان»: the next call, the place, then the calls of the day, the week, the month and the year.
struct NidaHomeView: View {
    @Environment(\.colorScheme) private var scheme
    private let state = NidaState.shared

    var body: some View {
        let t = Theme(scheme)
        let _ = state.revision
        let store = NidaStore.shared
        let place = NidaSettings.placeOrDefault
        let planner = NidaPlanner(place: place)
        let settings = NidaSettings.all()
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HiddenSectionEntry(section: .nida, bottom: 16)   // the super admin only
                    NidaHero()
                    NidaPermissionBanner().padding(.top, 16)
                    NidaPlaceRow(place: place, chosen: NidaSettings.place != nil).padding(.top, 16)
                    NidaNextCard(planner: planner, settings: settings).padding(.top, 16)
                    ForEach(NidaText.groups, id: \.id) { g in
                        // the year's seasons by the nearest first; the day, week and month in their own order
                        let calls = g.id == "year"
                            ? store.calls.filter { $0.group == g.id }.sorted {
                                (planner.next($0, shift: settings[$0.id]?.shift ?? 0) ?? .distantFuture)
                                    < (planner.next($1, shift: settings[$1.id]?.shift ?? 0) ?? .distantFuture)
                            }
                            : store.calls.filter { $0.group == g.id }
                        if !calls.isEmpty {
                            Text(g.title).font(AppFont.serif(22)).foregroundStyle(t.gold)
                                .padding(.top, 28).padding(.bottom, 10)
                                .id(g.id)
                            VStack(spacing: 0) {
                                ForEach(Array(calls.enumerated()), id: \.element.id) { i, c in
                                    NavigationLink(value: HomeDestination.nidaCall(c.id)) {
                                        NidaCallRow(call: c, setting: settings[c.id] ?? NidaCallSetting(), planner: planner)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityIdentifier("nida.call.\(c.id)")
                                    if i < calls.count - 1 { Divider().overlay(t.line).padding(.horizontal, 14) }
                                }
                            }
                            .background(t.surface, in: RoundedRectangle(cornerRadius: 16))
                            .overlay(RoundedRectangle(cornerRadius: 16).stroke(t.line, lineWidth: 1))
                        }
                    }
                    Text("المصدر: القرآن الكريم، والأحاديث الصحيحة والحسنة من مجموعة المنصة بلا تكرار. أوقات الصلاة بحساب أم القرى، والتاريخ الهجري بتقويم أم القرى.")
                        .font(AppFont.sans(13)).foregroundStyle(t.muted).lineSpacing(4)
                        .padding(.top, 24)
                }
                .padding(16).padding(.bottom, 24)
                .readingColumn()
            }
            .task {
                await state.refreshAuthorization()
                if Route.arg == "nidaseasons" {
                    try? await Task.sleep(nanoseconds: 700_000_000)
                    proxy.scrollTo("year", anchor: .top)
                }
            }
        }
        .sunanScreen(NidaText.title, t)
    }
}

private struct NidaHero: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let t = Theme(scheme)
        VStack(spacing: 12) {
            Image(systemName: NidaText.icon).font(.system(size: 36, weight: .light)).foregroundStyle(t.gold)
            Text(NidaText.title).font(AppFont.serif(30)).foregroundStyle(t.cream)
            Text(NidaText.lead).font(AppFont.sans(16)).foregroundStyle(t.muted).lineSpacing(5)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
    }
}

/// When notifications are not allowed: a way to allow them (or to the iPhone's settings once refused).
struct NidaPermissionBanner: View {
    @Environment(\.colorScheme) private var scheme
    private let state = NidaState.shared
    var body: some View {
        let t = Theme(scheme)
        switch state.authorization {
        case .denied:
            VStack(alignment: .leading, spacing: 8) {
                Label("الإشعارات مغلقة لهذا التطبيق", systemImage: "bell.slash")
                    .font(AppFont.sans(15, .medium)).foregroundStyle(t.neg)
                Text("لن يصلك أي نداء حتى تسمح بالإشعارات من إعدادات الآيفون.")
                    .font(AppFont.sans(14)).foregroundStyle(t.muted)
                Button("افتح الإعدادات") {
                    if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
                }
                .buttonStyle(PrimaryPill(compact: true))
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(t.neg.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(t.neg.opacity(0.4), lineWidth: 1))
        default:
            EmptyView()
        }
    }
}

private struct NidaPlaceRow: View {
    @Environment(\.colorScheme) private var scheme
    let place: NidaPlace
    let chosen: Bool
    var body: some View {
        let t = Theme(scheme)
        NavigationLink(value: HomeDestination.nidaSettings) {
            HStack(spacing: 10) {
                Image(systemName: "location").foregroundStyle(t.gold)
                VStack(alignment: .leading, spacing: 2) {
                    Text(chosen ? place.name : "اختر مدينتك").font(AppFont.sans(16, .medium)).foregroundStyle(t.cream)
                    Text(chosen ? "أوقات الصلاة بحساب أم القرى" : "الأوقات الآن على مكة المكرمة")
                        .font(AppFont.sans(13)).foregroundStyle(chosen ? t.muted : t.neg)
                }
                Spacer(minLength: 0)
                Text("تغيير").font(AppFont.sans(14)).foregroundStyle(t.gold)
                Image(systemName: "chevron.left").font(.system(size: 12)).foregroundStyle(t.muted)
            }
            .padding(.horizontal, 14).frame(minHeight: 56)
            .background(t.surface, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(chosen ? t.line : t.neg.opacity(0.45), lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("nida.place")
    }
}

/// «النداء القادم»: the earliest call the reader turned on (else the next prayer, with a word that all are off).
private struct NidaNextCard: View {
    @Environment(\.colorScheme) private var scheme
    let planner: NidaPlanner
    let settings: [String: NidaCallSetting]

    var body: some View {
        let t = Theme(scheme)
        let calls = NidaStore.shared.calls
        let on = calls.filter { (settings[$0.id]?.mode ?? .off) != .off }
        let pool = on.isEmpty ? calls.filter(\.isPrayer) : on
        let next = pool.compactMap { c in planner.next(c, shift: settings[c.id]?.shift ?? 0).map { (c, $0) } }
            .min { $0.1 < $1.1 }
        VStack(alignment: .leading, spacing: 6) {
            Text(on.isEmpty ? "الصلاة القادمة" : "النداء القادم").font(AppFont.sans(13)).foregroundStyle(t.gold)
            if let n = next {
                let c = n.0, d = n.1
                NavigationLink(value: HomeDestination.nidaCall(c.id)) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(c.title).font(AppFont.serif(24)).foregroundStyle(t.cream)
                        Spacer(minLength: 8)
                        Text(NidaText.when(d, planner.place.timeZone)).font(AppFont.sans(16, .medium)).foregroundStyle(t.gold)
                    }
                }
                .buttonStyle(.plain)
            }
            if on.isEmpty {
                Text("النداءات كلها مطفأة. افتح أي نداء واختر «إشعار» أو «إشعار بصوت».")
                    .font(AppFont.sans(14)).foregroundStyle(t.muted).lineSpacing(4)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(t.gold.opacity(0.1), in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(t.gold.opacity(0.5), lineWidth: 1))
    }
}

private struct NidaCallRow: View {
    @Environment(\.colorScheme) private var scheme
    let call: NidaCall
    let setting: NidaCallSetting
    let planner: NidaPlanner

    var body: some View {
        let t = Theme(scheme)
        let next = planner.next(call, shift: setting.shift)
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(call.title).font(AppFont.sans(17, .medium)).foregroundStyle(t.cream)
                Text(next.map { NidaText.when($0, planner.place.timeZone) } ?? "—")
                    .font(AppFont.sans(13)).foregroundStyle(t.muted)
            }
            Spacer(minLength: 8)
            Image(systemName: setting.mode.icon)
                .font(.system(size: 16))
                .foregroundStyle(setting.mode == .off ? t.muted.opacity(0.6) : t.gold)
                .accessibilityLabel(setting.mode.label)
            Image(systemName: "chevron.left").font(.system(size: 12)).foregroundStyle(t.muted)
        }
        .padding(.horizontal, 14).frame(minHeight: 58)
        .contentShape(Rectangle())
    }
}

// MARK: - A call

struct NidaCallView: View {
    @Environment(\.colorScheme) private var scheme
    let id: String
    private let state = NidaState.shared
    @State private var setting = NidaCallSetting()
    @State private var loaded = false

    var body: some View {
        let t = Theme(scheme)
        let _ = state.revision
        if let call = NidaStore.shared.call(id) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        NidaCallHeader(call: call, setting: setting)
                        NidaPermissionBanner().padding(.top, 12)
                        NidaModePicker(setting: $setting).padding(.top, 18)
                        if setting.mode == .sound {
                            NidaSoundList(setting: $setting).padding(.top, 14).id("sound")
                        }
                        NidaTimingEditor(call: call, setting: $setting).padding(.top, 14)
                        if !call.quran.isEmpty {
                            NidaSectionTitle("من القرآن").padding(.top, 28)
                            VStack(alignment: .leading, spacing: 14) {
                                ForEach(call.quran, id: \.self) { v in NidaVerseView(v: v) }
                            }
                        }
                        NidaActsList(call: call).padding(.top, 28).id("acts")
                        let cautions = NidaStore.shared.cautions(of: call).filter { !HiddenStore.shared.conceals(nida: $0.key) }
                        if !cautions.isEmpty {
                            NidaSectionTitle("تنبيهات في هذا الوقت").padding(.top, 28)
                            VStack(spacing: 12) {
                                ForEach(cautions) { c in NidaCautionCard(c: c) }
                            }
                        }
                    }
                    .padding(16).padding(.bottom, 32)
                    .readingColumn()
                }
                .task {
                    guard Route.arg == "nidacallacts" || Route.arg == "nidasound" else { return }
                    if Route.arg == "nidasound" { setting.mode = .sound }
                    try? await Task.sleep(nanoseconds: 700_000_000)
                    proxy.scrollTo(Route.arg == "nidasound" ? "sound" : "acts", anchor: .top)
                }
            }
            .onAppear {
                if !loaded { setting = NidaSettings.setting(id); loaded = true }
                Task { await state.refreshAuthorization() }
            }
            .onChange(of: setting) { old, new in
                guard loaded, !Route.isCI else { return }
                NidaSettings.set(id, new)
                if old.mode == .off && new.mode != .off {
                    Task { await state.ensureAuthorization(); state.changed() }
                } else {
                    state.changed()
                }
            }
            .sunanScreen(call.title, t)
        } else {
            HiddenNotice().sunanScreen(NidaText.title, t)
        }
    }
}

private struct NidaSectionTitle: View {
    @Environment(\.colorScheme) private var scheme
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(AppFont.serif(22)).foregroundStyle(Theme(scheme).gold).padding(.bottom, 12)
    }
}

private struct NidaCallHeader: View {
    @Environment(\.colorScheme) private var scheme
    let call: NidaCall
    let setting: NidaCallSetting

    var body: some View {
        let t = Theme(scheme)
        let planner = NidaPlanner(place: NidaSettings.placeOrDefault)
        let tz = planner.place.timeZone
        VStack(alignment: .leading, spacing: 8) {
            Text(call.title).font(AppFont.serif(30)).foregroundStyle(t.cream)
            ForEach(Array(call.rules.enumerated()), id: \.offset) { _, r in
                Label {
                    Text("\(NidaText.days(r)) · \(NidaText.moment(r, shift: setting.shift))")
                } icon: {
                    Image(systemName: "clock")
                }
                .font(AppFont.sans(15)).foregroundStyle(t.muted)
            }
            if let d = planner.next(call, shift: setting.shift) {
                Text("القادم: \(NidaText.gregorian(d, tz)) · \(NidaText.time(d, tz)) · \(NidaText.hijri(d, tz))")
                    .font(AppFont.sans(15, .medium)).foregroundStyle(t.gold)
            }
        }
    }
}

private struct NidaModePicker: View {
    @Environment(\.colorScheme) private var scheme
    @Binding var setting: NidaCallSetting
    var body: some View {
        let t = Theme(scheme)
        HStack(spacing: 8) {
            ForEach(NidaMode.allCases) { m in
                let on = setting.mode == m
                Button {
                    setting.mode = m
                } label: {
                    VStack(spacing: 6) {
                        Image(systemName: m.icon).font(.system(size: 18))
                        Text(m.label).font(AppFont.sans(14, on ? .bold : .regular))
                    }
                    .foregroundStyle(on ? t.bg : t.cream)
                    .frame(maxWidth: .infinity, minHeight: 68)
                    .background(on ? t.gold : t.surface, in: RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(on ? t.gold : t.line, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("nida.mode.\(m.rawValue)")
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

/// Plays a sound once (the preview of the sound list).
@MainActor
final class NidaPreview {
    static let shared = NidaPreview()
    private var player: AVAudioPlayer?
    private(set) var playing: NidaSound?

    func toggle(_ s: NidaSound) {
        if playing == s { stop(); return }
        stop()
        guard let url = Bundle.main.url(forResource: "nida-\(s.rawValue)", withExtension: "wav") else { return }
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [.mixWithOthers])
        player = try? AVAudioPlayer(contentsOf: url)
        player?.play()
        playing = s
    }

    func stop() {
        player?.stop()
        player = nil
        playing = nil
    }
}

private struct NidaSoundList: View {
    @Environment(\.colorScheme) private var scheme
    @Binding var setting: NidaCallSetting
    @State private var playing: NidaSound?

    var body: some View {
        let t = Theme(scheme)
        VStack(spacing: 0) {
            ForEach(Array(NidaSound.allCases.enumerated()), id: \.element.id) { i, s in
                let on = setting.sound == s
                HStack(spacing: 12) {
                    Button {
                        setting.sound = s
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: s.icon).frame(width: 26).foregroundStyle(t.gold)
                            Text(s.label).font(AppFont.sans(16, on ? .bold : .regular)).foregroundStyle(t.cream)
                            Spacer(minLength: 0)
                            if on { Image(systemName: "checkmark").foregroundStyle(t.gold) }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    Button {
                        NidaPreview.shared.toggle(s)
                        playing = NidaPreview.shared.playing
                    } label: {
                        Image(systemName: playing == s ? "stop.circle" : "play.circle")
                            .font(.system(size: 24)).foregroundStyle(t.gold)
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(playing == s ? "إيقاف" : "استمع إلى \(s.label)")
                }
                .padding(.horizontal, 14).frame(minHeight: 52)
                if i < NidaSound.allCases.count - 1 { Divider().overlay(t.line).padding(.horizontal, 14) }
            }
        }
        .background(t.surface, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(t.line, lineWidth: 1))
        .onDisappear { NidaPreview.shared.stop() }
    }
}

/// Earlier / later than the call's own time; for bed and waking up, the reader's own clock time.
private struct NidaTimingEditor: View {
    @Environment(\.colorScheme) private var scheme
    let call: NidaCall
    @Binding var setting: NidaCallSetting
    @State private var clock = Date()

    private var personal: NidaAnchor? {
        call.rules.first.flatMap { [.bedtime, .waking].contains($0.anchor) ? $0.anchor : nil }
    }

    var body: some View {
        let t = Theme(scheme)
        VStack(alignment: .leading, spacing: 8) {
            if let a = personal {
                DatePicker(selection: $clock, displayedComponents: .hourAndMinute) {
                    Text(a == .bedtime ? "وقت نومك" : "وقت استيقاظك").font(AppFont.sans(16)).foregroundStyle(t.cream)
                }
                .onAppear {
                    let m = a == .bedtime ? NidaSettings.bedtime : NidaSettings.waking
                    clock = Calendar.current.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: Date()) ?? Date()
                }
                .onChange(of: clock) { _, d in
                    let c = Calendar.current.dateComponents([.hour, .minute], from: d)
                    let m = (c.hour ?? 0) * 60 + (c.minute ?? 0)
                    if a == .bedtime { NidaSettings.bedtime = m } else { NidaSettings.waking = m }
                    NidaState.shared.changed()
                }
            } else {
                Stepper(value: $setting.shift, in: -120...120, step: 5) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("قدّم النداء أو أخّره").font(AppFont.sans(16)).foregroundStyle(t.cream)
                        Text(setting.shift == 0 ? "في وقته" : setting.shift > 0 ? "متأخر \(NidaText.minutes(setting.shift))" : "مبكر \(NidaText.minutes(setting.shift))")
                            .font(AppFont.sans(13)).foregroundStyle(t.muted)
                    }
                }
            }
        }
        .padding(14)
        .background(t.surface, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(t.line, lineWidth: 1))
    }
}

private struct NidaVerseView: View {
    @Environment(\.colorScheme) private var scheme
    let v: NidaVerse
    var body: some View {
        let t = Theme(scheme)
        VStack(alignment: .leading, spacing: 6) {
            Text("﴿\(v.text)﴾").font(AppFont.amiri(21)).foregroundStyle(t.cream).lineSpacing(10)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("\(v.sura) · \(v.a)").font(AppFont.sans(13)).foregroundStyle(t.muted)
        }
        .padding(14)
        .background(t.surface, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(t.line, lineWidth: 1))
    }
}

// MARK: - Acts

private struct NidaActsList: View {
    @Environment(\.colorScheme) private var scheme
    let call: NidaCall
    @State private var mine = NidaSettings.mine

    var body: some View {
        let t = Theme(scheme)
        let store = HiddenStore.shared
        let all = NidaStore.shared.acts(of: call).filter { !store.conceals(nida: $0.key) }
        let shown = all.filter { !mine.contains($0.key) }
        let removed = all.count - shown.count
        VStack(alignment: .leading, spacing: 12) {
            NidaSectionTitle("العبادات (\(shown.count))").padding(.bottom, -12)
            if call.isPrayer {
                Text("ومعها ما يُقال عند الأذان وبعد كل صلاة.").font(AppFont.sans(14)).foregroundStyle(t.muted)
            }
            ForEach(shown) { a in
                NidaActCard(act: a) {
                    mine.insert(a.key)
                    NidaSettings.mine = mine
                }
            }
            if removed > 0 {
                Button {
                    mine.subtract(all.map(\.key))
                    NidaSettings.mine = mine
                } label: {
                    Label("أخفيتَ \(removed) من هذا النداء · أظهرها", systemImage: "eye")
                        .font(AppFont.sans(14)).foregroundStyle(t.gold)
                }
                .buttonStyle(.plain)
                .padding(.top, 4)
            }
        }
    }
}

/// One act: what, when, its evidence verbatim (the first; the others folded), a counter when it has a number.
private struct NidaActCard: View {
    @Environment(\.colorScheme) private var scheme
    let act: NidaAct
    let removeMine: () -> Void
    @State private var more = false
    @State private var full = false

    var body: some View {
        let t = Theme(scheme)
        let hidden = HiddenStore.shared.isHidden(.nida, act.key)
        VStack(alignment: .leading, spacing: 10) {
            Text(act.title).font(AppFont.sans(17, .bold)).foregroundStyle(t.cream).lineSpacing(4)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(act.when).font(AppFont.sans(14)).foregroundStyle(t.muted).lineSpacing(3)
            if act.sahaba == true {
                Text("من فعل الصحابة").font(AppFont.sans(12, .medium)).foregroundStyle(t.gold)
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(t.gold.opacity(0.12), in: Capsule())
            }
            if let e = act.evidence.first {
                NidaEvidenceView(e: e, full: $full)
            }
            if act.evidence.count > 1 {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { more.toggle() }
                } label: {
                    Label(more ? "أخفِ الأدلة الأخرى" : "أدلة أخرى (\(act.evidence.count - 1))",
                          systemImage: more ? "chevron.up" : "chevron.down")
                        .font(AppFont.sans(14)).foregroundStyle(t.gold)
                }
                .buttonStyle(.plain)
                if more {
                    ForEach(act.evidence.dropFirst()) { e in NidaEvidenceView(e: e, full: .constant(true)) }
                }
            }
            if let n = act.count { NidaCounter(key: act.key, target: n) }
            if HiddenStore.shared.isSuperAdmin {
                if let r = act.review, !r.isEmpty {
                    Text("ملاحظة للمراجعة (لا يراها غيرك): \(r)")
                        .font(AppFont.sans(13)).foregroundStyle(t.muted).lineSpacing(3)
                        .padding(10)
                        .background(t.surface2, in: RoundedRectangle(cornerRadius: 10))
                }
                HidePill(section: .nida, key: act.key, label: act.title)
            }
        }
        .padding(16)
        .background(t.surface, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(t.line, lineWidth: 1))
        .contextMenu {
            Button { removeMine() } label: { Label("أخفِها من ندائي", systemImage: "eye.slash") }
        }
        .hiddenMark(hidden)
    }
}

private struct NidaEvidenceView: View {
    @Environment(\.colorScheme) private var scheme
    let e: NidaEvidence
    @Binding var full: Bool
    private static let foldAt = 420

    var body: some View {
        let t = Theme(scheme)
        let long = e.text.count > Self.foldAt
        VStack(alignment: .leading, spacing: 6) {
            Text("\u{200F}«\(e.text)»")   // right-to-left mark: the paragraph starts with «, a neutral sign
                .font(AppFont.amiri(19)).foregroundStyle(t.cream).lineSpacing(9)
                .lineLimit(long && !full ? 6 : nil)
                .frame(maxWidth: .infinity, alignment: .leading)
            if long {
                Button(full ? "أقلّ" : "اقرأ الحديث كاملًا") { full.toggle() }
                    .font(AppFont.sans(14)).foregroundStyle(t.gold).buttonStyle(.plain)
            }
            let who = [e.narrator.map { "الراوي: \($0)" }, e.reference.isEmpty ? nil : e.reference].compactMap { $0 }
            Text(who.joined(separator: " · ")).font(AppFont.sans(13)).foregroundStyle(t.muted)
        }
        .padding(12)
        .background(t.bg.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
    }
}

/// A tap counter for a dhikr said a number of times; starts again each day.
private struct NidaCounter: View {
    @Environment(\.colorScheme) private var scheme
    let key: String
    let target: Int
    @State private var n = 0

    private var storeKey: String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        return "nida.count.\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0).\(key)"
    }

    var body: some View {
        let t = Theme(scheme)
        let done = n >= target
        HStack(spacing: 12) {
            Button {
                n += 1
                UserDefaults.standard.set(n, forKey: storeKey)
                UIImpactFeedbackGenerator(style: done ? .light : .soft).impactOccurred()
            } label: {
                Text("\(min(n, 9999)) / \(target)")
                    .font(AppFont.sans(18, .bold)).monospacedDigit()
                    .foregroundStyle(done ? t.bg : t.gold)
                    .frame(minWidth: 110, minHeight: 46)
                    .background(done ? t.result : t.gold.opacity(0.12), in: Capsule())
                    .overlay(Capsule().stroke(done ? t.result : t.gold, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("العدد \(n) من \(target)")
            Text(done ? "تمّ العدد" : "المس للعدّ").font(AppFont.sans(13)).foregroundStyle(t.muted)
            Spacer(minLength: 0)
            if n > 0 {
                Button("من جديد") {
                    n = 0
                    UserDefaults.standard.set(0, forKey: storeKey)
                }
                .font(AppFont.sans(13)).foregroundStyle(t.muted).buttonStyle(.plain)
            }
        }
        .onAppear { n = UserDefaults.standard.integer(forKey: storeKey) }
    }
}

private struct NidaCautionCard: View {
    @Environment(\.colorScheme) private var scheme
    let c: NidaCaution
    @State private var full = false
    var body: some View {
        let t = Theme(scheme)
        VStack(alignment: .leading, spacing: 8) {
            Label(c.title, systemImage: "exclamationmark.triangle")
                .font(AppFont.sans(16, .bold)).foregroundStyle(t.neg)
            Text(c.when).font(AppFont.sans(14)).foregroundStyle(t.muted)
            if let e = c.evidence.first { NidaEvidenceView(e: e, full: $full) }
            if HiddenStore.shared.isSuperAdmin { HidePill(section: .nida, key: c.key, label: c.title) }
        }
        .padding(14)
        .background(t.neg.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(t.neg.opacity(0.35), lineWidth: 1))
        .hiddenMark(HiddenStore.shared.isHidden(.nida, c.key))
    }
}

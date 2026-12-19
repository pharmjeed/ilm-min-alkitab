import CoreLocation
import SwiftUI

/// One reading of the position (when the reader asks for it), for the prayer times; nothing is kept but the place.
@MainActor
final class NidaLocator: NSObject, CLLocationManagerDelegate {
    static let shared = NidaLocator()
    private let manager = CLLocationManager()
    private var done: ((CLLocation?) -> Void)?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    func locate(_ completion: @escaping (CLLocation?) -> Void) {
        done = completion
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .denied, .restricted: finish(nil)
        default: manager.requestLocation()
        }
    }

    private func finish(_ l: CLLocation?) {
        let d = done
        done = nil
        d?(l)
    }

    nonisolated func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        Task { @MainActor in
            guard self.done != nil else { return }
            switch m.authorizationStatus {
            case .authorizedWhenInUse, .authorizedAlways: m.requestLocation()
            case .denied, .restricted: self.finish(nil)
            default: break
            }
        }
    }

    nonisolated func locationManager(_ m: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let l = locations.last
        Task { @MainActor in self.finish(l) }
    }

    nonisolated func locationManager(_ m: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in self.finish(nil) }
    }
}

/// «المكان والأوقات»: the reader's position or a city, and today's prayer times there.
struct NidaSettingsView: View {
    @Environment(\.colorScheme) private var scheme
    @State private var place = NidaSettings.place
    @State private var busy = false
    @State private var failed = false
    @State private var query = ""

    var body: some View {
        let t = Theme(scheme)
        let current = place ?? .makkah
        let planner = NidaPlanner(place: current)
        List {
            Section {
                Button {
                    busy = true
                    failed = false
                    NidaLocator.shared.locate { loc in
                        busy = false
                        guard let loc else { failed = true; return }
                        let p = NidaPlace(name: "موقعي الحالي", lat: loc.coordinate.latitude, lng: loc.coordinate.longitude,
                                          tz: TimeZone.current.identifier)
                        choose(p)
                    }
                } label: {
                    Label {
                        Text(busy ? "جارٍ تحديد موقعك…" : "استعمل موقعي الحالي").font(AppFont.sans(17)).foregroundStyle(t.cream)
                    } icon: {
                        Image(systemName: "location.fill").foregroundStyle(t.gold)
                    }
                }
                .disabled(busy)
                if failed {
                    Text("تعذّر تحديد موقعك. اسمح للتطبيق بالموقع من الإعدادات، أو اختر مدينتك من القائمة.")
                        .font(AppFont.sans(14)).foregroundStyle(t.neg)
                }
            } footer: {
                Text("يُقرأ موقعك مرة واحدة لحساب أوقات الصلاة، ويبقى على جهازك فقط.")
                    .font(AppFont.sans(13))
            }
            .listRowBackground(t.surface)

            Section {
                if let p = planner.prayers(Date()) {
                    ForEach([NidaAnchor.fajr, .sunrise, .dhuhr, .asr, .maghrib, .isha], id: \.self) { a in
                        HStack {
                            Text(a.label).font(AppFont.sans(16)).foregroundStyle(t.cream)
                            Spacer()
                            Text(p.time(a).map { NidaText.time($0, current.timeZone) } ?? "—")
                                .font(AppFont.sans(16, .medium)).monospacedDigit().foregroundStyle(t.gold)
                        }
                    }
                }
            } header: {
                Text("أوقات اليوم في \(current.name) · \(NidaText.hijri(Date(), current.timeZone, year: true))")
                    .font(AppFont.sans(13))
            } footer: {
                Text("بحساب أم القرى: الفجر عند 18.5 درجة، والعشاء بعد المغرب بساعة ونصف (وساعتين في رمضان).")
                    .font(AppFont.sans(13))
            }
            .listRowBackground(t.surface)

            Section {
                TextField("ابحث عن مدينة", text: $query).font(AppFont.sans(16))
                ForEach(NidaPlace.cities.filter { query.isEmpty || $0.name.contains(query) }) { c in
                    Button { choose(c) } label: {
                        HStack {
                            Text(c.name).font(AppFont.sans(16)).foregroundStyle(t.cream)
                            Spacer()
                            if c.name == place?.name { Image(systemName: "checkmark").foregroundStyle(t.gold) }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            } header: {
                Text("أو اختر مدينة").font(AppFont.sans(13))
            }
            .listRowBackground(t.surface)
        }
        .scrollContentBackground(.hidden)
        .sunanScreen("المكان والأوقات", t)
    }

    private func choose(_ p: NidaPlace) {
        place = p
        guard !Route.isCI else { return }
        NidaSettings.place = p
        NidaState.shared.changed()
    }
}

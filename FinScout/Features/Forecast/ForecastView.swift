import FinScoutCore
import SwiftUI

struct ForecastView: View {
    @Environment(AppModel.self) private var model
    @State private var forecast = ForecastModel()
    @State private var dayOffset = 0
    @State private var picksPlace = false
    @State private var showsMethod = false

    private var place: SavedPlace? { model.preferences.forecastPlace }
    private var metric: Bool { model.preferences.usesMetric }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.m) {
                    SceneHeader(title: "Forecast", subtitle: place.map { "For \($0.name)" } ?? "Weather, water and light for your spot")
                    Group {
                        if let place { content(place) } else { choosePlace }
                    }
                    .padding(.horizontal, Space.gutter)
                }
                .padding(.bottom, Space.xl)
            }
            .ignoresSafeArea(edges: model.isDemo ? [] : .top)
            .screenBackground()
            .toolbar(.hidden, for: .navigationBar)
            .refreshable { await load(force: true) }
            .sheet(isPresented: $picksPlace) { PlacePicker { model.preferences.forecastPlace = $0; dayOffset = 0 } }
        }
        .task(id: place) { await load() }
    }

    private func load(force: Bool = false) async {
        guard let place else { return }
        await forecast.load(place, stations: model.data.stations?.stations ?? [], service: model.conditions, today: model.today, force: force)
    }

    private var choosePlace: some View {
        StateMessage(icon: "cloud.sun", title: "Choose a place", message: "Pick a saved spot, search for one, or use your location. FinScout sends the weather service a position rounded to about a kilometre.") {
            Button("Choose a place") { picksPlace = true }.buttonStyle(.action)
        }
        .panel()
    }

    @ViewBuilder private func content(_ place: SavedPlace) -> some View {
        Button { picksPlace = true } label: {
            HStack {
                Label(place.name, systemImage: "mappin.and.ellipse").font(.headline).multilineTextAlignment(.leading)
                Spacer()
                Text("Change").font(.subheadline.weight(.semibold)).foregroundStyle(Palette.teal)
            }
            .panel(padding: 14)
        }
        .buttonStyle(.plain)
        .foregroundStyle(Palette.text)

        alertsSection
        nowSection
        ScrollView(.horizontal) {
            HStack(spacing: Space.s) {
                ForEach(0..<6, id: \.self) { n in Chip(title: dayName(n), icon: nil, isOn: dayOffset == n) { dayOffset = n } }
            }
            .padding(.vertical, 1)
        }
        .scrollIndicators(.hidden)
        lightSection(place)
        hourlySection(place)
        waterSection
        Text("FinScout is not an emergency service. For warnings, follow the National Weather Service and local officials.").font(.footnote).foregroundStyle(Palette.muted)
    }

    // MARK: Alerts

    @ViewBuilder private var alertsSection: some View {
        switch forecast.alerts {
        case .idle, .loading: EmptyView()
        case .unavailable(let m): Banner(kind: .attention, message: m)
        case .failed(_, let last):
            Banner(kind: .attention, title: "Cannot check warnings now", message: last.map { "Last checked \(time($0.fetchedAt)). There may be newer warnings." } ?? "Check weather.gov before you go.")
            if let last { alertList(last.value) }
        case .loaded(let f, _):
            if f.value.filter({ $0.isCurrent(at: model.now()) }).isEmpty {
                Label("No active warnings here. Checked \(time(f.fetchedAt)).", systemImage: "checkmark.circle").font(.footnote).foregroundStyle(Palette.muted)
            } else { alertList(f.value) }
        }
    }
    private func alertList(_ all: [WeatherAlert]) -> some View {
        ForEach(all.filter { $0.isCurrent(at: model.now()) }) { a in
            NavigationLink { AlertDetail(alert: a) } label: {
                HStack(alignment: .top) {
                    Banner(kind: a.severity == "Extreme" || a.severity == "Severe" ? .failure : .attention, title: a.event, message: a.endsAt.map { "Until \(dayTime($0))" } ?? "No end time given")
                }
            }
            .buttonStyle(.plain)
            .accessibilityHint("Shows the full text")
        }
    }

    // MARK: Now

    @ViewBuilder private var nowSection: some View {
        switch forecast.observation {
        case .idle, .loading: ProgressView("Loading conditions").frame(maxWidth: .infinity).padding()
        case .unavailable(let m): Banner(message: m)
        case .failed(let e, let last):
            if let last { observed(last.value, stale: true) }
            failure("Current conditions", e, hasOld: last != nil)
        case .loaded(let f, let stale): observed(f.value, stale: stale)
        }
    }
    private func observed(_ o: WeatherObservation, stale: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(o.temperatureC.map { Format.temperature(celsius: $0, metric: metric) } ?? "No reading").font(.system(.largeTitle, design: .rounded).weight(.bold))
                Text(o.summary ?? "").font(.headline)
                Spacer()
            }
            if let k = o.windKPH {
                Label(k < 1 ? "Calm" : "Wind \(compass(o.windDegrees)) \(metric ? "\(Int(k.rounded())) km/h" : "\(Int((k / 1.609344).rounded())) mph")", systemImage: "wind").font(.subheadline)
            }
            Text("Measured at \(o.stationName ?? "the nearest station"), \(dayTime(o.observedAt))").font(.footnote).foregroundStyle(Palette.muted)
            if stale { StatusBadge(icon: "clock.badge.exclamationmark", text: "Older reading", tint: Palette.attention) }
        }
        .foregroundStyle(Palette.text)
        .panel()
    }

    // MARK: Light

    private func lightSection(_ place: SavedPlace) -> some View {
        let sun = sunTimes(place)
        let moon = Astronomy.moon(at: day.startOfDay(in: forecast.timeZone).addingTimeInterval(43_200))
        return LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
            StatTile(value: sun.sunrise.map(clock) ?? "None today", label: "Sunrise", icon: "sunrise.fill")
            StatTile(value: sun.sunset.map(clock) ?? "None today", label: "Sunset", icon: "sunset.fill")
            StatTile(value: moon.name, label: "\(Int((moon.illumination * 100).rounded()))% lit, calculated", icon: "moon.fill")
        }
    }

    // MARK: Hourly

    private func hours() -> [HourlyPeriod] {
        guard let all = forecast.hourly.value?.periods else { return [] }
        return all.filter { $0.end > model.now() && CalendarDate($0.start, in: forecast.timeZone) == day }
    }

    @ViewBuilder private func hourlySection(_ place: SavedPlace) -> some View {
        SectionTitle(text: "Hour by hour")
        switch forecast.hourly {
        case .idle, .loading: ProgressView().frame(maxWidth: .infinity).padding()
        case .unavailable(let m): Banner(message: m)
        case .failed(let e, let last):
            failure("The forecast", e, hasOld: last != nil)
            if let last { table(place, issued: last.value.issuedAt, stale: true) }
        case .loaded(let f, let stale): table(place, issued: f.value.issuedAt, stale: stale)
        }
    }

    @ViewBuilder private func table(_ place: SavedPlace, issued: Date?, stale: Bool) -> some View {
        let list = hours()
        let sun = sunTimes(place)
        if list.isEmpty {
            Banner(message: "No hourly forecast for this day yet.")
        } else {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(list) { h in
                    HourRow(hour: h, estimate: ActivityEstimate.estimate(for: h, sun: sun), time: clock(h.start), metric: metric)
                    if h.id != list.last?.id { Divider().overlay(Palette.border) }
                }
            }
            .panel(padding: 12)
            VStack(alignment: .leading, spacing: 8) {
                Label("The activity column is an experiment", systemImage: "flask").font(.subheadline.weight(.semibold))
                Text("It is a rule of thumb from light, cloud and wind. It does not predict or promise a catch.").font(.footnote).foregroundStyle(Palette.muted)
                DisclosureGroup("How it is worked out", isExpanded: $showsMethod) { Text(ActivityEstimate.methodology).font(.footnote).foregroundStyle(Palette.muted).padding(.top, 6) }.font(.footnote.weight(.semibold)).tint(Palette.teal)
            }
            .panel()
            Text("Source: National Weather Service\(issued.map { ", issued \(dayTime($0))" } ?? "")").font(.footnote).foregroundStyle(Palette.muted)
            if stale { StatusBadge(icon: "clock.badge.exclamationmark", text: "Out of date forecast", tint: Palette.attention) }
        }
    }

    // MARK: Water

    @ViewBuilder private var waterSection: some View {
        SectionTitle(text: "Water")
        if model.data.stations == nil {
            Banner(message: model.data.problems[AppData.stationsFile] ?? "No water stations are available.")
        } else if forecast.tides == nil && forecast.coast == nil && forecast.river == nil {
            Banner(message: "There is no tide station or river gauge in FinScout's list within 25 miles.")
        }
        if let t = forecast.tides { stationPanel(t, "Tide predictions", "Tide data: NOAA/NOS/CO-OPS. Predictions leave out wind and storm surge.") { tideRows($0) } }
        if let c = forecast.coast { stationPanel(c, "Coastal readings", "NOAA/NOS/CO-OPS. Recent readings are preliminary.") { readingRows($0) } }
        if let r = forecast.river { stationPanel(r, "Nearest river gauge", "U.S. Geological Survey. This may be a different river from yours. Provisional readings can change.") { readingRows($0) } }
    }

    private func stationPanel<T: Sendable, V: View>(_ n: ForecastModel.Nearby<T>, _ title: String, _ credit: String, @ViewBuilder rows: (T) -> V) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            Text("\(n.station.name), \(Format.distance(n.meters, metric: metric)) away").font(.subheadline).foregroundStyle(Palette.muted)
            switch n.state {
            case .idle, .loading: ProgressView()
            case .unavailable(let m): Text(m).font(.subheadline)
            case .failed(let e, let last):
                if let last { rows(last.value); Text("Saved \(dayTime(last.fetchedAt))").font(.footnote).foregroundStyle(Palette.attention) }
                Text(e.message).font(.subheadline).foregroundStyle(Palette.attention)
            case .loaded(let f, _): rows(f.value)
            }
            Text(credit).font(.footnote).foregroundStyle(Palette.muted)
            if let u = n.station.officialURL.flatMap(URL.init(string:)) { Link("Open station page", destination: u).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.teal).frame(minHeight: 44) }
        }
        .foregroundStyle(Palette.text)
        .panel()
    }
    @ViewBuilder private func tideRows(_ all: [TideEvent]) -> some View {
        let list = all.filter { CalendarDate($0.at, in: forecast.timeZone) == day }
        if list.isEmpty { Text("No saved predictions for this day.").font(.subheadline) }
        ForEach(list) { t in
            FactRow(label: "\(t.kind == .high ? "High" : "Low") at \(clock(t.at))", value: metric ? "\((t.feet * 0.3048).formatted(.number.precision(.fractionLength(1)))) m" : "\(t.feet.formatted(.number.precision(.fractionLength(1)))) ft")
        }
    }
    private func readingRows(_ all: [WaterReading]) -> some View {
        ForEach(all) { r in
            VStack(alignment: .leading, spacing: 2) {
                FactRow(label: r.quantity.title, value: r.text(metric: metric))
                Text("\(dayTime(r.observedAt))\(r.isProvisional ? ", provisional" : "")\(r.age(at: model.now()) == .old ? ", older reading" : "")").font(.footnote).foregroundStyle(r.age(at: model.now()) == .old ? Palette.attention : Palette.muted)
            }
        }
    }

    // MARK: Helpers

    private func failure(_ what: String, _ e: ProviderError, hasOld: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Banner(kind: .attention, title: hasOld ? "\(what): showing the last saved copy" : "\(what): not available", message: e.message)
            Button("Try again") { Task { await load(force: true) } }.buttonStyle(.secondary)
        }
    }
    private var day: CalendarDate { CalendarDate(model.now().addingTimeInterval(Double(dayOffset) * 86_400), in: forecast.timeZone) }
    private func sunTimes(_ p: SavedPlace) -> SunTimes { Astronomy.sunTimes(latitude: p.coordinate.latitude, longitude: p.coordinate.longitude, on: day, in: forecast.timeZone) }
    private func style(_ f: Date.FormatStyle) -> Date.FormatStyle { var f = f; f.timeZone = forecast.timeZone; return f }
    private func clock(_ d: Date) -> String { d.formatted(style(.dateTime.hour().minute())) }
    private func time(_ d: Date) -> String { clock(d) }
    private func dayTime(_ d: Date) -> String { d.formatted(style(.dateTime.month(.abbreviated).day().hour().minute())) }
    private func dayName(_ n: Int) -> String {
        n == 0 ? "Today" : model.now().addingTimeInterval(Double(n) * 86_400).formatted(style(.dateTime.weekday(.abbreviated).day()))
    }
    private func compass(_ d: Double?) -> String { d.map { ["N", "NE", "E", "SE", "S", "SW", "W", "NW"][Int(($0 / 45).rounded()) % 8] } ?? "" }
}

private struct HourRow: View {
    var hour: HourlyPeriod
    var estimate: ActivityEstimate
    var time: String
    var metric: Bool
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                Text(time).frame(width: 72, alignment: .leading)
                Image(systemName: hour.icon).foregroundStyle(Palette.teal).frame(width: 26)
                temperature.frame(width: 50, alignment: .leading)
                wind.frame(maxWidth: .infinity, alignment: .leading)
                level
            }
            .lineLimit(1)
            VStack(alignment: .leading, spacing: 4) {
                HStack { Text(time); temperature; Spacer() }
                wind
                level
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.subheadline)
        .foregroundStyle(Palette.text)
        .padding(.vertical, 10)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(time), \(hour.summary), \(hour.temperatureF.map { Format.temperature(fahrenheit: $0, metric: metric) } ?? "no temperature"), wind \(windText), rain chance \(hour.precipitationChance.map { "\($0) percent" } ?? "not given"). Experimental activity: \(estimate.level.title). \(estimate.reasons.joined(separator: ", "))")
    }
    private var temperature: some View { Text(hour.temperatureF.map { Format.temperature(fahrenheit: $0, metric: metric) } ?? "None").fontWeight(.semibold) }
    private var windText: String { [hour.windDirection, hour.windText].compactMap { $0?.nilIfEmpty }.joined(separator: " ") }
    private var wind: some View { Text(windText).foregroundStyle(Palette.muted) }
    private var level: some View {
        Label(estimate.level.title, systemImage: estimate.level.icon).labelStyle(.titleAndIcon).font(.footnote.weight(.semibold))
            .foregroundStyle(estimate.level == .notRated ? Palette.attention : (estimate.level == .higher ? Palette.positive : Palette.muted))
    }
}

private struct AlertDetail: View {
    var alert: WeatherAlert
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.m) {
                Text(alert.event).font(.title2.weight(.bold)).accessibilityAddTraits(.isHeader)
                if let h = alert.headline { Text(h).font(.headline) }
                Text(alert.details)
                if let i = alert.instruction { SectionTitle(text: "What to do"); Text(i) }
                Text("Issued by \(alert.senderName ?? "the National Weather Service"). Text is shown as issued.").font(.footnote).foregroundStyle(Palette.muted)
            }
            .foregroundStyle(Palette.text)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Space.gutter)
        }
        .screenBackground()
        .navigationBarTitleDisplayMode(.inline)
    }
}

extension ActivityEstimate.Level {
    var icon: String { switch self { case .higher: "arrow.up.circle.fill"; case .typical: "equal.circle"; case .lower: "arrow.down.circle"; case .notRated: "exclamationmark.triangle.fill" } }
}
extension HourlyPeriod {
    var icon: String {
        let s = summary.lowercased()
        if s.contains("thunder") { return "cloud.bolt.rain.fill" }
        if s.contains("snow") || s.contains("sleet") { return "cloud.snow.fill" }
        if s.contains("rain") || s.contains("shower") || s.contains("drizzle") { return "cloud.rain.fill" }
        if s.contains("fog") { return "cloud.fog.fill" }
        if s.contains("partly") || s.contains("mostly sunny") || s.contains("mostly clear") { return isDaytime ? "cloud.sun.fill" : "cloud.moon.fill" }
        if s.contains("cloud") || s.contains("overcast") { return "cloud.fill" }
        return isDaytime ? "sun.max.fill" : "moon.stars.fill"
    }
}
extension WaterReading.Quantity {
    var title: String { switch self { case .temperatureC: "Water temperature"; case .flowCFS: "Flow"; case .gageHeightFt: "Gauge height"; case .waterLevelFt: "Water level above MLLW" } }
}
extension WaterReading {
    func text(metric: Bool) -> String {
        switch quantity {
        case .temperatureC: return Format.temperature(celsius: value, metric: metric)
        case .flowCFS: return metric ? "\((value * 0.0283168).formatted(.number.precision(.fractionLength(1)))) m³/s" : "\(value.formatted(.number.precision(.fractionLength(0...1)))) ft³/s"
        case .gageHeightFt, .waterLevelFt: return metric ? "\((value * 0.3048).formatted(.number.precision(.fractionLength(2)))) m" : "\(value.formatted(.number.precision(.fractionLength(1...2)))) ft"
        }
    }
}

import FinScoutCore
import SwiftUI

struct ForecastView: View {
    @Environment(AppModel.self) private var model
    @State private var forecast = ForecastModel()
    @State private var dayOffset = 0
    @State private var picksPlace = false
    @State private var showsMethod = false
    @ScaledMetric(relativeTo: .footnote) private var tileWidth = 76.0

    private var place: SavedPlace? { model.preferences.forecastPlace }
    private var metric: Bool { model.preferences.usesMetric }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    SceneHeader(title: "Fishing Forecast", subtitle: place == nil ? "Weather, water and light for your spot" : nil, scene: .sunrise, style: .dark, height: 280) {
                        if let place {
                            Button { picksPlace = true } label: {
                                HStack(spacing: 8) { Image(systemName: "mappin.circle.fill"); Text(place.name).multilineTextAlignment(.leading); Image(systemName: "chevron.right").font(.subheadline.weight(.bold)) }
                                    .font(.title3.weight(.semibold)).foregroundStyle(.white).frame(minHeight: 44).contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                            .accessibilityHint("Changes the place")
                        }
                    }
                    VStack(alignment: .leading, spacing: Space.m) {
                        if let place { content(place) } else { choosePlace }
                    }
                    .padding(.horizontal, Space.gutter)
                    .overlapsHeader()
                }
                .padding(.bottom, Space.xl)
            }
            .ignoresSafeArea(edges: .top)
            .compactBar(place.map { "Forecast for \($0.name)" } ?? "Fishing Forecast")
            .screenBackground()
            .toolbar(.hidden, for: .navigationBar)
            // SwiftUI may cancel the refresh task when the view redraws, which would leave the page loading for ever.
            .refreshable { await Task { await load(force: true) }.value }
            .sheet(isPresented: $picksPlace) { PlacePicker { model.preferences.forecastPlace = $0; dayOffset = 0 } }
        }
        .task(id: place) { await load() }
    }

    private func load(force: Bool = false) async {
        guard let place else { return }
        await forecast.load(place, stations: model.data.stations?.stations ?? [], service: model.conditions, today: model.today, force: force)
    }

    private var choosePlace: some View {
        StateMessage(icon: "cloud.sun", title: "Choose a place", message: "Pick a saved spot, search for one, or use your location. FinScout sends the weather service a position rounded to about a kilometer.") {
            Button("Choose a place") { picksPlace = true }.buttonStyle(.action)
        }
        .panel()
    }

    @ViewBuilder private func content(_ place: SavedPlace) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: "flask").font(.title2.weight(.semibold)).foregroundStyle(Palette.clay).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text("Experimental forecast").font(.headline)
                Text("The activity rating is a rule of thumb from light, cloud and wind. It does not predict a catch.").font(.footnote)
                DisclosureGroup("How it is worked out", isExpanded: $showsMethod) { Text(ActivityEstimate.methodology).font(.footnote).padding(.top, 6) }.font(.footnote.weight(.bold)).tint(Palette.clay)
            }
        }
        .foregroundStyle(Palette.text)
        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.peach, in: .rect(cornerRadius: Space.corner))
        alertsSection
        ScrollView(.horizontal) {
            HStack(spacing: Space.s) {
                ForEach(0..<6, id: \.self) { n in Chip(title: dayName(n), icon: nil, isOn: dayOffset == n) { dayOffset = n } }
            }
            .padding(.vertical, 1)
        }
        .scrollIndicators(.hidden)
        outlookCard(place)
        tiles(place)
        nowSection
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
            HStack { Text(stale ? "Last saved reading" : "Latest reading").font(.headline); Spacer(); DataKind(kind: .measured) }
            HStack(alignment: .firstTextBaseline) {
                Text(o.temperatureC.map { Format.temperature(celsius: $0, metric: metric) } ?? "No reading").font(.title.weight(.heavy))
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

    // MARK: Outlook and tiles

    @ViewBuilder private func outlookCard(_ place: SavedPlace) -> some View {
        let sun = sunTimes(place)
        let o = ActivityEstimate.Outlook(hours().map { ActivityEstimate.estimate(for: $0, sun: sun).level })
        if o.total > 0 {
            HStack(spacing: 16) {
                FishMark().fill(Palette.pine, style: .init(eoFill: true)).frame(width: 46, height: 24).padding(12).background(Palette.surface.opacity(0.75), in: .circle).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    ViewThatFits(in: .horizontal) {
                        HStack { Text("Activity Outlook").font(.subheadline.weight(.bold)); Spacer(minLength: 8); DataKind(kind: .experiment) }
                        VStack(alignment: .leading, spacing: 4) { Text("Activity Outlook").font(.subheadline.weight(.bold)).fixedSize(horizontal: false, vertical: true); DataKind(kind: .experiment) }
                    }
                    Text(o.title).font(.title.weight(.heavy)).foregroundStyle(Palette.pine)
                    Text(o.details).font(.footnote)
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(Palette.text)
            .padding(14)
            .background(Palette.sage, in: .rect(cornerRadius: Space.corner))
            .accessibilityElement(children: .combine)
        }
    }

    private func tiles(_ place: SavedPlace) -> some View {
        let sun = sunTimes(place)
        let moon = Astronomy.moon(at: day.startOfDay(in: forecast.timeZone).addingTimeInterval(43_200))
        let list = hours()
        let hour = dayOffset == 0 ? list.first : list.min { abs($0.start.timeIntervalSince(noon)) < abs($1.start.timeIntervalSince(noon)) }
        let water = [forecast.river?.state, forecast.coast?.state].compactMap { $0?.value?.first { $0.quantity == .temperatureC } }.first
        let missing = forecast.isLoading ? "Loading" : "No data"
        return VStack(spacing: 10) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: tileWidth), spacing: 8)], spacing: 8) {
                tile("Sunrise", sun.sunrise.map(clock) ?? "None", "Calculated", "sunrise", Palette.sun)
                tile("Wind", hour?.windText?.nilIfEmpty ?? missing, hour?.windDirection.map { "\($0), forecast" } ?? "Forecast", "wind", Palette.teal)
                tile("Weather", hour?.summary ?? missing, "Forecast", hour?.icon.replacingOccurrences(of: ".fill", with: "") ?? "cloud", Palette.sun)
                tile("Water", water.map { $0.text(metric: metric) } ?? (forecast.isLoading ? "Loading" : "No reading"), water == nil ? "Nearby" : "Measured", "water.waves", Palette.teal)
            }
            Text("Wind and weather are the forecast for \(hour.map { hourName($0.start) } ?? "this day"). Water is the latest reading from the nearest station.").font(.caption).foregroundStyle(Palette.muted).frame(maxWidth: .infinity, alignment: .leading)
            HStack {
                Label("Sunset \(sun.sunset.map(clock) ?? "none today")", systemImage: "sunset")
                Spacer()
                Label("\(moon.name), \(Int((moon.illumination * 100).rounded()))% lit", systemImage: "moon")
            }
            .font(.footnote.weight(.medium)).foregroundStyle(Palette.muted)
        }
    }
    private func tile(_ title: String, _ value: String, _ note: String?, _ icon: String, _ tint: Color) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon).font(.title2).foregroundStyle(tint).frame(height: 30).accessibilityHidden(true)
            Text(title).font(.footnote.weight(.semibold))
            Text(value).font(.subheadline.weight(.bold)).multilineTextAlignment(.center).lineLimit(3).minimumScaleFactor(0.75)
            if let note { Text(note).font(.caption2).foregroundStyle(Palette.muted).multilineTextAlignment(.center) }
        }
        .foregroundStyle(Palette.text)
        .padding(.horizontal, 4).padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 126, alignment: .top)
        .background(Palette.raised, in: .rect(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Palette.border))
        .accessibilityElement(children: .combine)
    }
    private var noon: Date { day.startOfDay(in: forecast.timeZone).addingTimeInterval(43_200) }

    // MARK: Hourly

    private func hours() -> [HourlyPeriod] {
        guard let all = forecast.hourly.value?.periods else { return [] }
        return all.filter { $0.end > model.now() && CalendarDate($0.start, in: forecast.timeZone) == day }
    }

    @ViewBuilder private func hourlySection(_ place: SavedPlace) -> some View {
        HStack(alignment: .firstTextBaseline) { SectionTitle(text: "Hour by hour"); Spacer(); DataKind(kind: .forecast) }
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
            Text("\(dayName(dayOffset)). The colored labels are the experimental activity rating, not part of the official forecast.").font(.footnote).foregroundStyle(Palette.muted)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(list) { h in
                    HourRow(hour: h, estimate: ActivityEstimate.estimate(for: h, sun: sun), time: hourName(h.start), metric: metric)
                    if h.id != list.last?.id { Divider().overlay(Palette.border) }
                }
            }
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
    private func hourName(_ d: Date) -> String { d.formatted(style(.dateTime.hour())) }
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
            HStack(spacing: 8) {
                Text(time).fontWeight(.semibold).frame(width: 58, alignment: .leading)
                VStack(spacing: 2) { symbol; rain }.frame(width: 44)
                temperature.font(.headline).frame(width: 52, alignment: .leading)
                wind.frame(maxWidth: .infinity, alignment: .leading)
                level
            }
            .lineLimit(1)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 12) { Text(time).fontWeight(.semibold); symbol; temperature; Spacer(); rain }
                HStack { wind; Spacer(); level }
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.subheadline)
        .foregroundStyle(Palette.text)
        .frame(minHeight: 36)
        .padding(.vertical, 9)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(time), \(hour.summary), \(hour.temperatureF.map { Format.temperature(fahrenheit: $0, metric: metric) } ?? "no temperature"), wind \(windText), rain chance \(hour.precipitationChance.map { "\($0) percent" } ?? "not given"). Experimental activity: \(estimate.level.title). \(estimate.reasons.joined(separator: ", "))")
    }
    private var symbol: some View {
        Image(systemName: hour.icon.replacingOccurrences(of: ".fill", with: "")).font(.title3).foregroundStyle(hour.icon.contains("sun") ? Palette.sun : Palette.teal)
    }
    @ViewBuilder private var rain: some View {
        if let p = hour.precipitationChance, p >= 10 { Text("\(p)%").font(.caption.weight(.semibold)).foregroundStyle(Palette.teal) }
    }
    private var temperature: some View { Text(hour.temperatureF.map { Format.temperature(fahrenheit: $0, metric: metric) } ?? "None").fontWeight(.semibold) }
    private var windText: String { [hour.windDirection, hour.windText].compactMap { $0?.nilIfEmpty }.joined(separator: " ") }
    private var wind: some View { Text(windText).foregroundStyle(Palette.muted) }
    private var level: some View {
        let (fill, ink): (Color, Color) = switch estimate.level {
        case .higher: (Palette.pineFill, Palette.onFill)
        case .typical: (Palette.sage, Palette.text)
        case .lower: (Palette.sand, Palette.text)
        case .notRated: (Palette.peach, Palette.attention)
        }
        return Text(estimate.level.title).font(.footnote.weight(.bold)).foregroundStyle(ink).frame(minWidth: 62).padding(.horizontal, 10).padding(.vertical, 6).background(fill, in: .capsule)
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

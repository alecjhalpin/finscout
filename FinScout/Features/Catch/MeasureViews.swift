import FinScoutCore
import PhotosUI
import SwiftUI

/// Reads a typed number in the angler's own decimal style.
enum NumberEntry {
    static func parse(_ s: String) -> ExactDecimal? {
        var t = s.trimmingCharacters(in: .whitespaces)
        if let sep = Locale.current.decimalSeparator, sep != "." { t = t.replacingOccurrences(of: sep, with: ".") }
        if t.hasPrefix(".") { t = "0" + t }
        guard let v = ExactDecimal(t), v.value > 0, v.value < 10_000 else { return nil }
        return v
    }
}

struct LengthView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var session: CatchSession
    var wanted: LengthMethod
    @State private var text = ""
    @State private var unit: LengthUnit = .inches
    @State private var method: LengthMethod = .total

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        TextField("Length", text: $text).keyboardType(.decimalPad).font(.title2.weight(.semibold)).accessibilityIdentifier("lengthField")
                        Picker("Unit", selection: $unit) { Text("in").tag(LengthUnit.inches); Text("cm").tag(LengthUnit.centimeters) }.pickerStyle(.segmented).frame(width: 130)
                    }
                    Picker("Measured as", selection: $method) { ForEach([LengthMethod.total, .fork, .standard, .lowerJawFork], id: \.self) { Text($0.title).tag($0) } }
                } header: { Text("From a ruler or board") } footer: { Text(guide) }
                if !text.isEmpty && NumberEntry.parse(text) == nil { Text("Enter a number such as 14.5.").foregroundStyle(Palette.failure) }
                Section {
                    NavigationLink { PhotoMeasureView(session: session, method: method) { dismiss() } } label: { Label("Estimate from a photo", systemImage: "camera.metering.spot") }
                } footer: { Text("Needs a ruler or another object of known size beside the fish. An estimate is never used to check a rule.") }
                if session.draft.length != nil { Button("Remove the length", role: .destructive) { session.draft.length = nil; dismiss() } }
            }
            .scrollContentBackground(.hidden)
            .screenBackground()
            .navigationTitle("Length")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Use") {
                        if let v = NumberEntry.parse(text) { session.draft.length = LengthReading(value: v, unit: unit, method: method, source: .physical) }
                        dismiss()
                    }
                    .disabled(NumberEntry.parse(text) == nil)
                }
            }
            .onAppear {
                method = wanted == .unspecified || wanted == .carapace ? .total : wanted
                unit = model.preferences.usesMetric ? .centimeters : .inches
                if let l = session.draft.length, l.source == .physical { text = l.value.description; unit = l.unit == .centimeters ? .centimeters : .inches; method = l.method }
            }
        }
    }
    private var guide: String {
        switch method {
        case .total: "Tip of the snout to the end of the tail, mouth closed and tail pinched together. Some states define it differently, so check the source."
        case .fork: "Tip of the snout to the fork in the middle of the tail."
        case .standard: "Tip of the snout to where the tail fin begins."
        case .lowerJawFork: "Tip of the lower jaw to the fork of the tail."
        default: ""
        }
    }
}

struct WeightView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Binding var draft: CatchDraft
    @State private var text = ""
    @State private var unit: WeightUnit = .pounds
    @State private var measured = true
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        TextField("Weight", text: $text).keyboardType(.decimalPad).font(.title2.weight(.semibold))
                        Picker("Unit", selection: $unit) { ForEach(WeightUnit.allCases, id: \.self) { Text($0.rawValue).tag($0) } }.labelsHidden()
                    }
                    Toggle("Read from a scale", isOn: $measured)
                } footer: { Text("Turn this off if the weight is a guess or comes from a formula. Only a scale reading counts as a personal best.") }
                if draft.weight != nil { Button("Remove the weight", role: .destructive) { draft.weight = nil; dismiss() } }
            }
            .scrollContentBackground(.hidden)
            .screenBackground()
            .navigationTitle("Weight")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Use") { if let v = NumberEntry.parse(text) { draft.weight = WeightReading(value: v, unit: unit, source: measured ? .physical : .formula) }; dismiss() }.disabled(NumberEntry.parse(text) == nil)
                }
            }
            .onAppear {
                unit = model.preferences.usesMetric ? .kilograms : .pounds
                if let w = draft.weight { text = w.value.description; unit = w.unit; measured = w.source == .physical }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

/// Four marks on a photo: two on an object of known length, two on the fish.
struct PhotoMeasureView: View {
    @Environment(AppModel.self) private var model
    var session: CatchSession
    var method: LengthMethod
    var onUse: () -> Void
    @State private var image: UIImage?
    @State private var item: PhotosPickerItem?
    /// 0 to 1 across the picture.
    @State private var marks: [CGPoint] = [.init(x: 0.2, y: 0.75), .init(x: 0.8, y: 0.75), .init(x: 0.2, y: 0.45), .init(x: 0.8, y: 0.45)]
    @State private var reference = "12"

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.m) {
                if let image {
                    canvas(image)
                    Text("Drag the orange marks to the ends of the ruler, and the white marks to the ends of the fish.").font(.subheadline)
                    HStack {
                        Text("Known length").font(.subheadline)
                        Spacer()
                        TextField("12", text: $reference).keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 80).textFieldStyle(.roundedBorder)
                        Text("in").font(.subheadline)
                    }
                    .panel(padding: 14)
                    if let e = estimate(image) {
                        let r = e.reading(method: method)
                        StatTile(value: "About \(r.value) in", label: "Estimate, give or take \(r.uncertainty?.description ?? "?") in", icon: "ruler")
                        Banner(message: "This estimate goes in your journal. It is not used for size limits, so measure with a ruler before you keep a fish.")
                        Button("Use the estimate") { session.draft.length = r; onUse() }.buttonStyle(.action)
                    } else {
                        Banner(kind: .attention, message: "Move the marks further apart, and check the known length.")
                    }
                } else {
                    StateMessage(icon: "photo", title: "Choose a photo", message: "Take it straight from above, with a ruler lying flat beside the fish.")
                }
                let pickerTitle = image == nil ? "Choose a photo" : "Use another photo"
                PhotosPicker(selection: $item, matching: .images) { Label(pickerTitle, systemImage: "photo.on.rectangle") }.buttonStyle(.secondary)
            }
            .foregroundStyle(Palette.text)
            .padding(Space.gutter)
        }
        .screenBackground()
        .navigationTitle("Estimate length")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if let d = session.newPhotos.first ?? session.draft.photoIDs.first.flatMap(model.photos.data) { image = UIImage(data: d) }
        }
        .task(id: item) {
            guard let item, let d = try? await item.loadTransferable(type: Data.self), let p = try? PhotoStore.prepare(d) else { return }
            image = UIImage(data: p.jpeg)
        }
    }

    private func estimate(_ image: UIImage) -> PhotoMeasure.Estimate? {
        guard let known = NumberEntry.parse(reference) else { return nil }
        let w = Double(image.size.width * image.scale), h = Double(image.size.height * image.scale)
        let p = marks.map { PhotoMeasure.Point(x: $0.x * w, y: $0.y * h) }
        // About four points of finger error on a picture shown roughly 350 points wide.
        return PhotoMeasure.estimate(reference: (p[0], p[1]), referenceInches: NSDecimalNumber(decimal: known.value).doubleValue, fish: (p[2], p[3]), touchError: w * 4 / 350)
    }

    private func canvas(_ image: UIImage) -> some View {
        Image(uiImage: image).resizable().scaledToFit()
            .overlay {
                GeometryReader { g in
                    let at = { (i: Int) in CGPoint(x: marks[i].x * g.size.width, y: marks[i].y * g.size.height) }
                    Path { p in p.move(to: at(0)); p.addLine(to: at(1)) }.stroke(Color.orange, style: .init(lineWidth: 3, dash: [8, 5]))
                    Path { p in p.move(to: at(2)); p.addLine(to: at(3)) }.stroke(.white, lineWidth: 3).shadow(radius: 2)
                    ForEach(0..<4, id: \.self) { i in
                        Circle().fill(i < 2 ? Color.orange : .white).frame(width: 22, height: 22)
                            .overlay(Circle().strokeBorder(.black.opacity(0.6), lineWidth: 2))
                            .frame(width: 48, height: 48).contentShape(.circle)
                            .position(at(i))
                            .gesture(DragGesture(coordinateSpace: .named("photo")).onChanged { v in move(i, to: CGPoint(x: v.location.x / g.size.width, y: v.location.y / g.size.height)) })
                            .accessibilityLabel(["Ruler start", "Ruler end", "Fish snout", "Fish tail"][i])
                            .accessibilityValue("\(Int(marks[i].x * 100)) percent across, \(Int(marks[i].y * 100)) percent down")
                            .accessibilityAdjustableAction { d in move(i, to: CGPoint(x: marks[i].x + (d == .increment ? 0.01 : -0.01), y: marks[i].y)) }
                            .accessibilityAction(named: "Move up") { move(i, to: CGPoint(x: marks[i].x, y: marks[i].y - 0.01)) }
                            .accessibilityAction(named: "Move down") { move(i, to: CGPoint(x: marks[i].x, y: marks[i].y + 0.01)) }
                    }
                }
                .coordinateSpace(.named("photo"))
            }
            .clipShape(.rect(cornerRadius: 12))
    }
    private func move(_ i: Int, to p: CGPoint) { marks[i] = CGPoint(x: min(max(p.x, 0), 1), y: min(max(p.y, 0), 1)) }
}

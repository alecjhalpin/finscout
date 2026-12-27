import FinScoutCore
import SwiftUI

/// May this fish be kept? Shows each checked rule, what is missing, and who says so. Never a bare yes.
struct CheckView: View {
    @Environment(AppModel.self) private var model
    @Bindable var session: CatchSession
    @State private var sheet: Sheet?
    @ScaledMetric(relativeTo: .subheadline) private var iconWidth = 26.0
    enum Sheet: String, Identifiable { case species, place, length, weight; var id: String { rawValue } }

    var body: some View {
        let e = model.evaluate(session.draft)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
            SceneHeader(title: "Catch Compliance", subtitle: "Check rules and log your catch", scene: .forest, style: .dark, height: 220)
            VStack(alignment: .leading, spacing: Space.m) {
                VStack(spacing: 10) {
                    speciesCard
                    row("Where", session.draft.place.summary(model.data), "mappin.and.ellipse", missing: !session.draft.placeConfirmed || e.missingInputs.contains(.place), .place).panel(padding: 10)
                }
                VerdictPanel(evaluation: e, officialURL: officialURL(e))
                facts(e)
                questions(e)
                constraints(e, reference: false)
                constraints(e, reference: true)
                sources(e)
                Text("FinScout is an aid, not legal advice or a license check. The official rules decide.").font(.footnote).foregroundStyle(Palette.muted)
            }
            .padding(.horizontal, Space.gutter)
            .padding(.bottom, Space.gutter)
            .overlapsHeader()
            }
            .tint(Palette.pine)
        }
        .ignoresSafeArea(edges: .top)
        .foregroundStyle(Palette.text)
        .screenBackground()
        .navigationTitle("Rule check")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .principal) { Text("").accessibilityHidden(true) } }
        .modifier(DarkBarBeforeGlass())
        .safeAreaInset(edge: .bottom) {
            Button("Continue to save") { session.path.append(.details) }.buttonStyle(.action)
                .padding(.horizontal, Space.gutter).padding(.vertical, 10).background(.bar)
                .accessibilityIdentifier("continueToSave")
        }
        .sheet(item: $sheet) { s in
            switch s {
            case .species: SpeciesPicker(water: nil) { session.draft.confirmSpecies($0) }
            case .place: WhereView(draft: $session.draft)
            case .length: LengthView(session: session, wanted: wantedMethod(e))
            case .weight: WeightView(draft: $session.draft)
            }
        }
    }

    private func wantedMethod(_ e: Evaluation) -> LengthMethod {
        for m in e.missingInputs { if case .length(let method) = m { return method } }
        return session.draft.length?.method ?? .total
    }

    // MARK: Facts

    @ViewBuilder private func facts(_ e: Evaluation) -> some View {
        SectionTitle(text: "Catch Details")
        VStack(spacing: 0) {
            row("Length", session.draft.length.map { "\(Format.length($0)), \($0.method.title.lowercased())" } ?? "Not measured", "ruler", missing: e.missingInputs.contains { if case .length = $0 { true } else { false } }, .length)
            Divider()
            row("Weight", session.draft.weight.map(Format.weight) ?? "Not weighed", "scalemass", missing: e.missingInputs.contains(.weight), .weight)
            Divider()
            DatePicker(selection: Binding(get: { session.draft.caughtAt }, set: { session.draft.setCaughtAt($0) }), in: ...model.now()) { Label("Caught", systemImage: "clock").font(.subheadline) }
                .environment(\.timeZone, model.timeZone(of: session.draft))
                .padding(.vertical, 8)
        }
        .panel(padding: 14)
    }
    private var speciesCard: some View {
        let taxon = session.draft.taxonID.flatMap(model.data.species.taxon)
        return Button { sheet = .species } label: {
            HStack(spacing: 14) {
                Group {
                    if let d = session.newPhotos.first, let i = UIImage(data: d) { Color.clear.overlay { Image(uiImage: i).resizable().scaledToFill() }.clipped() }
                    else if let taxon { SpeciesImage(taxon: taxon) }
                    else { ZStack { Palette.sage; Image(systemName: "fish").font(.title2).foregroundStyle(Palette.pine) } }
                }
                .frame(width: 112, height: 72).clipShape(.rect(cornerRadius: 10)).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Species").font(.footnote).foregroundStyle(Palette.muted)
                    Text(speciesText).font(.title3.weight(.bold))
                    if taxon == nil { StatusBadge(icon: "exclamationmark.circle", text: "Needed", tint: Palette.attention) }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Palette.muted)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .panel(padding: 10)
        .accessibilityIdentifier("fact-species")
    }
    /// The page that settles the question: the source of a checked rule, or the state's own rules page.
    private func officialURL(_ e: Evaluation) -> URL? {
        let state = model.data.directory?.state(session.draft.place.jurisdictionID ?? model.preferences.homeJurisdictionID ?? "us-ga")
        return (e.sources.first?.officialURL ?? state?.regulationsURL).flatMap(URL.init(string:))
    }
    private var speciesText: String {
        switch session.draft.identity {
        case .confirmed: session.draft.speciesName ?? "Confirmed"
        case .ambiguous: "Not settled between look-alikes"
        case .unknown: "Not confirmed"
        }
    }
    private func row(_ title: String, _ value: String, _ icon: String, missing: Bool, _ target: Sheet) -> some View {
        Button { sheet = target } label: {
            HStack(spacing: 12) {
                Image(systemName: icon).foregroundStyle(Palette.teal).frame(width: iconWidth)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.footnote).foregroundStyle(Palette.muted)
                    Text(value).font(.subheadline.weight(.semibold))
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                if missing { StatusBadge(icon: "exclamationmark.circle", text: "Needed", tint: Palette.attention) }
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Palette.muted)
            }
            .frame(minHeight: 52)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("fact-\(target.rawValue)")
    }

    // MARK: Questions

    @ViewBuilder private func questions(_ e: Evaluation) -> some View {
        let counts = countRules(e)
        let answers = questionList(e)
        if !counts.isEmpty || !answers.isEmpty {
            SectionTitle(text: "Your bag and answers")
            ForEach(counts, id: \.rule.id) { c in CountQuestion(rule: c.rule, label: c.label, session: session) }
            ForEach(answers, id: \.key) { q in
                VStack(alignment: .leading, spacing: 10) {
                    Text(q.text).font(.subheadline.weight(.semibold))
                    HStack(spacing: Space.s) {
                        Chip(title: "Yes", icon: nil, isOn: session.draft.answers[q.key] == true) { session.draft.answers[q.key] = true }
                        Chip(title: "No", icon: nil, isOn: session.draft.answers[q.key] == false) { session.draft.answers[q.key] = false }
                    }
                }
                .panel()
            }
        }
    }
    /// Count rules that are asked for or already answered.
    private func countRules(_ e: Evaluation) -> [(rule: Rule, label: String)] {
        guard let pack = model.data.rules else { return [] }
        var ids = Set(session.draft.counts.keys)
        for m in e.missingInputs { if case .count(let id, _) = m { ids.insert(id) } }
        let shown = Set(e.constraints.map(\.id))
        return pack.ruleSets.flatMap(\.rules).filter { ids.contains($0.id) && shown.contains($0.id) }.map { ($0, model.evaluator.countLabel($0, pack: pack)) }
    }
    private func questionList(_ e: Evaluation) -> [(key: String, text: String)] {
        var out: [String: String] = [:]
        for m in e.missingInputs { if case .answer(let k, let q) = m { out[k] = q } }
        if let pack = model.data.rules {
            for r in pack.ruleSets.flatMap(\.rules) {
                for c in r.conditions where session.draft.answers[c.id] != nil { out[c.id] = c.question }
                let k = RuleEvaluator.requirementKey(r.id)
                if session.draft.answers[k] != nil, case .requirement(_, let q) = r.value { out[k] = q }
            }
        }
        return out.sorted { $0.key < $1.key }.map { (key: $0.key, text: $0.value) }
    }

    // MARK: Rules

    @ViewBuilder private func constraints(_ e: Evaluation, reference: Bool) -> some View {
        let list = e.constraints.filter { $0.referenceOnly == reference }
        if !list.isEmpty {
            SectionTitle(text: reference ? "For reference, not verified" : "Checked rules")
            if reference { Text("Copied from official pages, but no person has checked the copy. Read the source before you rely on it.").font(.subheadline).foregroundStyle(Palette.muted) }
            VStack(spacing: 0) {
                ForEach(list) { c in
                    ConstraintRow(constraint: c)
                    if c.id != list.last?.id { Divider() }
                }
            }
            .panel(padding: 14)
        }
    }

    @ViewBuilder private func sources(_ e: Evaluation) -> some View {
        SectionTitle(text: "Official sources")
        ForEach(e.sources) { SourceStrip(source: $0) }
        let state = model.data.directory?.state(session.draft.place.jurisdictionID ?? model.preferences.homeJurisdictionID ?? "us-ga")
        if let state {
            VStack(alignment: .leading, spacing: 0) {
                OfficialLinkRow(title: "\(state.name) fishing rules", subtitle: state.agency, url: state.regulationsURL)
                if state.saltwaterURL != state.regulationsURL { OfficialLinkRow(title: "\(state.name) saltwater rules", subtitle: state.saltwaterAgency, url: state.saltwaterURL) }
                OfficialLinkRow(title: "Licenses", subtitle: nil, url: state.licenseURL)
            }
            .panel()
        }
    }
}

/// Before the glass navigation bar, a solid dark bar keeps its buttons readable over the photo.
private struct DarkBarBeforeGlass: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26, *) { content } else {
            content.toolbarBackground(Palette.night, for: .navigationBar).toolbarBackground(.visible, for: .navigationBar).toolbarColorScheme(.dark, for: .navigationBar)
        }
    }
}

struct VerdictPanel: View {
    var evaluation: Evaluation
    var officialURL: URL?
    @State private var showsAll = false
    private var style: (icon: String, tint: Color, text: String) {
        switch evaluation.verdict {
        case .doesNotMeet: ("xmark.octagon.fill", Palette.failure, "At least one verified rule is not met. Do not keep this fish.")
        case .meetsChecked: ("checkmark.seal.fill", Palette.positive, "Every rule FinScout checked is met. It has not checked your license, or any rule outside its coverage.")
        case .cannotVerify: ("questionmark.diamond.fill", Palette.attention, "Not enough is confirmed to say. Release the fish or check the official rules.")
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: style.icon).font(.system(.largeTitle)).foregroundStyle(style.tint).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(evaluation.verdict.title).font(.title2.weight(.bold)).accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("verdict")
                    Text(style.text).font(.subheadline)
                }
            }
            let failed = evaluation.constraints.filter { !$0.referenceOnly && $0.outcome == .fail }
            if !failed.isEmpty {
                Divider()
                ForEach(failed) { c in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(c.requirement).font(.subheadline.weight(.bold))
                        Text(c.explanation).font(.subheadline)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            if !evaluation.reasons.isEmpty {
                Divider()
                ForEach(showsAll ? evaluation.reasons : Array(evaluation.reasons.prefix(3)), id: \.self) { r in
                    Label { Text(r) } icon: { Image(systemName: "circle.fill").font(.system(size: 6)) }.font(.subheadline)
                }
                if evaluation.reasons.count > 3 { Button(showsAll ? "Show fewer" : "Show all \(evaluation.reasons.count) reasons") { showsAll.toggle() }.font(.subheadline.weight(.semibold)).frame(minHeight: 44) }
            }
            if let officialURL {
                Link(destination: officialURL) { Label("View Official Source", systemImage: "arrow.up.right.square") }.buttonStyle(.primary)
            }
            Text("Coverage here: \(evaluation.coverageStatus.title). Rule data \(evaluation.rulePackVersion ?? "not available").").font(.footnote).foregroundStyle(Palette.muted)
        }
        .foregroundStyle(Palette.text)
        .padding(Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(style.tint.opacity(0.1), in: .rect(cornerRadius: Space.corner))
        .overlay(RoundedRectangle(cornerRadius: Space.corner).strokeBorder(style.tint.opacity(0.45), lineWidth: 1.5))
    }
}

private struct ConstraintRow: View {
    var constraint: ConstraintResult
    @State private var open = false
    private var mark: (icon: String, tint: Color, word: String) {
        if constraint.referenceOnly { return ("text.book.closed", Palette.teal, "Reference") }
        switch constraint.outcome {
        case .pass: return ("checkmark.circle.fill", Palette.positive, "Met")
        case .fail: return ("xmark.octagon.fill", Palette.failure, "Not met")
        case .unknown: return ("questionmark.circle.fill", Palette.attention, "Unknown")
        case .notApplicable: return ("minus.circle", Palette.muted, "Does not apply")
        }
    }
    var body: some View {
        DisclosureGroup(isExpanded: $open) {
            VStack(alignment: .leading, spacing: 8) {
                Text(constraint.explanation)
                if let t = constraint.originalText { Text("“\(t)”").italic() }
                if let l = constraint.locator { Text(l).foregroundStyle(Palette.muted) }
            }
            .font(.footnote)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 6)
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: mark.icon).foregroundStyle(mark.tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(constraint.type.title), \(mark.word.lowercased())").font(.footnote).foregroundStyle(Palette.muted)
                    Text(constraint.requirement).font(.subheadline.weight(.semibold))
                }
                .multilineTextAlignment(.leading)
            }
            .frame(minHeight: 48)
            .accessibilityElement(children: .combine)
        }
        .tint(Palette.muted)
        .padding(.vertical, 4)
    }
}

/// How many the angler already has. FinScout proposes a number, and the angler confirms it.
private struct CountQuestion: View {
    @Environment(AppModel.self) private var model
    var rule: Rule
    var label: String
    var session: CatchSession

    private var proposal: BagCounter.Proposal? {
        guard let pack = model.data.rules, let j = session.draft.place.jurisdictionID else { return nil }
        return BagCounter.proposal(for: rule, pack: pack, journal: model.journal, catchID: session.draft.recordID, caughtAt: session.draft.caughtAt, tripID: session.draft.tripID, jurisdictionID: j)
    }
    var body: some View {
        let fact = session.draft.counts[rule.id]
        let value = fact?.alreadyKept ?? proposal?.count ?? 0
        VStack(alignment: .leading, spacing: 10) {
            Text(label).font(.subheadline.weight(.semibold))
            Text(model.evaluator.describe(rule)).font(.footnote).foregroundStyle(Palette.muted)
            Stepper(value: Binding(get: { value }, set: { session.draft.counts[rule.id] = CountFact(alreadyKept: $0, isComplete: false) }), in: 0...200) {
                Text("\(value) before this fish").font(.headline)
            }
            if let p = proposal {
                Text("Your journal shows \(p.count).\(p.undecided > 0 ? " \(p.undecided) more might count." : "") Add any fish you kept without recording them.").font(.footnote).foregroundStyle(Palette.muted)
            }
            Toggle("This is all of them", isOn: Binding(get: { fact?.isComplete ?? false }, set: { session.draft.counts[rule.id] = CountFact(alreadyKept: value, isComplete: $0) })).font(.subheadline)
        }
        .panel()
    }
}

extension RecordedPlace {
    @MainActor func summary(_ data: AppData) -> String {
        let water = waterbodyID.flatMap { data.rules?.waterbody($0)?.name } ?? name
        return [water, data.jurisdictionName(jurisdictionID)].compactMap { $0 }.joined(separator: ", ").nilIfEmpty ?? "Not chosen"
    }
}

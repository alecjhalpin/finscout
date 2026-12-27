import FinScoutCore
import SwiftUI

/// Two fish side by side: pictures, what sets them apart, and the plain facts.
struct CompareView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    var first: Taxon
    @State var second: Taxon?
    @State private var picks = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.m) {
                HStack(alignment: .top, spacing: 12) {
                    column(first)
                    if let second { column(second) } else {
                        Button { picks = true } label: {
                            VStack(spacing: 8) { Image(systemName: "plus.circle").font(.largeTitle); Text("Choose a fish").font(.subheadline.weight(.bold)) }
                                .foregroundStyle(Palette.pine).frame(maxWidth: .infinity, minHeight: 170).background(Palette.sand, in: .rect(cornerRadius: Space.corner))
                        }
                        .buttonStyle(.plain)
                    }
                }
                if let second {
                    let notes = difference(first, second)
                    SectionTitle(text: "How to tell them apart")
                    if notes.isEmpty { Banner(message: "No sourced comparison of these two yet. Use the clues for each fish below.") }
                    ForEach(notes, id: \.self) { Text($0).font(.subheadline).panel() }
                    clues(first)
                    clues(second)
                    SectionTitle(text: "Facts")
                    facts(second)
                    Button { picks = true } label: { Label("Compare with another fish", systemImage: "arrow.left.arrow.right") }.buttonStyle(.secondary)
                }
                Text("Look-alikes can have different rules. If you cannot tell them apart, do not rely on a rule check for either one.").font(.footnote).foregroundStyle(Palette.muted)
            }
            .foregroundStyle(Palette.text)
            .padding(Space.gutter)
        }
        .screenBackground()
        .solidBar("Compare")
        .navigationTitle("Compare").navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $picks) { SpeciesPicker(water: nil, isComparing: true) { second = $0 } }
    }

    private func column(_ t: Taxon) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            SpeciesImage(taxon: t, pixels: 700).frame(height: 128).clipShape(.rect(cornerRadius: 12)).padding(.bottom, 4)
            Text(t.name).font(.headline)
            Text(t.scientificName).font(.footnote).italic().foregroundStyle(Palette.muted)
            if let i = t.primaryImage { Text("Photo: \(i.creator), \(i.licence)").font(.caption2).foregroundStyle(Palette.muted) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
    /// Either fish may carry the note about the other.
    private func difference(_ a: Taxon, _ b: Taxon) -> [String] {
        [a.lookAlikes.first { $0.taxonID == b.id }?.distinguishing, b.lookAlikes.first { $0.taxonID == a.id }?.distinguishing].compactMap { $0 }.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
    }
    @ViewBuilder private func clues(_ t: Taxon) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(t.name).font(.headline)
            if t.idClues.isEmpty { Text("No sourced clues yet.").foregroundStyle(Palette.muted) }
            ForEach(t.idClues, id: \.self) { Label($0, systemImage: "eye") }
        }
        .font(.subheadline).panel()
    }
    private func facts(_ other: Taxon) -> some View {
        let rows: [(String, (Taxon) -> String?)] = [
            ("Family", { $0.familyCommonName ?? $0.family }), ("Water", { $0.waterClasses.map(\.title).joined(separator: ", ").nilIfEmpty }), ("Typical length", { $0.lengthText }), ("Habitat", { $0.habitat }), ("Range", { $0.range }),
        ]
        return VStack(alignment: .leading, spacing: 14) {
            ForEach(rows, id: \.0) { r in
                if r.1(first) != nil || r.1(other) != nil {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(r.0).font(.footnote.weight(.bold)).foregroundStyle(Palette.muted)
                        HStack(alignment: .top, spacing: 12) {
                            Text(r.1(first) ?? "Not known").frame(maxWidth: .infinity, alignment: .leading)
                            Text(r.1(other) ?? "Not known").frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .font(.subheadline)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .panel()
    }
}

extension Taxon {
    var lengthText: String? {
        guard let l = typicalLength else { return nil }
        let range = [l.minInches, l.maxInches].compactMap { $0.map { $0.formatted(.number.precision(.fractionLength(0...1))) } }.joined(separator: " to ")
        return [range.nilIfEmpty.map { "\($0) in" }, l.note].compactMap { $0 }.joined(separator: ". ").nilIfEmpty
    }
}

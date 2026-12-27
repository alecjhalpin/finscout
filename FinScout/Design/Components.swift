import FinScoutCore
import SwiftUI

/// Icon and words together. Colour alone never carries a status.
struct StatusBadge: View {
    var icon: String
    var text: String
    var tint: Color
    var body: some View {
        Label(text, systemImage: icon)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(tint.opacity(0.12), in: .capsule)
    }
}

struct Chip: View {
    var title: String
    var icon: String?
    var isOn: Bool
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon { Image(systemName: icon).imageScale(.small) }
                Text(title)
            }
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .foregroundStyle(isOn ? Palette.onFill : Palette.text)
            .background(isOn ? Palette.pineFill : Palette.raised, in: .capsule)
            .overlay(Capsule().strokeBorder(isOn ? .clear : Palette.border))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// Empty, offline, denied and failed states. Always says what to do next.
struct StateMessage<Actions: View>: View {
    var icon: String
    var title: String
    var message: String
    @ViewBuilder var actions: Actions
    var body: some View {
        VStack(spacing: Space.s) {
            Image(systemName: icon)
                .font(.largeTitle)
                .foregroundStyle(Palette.teal)
                .padding(.bottom, Space.xs)
                .accessibilityHidden(true)
            Text(title).font(.headline).multilineTextAlignment(.center)
            Text(message).font(.subheadline).foregroundStyle(Palette.muted).multilineTextAlignment(.center)
            VStack(spacing: Space.s) { actions }.padding(.top, Space.s)
        }
        .foregroundStyle(Palette.text)
        .frame(maxWidth: 480)
        .frame(maxWidth: .infinity)
        .padding(Space.l)
    }
}
extension StateMessage where Actions == EmptyView {
    init(icon: String, title: String, message: String) { self.init(icon: icon, title: title, message: message) { EmptyView() } }
}

struct Banner: View {
    enum Kind { case info, attention, failure
        var tint: Color { switch self { case .info: Palette.teal; case .attention: Palette.attention; case .failure: Palette.failure } }
        var icon: String { switch self { case .info: "info.circle.fill"; case .attention: "exclamationmark.triangle.fill"; case .failure: "xmark.octagon.fill" } }
    }
    var kind: Kind = .info
    var title: String?
    var message: String
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: kind.icon).foregroundStyle(kind.tint).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                if let title { Text(title).font(.subheadline.weight(.semibold)) }
                Text(message).font(.subheadline)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(Palette.text)
        .padding(12)
        .background(kind.tint.opacity(0.1), in: .rect(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(kind.tint.opacity(0.35)))
        .accessibilityElement(children: .combine)
    }
}

struct SectionTitle: View {
    var text: String
    var body: some View {
        Text(text).font(.title3.weight(.bold)).foregroundStyle(Palette.text).accessibilityAddTraits(.isHeader)
    }
}

struct StatTile: View {
    @ScaledMetric(relativeTo: .headline) private var iconHeight = 24.0
    var value: String
    var label: String
    var icon: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let icon { Image(systemName: icon).font(.headline).foregroundStyle(Palette.teal).frame(height: iconHeight).accessibilityHidden(true) }
            Text(value).font(.title3.weight(.bold)).minimumScaleFactor(0.7).lineLimit(2)
            Text(label).font(.footnote).foregroundStyle(Palette.muted)
        }
        .foregroundStyle(Palette.text)
        .panel(padding: 14)
        .accessibilityElement(children: .combine)
    }
}

/// Label and value on one line, or stacked when the text is large.
struct FactRow: View {
    var label: String
    var value: String
    var isUnknown = false
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline) {
                Text(label).foregroundStyle(Palette.muted)
                Spacer(minLength: Space.m)
                valueText.multilineTextAlignment(.trailing).lineLimit(1)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(label).foregroundStyle(Palette.muted)
                valueText.fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.subheadline)
        .accessibilityElement(children: .combine)
    }
    private var valueText: some View {
        Text(value).fontWeight(isUnknown ? .regular : .semibold).foregroundStyle(isUnknown ? Palette.muted : Palette.text)
    }
}

/// Who says so, since when, and the link to read it.
struct SourceStrip: View {
    var source: Source
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(source.title).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.text)
            Text(source.authority).font(.footnote).foregroundStyle(Palette.muted)
            if let detail = [source.section, source.revision].compactMap({ $0 }).joined(separator: ", ").nilIfEmpty {
                Text(detail).font(.footnote).foregroundStyle(Palette.muted)
            }
            StatusBadge(icon: reviewed ? "checkmark.seal.fill" : "hourglass", text: reviewText, tint: reviewed ? Palette.positive : Palette.attention)
            if let url = URL(string: source.officialURL) {
                Link(destination: url) { Label(isInvented ? "Open demo source" : "Open official source", systemImage: "arrow.up.right.square") }
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Palette.teal).frame(minHeight: 44)
            }
        }
        .panel()
    }
    private var isInvented: Bool { source.authority.hasPrefix("Synthetic") }
    private var reviewed: Bool { source.reviewStatus == .humanReviewed && !isInvented }
    private var reviewText: String {
        if isInvented { return "Invented for the demo" }
        if reviewed, let d = source.lastReviewedAt { return "Reviewed \(d.formatted(date: .abbreviated, time: .omitted))" }
        if let d = source.retrievedAt { return "Not reviewed, copied \(d.formatted(date: .abbreviated, time: .omitted))" }
        return "Not reviewed"
    }
}

struct OfficialLinkRow: View {
    var title: String
    var subtitle: String?
    var url: String?
    var body: some View {
        if let u = url.flatMap(URL.init(string:)) {
            Link(destination: u) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.text)
                        if let subtitle { Text(subtitle).font(.footnote).foregroundStyle(Palette.muted) }
                    }
                    .multilineTextAlignment(.leading)
                    Spacer()
                    Image(systemName: "arrow.up.right.square").foregroundStyle(Palette.teal).accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .accessibilityHint("Opens in your browser")
        }
    }
}

extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

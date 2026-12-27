import SwiftUI

struct IntroView: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                SceneImage(scene: .river).frame(height: 230).overlay(alignment: .top) { BrandLogo(tint: Color(red: 0.12, green: 0.3, blue: 0.2)).padding(.top, 20) }.clipShape(.rect(cornerRadius: 20))
                VStack(alignment: .leading, spacing: 8) {
                    Text("Know your water.\nRemember your catch.").font(.largeTitle.weight(.bold)).accessibilityAddTraits(.isHeader)
                    Text("FinScout works without an account.").foregroundStyle(Palette.muted)
                }
                point("map", "Find public access", "Places that agencies list as public, with the date they were checked.")
                point("text.book.closed", "Check the rules", "See the official source for each rule. If something is not certain, FinScout says so.")
                point("lock", "Keep your spots private", "Photos and positions stay on this iPhone unless you share them.")
                Text("FinScout asks for the camera or your location only when you use a feature that needs it.").font(.footnote).foregroundStyle(Palette.muted)
            }
            .foregroundStyle(Palette.text)
            .padding(Space.l)
        }
        .screenBackground()
        .safeAreaInset(edge: .bottom) { Button("Get started") { dismiss() }.buttonStyle(.action).padding(Space.gutter).background(.bar).accessibilityIdentifier("getStarted") }
    }
    private func point(_ icon: String, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: icon).font(.title2).foregroundStyle(Palette.teal).frame(width: 34).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) { Text(title).font(.headline); Text(text).font(.subheadline).foregroundStyle(Palette.muted) }
        }
        .accessibilityElement(children: .combine)
    }
}

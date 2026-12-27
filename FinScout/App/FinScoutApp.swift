import FinScoutCore
import SwiftUI

@main
struct FinScoutApp: App {
    @State private var model = AppModel.launch()
    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(Self.testScheme)
                .environment(model)
                .tint(Palette.pine)
        }
    }
}

extension FinScoutApp {
    /// UI tests ask for a scheme with "-dark". Everyone else follows the system.
    static var testScheme: ColorScheme? {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-dark") { return .dark }
        #endif
        return nil
    }
}

extension AppModel {
    static func launch() -> AppModel {
        #if DEBUG
        if let demo = Demo.model() { return demo }
        #endif
        let support = URL.applicationSupportDirectory.appending(path: "FinScout")
        return AppModel(data: AppData.load(from: Bundle.main.resourceURL ?? Bundle.main.bundleURL), identifier: IdentifierFactory.make(),
                        evaluator: RuleEvaluator(environment: .production), fetcher: URLSessionFetcher(), directory: support, caches: URL.cachesDirectory.appending(path: "FinScout"), defaults: .standard, isDemo: false)
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @State private var showsIntro = false

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
        if model.isDemo {
            Text("DEMO DATA: invented species, rules and places")
                .font(.caption.weight(.bold)).lineLimit(1).minimumScaleFactor(0.4)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
                .foregroundStyle(.white)
                .background(Color(red: 0.65, green: 0.21, blue: 0.19).ignoresSafeArea(edges: .top))
        }
        TabView(selection: $model.tab) {
            Tab("Explore", systemImage: "map", value: AppTab.explore) { ExploreView() }
            Tab("Forecast", systemImage: "cloud.sun", value: AppTab.forecast) { ForecastView() }
            Tab("Scan", systemImage: "camera.viewfinder", value: AppTab.scan) { ScanView() }
            Tab("Journal", systemImage: "book.closed", value: AppTab.journal) { JournalView() }
            Tab("Profile", systemImage: "person.crop.circle", value: AppTab.profile) { ProfileView() }
        }
        }
        .onAppear { showsIntro = !model.preferences.hasSeenIntro }
        .sheet(isPresented: $showsIntro) { IntroView().interactiveDismissDisabled(false) }
        .onChange(of: showsIntro) { _, shown in if !shown { model.preferences.hasSeenIntro = true } }
    }
}

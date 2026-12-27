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
    @State private var returnTab = AppTab.explore

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            TabView(selection: $model.tab) {
                Tab(value: AppTab.explore) { ExploreView().toolbar(.hidden, for: .tabBar) }
                Tab(value: AppTab.forecast) { ForecastView().toolbar(.hidden, for: .tabBar) }
                Tab(value: AppTab.scan) { ScanView(onClose: { model.tab = returnTab }).toolbar(.hidden, for: .tabBar) }
                Tab(value: AppTab.journal) { JournalView().toolbar(.hidden, for: .tabBar) }
                Tab(value: AppTab.profile) { ProfileView().toolbar(.hidden, for: .tabBar) }
            }
            if model.isDemo { DemoStrip() }
            #if DEBUG
            if CoverageProbe.isRequested { CoverageProbe() }
            #endif
            // The camera fills the screen, with its own close button.
            if model.tab != .scan { MainTabBar(selection: $model.tab) }
        }
        .background(model.tab == .scan ? Palette.nightPanel : Palette.surface)
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .onChange(of: model.tab) { old, new in if new == .scan { returnTab = old } }
        .onAppear { showsIntro = !model.preferences.hasSeenIntro }
        .sheet(isPresented: $showsIntro) { IntroView().interactiveDismissDisabled(false) }
        .onChange(of: showsIntro) { _, shown in if !shown { model.preferences.hasSeenIntro = true } }
    }
}

#if DEBUG
import FinScoutCore
import MapKit
import SwiftUI

/// Counts how many listed places have Apple street-level imagery, for the launch argument "-countLookAround".
/// Shows numbers only: no place names, no pictures. Release builds do not contain it.
struct CoverageProbe: View {
    @Environment(AppModel.self) private var model
    @State private var text = "waiting"
    static var isRequested: Bool { ProcessInfo.processInfo.arguments.contains("-countLookAround") }

    var body: some View {
        Text(text).font(.caption2).accessibilityIdentifier("lookAroundCount")
            .task(id: model.accessPoints.count) {
                guard case .loaded = model.liveAccess else { return }
                // The places the map shows by default, which are the ones an angler would open.
                let all = AccessFilter().apply(to: model.accessPoints, from: nil, saved: [], today: model.today).map(\.point)
                // An even sample keeps the check short and polite.
                let sample = stride(from: 0, to: all.count, by: max(1, all.count / 60)).map { all[$0].coordinate.clLocation }
                var covered = 0, failed = 0
                for (i, c) in sample.enumerated() {
                    if Task.isCancelled { return }
                    // Apple refuses fast bursts, so wait between requests and try a refused one again.
                    var answer: Bool?
                    for pause in [1.2, 5, 12] where answer == nil {
                        try? await Task.sleep(for: .seconds(pause))
                        do { answer = try await MKLookAroundSceneRequest(coordinate: c).scene != nil } catch { answer = nil }
                    }
                    if answer == true { covered += 1 } else if answer == nil { failed += 1 }
                    text = "checking \(i + 1) of \(sample.count)"
                }
                text = "done: \(covered) covered, \(sample.count - covered - failed) without, \(failed) failed, \(sample.count) checked of \(all.count)"
            }
    }
}
#endif

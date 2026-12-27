#if DEBUG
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
                let all = model.accessPoints
                // An even sample keeps the check short and polite.
                let sample = stride(from: 0, to: all.count, by: max(1, all.count / 100)).map { all[$0].coordinate.clLocation }
                var covered = 0, failed = 0
                for (i, c) in sample.enumerated() {
                    if Task.isCancelled { return }
                    do { if try await MKLookAroundSceneRequest(coordinate: c).scene != nil { covered += 1 } } catch { failed += 1 }
                    text = "checking \(i + 1) of \(sample.count)"
                }
                text = "done: \(covered) covered, \(sample.count - covered - failed) without, \(failed) failed, \(sample.count) checked of \(all.count)"
            }
    }
}
#endif

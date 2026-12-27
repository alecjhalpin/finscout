import SwiftUI
struct ScanView: View { var body: some View { Text("Scan") } }
struct JournalView: View { var body: some View { Text("Journal") } }
struct ProfileView: View { var body: some View { Text("Profile") } }
struct IntroView: View { var body: some View { Text("Welcome") } }
enum Demo { @MainActor static func model() -> AppModel? { nil } }

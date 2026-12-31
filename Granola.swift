import SwiftUI

// Who records a class. Granola is another app: Orbit only opens a new note in it, by the link Granola describes
// at granola.ai/docs. There is no link to stop, and nothing tells Orbit whether Granola records.
enum Recorder: String, CaseIterable {
  case orbit = "Orbit", granola = "Granola"
  static let key = "Class recorder"
  static var now: Recorder { Recorder(rawValue: defaults.string(forKey: key) ?? "") ?? .orbit }
}
enum Granola {
  static let link = URL(string: "granola://new-document?creation_source=orbit")!
  static let site = "https://www.granola.ai"
  enum Result: Equatable { case note, app, missing }
  // Changed only by tests, which open nothing. The iPhone app's shadow on a Mac isn't the Mac app.
  static var app: () -> URL? = {
    NSWorkspace.shared.urlsForApplications(toOpen: link).first { !$0.path.contains("Daemon Containers") }
  }
  static var open: (URL, URL) async -> Bool = { link, app in
    (try? await NSWorkspace.shared.open([link], withApplicationAt: app, configuration: .init())) != nil
  }
  static var launch: (URL) async -> Bool = { app in (try? await NSWorkspace.shared.openApplication(at: app, configuration: .init())) != nil }
  static var web: (String) -> Void = { openURL($0) }
  @MainActor static func record() async -> Result {
    guard let app = app() else {
      web(site)
      return .missing
    }
    if await open(link, app) { return .note }
    if await launch(app) { return .app }
    web(site)
    return .missing
  }
  static func says(_ r: Result) -> String {
    switch r {
    case .note: "Recording in Granola. Stop it there."
    case .app: "Granola is open, but it didn't take the link. Start a new note there yourself."
    case .missing: "Granola isn't on this Mac, so nothing is being recorded. Its website is open, where you can get it."
    }
  }
}
// Shown after Record class while Granola is chosen. No red dot, because Orbit can't know.
struct GranolaNote: View {
  let result: Granola.Result
  let close: () -> Void
  var body: some View {
    HStack(alignment: .firstTextBaseline) {
      VStack(alignment: .leading, spacing: 2) {
        Text(Granola.says(result)).foregroundStyle(result == .note ? Color.white : UI.warning).fixedSize(horizontal: false, vertical: true)
        if result == .note {
          Text("Look in Granola that it has really started. Orbit can't see that. The notes stay in Granola.").font(UI.note).foregroundStyle(UI.dim)
            .fixedSize(horizontal: false, vertical: true)
        }
      }
      Spacer()
      Button("OK", action: close)
    }.tile()
  }
}

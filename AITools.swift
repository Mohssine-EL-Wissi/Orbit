import SwiftUI

// The AI tools whose sessions Orbit can follow. Only what was tried out with the real program is here.
enum AITool: String, CaseIterable {
  case claude = "Claude", codex = "Codex"
  static let key = "AI"
  static let asked = "AI asked"
  // Somebody who uses something else, or nothing.
  static let none = "None"
  init(_ m: Model) { self = AITool(rawValue: m.str(Self.key)) ?? .claude }
  // As its own makers call it.
  var full: String { self == .claude ? "Claude Code" : "Codex" }
  var file: String { self == .claude ? "~/.claude/settings.json" : "~/.codex/hooks.json" }
  var does: String {
    switch self {
    case .claude: "Checklists, finished work, and permission questions you can answer here."
    case .codex: "Finished work, and permission questions you can answer here. Checklists when Codex keeps a plan."
    }
  }
  var limits: String {
    switch self {
    case .claude: "Only Claude Code sessions on this Mac reach Orbit. Cloud chats and Cowork don't. Some cards come from the Claude app itself, such as the one to control your computer. Those can only be answered in Claude."
    case .codex: "Only Codex sessions on this Mac reach Orbit. Cloud tasks don't. Codex asks Orbit first, and asks you itself if there is no answer within two minutes."
    }
  }
  static let others = "GitHub Copilot, Cursor and Google Antigravity aren't offered yet. They aren't on this Mac, so Orbit couldn't be tried out with them."
  // Which one to suggest, from what is connected or there.
  static func likely() -> AITool {
    if let on = allCases.first(where: { ClaudeSetup($0).state().connected }) { return on }
    let files = FileManager.default
    return !files.fileExists(atPath: ClaudeSetup(.claude).folder.path) && files.fileExists(atPath: ClaudeSetup(.codex).folder.path) ? .codex : .claude
  }
}
extension Model {
  // What a tool is called on screen. The AI's page has the name of the chosen one.
  func title(_ tab: String) -> String { tab == "Claude" ? AITool(self).rawValue : tab }
  func use(_ ai: AITool) {
    defaults.set(ai.rawValue, forKey: AITool.key)
    keyRevision += 1
  }
}

// The switch between them, on the page and in Settings.
struct AISwitch: View {
  @EnvironmentObject var m: Model
  var body: some View {
    Segments(options: AITool.allCases.map(\.full), selection: Binding(
      get: { AITool(m).full }, set: { name in AITool.allCases.first { $0.full == name }.map(m.use) }))
      .accessibilityLabel("Which AI to show")
  }
}

// Asked once, on top of Home. Nothing is connected here.
struct Welcome: View {
  @EnvironmentObject var m: Model
  @State var pick: String?
  @State private var connected = Set<AITool>()
  static let height: CGFloat = 318
  static func due(_ m: Model) -> Bool { !m.flag(AITool.asked) }
  var body: some View {
    let now = pick ?? AITool.likely().rawValue
    VStack(alignment: .leading, spacing: UI.pad) {
      VStack(alignment: .leading, spacing: 3) {
        Text("Which AI do you use?").font(UI.title).accessibilityAddTraits(.isHeader)
        Text("Orbit can show what it is doing and ask you when it needs your OK. You can change this any time.")
          .font(.system(size: 12)).foregroundStyle(UI.dim).fixedSize(horizontal: false, vertical: true)
      }
      ForEach(AITool.allCases, id: \.self) { ai in
        choice(ai.rawValue, ai.full, connected.contains(ai) ? "Connected" : "", ai.does, on: now == ai.rawValue)
      }
      choice(AITool.none, "Another one, or none", "", "Hides the AI page. Settings brings it back.", on: now == AITool.none)
      Spacer(minLength: 0)
      HStack {
        Button("Skip") { done(nil) }
        Spacer()
        Button("Continue") { done(now) }.buttonStyle(Press(.primary))
      }
    }.onAppear { connected = Set(AITool.allCases.filter { ClaudeSetup($0).state().connected }) }
  }
  private func choice(_ id: String, _ name: String, _ tag: String, _ text: String, on: Bool) -> some View {
    Button { pick = id } label: {
      HStack(alignment: .firstTextBaseline, spacing: 10) {
        Image(systemName: on ? "largecircle.fill.circle" : "circle").foregroundStyle(on ? .white : UI.dim)
        VStack(alignment: .leading, spacing: 2) {
          HStack(spacing: 8) {
            Text(name).font(UI.heading)
            if !tag.isEmpty { Text(tag).font(UI.note).foregroundStyle(UI.saved) }
          }
          Text(text).font(UI.note).foregroundStyle(UI.dim).fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.leading)
        }
        Spacer(minLength: 0)
      }.padding(.horizontal, 10).padding(.vertical, 7)
    }.buttonStyle(Press(.row(selected: on))).accessibilityAddTraits(on ? .isSelected : [])
  }
  private func done(_ answer: String?) {
    defaults.set(true, forKey: AITool.asked)
    if let answer {
      defaults.set(answer == AITool.none, forKey: "HiddenClaude")
      if let ai = AITool(rawValue: answer) {
        m.use(ai)
        if connected.contains(ai) { m.choose("Claude") } else { host.openSettings("Your AI") }
      }
    }
    m.keyRevision += 1
  }
}

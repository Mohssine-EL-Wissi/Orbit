import SwiftUI

// One step of the checklist an AI keeps for itself.
struct ClaudeStep: Identifiable, Equatable {
  enum State { case waiting, now, done }
  let id: String
  var title: String
  // The same in other words while it is going on.
  var doing = ""
  var state = State.waiting
  static let most = 500
  static func short(_ s: String) -> String { oneLine(s, 120) }
  // The checklist Claude shows in a project chat, word for word: a title, then one line for each step.
  static let chat = "mcp__claude-code-remote__send_message"
  static func read(_ text: String) -> (heading: String, steps: [ClaudeStep])? {
    var lines = text.split(whereSeparator: \.isNewline).map { $0.replacingOccurrences(of: "**", with: "").trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    guard lines.count > 1 else { return nil }
    let heading = oneLine(lines.removeFirst(), 80), marks: [Character: State] = ["✓": .done, "✱": .now, "○": .waiting]
    var steps = [ClaudeStep]()
    for (n, l) in lines.prefix(most).enumerated() {
      guard let state = marks[l.first!] else { return nil }
      let title = short(l.dropFirst().trimmingCharacters(in: .whitespaces))
      guard !title.isEmpty else { return nil }
      steps.append(ClaudeStep(id: "chat \(n)", title: title, state: state))
    }
    return (heading, steps)
  }
  static func state(_ s: String) -> State? {
    ["pending": .waiting, "in_progress": .now, "completed": .done][s]
  }
}
extension ClaudeSession {
  var done: Int { steps.reduce(0) { $0 + ($1.state == .done ? 1 : 0) } }
  var left: Int { steps.count - done }
  // Only when every step is known.
  var total: Int? { whole && !steps.isEmpty ? steps.count : nil }
  var progress: String? {
    guard !steps.isEmpty else { return nil }
    if let total { return left == 0 ? "All \(total) done" : "\(done) of \(total) done, \(left) left" }
    return "\(done) done, " + (left == 0 ? "none waiting that Orbit knows of" : "at least \(left) left")
  }
  // For the places with little room.
  var short: String? { whole && left > 0 ? left == 1 ? "1 step left" : "\(left) steps left" : nil }

  private mutating func put(_ id: String, _ change: (inout ClaudeStep) -> Void) {
    guard !id.isEmpty, id.utf8.count <= 100 else { return }
    let i: Int
    if let n = steps.firstIndex(where: { $0.id == id }) { i = n } else {
      guard steps.count < ClaudeStep.most else { return }
      steps.append(ClaudeStep(id: id, title: ""))
      i = steps.count - 1
    }
    let before = steps[i].state
    change(&steps[i])
    if steps[i].title.isEmpty { steps[i].title = "Step " + oneLine(id, 12) }
    if steps[i].state == .done, before != .done { fresh.append(steps[i].title) }
  }
  private mutating func replace(_ new: [ClaudeStep]) {
    for s in new.prefix(ClaudeStep.most) where s.state == .done && !steps.contains(where: { $0.title == s.title && $0.state == .done }) { fresh.append(s.title) }
    steps = Array(new.prefix(ClaudeStep.most))
    whole = true
  }
  // A new request starts a new list once the last one is finished.
  mutating func turnPage() {
    guard !steps.isEmpty && left == 0 else { return }
    steps = []
    heading = ""
  }
  // Both the task events and the results of Claude's task tools arrive. Whatever comes twice changes nothing.
  mutating func follow(_ e: ClaudeEvent) {
    if e.name == "PostToolUse", e.tool == ClaudeStep.chat, e.agent.isEmpty {
      guard e.input["live_status"] as? String == "update", let new = ClaudeStep.read(e.input["message"] as? String ?? "") else { return }
      if heading != new.heading { steps = [] }
      heading = new.heading
      return replace(new.steps)
    }
    // One list for each session, so nothing is counted twice.
    if !heading.isEmpty {
      if left > 0 { return }
      turnPage()
    }
    switch e.name {
    case "TaskCreated":
      let id = e.text("task_id")
      // The numbers start again: this is another list.
      if steps.contains(where: { $0.id == id && $0.state == .done }), left == 0 { steps = [] }
      put(id) { $0.title = ClaudeStep.short(e.text("task_subject")) }
    case "TaskCompleted":
      let id = e.text("task_id")
      if !id.isEmpty, !steps.contains(where: { $0.id == id }) { whole = false }
      put(id) {
        if $0.title.isEmpty { $0.title = ClaudeStep.short(e.text("task_subject")) }
        $0.state = .done
      }
    case "PostToolUse": result(e)
    default: break
    }
  }
  private mutating func result(_ e: ClaudeEvent) {
    let answer = e.fields["tool_response"] as? [String: Any] ?? [:]
    func field(_ k: String) -> String { e.input[k] as? String ?? "" }
    switch e.tool {
    case "TaskCreate":
      guard let t = answer["task"] as? [String: Any], let id = t["id"] as? String else { return }
      put(id) {
        $0.title = ClaudeStep.short(t["subject"] as? String ?? field("subject"))
        $0.doing = ClaudeStep.short(field("activeForm"))
      }
    case "TaskUpdate":
      let id = field("taskId")
      guard !id.isEmpty, answer["success"] as? Bool != false else { return }
      if field("status") == "deleted" {
        steps.removeAll { $0.id == id }
        return
      }
      let state = ClaudeStep.state(field("status")), title = field("subject"), doing = field("activeForm")
      guard state != nil || !title.isEmpty || !doing.isEmpty else { return }
      if !steps.contains(where: { $0.id == id }) { whole = false }
      put(id) {
        if !title.isEmpty { $0.title = ClaudeStep.short(title) }
        if !doing.isEmpty { $0.doing = ClaudeStep.short(doing) }
        if let state { $0.state = state }
      }
    case "TaskList":
      // The whole list as it is. This also catches up with a session Orbit joined midway.
      guard let list = answer["tasks"] as? [[String: Any]] else { return }
      replace(list.compactMap { t in
        guard let id = t["id"] as? String, let state = ClaudeStep.state(t["status"] as? String ?? "") else { return nil }
        return ClaudeStep(id: id, title: ClaudeStep.short(t["subject"] as? String ?? ""), doing: steps.first { $0.id == id }?.doing ?? "", state: state)
      })
    case "update_plan":
      // Codex's plan, always complete.
      guard e.ai == .codex, e.agent.isEmpty, let list = e.input["plan"] as? [[String: Any]] else { return }
      replace(list.enumerated().compactMap { n, t in
        guard let state = ClaudeStep.state(t["status"] as? String ?? "") else { return nil }
        return ClaudeStep(id: "plan \(n)", title: ClaudeStep.short(t["step"] as? String ?? ""), state: state)
      })
    case "TodoWrite":
      // The older checklist is always sent complete. A helper has one of its own, which isn't the session's.
      guard e.agent.isEmpty, let list = e.input["todos"] as? [[String: Any]] else { return }
      replace(list.enumerated().compactMap { n, t in
        guard let state = ClaudeStep.state(t["status"] as? String ?? "") else { return nil }
        return ClaudeStep(id: "todo \(n)", title: ClaudeStep.short(t["content"] as? String ?? ""), doing: ClaudeStep.short(t["activeForm"] as? String ?? ""), state: state)
      })
    default: break
    }
  }
}

// What Claude finished lately: names and short titles, never commands, file contents or replies.
struct ClaudeDone: Codable, Identifiable, Equatable {
  var id = UUID()
  var at: Date
  var name: String
  // Empty when there was no checklist.
  var title: String
  var more = 0
  var done = 0
  var total: Int?
  // Nothing for Claude, as before there was a choice.
  var ai: String?
  // nil when it isn't certain. Then no AI's page shows it.
  var owner: AITool? { ai.map { $0 == LocalList.ours ? .claude : AITool(rawValue: $0) } ?? .claude }
}
final class ClaudeLedger: ObservableObject {
  static let days = 7.0
  static let most = 50
  static var standard: URL {
    FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Orbit/claude-finished.json")
  }
  @Published private(set) var entries = [ClaudeDone]()
  // Nothing is read or written before the app opens it, so tests can't touch the real file.
  private var file: URL?
  // The last entry of each session that had no checklist, so a chat doesn't fill the list.
  private var plain = [String: UUID]()

  func open(_ url: URL = ClaudeLedger.standard, now: Date = Date()) {
    file = url
    let saved = (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode([ClaudeDone].self, from: $0) } ?? []
    entries = Self.kept(saved, now)
    if entries != saved { save() }
  }
  static func kept(_ a: [ClaudeDone], _ now: Date) -> [ClaudeDone] {
    Array(a.filter { now.timeIntervalSince($0.at) < days * 86400 }.sorted { $0.at > $1.at }.prefix(most))
  }
  func add(_ s: ClaudeSession, now: Date = Date()) {
    guard defaults.bool(forKey: "Keep finished") else { return }
    let e = ClaudeDone(
      at: now, name: oneLine(!s.heading.isEmpty ? s.heading : s.title.isEmpty ? s.project : s.title, 60), title: oneLine(s.fresh.first ?? "", 90), more: max(0, s.fresh.count - 1),
      done: s.done, total: s.total, ai: s.ai == AITool.claude.rawValue ? nil : s.ai)
    if let old = plain.removeValue(forKey: s.id), e.title.isEmpty { entries.removeAll { $0.id == old } }
    if e.title.isEmpty { plain[s.id] = e.id }
    entries = Self.kept([e] + entries, now)
    save()
  }
  func tidy(_ now: Date = Date()) {
    let k = Self.kept(entries, now)
    if k != entries {
      entries = k
      save()
    }
  }
  // Only what this AI finished.
  func clear(_ ai: AITool) {
    entries.removeAll { $0.owner == ai }
    entries.isEmpty ? clear() : save()
  }
  func clear() {
    entries = []
    plain = [:]
    if let file { try? FileManager.default.removeItem(at: file) }
  }
  private func save() {
    guard let file, let data = try? JSONEncoder().encode(entries) else { return }
    let files = FileManager.default
    try? files.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    // Private from its first moment, then put in place in one go.
    let new = file.appendingPathExtension("new")
    try? files.removeItem(at: new)
    guard files.createFile(atPath: new.path, contents: data, attributes: [.posixPermissions: 0o600]) else { return }
    if rename(new.path, file.path) != 0 { try? files.removeItem(at: new) }
  }
}

// A small turning arc that costs Orbit nothing while it turns.
struct Spinner: NSViewRepresentable {
  final class Arc: NSView {
    let shape = CAShapeLayer()
    override init(frame: NSRect) {
      super.init(frame: frame)
      wantsLayer = true
      shape.fillColor = nil
      shape.strokeColor = .white
      shape.lineWidth = 1.6
      shape.lineCap = .round
      layer?.addSublayer(shape)
    }
    required init?(coder: NSCoder) { nil }
    override func layout() {
      super.layout()
      shape.frame = bounds
      shape.path = CGPath(ellipseIn: bounds.insetBy(dx: 1.5, dy: 1.5), transform: nil)
      shape.strokeEnd = 0.68
    }
    override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      guard window != nil, !host.calm else { return shape.removeAllAnimations() }
      let a = CABasicAnimation(keyPath: "transform.rotation.z")
      a.byValue = -2 * Double.pi
      a.duration = 1.1
      a.repeatCount = .infinity
      a.preferredFrameRateRange = CAFrameRateRange(minimum: 15, maximum: 30, preferred: 30)
      shape.add(a, forKey: "turn")
    }
  }
  func makeNSView(context: Context) -> Arc { Arc(frame: .zero) }
  func updateNSView(_ v: Arc, context: Context) {}
}

struct StepList: View {
  let session: ClaudeSession
  @State private var all = false
  @State private var finished = false
  static let few = 3
  private func row(_ s: ClaudeStep) -> some View {
    HStack(alignment: .top, spacing: 8) {
      Group {
        switch s.state {
        case .now where session.state == .working: Spinner()
        case .now: Image(systemName: "circle.lefthalf.filled").font(.system(size: 12)).foregroundStyle(UI.dim)
        case .waiting: Circle().strokeBorder(style: StrokeStyle(lineWidth: 1.3, dash: [2, 2.2])).foregroundStyle(UI.dim)
        case .done: Image(systemName: "checkmark.circle.fill").font(.system(size: 13)).foregroundStyle(UI.saved)
        }
      }.frame(width: 14, height: 14).padding(.top, 1)
      Text(verbatim: s.state == .now && !s.doing.isEmpty ? s.doing : s.title).font(.system(size: 12, weight: s.state == .now ? .semibold : .regular))
        .foregroundStyle(s.state == .now ? .white : UI.dim).lineLimit(2).fixedSize(horizontal: false, vertical: true)
      Spacer(minLength: 0)
    }.accessibilityElement(children: .combine)
      .accessibilityValue(s.state == .now ? "Now" : s.state == .done ? "Finished" : "Waiting")
  }
  private func fold(_ text: String, _ open: Bool, _ act: @escaping () -> Void) -> some View {
    Button(action: act) {
      HStack(spacing: 8) {
        Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).rotationEffect(.degrees(open ? 90 : 0)).frame(width: 14)
        Text(text).font(.system(size: 12))
      }
    }.buttonStyle(Press(.link)).accessibilityValue(open ? "Expanded" : "Collapsed")
  }
  var body: some View {
    let ahead = session.steps.filter { $0.state == .now } + session.steps.filter { $0.state == .waiting }
    let past = session.steps.filter { $0.state == .done }
    VStack(alignment: .leading, spacing: 6) {
      ForEach(all ? ahead : Array(ahead.prefix(Self.few))) { row($0) }
      if ahead.count > Self.few { fold(all ? "Show less" : "Show \(ahead.count - Self.few) more", all) { all.toggle() } }
      if !past.isEmpty {
        fold("\(past.count) finished", finished) { finished.toggle() }
        if finished { ForEach(past) { row($0) } }
      }
    }
  }
}
struct FinishedList: View {
  @EnvironmentObject var m: Model
  @ObservedObject var ledger: ClaudeLedger
  @State private var all = false
  static let few = 4
  static func when(_ d: Date, _ now: Date, short: Bool) -> String {
    let c = Calendar.current
    let day = c.isDate(d, inSameDayAs: now) ? "" : c.isDate(d, inSameDayAs: now.addingTimeInterval(-86400)) ? "Yesterday " : d.formatted(.dateTime.weekday(.abbreviated).day()) + " "
    return day + clockText(d, short)
  }
  var body: some View {
    let ai = AITool(m), list = ledger.entries.filter { $0.owner == ai }
    if !list.isEmpty {
      HStack {
        Text("Finished").font(UI.heading)
        Spacer()
        Button("Clear") { ledger.clear(ai) }.buttonStyle(Press(.link)).font(UI.note)
      }
      VStack(alignment: .leading, spacing: 8) {
        ForEach(all ? list : Array(list.prefix(Self.few))) { e in
          HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(UI.saved).frame(width: 14)
            VStack(alignment: .leading, spacing: 1) {
              Text(verbatim: e.title.isEmpty ? "Finished without a checklist" : e.title + (e.more > 0 ? " and \(e.more) more" : ""))
                .font(.system(size: 12)).foregroundStyle(e.title.isEmpty ? UI.dim : .white).lineLimit(1)
              Text(verbatim: e.name + (e.done > 0 ? " · " + (e.total.map { "\(e.done) of \($0) steps" } ?? "\(e.done) steps") : ""))
                .font(UI.note).foregroundStyle(UI.dim).lineLimit(1)
            }
            Spacer(minLength: 6)
            Text(Self.when(e.at, m.now, short: m.flag("12-hour"))).font(UI.note).foregroundStyle(UI.dim).monospacedDigit().fixedSize()
          }.accessibilityElement(children: .combine)
        }
        if list.count > Self.few { Button(all ? "Show less" : "Show \(list.count - Self.few) more") { all.toggle() }.buttonStyle(Press(.link)).font(.system(size: 12)) }
      }.frame(maxWidth: .infinity, alignment: .leading).tile()
    }
  }
}
// On Home: how much is left, if a session is at work on a list.
struct ClaudeLabel: View {
  @EnvironmentObject var m: Model
  @ObservedObject var claude: ClaudeStore
  var body: some View { Text(claude.left(AITool(m)) ?? AITool(m).rawValue) }
}

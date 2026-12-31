import AppKit
import SwiftUI

// What Claude Code or Codex sent, checked and turned into plain values. Everything here is untrusted text.
struct ClaudeEvent {
  let name: String
  let session: String
  let folder: String
  let app: String
  let agent: String
  let agentID: String
  let fields: [String: Any]
  let ai: AITool
  init?(_ data: Data, app: String = "", ai: AITool = .claude) {
    guard let all = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
      let name = all["hook_event_name"] as? String, ClaudeSetup.events(ai).contains(where: { $0.name == name }),
      let id = all["session_id"] as? String, !id.isEmpty, id.utf8.count <= 200
    else { return nil }
    self.name = name
    self.ai = ai
    session = id
    folder = all["cwd"] as? String ?? ""
    agent = all["agent_id"] == nil ? "" : all["agent_type"] as? String ?? "helper"
    agentID = all["agent_id"] as? String ?? ""
    self.app = appName(app) == nil ? "" : app
    fields = all
  }
  func text(_ key: String) -> String { fields[key] as? String ?? "" }
  var tool: String { text("tool_name") }
  var input: [String: Any] { fields["tool_input"] as? [String: Any] ?? [:] }
  var project: String { plain(folder.isEmpty ? ai.rawValue : (folder as NSString).lastPathComponent) }
}
// The app a session runs in, if macOS told the hook. Only ever an app that is running right now.
func appName(_ id: String) -> String? {
  guard !id.isEmpty, id.count <= 200,
    id.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || ".-_".contains($0)) })
  else { return nil }
  return NSRunningApplication.runningApplications(withBundleIdentifier: id).first?.localizedName
}
// Makes characters visible that could hide or reorder what a command really says.
func plain(_ s: String) -> String {
  var out = String.UnicodeScalarView()
  for u in s.replacingOccurrences(of: "\r\n", with: "\n").unicodeScalars {
    switch u.properties.generalCategory {
    case .control where u == "\n" || u == "\t": out.append(u)
    case .control, .format, .lineSeparator, .paragraphSeparator, .privateUse, .surrogate, .unassigned:
      out.append(contentsOf: String(format: "⟨U+%04X⟩", u.value).unicodeScalars)
    case .spaceSeparator where u != " ":
      out.append(contentsOf: String(format: "⟨U+%04X⟩", u.value).unicodeScalars)
    default: out.append(u)
    }
  }
  return String(out)
}
func oneLine(_ s: String, _ most: Int = 90) -> String {
  let line = plain(s).split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
  return line.count > most ? line.prefix(most - 1) + "…" : line
}

struct ClaudeRequest: Identifiable {
  struct Part: Equatable {
    let name: String
    let text: String
  }
  let id = UUID()
  let session: String
  let project: String
  let folder: String
  let app: String
  let tool: String
  let agent: String
  let parts: [Part]
  let reply: ClaudeLink.Reply
  let title: String
  // To notice when it was answered in Claude instead.
  var source: ClaudeEvent?
  var ai: AITool { source?.ai ?? .claude }
  var lines: Int { Self.rows(parts) }
  // Rows on the card, not line breaks: one long line wraps out of sight just as well.
  // shortcut: assumes about 50 characters a row, measure the text if the card's width changes.
  static func rows(_ parts: [Part]) -> Int {
    parts.reduce(0) { sum, p in p.text.split(separator: "\n", omittingEmptySubsequences: false).reduce(sum) { $0 + 1 + $1.count / 50 } }
  }

  static let first = ["command", "file_path", "notebook_path", "path", "url", "query", "pattern"]
  static let names = [
    "command": "Command", "file_path": "File", "notebook_path": "Notebook", "path": "Path",
    "url": "Address", "query": "Search", "pattern": "Pattern", "description": "Reason given",
    "old_string": "Replace", "new_string": "With", "content": "New content",
  ]
  // Every field Claude sent is listed, so nothing about a request stays out of sight.
  static func parts(_ input: [String: Any]) -> [Part] {
    let order = first + ["description", "old_string", "new_string", "content"]
    let keys = order.filter { input[$0] != nil } + input.keys.filter { !order.contains($0) }.sorted()
    return keys.map { key in
      let value = input[key]!
      var text = value as? String
      if text == nil,
        let d = try? JSONSerialization.data(
          withJSONObject: value, options: [.prettyPrinted, .fragmentsAllowed, .sortedKeys, .withoutEscapingSlashes])
      {
        text = String(decoding: d, as: UTF8.self)
      }
      return Part(name: names[key] ?? plain(key), text: plain(text ?? "Can't be shown"))
    }
  }
}

struct ClaudeSession: Identifiable {
  enum State: String {
    case ready = "Ready"
    case working = "Working"
    case needsYou = "Needs you"
    case finished = "Finished"
    case ended = "Ended"
  }
  let id: String
  var project: String
  var state = State.ready
  var updated = Date()
  // The session's own name, if it has one.
  var title = ""
  // The name of the checklist Claude keeps in a project chat. While that one runs, it is the list.
  var heading = ""
  // Claude's checklist in its own order, and whether that is all of it.
  var steps = [ClaudeStep]()
  var whole = false
  // Finished since the last time it was written down.
  var fresh = [String]()
  // A permission request reached Orbit since the last time Claude moved on.
  var asked = false
  // Whose it is, by name. Empty when nobody knows.
  var ai = AITool.claude.rawValue
}

// Requests, and what is known of each session: its checklist, and whether it works, waits or is done.
// Kept in memory only, and gone when Orbit quits. Only the short list of what was finished stays, in
// ClaudeLedger.
final class ClaudeStore: ObservableObject {
  @Published private(set) var requests = [ClaudeRequest]()
  @Published private(set) var sessions = [ClaudeSession]()
  @Published private(set) var listening = false
  // The request on screen and when it appeared. Clicks right after that don't count.
  var shown: (id: UUID, at: Date)?
  // The card that shows it.
  var holder: UUID?
  var current: ClaudeRequest? { requests.first }
  var changed: () -> Void = {}
  let ledger = ClaudeLedger()
  let checklist = ChecklistKeeper()
  // The session that worked last and still has steps to go.
  func left(_ ai: AITool) -> String? {
    sessions.filter { $0.ai == ai.rawValue && [.working, .needsYou].contains($0.state) && $0.short != nil }.max { $0.updated < $1.updated }?.short
  }
  // What the page shows of the sessions: only real checklists that aren't finished.
  func lists(_ ai: AITool) -> [ClaudeSession] {
    sessions.filter { $0.ai == ai.rawValue && $0.state != .ended && $0.left > 0 }.sorted { $0.updated > $1.updated }
  }
  private var link: ClaudeLink?
  // Sessions waiting for something only Claude's own window can take, and what it is.
  private var waiting = [String: String]()
  static let pause = 0.8
  static let most = 20

  func listen(_ url: URL = ClaudeLink.standard) {
    link?.stop()
    let link = ClaudeLink(url) { [weak self] message, reply in
      DispatchQueue.main.async {
        guard let self else { return reply.end() }
        self.receive(message, reply)
      }
    }
    listening = link.start()
    self.link = link
  }
  // Waiting hooks get no decision, so Claude's own prompts stay in charge.
  func stop() {
    link?.stop()
    link = nil
    listening = false
    requests.forEach { $0.reply.finish(nil) }
    requests = []
  }
  func receive(_ message: ClaudeLink.Message, _ reply: ClaudeLink.Reply) {
    let ai: AITool = [.codexEvent, .codexAsk].contains(message.kind) ? .codex : .claude
    switch message.kind {
    case .event, .codexEvent:
      reply.finish(nil)
      if let e = ClaudeEvent(message.data, app: message.app, ai: ai), e.name != "PermissionRequest" { note(e) }
    case .ask, .codexAsk:
      guard let e = ClaudeEvent(message.data, app: message.app, ai: ai), e.name == "PermissionRequest",
        !e.tool.isEmpty
      else { return reply.end() }
      ask(e, reply)
    }
  }
  // These need an answer in words, which only Claude's own window can take.
  static let questions = [
    "AskUserQuestion": "Claude has a question", "ExitPlanMode": "Claude has a plan ready", "request_user_input": "Codex has a question",
  ]
  private func ask(_ e: ClaudeEvent, _ reply: ClaudeLink.Reply) {
    update(e) {
      $0.state = .needsYou
      $0.asked = true
    }
    if let title = Self.questions[e.tool] {
      reply.finish(nil)
      tell(e, title)
      return
    }
    guard requests.count < Self.most else { return reply.end() }
    let r = ClaudeRequest(
      session: e.session, project: e.project, folder: plain(e.folder), app: e.app,
      tool: Self.name(e.tool), agent: plain(e.agent), parts: ClaudeRequest.parts(e.input),
      reply: reply, title: e.ai.rawValue + " needs your OK", source: e)
    requests.append(r)
    reply.onGone(.main) { [weak self] in self?.drop(r.id) }
    changed()
    // He asks it himself.
    guard !host.pip.asking else { return }
    host.m.messages.post(
      Message(
        kind: .needs, text: "\(e.ai.rawValue) needs your OK: \(oneLine(e.project, 40))", short: e.ai.rawValue + " needs your OK",
        page: "Claude", session: Self.asking(e.session), ai: e.ai, asks: true))
  }
  private func tell(_ e: ClaudeEvent, _ title: String, _ detail: String = "") {
    guard waiting[e.session] != title else { return }
    waiting[e.session] = title
    host.m.messages.post(
      Message(
        kind: .needs, text: "\(title): \(oneLine(e.project, 40))" + (detail.isEmpty ? "" : "\n" + oneLine(detail)),
        short: title, page: "Claude", app: e.app, session: e.session, ai: e.ai))
  }
  private func moveOn(_ session: String) {
    guard waiting.removeValue(forKey: session) != nil else { return }
    host.m.messages.settle(session)
  }
  // Answering in Claude doesn't always stop the hook, so its next steps show what was settled.
  private func settle(_ e: ClaudeEvent) {
    let over = requests.filter { r in
      guard let s = r.source, s.session == e.session, s.agentID == e.agentID else { return false }
      switch e.name {
      case "PostToolUse", "PostToolUseFailure":
        return s.tool == e.tool && NSDictionary(dictionary: s.input).isEqual(to: e.input)
      case "PostToolBatch", "Stop", "StopFailure", "Interrupt", "UserPromptSubmit": return true
      default: return false
      }
    }
    guard !over.isEmpty else { return }
    over.forEach { $0.reply.finish(nil) }
    requests.removeAll { r in over.contains { $0.id == r.id } }
    answered(e.session)
    changed()
  }
  // Requests on the island are told apart from what waits in Claude's own window.
  private static func asking(_ session: String) -> String { "request " + session }
  private func answered(_ session: String) {
    if !requests.contains(where: { $0.session == session }) { host.m.messages.settle(Self.asking(session)) }
  }
  private func drop(_ id: UUID) {
    guard let gone = requests.first(where: { $0.id == id }) else { return }
    requests.removeAll { $0.id == id }
    answered(gone.session)
    changed()
  }

  // MARK: Answers. Called from a click on the card and nowhere else.
  var ready: Bool {
    guard let shown, shown.id == current?.id else { return false }
    return Date().timeIntervalSince(shown.at) >= Self.pause
  }
  func answer(_ id: UUID, allow: Bool) {
    guard let r = current, r.id == id, ready else { return }
    let sent = r.reply.finish(Array((allow ? "a" : "d").utf8))
    if !sent { host.m.notify(r.ai.rawValue + " had already moved on.") }
    if sent {
      edit(r.session) { $0.state = .working }
    }
    drop(id)
  }
  // No decision. Claude keeps asking in its own window.
  func dismiss() {
    guard let r = current else { return }
    r.reply.finish(nil)
    drop(r.id)
  }

  // MARK: Progress
  private func edit(_ id: String, _ change: (inout ClaudeSession) -> Void) {
    guard let i = sessions.firstIndex(where: { $0.id == id }) else { return }
    change(&sessions[i])
    sessions[i].updated = Date()
  }
  private func update(_ e: ClaudeEvent, _ change: (inout ClaudeSession) -> Void) {
    if !sessions.contains(where: { $0.id == e.session }) {
      var s = ClaudeSession(id: e.session, project: e.project)
      s.ai = e.ai.rawValue
      sessions.insert(s, at: 0)
      if sessions.count > Self.most {
        let old = sessions.lastIndex { [.ended, .finished].contains($0.state) }
        sessions.remove(at: old ?? sessions.count - 1)
      }
    }
    edit(e.session, change)
  }
  private func note(_ e: ClaudeEvent) {
    settle(e)
    // Claude moved on, so what it was waiting for has been answered. Its helpers work side by side
    // with it, so their steps don't count.
    if !["Notification", "TaskCreated", "TaskCompleted"].contains(e.name) && e.agent.isEmpty {
      moveOn(e.session)
    }
    let before = sessions.first { $0.id == e.session }?.state
    update(e) { s in
      let waiting = requests.contains { $0.session == e.session } || waiting[e.session] != nil
      switch e.name {
      case "SessionStart":
        s.state = .ready
        if ["startup", "clear"].contains(e.text("source")) {
          s.steps = []
          s.whole = true
        }
        if !e.text("session_title").isEmpty { s.title = oneLine(e.text("session_title"), 60) }
      case "UserPromptSubmit":
        if e.agent.isEmpty { s.turnPage() }
        s.state = .working
        s.asked = false
      case "PreToolUse":
        s.state = waiting ? .needsYou : .working
        s.asked = false
      case "PostToolUse", "PostToolUseFailure", "PostToolBatch":
        s.state = waiting ? .needsYou : .working
        s.asked = false
        s.follow(e)
      case "TaskCreated", "TaskCompleted": s.follow(e)
      case "Notification":
        switch e.text("notification_type") {
        case "permission_prompt", "agent_needs_input", "elicitation_dialog", "elicitation_url_dialog":
          s.state = .needsYou
        default: break
        }
      case "Stop":
        let background = e.fields["background_tasks"] as? [Any] ?? []
        s.state = background.isEmpty ? .finished : .working
      case "StopFailure":
        s.state = .needsYou
      case "Interrupt":
        s.state = .finished
      case "SessionEnd":
        s.state = .ended
      default: break
      }
    }
    if e.name == "Notification",
      let s = sessions.first(where: { $0.id == e.session }), !s.asked, s.state == .needsYou,
      !requests.contains(where: { $0.session == e.session })
    {
      tell(e, e.ai.rawValue + " needs you", e.text("message"))
    }
    let after = sessions.first { $0.id == e.session }?.state
    if e.name == "Stop", e.agent.isEmpty, after == .finished, before != .finished {
      let left = sessions.first { $0.id == e.session }?.short
      if let s = sessions.first(where: { $0.id == e.session }) { ledger.add(s) }
      edit(e.session) { $0.fresh = [] }
      // With steps left it only stopped, and that must not sound like success.
      let name = e.ai.rawValue
      host.m.messages.post(
        Message(
          kind: left == nil ? .claude : .task, text: left.map { "\(name) stopped with \($0)" } ?? "\(name) finished: " + oneLine(e.project, 40),
          short: left == nil ? name + " finished" : name + " stopped", page: "Claude", app: e.app, session: e.session, ai: e.ai))
    }
    if e.name == "StopFailure", e.agent.isEmpty { tell(e, e.ai.rawValue + " stopped with an error") }
    if e.name == "SessionEnd" {
      for r in requests where r.session == e.session { r.reply.finish(nil) }
      let before = requests.count
      requests.removeAll { $0.session == e.session }
      answered(e.session)
      if requests.count != before { changed() }
    }
  }
  static func name(_ tool: String) -> String {
    let known = [
      "Bash": "Run a command", "Write": "Write a file", "Edit": "Edit a file",
      "MultiEdit": "Edit a file", "NotebookEdit": "Edit a notebook", "Read": "Read a file",
      "WebFetch": "Open a web page", "WebSearch": "Search the web", "apply_patch": "Change files",
    ]
    if let k = known[tool] { return k }
    let a = tool.components(separatedBy: "__")
    if a.count >= 3 && a[0] == "mcp" {
      return "Use " + plain(a[2...].joined(separator: "__")) + " from " + plain(a[1])
    }
    return "Use " + plain(tool)
  }
}

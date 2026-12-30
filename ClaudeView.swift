import AppKit
import SwiftUI

// Asks for one permission. In the island, or on top of Home when that is open.
struct RequestCard: View {
  static let height: CGFloat = 300
  @EnvironmentObject var m: Model
  @ObservedObject var claude: ClaudeStore
  @State private var ready = false
  var body: some View {
    if let r = claude.current {
      card(r).id(r.id).onDisappear { if claude.shown?.id == r.id { claude.shown = nil } }
        .task(id: r.id) {
          ready = false
          claude.shown = (r.id, Date())
          try? await Task.sleep(for: .seconds(ClaudeStore.pause))
          if !Task.isCancelled { ready = true }
        }
    }
  }
  private func card(_ r: ClaudeRequest) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack(alignment: .top, spacing: 10) {
        Image(systemName: "sparkle").font(.system(size: 15, weight: .semibold))
          .frame(width: 30, height: 30).background(UI.fill, in: RoundedRectangle(cornerRadius: 8))
        VStack(alignment: .leading, spacing: 2) {
          Text(verbatim: r.title).font(.system(size: 15, weight: .semibold))
          Text(verbatim: [r.project, appName(r.app) ?? "", r.agent.isEmpty ? "" : "helper: " + r.agent]
            .filter { !$0.isEmpty }.joined(separator: " · "))
            .font(.system(size: 12)).foregroundStyle(UI.dim).lineLimit(1).help(Text(verbatim: r.folder))
        }
        Spacer(minLength: 0)
        if claude.requests.count > 1 {
          Text("1 of \(claude.requests.count)").font(.system(size: 11, weight: .semibold))
            .monospacedDigit().padding(.horizontal, 8).frame(height: 20)
            .background(UI.fill, in: Capsule())
        }
      }
      HStack {
        Text(verbatim: r.tool).font(UI.heading).lineLimit(1)
        Spacer()
        if r.lines > 8 {
          Text("\(r.lines) lines, scroll to read all").font(UI.note).foregroundStyle(UI.warning)
        }
      }
      PlainText(parts: r.parts).frame(maxHeight: .infinity)
        .background(UI.field, in: RoundedRectangle(cornerRadius: UI.small))
        .clipShape(RoundedRectangle(cornerRadius: UI.small))
      HStack(spacing: UI.gap) {
        Button("Answer in " + r.ai.rawValue) { later(r) }
          .help("Orbit gives no answer, and \(r.ai.rawValue) asks you itself.")
        Spacer()
        RealClick("Deny", primary: false, ready: ready) { claude.answer(r.id, allow: false) }
        RealClick("Allow once", primary: true, ready: ready) { claude.answer(r.id, allow: true) }
      }
    }
  }
  private func later(_ r: ClaudeRequest) {
    claude.dismiss()
    if appName(r.app) != nil {
      NSRunningApplication.runningApplications(withBundleIdentifier: r.app).first?.activate()
    }
  }
}

// Long text that scrolls, can be selected, and is never read as formatting or links.
struct PlainText: NSViewRepresentable {
  let parts: [ClaudeRequest.Part]
  func makeNSView(context: Context) -> NSScrollView {
    let scroll = NSTextView.scrollableTextView()
    scroll.drawsBackground = false
    scroll.scrollerStyle = .legacy
    scroll.appearance = NSAppearance(named: .darkAqua)
    let text = scroll.documentView as! NSTextView
    text.isEditable = false
    text.isRichText = false
    text.drawsBackground = false
    text.isAutomaticLinkDetectionEnabled = false
    text.textContainerInset = NSSize(width: 6, height: 7)
    return scroll
  }
  func updateNSView(_ scroll: NSScrollView, context: Context) {
    let text = scroll.documentView as! NSTextView
    let new = Self.build(parts)
    guard text.textStorage?.isEqual(to: new) != true else { return }
    text.textStorage?.setAttributedString(new)
    text.scrollToBeginningOfDocument(nil)
  }
  static func build(_ parts: [ClaudeRequest.Part]) -> NSAttributedString {
    let out = NSMutableAttributedString()
    for (n, p) in parts.enumerated() {
      out.append(
        NSAttributedString(
          string: (n == 0 ? "" : "\n\n") + p.name + "\n",
          attributes: [
            .font: NSFont.systemFont(ofSize: 11, weight: .medium),
            .foregroundColor: NSColor(white: 1, alpha: 0.62),
          ]))
      out.append(
        NSAttributedString(
          string: p.text.isEmpty ? "(empty)" : p.text,
          attributes: [
            .font: NSFont.monospacedSystemFont(ofSize: 12, weight: .regular),
            .foregroundColor: NSColor.white,
          ]))
    }
    return out
  }
}

// Answers only to a physical click: no key, no script, no other program pressing it. The press and
// the release both have to land on it, and both after the short pause.
struct RealClick: View {
  let title: String
  let primary: Bool
  let ready: Bool
  let action: () -> Void
  @State private var hover = false
  @State private var pressed = false
  init(_ title: String, primary: Bool, ready: Bool, action: @escaping () -> Void) {
    self.title = title
    self.primary = primary
    self.ready = ready
    self.action = action
  }
  var body: some View {
    let kind: Press.Kind = primary ? .primary : .secondary
    Text(title).font(.system(size: 13, weight: .semibold)).padding(.horizontal, 16)
      .frame(height: 30)
      .foregroundStyle(Press.text(kind, hover: hover))
      .background(
        Press.background(kind, hover: hover, pressed: pressed),
        in: RoundedRectangle(cornerRadius: UI.small)
      )
      .opacity(ready ? 1 : 0.4)
      .overlay { Catcher(ready: ready, pressed: $pressed, action: action) }
      .onHover { hover = $0 && ready }
      .animation(UI.quick, value: hover).animation(UI.quick, value: ready)
      .accessibilityElement().accessibilityLabel(title + ". Needs a click.")
  }
  private struct Catcher: NSViewRepresentable {
    let ready: Bool
    @Binding var pressed: Bool
    let action: () -> Void
    func makeNSView(context: Context) -> ClickCatcher { ClickCatcher() }
    func updateNSView(_ v: ClickCatcher, context: Context) {
      v.ready = ready
      v.show = { pressed = $0 }
      v.action = action
    }
  }
}
final class ClickCatcher: NSView {
  var ready = false
  var show: (Bool) -> Void = { _ in }
  var action: () -> Void = {}
  private var armed = false
  // Clicks made by programs carry the number of the program that made them. The mouse has none.
  static func physical(_ e: NSEvent) -> Bool {
    guard let c = e.cgEvent else { return false }
    return c.getIntegerValueField(.eventSourceUnixProcessID) == 0
  }
  override var acceptsFirstResponder: Bool { false }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override func mouseDown(with event: NSEvent) {
    guard Self.physical(event) else {
      host.m.notify("Orbit only takes a click from your own mouse or trackpad.")
      return
    }
    armed = ready && host.motion == nil
    show(armed)
  }
  override func mouseUp(with event: NSEvent) {
    let go = armed && ready && Self.physical(event)
      && bounds.contains(convert(event.locationInWindow, from: nil))
    armed = false
    show(false)
    if go { action() }
  }
}

// The page of the chosen AI: its checklists and what it finished. The other one's work never shows here.
struct ClaudeView: View {
  @EnvironmentObject var m: Model
  @ObservedObject var claude: ClaudeStore
  @State var state = ClaudeSetup.State()
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: UI.pad) {
        AISwitch()
        AIWork(claude: claude, checklist: claude.checklist, ledger: claude.ledger, state: state)
        Text(AITool(m).limits).font(UI.note).foregroundStyle(UI.dim).fixedSize(horizontal: false, vertical: true)
      }.padding(.trailing, 4)
    }.onAppear {
      if state.data == nil { state = ClaudeSetup(AITool(m)).state() }
      claude.ledger.tidy()
    }.onChange(of: AITool(m)) { state = ClaudeSetup(AITool(m)).state() }
  }
}
struct AIWork: View {
  @EnvironmentObject var m: Model
  @ObservedObject var claude: ClaudeStore
  @ObservedObject var checklist: ChecklistKeeper
  @ObservedObject var ledger: ClaudeLedger
  let state: ClaudeSetup.State
  private var ai: AITool { AITool(m) }
  // The list from the file, if it is this AI's.
  static func list(_ k: ChecklistKeeper, _ ai: AITool) -> LocalList? { k.list.flatMap { $0.owner == ai ? $0 : nil } }
  var body: some View {
    let file = Self.list(checklist, ai), lists = claude.lists(ai)
    if state.connected { trouble } else { intro }
    if let file { StepCard(session: file.session(m.now), note: file.source, now: m.now) }
    ForEach(lists) { StepCard(session: $0, note: $0.title, now: m.now) }
    if state.connected, file == nil, lists.isEmpty, !ledger.entries.contains(where: { $0.owner == ai }) {
      EmptyNote(symbol: "sparkle", text: "Nothing from \(ai.full) yet. Its checklists and finished work show here.").frame(height: 90)
    }
    FinishedList(ledger: ledger)
  }
  private var intro: some View {
    VStack(alignment: .leading, spacing: UI.pad) {
      Text("See and answer \(ai.full) from the notch").font(UI.heading)
      line("hand.raised", "When \(ai.full) needs your OK, Orbit opens and you choose Deny or Allow once.")
      line("checklist", ai == .claude ? "See which steps are left and what is finished." : "See what is finished, and the steps when Codex keeps a plan.")
      Button("Connect") { host.openSettings("Your AI") }.buttonStyle(Press(.primary))
    }.frame(maxWidth: .infinity, alignment: .leading).tile()
  }
  private func line(_ symbol: String, _ text: String) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: 10) {
      Image(systemName: symbol).frame(width: 18)
      Text(text).fixedSize(horizontal: false, vertical: true)
    }
  }
  @ViewBuilder private var trouble: some View {
    if !claude.listening {
      Text("Orbit can't listen for \(ai.rawValue) right now. Quit and reopen Orbit.").foregroundStyle(UI.warning).tile()
    }
    if !state.current {
      HStack {
        Text("Orbit's connection to \(ai.rawValue) needs an update.").foregroundStyle(UI.warning)
        Spacer()
        Button("Update connection") { host.openSettings("Your AI") }
      }.tile()
    }
  }
}
// In Settings: which AI, and what Orbit keeps.
struct AISettings: View {
  @EnvironmentObject var m: Model
  @ObservedObject var claude: ClaudeStore
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      AISwitch()
      Text(AITool(m).does).font(UI.note).foregroundStyle(UI.dim).fixedSize(horizontal: false, vertical: true)
      ClaudeSettings(claude: claude, setup: ClaudeSetup(AITool(m))).id(AITool(m))
      Text("Both can be connected at once. The page shows one, and permission questions come from both. " + AITool.others)
        .font(UI.note).foregroundStyle(UI.dim).fixedSize(horizontal: false, vertical: true)
      Divider().overlay(UI.line)
      Toggle("Remember finished work", isOn: Binding(
        get: { m.flag("Keep finished") },
        set: {
          defaults.set($0, forKey: "Keep finished")
          if !$0 { claude.ledger.clear() }
          m.keyRevision += 1
        }))
      Text("Project names and short step titles of the last 7 days, at most 50, in a file only you can read. Never commands, files or replies. Turning this off also clears the list.")
        .font(UI.note).foregroundStyle(UI.dim).fixedSize(horizontal: false, vertical: true)
    }
  }
}
// The connection to one of them.
struct ClaudeSettings: View {
  static let trust = "Codex ignores new hooks until you trust them: type /hooks in the Codex command line, or open Settings, then Hooks, in its app."
  @EnvironmentObject var m: Model
  @ObservedObject var claude: ClaudeStore
  @State var setup = ClaudeSetup()
  @State var state = ClaudeSetup.State()
  @State var review: String?
  @State private var trouble = ""
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      if let review {
        reviewing(review)
      } else if state.connected {
        HStack {
          VStack(alignment: .leading, spacing: 2) {
            Text("Connected")
            Text("Through " + setup.ai.file).font(UI.note).foregroundStyle(UI.dim)
          }
          Spacer()
          if !state.current { Button("Update connection") { look() }.buttonStyle(Press(.primary)) }
          Button("Disconnect") {
            do {
              try setup.disconnect()
              trouble = ""
              m.notify("Removed Orbit's entries. The rest of the file is unchanged.")
            } catch { trouble = error.localizedDescription }
            state = setup.state()
          }
        }
      } else {
        Text((setup.ai == .claude ? "Shows Claude Code sessions on this Mac: the Claude app's Code tab, a terminal and VS Code." : "Shows Codex sessions on this Mac: the ChatGPT app and the command line.") + " Next you see exactly what will be added. Nothing changes before you agree.")
          .font(UI.note).foregroundStyle(UI.dim).fixedSize(horizontal: false, vertical: true)
        Button("Connect " + setup.ai.rawValue) { look() }.buttonStyle(Press(.primary))
        if let t = state.trouble { Text(t).font(UI.note).foregroundStyle(UI.danger) }
      }
      if !trouble.isEmpty {
        Text(trouble).font(UI.note).foregroundStyle(UI.danger).fixedSize(horizontal: false, vertical: true)
      }
      if setup.ai == .codex, state.connected { Text(Self.trust).font(UI.note).foregroundStyle(UI.warning).fixedSize(horizontal: false, vertical: true) }
    }.onAppear { if state.data == nil { state = setup.state() } }
  }
  private func look() {
    trouble = ""
    state = setup.state()
    do { review = try setup.preview(state.data) } catch { trouble = error.localizedDescription }
  }
  private func reviewing(_ text: String) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      Text("This is added to " + setup.ai.file).font(UI.heading)
      PlainText(parts: [.init(name: "Added", text: text)]).frame(height: 150)
        .background(UI.field, in: RoundedRectangle(cornerRadius: UI.small))
        .clipShape(RoundedRectangle(cornerRadius: UI.small))
      Text(
        state.data == nil
          ? "The file doesn't exist yet, so Orbit creates it."
          : "Your own settings and hooks stay. The file is backed up beside it first, and its lines may be put in a new order."
      ).font(UI.note).foregroundStyle(UI.dim).fixedSize(horizontal: false, vertical: true)
      if state.hooksOff {
        Text("Your settings turn all hooks off (disableAllHooks), so this has no effect until you change that.")
          .font(UI.note).foregroundStyle(UI.warning)
      }
      HStack {
        Button("Cancel") {
          review = nil
          trouble = ""
        }
        Spacer()
        Button("Add and connect") {
          do {
            let backup = try setup.connect(seen: state.data)
            trouble = ""
            review = nil
            state = setup.state()
            m.notify(backup.map { "Connected. Backup: " + $0 } ?? "Connected. Start a new \(setup.ai.rawValue) session.")
          } catch {
            trouble = error.localizedDescription
            state = setup.state()
            review = try? setup.preview(state.data)
          }
        }.buttonStyle(Press(.primary))
      }
    }
  }
}
func ago(_ d: Date, _ now: Date) -> String {
  let s = Int(now.timeIntervalSince(d))
  return s < 60 ? "just now" : s < 3600 ? "\(s / 60) min ago" : s < 86400 ? "\(s / 3600) h ago" : "over a day ago"
}

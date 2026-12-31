// A question of an AI, asked by the character, and the checklist Claude shows in a project chat.
let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
let suite = "local.OrbitAskTest"
defaults.removePersistentDomain(forName: suite)
for k in ["Hover", "Music enabled"] { defaults.set(false, forKey: k) }
defaults.set(true, forKey: AITool.asked)
do { let c = Calendar.current.dateComponents([.hour, .minute], from: Date()), t = c.hour! * 60 + c.minute!; for (k, d) in [("Camp from", 600), ("Sleep from", 700), ("Wake at", 800)] { defaults.set((t + d) % 1440, forKey: k) } }
let m = host.m, c = m.claude, files = FileManager.default
let temp = URL(fileURLWithPath: "/tmp/orbit-ask-" + UUID().uuidString.prefix(8)), socketURL = temp.appendingPathComponent("private/socket")
try! files.createDirectory(at: temp, withIntermediateDirectories: true)
func rest(_ s: Double) { RunLoop.main.run(until: Date().addingTimeInterval(s)) }
func spin(_ most: Double = 4, line: UInt = #line, until done: () -> Bool) { let end = Date().addingTimeInterval(most); while !done() { precondition(Date() < end, "timed out", line: line); rest(0.005) } }
final class Run {
  let p = Process(), out = Pipe()
  init(_ kind: String, _ o: [String: Any]) {
    let pipe = Pipe()
    p.executableURL = URL(fileURLWithPath: ProcessInfo.processInfo.environment["ORBIT_HOOK"]!)
    p.arguments = [kind, socketURL.path]; p.standardInput = pipe; p.standardOutput = out
    try! p.run()
    pipe.fileHandleForWriting.write(try! JSONSerialization.data(withJSONObject: o)); try! pipe.fileHandleForWriting.close()
  }
  func answer(line: UInt = #line) -> String {
    spin(line: line) { !p.isRunning }
    let s = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    return s.contains("\"allow\"") ? "allow" : s.contains("\"deny\"") ? "deny" : s
  }
}
func event(_ name: String, _ more: [String: Any] = [:], _ id: String = "a") -> [String: Any] { ["hook_event_name": name, "session_id": id, "cwd": "/Users/x/Project " + id].merging(more) { $1 } }
func ask(_ command: String, _ id: String = "a") -> Run { Run("ask", event("PermissionRequest", ["tool_name": "Bash", "tool_input": ["command": command]], id)) }
c.listen(socketURL)
c.changed = { host.showRequests() }

if PipKeeper.screen != nil {
  host.window = Panel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
  let view = NSHostingView(rootView: Root().environmentObject(m)); view.sizingOptions = []; host.window.contentView = view
  host.status = NSStatusBar.system.statusItem(withLength: 0); host.status.isVisible = false; host.layout()
  let k = host.pip, front = NSWorkspace.shared.frontmostApplication?.processIdentifier, idle = host.window.frame
  k.list = { [] }; k.playing = { false }
  var now = 1000.0
  func run(_ s: Double) { for _ in 0..<Int(s / 0.05) { now += 0.05; k.tick(now, pointer: NSPoint(x: 300, y: 300)) } }
  func appear(line: UInt = #line) { var t = 0.0; while !k.card.visible { run(0.05); t += 0.05; precondition(t < 9, "no card", line: line) } }
  run(5)

  // MARK: He asks, and the island stays shut
  let one = ask("rm -r build")
  spin { c.current != nil }
  precondition(k.asking && !m.expanded && m.messages.current == nil && m.messages.queue.isEmpty)
  appear()
  let w = k.card.window!
  rest(0.1)
  precondition(w.isVisible && !w.canBecomeKey && !w.canBecomeMain && !w.ignoresMouseEvents && k.card.view!.acceptsFirstMouse(for: nil))
  precondition(w.collectionBehavior.contains([.canJoinAllSpaces, .fullScreenAuxiliary]) && w.level.rawValue > host.window.level.rawValue)
  precondition(w.frame.minX <= k.brain.x! && w.frame.maxX >= k.brain.x! && PipKeeper.screen!.frame.contains(w.frame) && k.bubble.window?.isVisible != true)
  // A click right after it appeared doesn't count, and time alone answers nothing.
  precondition(!c.ready); c.answer(c.current!.id, allow: true); precondition(c.current != nil && one.p.isRunning)
  run(120); rest(0.9)
  precondition(c.ready && one.p.isRunning && c.current != nil && w.isVisible && k.brain.speaking && host.window.frame == idle)
  precondition(NSWorkspace.shared.frontmostApplication?.processIdentifier == front && NSApp.keyWindow == nil)
  func shot(_ name: String) { if let d = ProcessInfo.processInfo.environment["ASK_SHOTS"] { let v = k.card.view!, b = v.bitmapImageRepForCachingDisplay(in: v.bounds)!; v.cacheDisplay(in: v.bounds, to: b); try! b.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: d + "/ask-" + name + ".png")) } }
  shot("short")

  // MARK: One by one, each with its own wait
  let two = ask((1...60).map { "echo line \($0)" }.joined(separator: "\n"), "b"), first = c.current!.id
  spin { c.requests.count == 2 }
  run(0.2); precondition(c.current!.id == first && k.asking)
  c.answer(first, allow: true); precondition(one.answer() == "allow" && c.requests.count == 1 && k.asking)
  run(0.2); rest(0.1); precondition(k.card.visible && !c.ready); c.answer(c.current!.id, allow: true); precondition(two.p.isRunning)
  // A long one says how long it is, and opens up.
  let low = w.frame.height; shot("long")
  func views(_ v: NSView) -> [NSView] { [v] + v.subviews.flatMap(views) }
  let text = views(k.card.view!).compactMap { $0 as? NSTextView }[0].string
  precondition(text.contains("echo line 60") && text.contains("echo line 1\n"))
  k.card.view!.rootView.grow(); run(0.2); rest(0.1); precondition(w.frame.height > low + 200 && PipKeeper.screen!.frame.contains(w.frame)); shot("tall")
  rest(0.9); c.answer(c.current!.id, allow: false); precondition(two.answer() == "deny" && c.current == nil && !k.asking && !k.card.visible && !w.isVisible)
  run(3); precondition(!k.brain.errand && !m.expanded)

  // MARK: Settled elsewhere, or Claude went away
  let three = ask("make"); spin { c.current != nil }; appear()
  _ = Run("event", event("PostToolUse", ["tool_name": "Bash", "tool_input": ["command": "make"]])); spin { c.current == nil }
  precondition(c.current == nil && !k.card.visible && three.answer() == "")
  let four = ask("make"); spin { c.current != nil }; appear(); four.p.terminate(); spin { c.current == nil }; precondition(!k.card.visible && !m.expanded)
  run(3)

  // MARK: Hidden details stay hidden until they are asked for
  defaults.set(true, forKey: "Hide details")
  let five = ask("secret thing"); spin { c.current != nil }; appear(); rest(0.1)
  precondition(views(k.card.view!).allSatisfy { !($0 is NSTextView) } && k.card.view!.rootView.covered); shot("covered")
  k.card.view!.rootView.uncover(); run(0.2); rest(0.1); precondition(!k.card.view!.rootView.covered && views(k.card.view!).contains { $0 is NSTextView })
  defaults.removeObject(forKey: "Hide details"); c.dismiss(); precondition(five.answer() == ""); run(3)

  // MARK: Without him the island asks
  func atIsland(_ why: String) { let r = ask("ls"); spin { c.current != nil }; precondition(!k.asking && m.island && m.expanded, why); c.dismiss(); precondition(r.answer() == ""); spin { !m.expanded && host.motion == nil }; run(4) }
  defaults.set(false, forKey: "Pip"); run(8); atIsland("off"); defaults.set(true, forKey: "Pip"); run(10)
  k.locked = true; run(0.2); atIsland("locked"); k.locked = false; run(5)
  // Sent away while he asks: it moves to the island, unanswered.
  let six = ask("ls"); spin { c.current != nil }; appear(); defaults.set(false, forKey: "Pip"); run(1)
  precondition(!k.asking && !k.card.visible && m.island && c.current != nil && six.p.isRunning); c.dismiss(); _ = six.answer(); spin { !m.expanded && host.motion == nil }
  defaults.set(true, forKey: "Pip"); run(10)
  // No room for him anywhere.
  k.list = { (0..<49).map { [kCGWindowBounds as String: ["X": $0 * 30, "Y": 0, "Width": 40, "Height": 33] as NSDictionary, kCGWindowLayer as String: 25, kCGWindowOwnerPID as String: Int32(9), kCGWindowAlpha as String: 1.0] } }
  run(3); let seven = ask("ls"); spin { c.current != nil }; run(8); precondition(!k.asking && m.island && c.current != nil); c.dismiss(); _ = seven.answer(); spin { !m.expanded && host.motion == nil }
  k.list = { [] }; run(5)
  // Opening the island oneself shows it there, once.
  let eight = ask("ls"); spin { c.current != nil }; appear(); host.show(true, false, island: true); run(0.2); rest(1); precondition(!k.card.visible && m.island && c.ready)
  c.answer(c.current!.id, allow: false); precondition(eight.answer() == "deny"); host.show(false); spin { host.motion == nil }
  k.strip.hide(); host.window.orderOut(nil)
  print("He asks in his own bubble, one at a time, only a late enough answer counts, and the island takes over without him")
}

// MARK: The checklist of a project chat, word for word
func chat(_ s: String, _ id: String) -> Run { Run("event", event("PostToolUse", ["tool_name": ClaudeStep.chat, "tool_input": ["session_id": "@parent", "live_status": "update", "message": s], "tool_response": "Checklist shown"], id)) }
func of(_ id: String) -> ClaudeSession? { c.sessions.first { $0.id == id } }
var slowest = 0.0
func timed(_ r: () -> Run, line: UInt = #line, _ done: () -> Bool) { let t = Date(); let x = r(); spin(line: line, until: done); slowest = max(slowest, Date().timeIntervalSince(t)); spin { !x.p.isRunning } }
timed({ chat("Add features\n\n✱ First\n○ Second\n○ Third", "p") }) { of("p")?.steps.count == 3 }
precondition(of("p")!.heading == "Add features" && of("p")!.progress == "0 of 3 done, 3 left" && of("p")!.steps.map(\.title) == ["First", "Second", "Third"] && of("p")!.steps[0].state == .now)
// Another one side by side, with Claude's own task tools.
func task(_ tool: String, _ input: [String: Any], _ answer: [String: Any] = ["success": true]) -> Run { Run("event", event("PostToolUse", ["tool_name": tool, "tool_input": input, "tool_response": answer], "q")) }
_ = Run("event", event("SessionStart", ["source": "startup"], "q")); spin { of("q") != nil }
for (i, s) in ["One", "Two", "Three"].enumerated() { timed({ task("TaskCreate", ["subject": s], ["task": ["id": "\(i + 1)", "subject": s]]) }) { of("q")!.steps.count == i + 1 } }
timed({ task("TaskUpdate", ["taskId": "1", "status": "completed"]) }) { of("q")!.done == 1 }
timed({ task("TaskUpdate", ["taskId": "2", "subject": "Two, renamed"]) }) { of("q")!.steps[1].title == "Two, renamed" }
timed({ task("TaskUpdate", ["taskId": "3", "status": "deleted"]) }) { of("q")!.steps.count == 2 }
precondition(of("q")!.progress == "1 of 2 done, 1 left" && of("p")!.steps.count == 3 && c.lists(.claude).count == 2)
// Added, renamed, finished and removed in the chat's list.
timed({ chat("Add features\n\n**✓ First**\n✱ Second, renamed\n○ Third\n○ Fourth", "p") }) { of("p")!.steps.count == 4 }
precondition(of("p")!.progress == "1 of 4 done, 3 left" && of("p")!.steps[1].title == "Second, renamed" && of("p")!.steps[0].title == "First")
timed({ chat("Add features\n\n✓ First\n✱ Second, renamed", "p") }) { of("p")!.steps.count == 2 }
// Its other messages, broken lists and helpers change nothing, and task tools don't add to it.
_ = Run("event", event("PostToolUse", ["tool_name": ClaudeStep.chat, "tool_input": ["message": "Hello\n\n○ no"], "tool_response": ""], "p"))
_ = chat("Only a title", "p"); _ = chat("Title\n\nnot a step", "p")
_ = Run("event", event("PostToolUse", ["tool_name": "TaskCreate", "tool_input": ["subject": "Extra"], "tool_response": ["task": ["id": "9", "subject": "Extra"]]], "p"))
rest(0.6); precondition(of("p")!.progress == "1 of 2 done, 1 left" && of("p")!.heading == "Add features")
if let d = ProcessInfo.processInfo.environment["ASK_SHOTS"] {
  host.m.tab = "Claude"; host.m.expanded = true
  let h = NSHostingView(rootView: Root().environmentObject(host.m).frame(width: 738, height: 450)); h.frame = NSRect(x: 0, y: 0, width: 738, height: 450)
  let w = NSWindow(contentRect: h.frame, styleMask: [.borderless], backing: .buffered, defer: false); w.contentView = h; w.setFrameOrigin(NSPoint(x: -4000, y: -4000)); w.orderFrontRegardless(); rest(0.6)
  let b = h.bitmapImageRepForCachingDisplay(in: h.bounds)!; h.cacheDisplay(in: h.bounds, to: b); try! b.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: d + "/ask-page.png")); w.orderOut(nil); host.m.expanded = false
}
timed({ chat("Add features\n\n✓ First\n✓ Second, renamed", "p") }) { of("p")!.left == 0 }
precondition(c.lists(.claude).map(\.id) == ["q"])
print("Checklists of two sessions follow every change, the slowest after \(Int(slowest * 1000)) ms")
c.stop(); defaults.removePersistentDomain(forName: suite); try? files.removeItem(at: temp)

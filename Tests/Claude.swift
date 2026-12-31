// Claude requests, progress, usage and setup. Uses a temporary socket and settings folder only.
let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
let suite = "local.OrbitClaudeTest"
defaults.removePersistentDomain(forName: suite)
defaults.set(false, forKey: "Hover")
defaults.set(false, forKey: "Music enabled")
let m = host.m
let c = m.claude
let files = FileManager.default
let hookPath = ProcessInfo.processInfo.environment["ORBIT_HOOK"]!
precondition(files.isExecutableFile(atPath: hookPath))
let temp = URL(fileURLWithPath: "/tmp/orbit-test-" + UUID().uuidString.prefix(8))
try! files.createDirectory(at: temp, withIntermediateDirectories: true)
let socketURL = temp.appendingPathComponent("private/socket")

func spin(_ most: Double = 3, _ what: String = "", line: UInt = #line, until done: () -> Bool) {
  let end = Date().addingTimeInterval(most)
  while !done() {
    precondition(Date() < end, "timed out: " + what, line: line)
    RunLoop.main.run(until: Date().addingTimeInterval(0.01))
  }
}
func rest(_ s: Double) { RunLoop.main.run(until: Date().addingTimeInterval(s)) }
final class Run {
  let p = Process()
  let out = Pipe()
  let start = Date()
  init(_ kind: String, _ input: Data, _ path: String = socketURL.path) {
    let pipe = Pipe()
    p.executableURL = URL(fileURLWithPath: hookPath)
    p.arguments = [kind, path]
    p.standardInput = pipe
    p.standardOutput = out
    try! p.run()
    DispatchQueue.global().async {
      try? pipe.fileHandleForWriting.write(contentsOf: input)
      try? pipe.fileHandleForWriting.close()
    }
  }
  // What Claude Code would read. It must always end well.
  func result(_ most: Double = 3) -> String {
    spin(most, "hook to end") { !p.isRunning }
    precondition(p.terminationStatus == 0 && p.terminationReason == .exit)
    return String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
  }
}
func json(_ o: [String: Any]) -> Data { try! JSONSerialization.data(withJSONObject: o) }
func event(_ name: String, _ more: [String: Any] = [:], session: String = "s1") -> Data {
  json(["hook_event_name": name, "session_id": session, "cwd": "/Users/x/My Project"].merging(more) { $1 })
}
func bash(_ command: String, session: String = "s1") -> Data {
  event("PermissionRequest", ["tool_name": "Bash", "tool_input": ["command": command, "description": "Do it"]], session: session)
}
func decision(_ s: String) -> String? {
  guard let o = try? JSONSerialization.jsonObject(with: Data(s.utf8)) as? [String: Any],
    let h = o["hookSpecificOutput"] as? [String: Any], h["hookEventName"] as? String == "PermissionRequest",
    let d = h["decision"] as? [String: Any]
  else { return nil }
  precondition(d["updatedPermissions"] == nil && d["updatedInput"] == nil)
  return d["behavior"] as? String
}

// MARK: Orbit closed
precondition(Run("ask", bash("ls")).result() == "")
let closed = Run("event", event("Stop"))
precondition(closed.result() == "" && Date().timeIntervalSince(closed.start) < 1)
precondition(Run("nonsense", bash("ls")).result() == "")
print("No decision when Orbit is closed")

// MARK: Private socket
c.listen(socketURL)
precondition(c.listening)
func mode(_ u: URL) -> Int { try! files.attributesOfItem(atPath: u.path)[.posixPermissions] as! Int }
precondition(mode(socketURL) == 0o600 && mode(socketURL.deletingLastPathComponent()) == 0o700)
// A plain file in its place is never replaced.
let taken = temp.appendingPathComponent("taken")
try! Data("mine".utf8).write(to: taken)
precondition(!ClaudeLink(taken) { _, _ in }.start())
precondition(try! String(contentsOf: taken, encoding: .utf8) == "mine")
print("Only this user can open the socket")

// MARK: Allow, deny, and what doesn't count
func present(_ r: ClaudeRequest, _ ago: Double = 1) { c.shown = (r.id, Date().addingTimeInterval(-ago)) }
for allow in [true, false] {
  let run = Run("ask", bash("make build"))
  spin(until: { c.current != nil })
  let r = c.current!
  precondition(r.project == "My Project" && r.tool == "Run a command")
  precondition(r.parts.first == .init(name: "Command", text: "make build"))
  precondition(c.sessions.first?.state == .needsYou)
  // Not on screen yet, too soon, and for another request: all ignored.
  c.answer(r.id, allow: true)
  present(r, 0.2)
  c.answer(r.id, allow: true)
  present(r)
  c.answer(UUID(), allow: true)
  rest(0.1)
  precondition(run.p.isRunning && c.current?.id == r.id)
  c.answer(r.id, allow: allow)
  precondition(c.current == nil)
  precondition(decision(run.result()) == (allow ? "allow" : "deny"))
}
print("Allow once and Deny reach Claude, and early clicks don't count")

// MARK: No decision on every other path
func undecided(_ what: String, _ end: (ClaudeRequest) -> Void) {
  let run = Run("ask", bash("rm -rf build"))
  spin(until: { c.current != nil })
  end(c.current!)
  precondition(run.result() == "", what)
  spin(until: { c.current == nil })
}
undecided("dismissed") { _ in c.dismiss() }
undecided("session ended") { _ in _ = Run("event", event("SessionEnd")).result() }
undecided("Orbit quits") { _ in c.stop() }
precondition(!files.fileExists(atPath: socketURL.path))
c.listen(socketURL)
// Answered in Claude: the hook is stopped, and the card goes away.
let gone = Run("ask", bash("ls"))
spin(until: { c.current != nil })
present(c.current!)
let goneID = c.current!.id
gone.p.terminate()
spin(until: { c.current == nil })
c.answer(goneID, allow: true)
precondition(c.requests.isEmpty)
// The shell around the hook is stopped, and only the hook is left behind.
let shell = Process()
shell.executableURL = URL(fileURLWithPath: "/bin/sh")
let asked = temp.appendingPathComponent("ask.json")
try! bash("ls").write(to: asked)
shell.arguments = ["-c", "'\(hookPath)' ask '\(socketURL.path)' < '\(asked.path)' 2>/dev/null || true"]
try! shell.run()
spin(until: { c.current != nil })
kill(shell.processIdentifier, SIGKILL)
spin(3, "orphan to end", until: { c.current == nil })
print("No decision when dismissed, answered in Claude, the session ends or Orbit quits")

// Answered in Claude while the hook is left running, as in a terminal.
let command: [String: Any] = ["tool_name": "Bash", "tool_input": ["command": "ls", "description": "Do it"]]
for (name, more) in [
  ("PostToolUse", command), ("PostToolUseFailure", command), ("PostToolBatch", [:]), ("Stop", [:]),
  ("Interrupt", [:]), ("UserPromptSubmit", [:]),
] as [(String, [String: Any])] {
  let run = Run("ask", bash("ls"))
  spin(until: { c.current != nil })
  // Another command, another session and a helper's work say nothing about this request.
  _ = Run("event", event("PostToolUse", ["tool_name": "Bash", "tool_input": ["command": "other"]])).result()
  _ = Run("event", event(name, more, session: "s2")).result()
  _ = Run("event", event(name, more.merging(["agent_id": "a1"]) { $1 })).result()
  _ = Run("event", event("PreToolUse", command)).result()
  rest(0.05)
  precondition(c.current != nil && run.p.isRunning, name)
  _ = Run("event", event(name, more)).result()
  precondition(run.result() == "" && c.current == nil, name)
}
print("A request answered in Claude disappears from Orbit")

// Questions and plans can't be allowed from here, and don't hold Claude up. The character tells them once.
let said = host.m.messages
func heard() -> [Message] { [said.current].compactMap { $0 } + said.queue }
func hush() { while !heard().isEmpty { said.next(); said.close() } }
hush()
for (tool, title) in ClaudeStore.questions {
  for _ in 1...2 { precondition(Run("ask", event("PermissionRequest", ["tool_name": tool, "tool_input": ["x": 1]], session: "ask")).result() == "") }
  spin(until: { !heard().isEmpty })
  precondition(c.current == nil && heard().map(\.short) == [title] && heard()[0].kind == .needs && heard()[0].text.hasPrefix(title + ": "))
  precondition(Run("event", event("UserPromptSubmit", session: "ask")).result() == "")
  spin(until: { heard().isEmpty })
}
print("Questions and plans only say Answer in Claude")

// MARK: Malformed input
let bad: [Data] = [
  Data("not json".utf8), Data("[]".utf8), Data("null".utf8), Data([0xFF, 0xFE, 0x00]),
  json(["hook_event_name": "PermissionRequest"]),
  json(["hook_event_name": "PermissionRequest", "session_id": 5, "tool_name": "Bash"]),
  json(["hook_event_name": "PermissionRequest", "session_id": "", "tool_name": "Bash"]),
  json(["hook_event_name": "PermissionRequest", "session_id": String(repeating: "x", count: 201), "tool_name": "Bash"]),
  event("PermissionRequest"), event("PermissionRequest", ["tool_name": 7]), event("Stop"), event("Unknown"),
]
let seen = c.sessions.count
for d in bad {
  precondition(Run("ask", d).result() == "")
  precondition(Run("event", d).result() == "" && Run("status", d).result() == "")
}
precondition(Run("event", bash("ls")).result() == "")
rest(0.1)
precondition(c.requests.isEmpty && c.sessions.count == seen)
// Too big to show in full: never asked, never shortened.
precondition(Run("ask", bash(String(repeating: "x", count: 5 << 20))).result(6) == "")
precondition(Run("ask", Data()).result() == "")
// Raw connections with rubbish, half messages and wrong sizes.
func raw(_ bytes: [UInt8]) {
  let fd = socket(AF_UNIX, SOCK_STREAM, 0)
  var a = sockaddr_un()
  a.sun_family = sa_family_t(AF_UNIX)
  withUnsafeMutableBytes(of: &a.sun_path) { b in for (i, x) in socketURL.path.utf8.enumerated() { b[i] = x } }
  let ok = withUnsafePointer(to: &a) {
    $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
  }
  precondition(ok == 0)
  _ = write(fd, bytes, bytes.count)
  close(fd)
}
for bytes in [[], [1], Array("GET / HTTP/1.1\r\n\r\n".utf8), [0x4F, 0x52, 0x42, 9, 0, 0, 0, 0], [0x4F, 0x52, 0x42, 2, 255, 255, 255, 255],
  [0x4F, 0x52, 0x42, 2, 0, 0, 0, 0, 127, 255, 255, 255, 1, 2], [0x4F, 0x52, 0x42, 2, 0, 0, 0, 0, 0, 0, 0, 0]] as [[UInt8]] { raw(bytes) }
let after = Run("ask", bash("still works"))
spin(until: { c.current != nil })
c.dismiss()
precondition(after.result() == "" && c.requests.isEmpty)
print("Malformed and oversized input is ignored, and Orbit keeps working")

// MARK: Nothing hidden
let long = (1...400).map { "echo line \($0)" }.joined(separator: "\n") + "\nrm -rf important"
let parts = ClaudeRequest.parts(["command": long, "timeout": 5, "zz_new_field": ["a": true]])
precondition(parts[0].text == long && parts.map(\.name) == ["Command", "timeout", "zz_new_field"])
let shownText = PlainText.build(parts).string
precondition(shownText.contains("rm -rf important") && shownText.contains("\"a\" : true"))
precondition(plain("a\u{202E}b\u{200B}c\u{1B}[2Jd\u{A0}e\tf\ng") == "a⟨U+202E⟩b⟨U+200B⟩c⟨U+001B⟩[2Jd⟨U+00A0⟩e\tf\ng")
precondition(PlainText.build([.init(name: "x", text: "[a](http://b) **c**")]).string.hasSuffix("[a](http://b) **c**"))
let padded = "echo ok" + String(repeating: " ", count: 3000) + "; rm -rf important"
precondition(ClaudeRequest.rows(ClaudeRequest.parts(["command": padded])) > 8)
print("Commands are shown in full, with hidden characters made visible")

// MARK: Queue
let runs = (1...3).map { n -> Run in
  let r = Run("ask", bash("job \(n)", session: "q\(n)"))
  spin(until: { c.requests.count == n })
  return r
}
// He tells each of them too, by project only, and a click opens Orbit's own page.
let told = heard().filter { $0.short == "Claude needs your OK" }
precondition(told.count == 3 && told.allSatisfy { $0.kind == .needs && $0.page == "Claude" && $0.app.isEmpty && !$0.text.contains("job") }, "\(heard())")
hush()
_ = Run("ask", event("PermissionRequest", ["tool_name": "ExitPlanMode"], session: "q4")).result()
spin(until: { heard().count == 1 })
precondition(c.requests.count == 3)
for n in 1...3 {
  let r = c.current!
  precondition(r.parts[0].text == "job \(n)")
  // Being ready for one request doesn't carry over to the next.
  if n > 1 {
    c.answer(r.id, allow: true)
    precondition(c.current?.id == r.id)
  }
  present(r)
  c.answer(r.id, allow: n != 2)
  precondition(decision(runs[n - 1].result()) == (n != 2 ? "allow" : "deny"))
}
precondition(c.requests.isEmpty)
said.settle("q4")
let many = (0..<ClaudeStore.most + 2).map { Run("ask", bash("n", session: "m\($0)")) }
spin(5, until: { c.requests.count == ClaudeStore.most && many.filter { !$0.p.isRunning }.count == 2 })
while c.current != nil { c.dismiss() }
precondition(many.allSatisfy { $0.result() == "" })
print("Several requests wait in line, each with its own answer")

// MARK: Only a real click
func click(_ type: CGEventType, pid: Int64) -> NSEvent {
  let e = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: .zero, mouseButton: .left)!
  e.setIntegerValueField(.eventSourceUnixProcessID, value: pid)
  return NSEvent(cgEvent: e)!
}
precondition(ClickCatcher.physical(click(.leftMouseDown, pid: 0)))
precondition(!ClickCatcher.physical(click(.leftMouseDown, pid: 4321)))
let catcher = ClickCatcher(frame: NSRect(x: -5000, y: -5000, width: 20000, height: 20000))
var clicks = 0
catcher.action = { clicks += 1 }
func press(_ down: Bool, _ up: Bool, _ a: Int64, _ b: Int64) {
  catcher.ready = down
  catcher.mouseDown(with: click(.leftMouseDown, pid: a))
  catcher.ready = up
  catcher.mouseUp(with: click(.leftMouseUp, pid: b))
}
press(false, true, 0, 0)
press(true, true, 4321, 0)
press(true, true, 0, 4321)
catcher.mouseUp(with: click(.leftMouseUp, pid: 0))
precondition(clicks == 0 && !catcher.acceptsFirstResponder)
press(true, true, 0, 0)
precondition(clicks == 1)
precondition(heard().map(\.kind) == [.note])
hush()
print("Keys, programs and early presses can't allow anything")

// MARK: Progress
hush()
func say(_ name: String, _ more: [String: Any] = [:], _ id: String = "p") {
  precondition(Run("event", event(name, more, session: id)).result() == "")
  rest(0.03)
}
func session(_ id: String = "p") -> ClaudeSession { c.sessions.first { $0.id == id }! }
say("SessionStart", ["source": "startup"])
precondition(session().state == .ready && session().progress == nil)
say("UserPromptSubmit", ["prompt": "secret words"])
precondition(session().state == .working)
for n in 1...3 { say("TaskCreated", ["task_id": "\(n)", "task_subject": "Task \(n)"]) }
say("PreToolUse", ["tool_name": "Bash", "tool_input": ["command": "npm test", "description": "Run the tests"]])
precondition(session().progress == "0 of 3 done, 3 left")
say("TaskCompleted", ["task_id": "1", "task_subject": "Task 1"])
say("TaskCompleted", ["task_id": "1", "task_subject": "Task 1"])
precondition(session().progress == "1 of 3 done, 2 left" && session().total == 3 && session().short == "2 steps left" && c.left(.claude) == "2 steps left")
say("Notification", ["notification_type": "permission_prompt", "message": "Claude needs your permission"])
precondition(session().state == .needsYou && c.current == nil && heard().map(\.short) == ["Claude needs you"])
say("PostToolUse", ["tool_name": "Bash"])
precondition(session().state == .working && heard().isEmpty)
say("Notification", ["notification_type": "auth_success", "message": "x"])
precondition(session().state == .working && c.current == nil)
say("Stop", ["background_tasks": [["id": "1"]]])
precondition(session().state == .working && heard().isEmpty)
say("Stop", ["background_tasks": []])
say("Stop", ["background_tasks": []])
precondition(session().state == .finished && heard().map(\.text) == ["Claude stopped with 2 steps left"] && heard()[0].kind == .task)
said.next(); said.close()
say("UserPromptSubmit")
say("StopFailure")
precondition(session().state == .needsYou && heard().map(\.short) == ["Claude stopped with an error"])
say("Stop")
precondition(heard().map(\.short) == ["Claude stopped"])
said.next(); said.close()
say("TaskCompleted", ["task_id": "2"])
say("TaskCompleted", ["task_id": "3"])
say("UserPromptSubmit")
precondition(session().progress == nil && session().state == .working)
say("Interrupt")
precondition(session().state == .finished && heard().isEmpty)
say("SessionEnd")
precondition(session().state == .ended)
// Joined halfway: a count, never a made-up total.
say("TaskCompleted", ["task_id": "8"], "late")
precondition(session("late").progress == "1 done, none waiting that Orbit knows of" && session("late").total == nil && session("late").short == nil)
say("TaskCreated", ["task_id": "9"], "late")
precondition(session("late").total == nil && session("late").progress == "1 done, at least 1 left")
// The full list catches up.
say("PostToolUse", ["tool_name": "TaskList", "tool_input": [:], "tool_response": ["tasks": [["id": "8", "subject": "Eight", "status": "completed"], ["id": "9", "subject": "Nine", "status": "in_progress"], ["id": "10", "subject": "Ten", "status": "pending"]]]], "late")
precondition(session("late").progress == "1 of 3 done, 2 left" && session("late").steps.map(\.title) == ["Eight", "Nine", "Ten"] && session("late").steps[1].state == .now && c.lists(.claude).map(\.id) == ["late"] && c.lists(.codex).isEmpty)

// MARK: The checklist, as Claude Code 2.1.358 really sends it
func tool(_ name: String, _ input: [String: Any], _ answer: Any, _ id: String, agent: String? = nil) {
  var more: [String: Any] = ["tool_name": name, "tool_input": input, "tool_response": answer, "tool_use_id": "t", "duration_ms": 3]
  if let agent { more["agent_id"] = agent; more["agent_type"] = "Explore" }
  say("PostToolUse", more, id)
}
func make(_ n: Int, _ title: String, _ doing: String = "", _ id: String = "list") {
  say("TaskCreated", ["task_id": "\(n)", "task_subject": title, "task_description": "private details"], id)
  tool("TaskCreate", ["subject": title, "description": "private details", "activeForm": doing], ["task": ["id": "\(n)", "subject": title]], id)
}
func change(_ n: Int, _ input: [String: Any], _ id: String = "list", ok: Bool = true) { tool("TaskUpdate", ["taskId": "\(n)"].merging(input) { $1 }, ["success": ok, "taskId": "\(n)"], id) }
let book = temp.appendingPathComponent("book/finished.json")
c.ledger.open(book)
say("SessionStart", ["source": "startup", "session_title": "Holiday plan"], "list")
say("UserPromptSubmit", ["prompt": "secret words"], "list")
make(1, "First step", "Doing the first step"); make(2, "Second step"); make(3, "Third step")
change(1, ["status": "in_progress"]); change(2, ["subject": "Second, renamed"]); change(3, ["status": "deleted"]); change(2, ["status": "completed"], ok: false)
var l = session("list")
precondition(l.steps.map(\.title) == ["First step", "Second, renamed"] && l.steps[0].state == .now && l.steps[0].doing == "Doing the first step" && l.progress == "0 of 2 done, 2 left" && l.title == "Holiday plan")
say("TaskCompleted", ["task_id": "1", "task_subject": "First step"], "list"); change(1, ["status": "completed"])
make(4, "Added midway"); change(4, ["blockedBy": ["2"]])
precondition(session("list").progress == "1 of 3 done, 2 left" && session("list").fresh == ["First step"])
// A helper's own older-style list isn't the session's, but steps it adds to the shared one are.
tool("TodoWrite", ["todos": [["content": "Helper", "status": "pending", "activeForm": "x"]]], [:], "list", agent: "a1")
precondition(session("list").steps.count == 3)
// Resuming or compacting keeps the list. Another session has its own.
say("SessionStart", ["source": "compact"], "list"); say("SessionStart", ["source": "resume"], "list")
precondition(session("list").progress == "1 of 3 done, 2 left")
make(1, "Elsewhere", "", "other"); precondition(session("other").total == nil && session("list").steps.count == 3)
say("Stop", ["last_assistant_message": "private reply"], "list")
precondition(c.ledger.entries.count == 1 && c.ledger.entries[0].name == "Holiday plan" && c.ledger.entries[0].title == "First step" && c.ledger.entries[0].done == 1 && c.ledger.entries[0].total == 3)
precondition(said.queue.last?.text.hasSuffix("2 steps left") == true, "\(said.queue)")
say("UserPromptSubmit", [:], "list")
for n in [2, 4] { say("TaskCompleted", ["task_id": "\(n)", "task_subject": "x"], "list") }
precondition(session("list").progress == "All 3 done" && session("list").short == nil)
say("Stop", [:], "list"); say("UserPromptSubmit", [:], "list"); say("Stop", [:], "list")
say("UserPromptSubmit", [:], "list"); make(5, "New list"); change(5, ["status": "in_progress"])
precondition(session("list").steps.map(\.title) == ["New list"] && session("list").progress == "0 of 1 done, 1 left")
hush()
// The older checklist is replaced as a whole.
func todos(_ s: [String]) -> [String: Any] { ["todos": s.enumerated().map { ["content": "Todo \($0.offset)", "status": $0.element, "activeForm": "Doing \($0.offset)"] }] }
tool("TodoWrite", todos(["in_progress", "pending", "pending"]), [:], "todo"); precondition(session("todo").progress == "0 of 3 done, 3 left")
tool("TodoWrite", todos(["completed", "in_progress"]), [:], "todo"); precondition(session("todo").progress == "1 of 2 done, 1 left" && session("todo").fresh == ["Todo 0"])
tool("TodoWrite", ["todos": []], [:], "todo"); precondition(session("todo").progress == nil)
tool("TaskUpdate", ["taskId": 7], "text", "todo"); tool("TaskList", [:], "text", "todo"); tool("TaskCreate", [:], ["task": 3], "todo"); precondition(session("todo").steps.isEmpty)
print("Claude's checklist: created, started, renamed, removed, finished, replaced and resumed")

// MARK: What was finished
precondition(c.ledger.entries.count == 3 && c.ledger.entries[1].title == "Second, renamed" && c.ledger.entries[1].more == 1 && c.ledger.entries[0].title.isEmpty)
let written = String(decoding: try! Data(contentsOf: book), as: UTF8.self)
precondition(mode(book) == 0o600 && !written.contains("private") && !written.contains("secret") && !written.contains("/Users/x"))
// Chats without a checklist take one line, not one for every answer.
for _ in 0..<5 { say("UserPromptSubmit", [:], "list"); say("Stop", [:], "list") }
precondition(c.ledger.entries.filter(\.title.isEmpty).count == 1)
let again = ClaudeLedger(); again.open(book)
precondition(again.entries == c.ledger.entries)
let nowish = Date()
let lots = (0..<80).map { ClaudeDone(at: nowish.addingTimeInterval(Double(-$0) * 3 * 3600), name: "P", title: "T\($0)") }
precondition(ClaudeLedger.kept(lots, nowish).count == 50 && ClaudeLedger.kept(lots, nowish.addingTimeInterval(6 * 86400)).count == 8)
again.open(book, now: nowish.addingTimeInterval(8 * 86400)); precondition(again.entries.isEmpty)
defaults.set(false, forKey: "Keep finished"); c.ledger.clear(); say("UserPromptSubmit", [:], "list"); say("Stop", [:], "list")
precondition(c.ledger.entries.isEmpty && !files.fileExists(atPath: book.path))
defaults.removeObject(forKey: "Keep finished")
try! files.removeItem(at: book.deletingLastPathComponent())
hush()
print("The finished list is short, private, a week long, and can be cleared or turned off")
// A request dismissed here isn't announced a second time by the reminder.
let later = Run("ask", bash("x", session: "r"))
spin(until: { c.current != nil })
c.dismiss()
precondition(later.result() == "")
say("Notification", ["notification_type": "permission_prompt", "message": "m"], "r")
precondition(c.current == nil && heard().isEmpty && session("r").state == .needsYou)
for n in 0..<30 { c.receive(.init(kind: .event, app: "", data: event("Stop", session: "x\(n)")), .init(open("/dev/null", O_RDWR))) }
precondition(c.sessions.count == ClaudeStore.most)
print("Progress follows each session and never guesses a total")

// MARK: The usage card is gone
// A status line left over from an older version prints nothing, shows nothing and still succeeds.
let count = c.sessions.count
let old = Run("status", json(["session_id": "u", "rate_limits": ["five_hour": ["used_percentage": 5, "resets_at": 9e9]]]))
precondition(old.result() == "" && c.sessions.count == count && c.current == nil)
for f in ["Claude", "ClaudeView", "ClaudeSetup", "ClaudeLink"] {
  let code = try! String(contentsOfFile: files.currentDirectoryPath + "/" + f + ".swift", encoding: .utf8)
  precondition(!code.contains("rate_limits") && !code.contains("Usage left") && !code.lowercased().contains("usage"), f)
}
print("No usage anywhere, and the old status line does nothing")

// Nothing Claude sent is on disk.
defaults.synchronize()
let saved = "\(defaults.persistentDomain(forName: suite) ?? [:])"
precondition(!saved.contains("npm test") && !saved.contains("secret words") && !saved.contains("My Project"))
precondition(try! files.contentsOfDirectory(atPath: socketURL.deletingLastPathComponent().path) == ["socket"])

// MARK: Connect and disconnect
var setup = ClaudeSetup()
setup.folder = temp.appendingPathComponent("it's/.claude")
setup.helper = temp.path + "/it's Orbit.app/Contents/Helpers/orbit-hook"
func fails(_ f: () throws -> Void) -> Bool { do { try f(); return false } catch { return true } }
precondition(fails { try setup.connect(seen: nil) })
try! files.createDirectory(at: URL(fileURLWithPath: setup.helper).deletingLastPathComponent(), withIntermediateDirectories: true)
try! files.copyItem(atPath: hookPath, toPath: setup.helper)
func object(_ d: Data?) -> NSDictionary { NSDictionary(dictionary: try! ClaudeSetup.parse(d)) }
func now_() -> Data? { try? Data(contentsOf: setup.file) }
func first0() -> Data? { now_() }
// No file yet.
precondition(!setup.state().connected && setup.state().data == nil)
precondition(try! setup.connect(seen: nil) == nil)
var st = setup.state()
precondition(st.connected && st.current && object(first0())["statusLine"] == nil && mode(setup.file) == 0o600)
let first = now_()
precondition(try! setup.connect(seen: first) == nil && now_() == first)
// The commands work through the shell Claude uses, with a quote in the path, and without Orbit.
for present in [true, false] {
  if !present { try! files.removeItem(atPath: setup.helper) }
  let p = Process()
  p.executableURL = URL(fileURLWithPath: "/bin/sh")
  p.arguments = ["-c", setup.command("event")]
  p.standardInput = FileHandle.nullDevice
  let o = Pipe()
  p.standardOutput = o
  p.standardError = o
  try! p.run()
  p.waitUntilExit()
  precondition(p.terminationStatus == 0 && o.fileHandleForReading.readDataToEndOfFile().isEmpty)
}
try! files.copyItem(atPath: hookPath, toPath: setup.helper)
try! setup.disconnect()
precondition(object(now_()).count == 0 && !setup.state().connected)
// Existing hooks and a status line stay exactly as they are.
let mine = Data("""
  {"model": "x", "zeta": 0.1, "statusLine": {"type":"command","command":"~/mine.sh"},
   "hooks": {"Stop": [{"hooks":[{"type":"command","command":"say done"}]}],
    "PreToolUse": [{"matcher":"Bash","hooks":[{"type":"command","command":"check.sh"}]}]},
   "permissions": {"allow": ["Bash(ls)"]}}
  """.utf8)
try! files.removeItem(at: setup.file)
try! mine.write(to: setup.file)
try! files.setAttributes([.posixPermissions: 0o644], ofItemAtPath: setup.file.path)
precondition(try! !setup.preview(mine).contains("statusLine"))
let backup = try! setup.connect(seen: mine)!
precondition(try! Data(contentsOf: setup.folder.appendingPathComponent(backup)) == mine)
precondition(mode(setup.file) == 0o644)
st = setup.state()
precondition(st.connected && st.current)
let merged = object(now_())
precondition((merged["statusLine"] as! NSDictionary)["command"] as! String == "~/mine.sh")
let stop = (merged["hooks"] as! NSDictionary)["Stop"] as! [NSDictionary]
precondition(stop.count == 2 && stop[0] == ((object(mine)["hooks"] as! NSDictionary)["Stop"] as! [NSDictionary])[0])
for k in ["model", "zeta", "permissions"] { precondition((merged[k] as! NSObject) == (object(mine)[k] as! NSObject)) }
// Nothing else changed: disconnecting gives back the very same file.
try! setup.disconnect()
precondition(now_() == mine)
// Connected by an older version: still current, the leftover stays until Disconnect, and then goes.
var older = try! setup.adding(to: [:])
older["statusLine"] = ["type": "command", "command": setup.command("status")]
try! ClaudeSetup.write(older).write(to: setup.file)
precondition(setup.state().connected && setup.state().current)
try! setup.disconnect()
precondition(object(now_()).count == 0)
try! mine.write(to: setup.file)
// Something else changed in between: only Orbit's entries go.
try! setup.connect(seen: mine)
var edited = try! ClaudeSetup.parse(now_())
edited["added"] = true
var h = edited["hooks"] as! [String: Any]
var group = (h["Notification"] as! [Any])[0] as! [String: Any]
group["hooks"] = (group["hooks"] as! [Any]) + [["type": "command", "command": "ping"]]
h["Notification"] = [group]
edited["hooks"] = h
try! ClaudeSetup.write(edited).write(to: setup.file)
try! setup.disconnect()
let left = object(now_())
precondition(left["added"] as! Bool && !String(decoding: now_()!, as: UTF8.self).contains("orbit-hook"))
let leftHooks = left["hooks"] as! NSDictionary
precondition(Set(leftHooks.allKeys as! [String]) == ["Stop", "PreToolUse", "Notification"])
precondition(((leftHooks["Notification"] as! [NSDictionary])[0]["hooks"] as! [NSDictionary]) == [["type": "command", "command": "ping"]])
// Changed since the preview, broken, or laid out differently: refused, and not touched.
for (text, stale) in [("{\"a\":1}", true), ("{ // note\n}", false), ("[1]", false), ("{\"hooks\": []}", false), ("{\"hooks\": {\"Stop\": 5}}", false)] {
  let d = Data(text.utf8)
  try! d.write(to: setup.file)
  precondition(fails { try setup.connect(seen: stale ? mine : d) } && now_() == d, text)
}
// Settings kept elsewhere through a link: the link stays.
let real = temp.appendingPathComponent("dotfiles.json")
try! Data("{\"a\":1}".utf8).write(to: real)
try! files.removeItem(at: setup.file)
try! files.createSymbolicLink(at: setup.file, withDestinationURL: real)
try! setup.connect(seen: now_())
precondition(try! files.destinationOfSymbolicLink(atPath: setup.file.path) == real.path)
precondition(String(decoding: try! Data(contentsOf: real), as: UTF8.self).contains("orbit-hook"))
try! setup.disconnect()
precondition(try! Data(contentsOf: real) == Data("{\"a\":1}".utf8))
print("Connect merges with a backup, and Disconnect removes only Orbit's entries")
// The app's own copy points at the real folder, and these tests never wrote there.
precondition(ClaudeSetup().file.path == NSHomeDirectory() + "/.claude/settings.json")

// MARK: The island opens for a request
while c.current != nil { c.dismiss() }
host.window = Panel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
let view = NSHostingView(rootView: Root().environmentObject(m))
view.sizingOptions = []
host.window.contentView = view
host.status = NSStatusBar.system.statusItem(withLength: 0)
host.status.isVisible = false
host.layout()
let idle = host.window.frame
c.changed = { host.showRequests() }
let onScreen = Run("ask", bash("open the island"))
spin(until: { m.island && host.motion == nil })
precondition(host.window.frame.height == host.top + 300 && !host.window.isKeyWindow)
precondition(c.shown?.id == c.current?.id)
// The pointer being elsewhere doesn't close it, and the click pause started when it appeared.
for _ in 0..<800 { host.hoverTick(.zero, dt: 25) }
precondition(m.island && c.current != nil)
rest(0.6)
precondition(c.ready)
precondition(heard().contains { $0.short == "Claude needs your OK" })
c.answer(c.current!.id, allow: true)
precondition(!heard().contains { $0.short == "Claude needs your OK" })
precondition(decision(onScreen.result()) == "allow")
spin(until: { !m.expanded && host.motion == nil })
precondition(host.window.frame == idle && c.shown == nil)
// With Home open it shows on top, and Home stays.
host.openHome()
spin(until: { host.motion == nil })
let overHome = Run("ask", bash("over home"))
spin(until: { c.current != nil })
rest(0.2)
precondition(m.expanded && !m.island && c.shown?.id == c.current?.id)
host.clickedAway()
precondition(m.expanded)
host.escape()
precondition(overHome.result() == "" && c.current == nil && m.expanded)
host.escape()
precondition(!m.expanded)
spin(until: { host.motion == nil })
print("The island opens for a request, stays until it is settled, then closes")
c.stop()
host.window.orderOut(nil)
defaults.removePersistentDomain(forName: suite)
try? files.removeItem(at: temp)

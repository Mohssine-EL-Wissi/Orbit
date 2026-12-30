// The choice between the AIs, Codex's hooks, the checklist from a file, and saving battery.
// Uses temporary folders and a temporary socket only.
let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
let suite = "local.OrbitAITest"
defaults.removePersistentDomain(forName: suite)
setbuf(stdout, nil)
defaults.set(false, forKey: "Hover"); defaults.set(false, forKey: "Music enabled")
let m = host.m, c = m.claude, files = FileManager.default
let hookPath = ProcessInfo.processInfo.environment["ORBIT_HOOK"]!
let temp = URL(fileURLWithPath: "/tmp/orbit-test-" + UUID().uuidString.prefix(8))
try! files.createDirectory(at: temp, withIntermediateDirectories: true)
defer { try? files.removeItem(at: temp) }
func rest(_ s: Double) { RunLoop.main.run(until: Date().addingTimeInterval(s)) }
func spin(_ most: Double = 4, line: UInt = #line, until done: () -> Bool) { let end = Date().addingTimeInterval(most); while !done() { precondition(Date() < end, "timed out", line: line); rest(0.01) } }
func mode(_ u: URL) -> Int { (try! files.attributesOfItem(atPath: u.path))[.posixPermissions] as! Int }

// MARK: The choice
ClaudeSetup.standard = temp.appendingPathComponent(".claude"); ClaudeSetup.codexFolder = temp.appendingPathComponent(".codex")
precondition(AITool(m) == .claude && m.title("Claude") == "Claude" && m.title("Notes") == "Notes" && Welcome.due(m) && AITool.likely() == .claude)
m.use(.codex); precondition(AITool(m) == .codex && m.title("Claude") == "Codex"); m.use(.claude)
defaults.set("Something", forKey: AITool.key); precondition(AITool(m) == .claude); m.use(.claude)
// What is there or connected is suggested. Nothing is ever connected by choosing.
try! files.createDirectory(at: ClaudeSetup.codexFolder, withIntermediateDirectories: true); precondition(AITool.likely() == .codex)
try! files.createDirectory(at: ClaudeSetup.standard, withIntermediateDirectories: true); precondition(AITool.likely() == .claude)
precondition(try! files.contentsOfDirectory(atPath: ClaudeSetup.codexFolder.path).isEmpty && files.contentsOfDirectory(atPath: ClaudeSetup.standard.path).isEmpty)
print("One AI is shown at a time, the page has its name, and choosing connects nothing")

// MARK: Codex's file
var setup = ClaudeSetup(.codex)
setup.helper = temp.path + "/it's Orbit.app/Contents/Helpers/orbit-hook"
try! files.createDirectory(at: URL(fileURLWithPath: setup.helper).deletingLastPathComponent(), withIntermediateDirectories: true)
try! files.copyItem(atPath: hookPath, toPath: setup.helper)
precondition(setup.file.lastPathComponent == "hooks.json" && setup.state().data == nil && !setup.state().connected)
precondition(try! setup.connect(seen: nil) == nil); precondition(setup.state().connected && setup.state().current && mode(setup.file) == 0o600)
let made = try! ClaudeSetup.parse(Data(contentsOf: setup.file)), hooks = made["hooks"] as! [String: [[String: Any]]]
precondition(Set(hooks.keys) == ["SessionStart", "UserPromptSubmit", "PreToolUse", "PermissionRequest", "PostToolUse", "Stop", "Interrupt", "SessionEnd"])
for (k, v) in hooks { let h = (v[0]["hooks"] as! [[String: Any]])[0]; precondition(h["type"] as! String == "command" && (h["command"] as! String).contains(k == "PermissionRequest" ? "codex-ask" : "codex-event") && (h["timeout"] as! Int) <= 120 && Set(h.keys) == ["type", "command", "timeout"]) }
try! setup.disconnect(); precondition(!setup.state().connected)
let mine = Data(#"{"hooks": {"Stop": [{"hooks": [{"type": "command", "command": "say done"}]}]}, "note": 1}"#.utf8)
try! mine.write(to: setup.file)
let backup = try! setup.connect(seen: mine)!
precondition(backup.hasPrefix("hooks.json.orbit-backup-")); precondition(try! Data(contentsOf: setup.folder.appendingPathComponent(backup)) == mine)
precondition(String(decoding: try! Data(contentsOf: setup.file), as: UTF8.self).contains("say done"))
// The other AI's file isn't touched, and each knows only its own.
precondition(!ClaudeSetup(.claude).state().connected && files.fileExists(atPath: ClaudeSetup(.claude).file.path) == false)
try! setup.disconnect(); precondition(try! Data(contentsOf: setup.file) == mine)
precondition(ClaudeSetup(.claude).events.map(\.name).contains("TaskCreated") && ClaudeSetup(.claude).command("event").hasSuffix("orbit-hook' event 2>/dev/null || true"))
print("Codex's file gets Orbit's entries with a backup, and gives them back")

// MARK: Codex through the real hook program. The events are as Codex 0.180 sent them.
let socketURL = temp.appendingPathComponent("s/socket")
c.listen(socketURL); precondition(c.listening)
c.ledger.open(temp.appendingPathComponent("finished.json"))
final class Run {
  let p = Process(), out = Pipe()
  init(_ kind: String, _ o: [String: Any]) {
    let i = Pipe(); p.executableURL = URL(fileURLWithPath: hookPath); p.arguments = [kind, socketURL.path]; p.standardInput = i; p.standardOutput = out
    try! p.run(); i.fileHandleForWriting.write(try! JSONSerialization.data(withJSONObject: o)); try! i.fileHandleForWriting.close()
  }
  func result() -> String { p.waitUntilExit(); return String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self) }
}
func codex(_ name: String, _ more: [String: Any] = [:], id: String = "01a2-x") -> [String: Any] {
  ["session_id": id, "turn_id": "t", "transcript_path": "/x/rollout.jsonl", "cwd": "/Users/x/Website", "hook_event_name": name, "model": "m", "permission_mode": "default"].merging(more) { $1 } }
func plan(_ s: [String]) -> [String: Any] { ["tool_name": "update_plan", "tool_input": ["plan": zip(["Read the page", "Fix the menu", "Check it"], s).map { ["step": $0, "status": $1] }], "tool_response": "Plan updated", "tool_use_id": "c"] }
for e in [codex("SessionStart", ["source": "startup"]), codex("UserPromptSubmit", ["prompt": "secret words"]), codex("PostToolUse", plan(["completed", "in_progress", "pending"]))] { precondition(Run("codex-event", e).result() == "") }
spin { c.sessions.first?.steps.count == 3 }
var s = c.sessions[0]
precondition(s.ai == "Codex" && s.project == "Website" && s.progress == "1 of 3 done, 2 left" && s.state == .working && c.left(.codex) == "2 steps left" && c.left(.claude) == nil)
// A question: only the card answers it, once, with exactly one of two answers.
for allow in [true, false] {
  let ask = Run("codex-ask", codex("PermissionRequest", ["tool_name": "Bash", "tool_input": ["command": "rm x", "description": "Because", "sandbox_permissions": "require_escalated"]]))
  spin { c.current != nil }
  let r = c.current!
  precondition(r.ai == .codex && r.title == "Codex needs your OK" && r.parts.map(\.name) == ["Command", "Reason given", "sandbox_permissions"] && ask.p.isRunning)
  c.shown = (r.id, Date()); c.answer(r.id, allow: allow); precondition(ask.p.isRunning && c.current != nil)
  c.shown = (r.id, Date().addingTimeInterval(-1)); c.answer(r.id, allow: allow)
  let o = try! JSONSerialization.jsonObject(with: Data(ask.result().utf8)) as! [String: [String: Any]], d = o["hookSpecificOutput"]!["decision"] as! [String: Any]
  precondition(d["behavior"] as! String == (allow ? "allow" : "deny") && Set(d.keys).isSubset(of: ["behavior", "message"]) && Set(o.keys) == ["hookSpecificOutput"])
}
// "Answer in Codex", Orbit going away, and nonsense give no answer at all.
let later = Run("codex-ask", codex("PermissionRequest", ["tool_name": "apply_patch", "tool_input": ["command": "*** Begin Patch"]])); spin { c.current != nil }; precondition(c.current!.tool == "Change files"); c.dismiss(); precondition(later.result() == "")
let gone = Run("codex-ask", codex("PermissionRequest", ["tool_name": "Bash", "tool_input": ["command": "ls"]])); spin { c.current != nil }; c.stop(); precondition(gone.result() == "" && c.current == nil); c.listen(socketURL)
for bad in [codex("TaskCreated", ["task_id": "1"]), codex("Stop"), ["a": 1]] { precondition(Run("codex-ask", bad).result() == "" && c.current == nil) }
// Finished work, under its own name. An event of one AI doesn't pass as the other's.
_ = Run("codex-event", codex("PostToolUse", plan(["completed", "completed", "completed"]))).result(); _ = Run("codex-event", codex("Stop", ["stop_hook_active": false, "last_assistant_message": "secret reply"])).result()
spin { c.sessions[0].state == .finished }
precondition(c.ledger.entries[0].ai == "Codex" && c.ledger.entries[0].total == 3 && (m.messages.queue + m.messages.missed).contains { $0.text.hasPrefix("Codex finished") || $0.parts.contains { $0.text.hasPrefix("Codex finished") } })
_ = Run("event", codex("SessionStart", ["source": "startup"], id: "claude-1")).result(); spin { c.sessions.contains { $0.id == "claude-1" } }
precondition(c.sessions.first { $0.id == "claude-1" }!.ai == "Claude")
let kept = String(decoding: try! Data(contentsOf: temp.appendingPathComponent("finished.json")), as: UTF8.self); precondition(!kept.contains("secret") && kept.contains("Codex"))
// Each page has only its own: sessions, lists, and what was finished.
precondition(c.lists(.claude).isEmpty && c.ledger.entries.allSatisfy { $0.owner == .codex })
func old(_ ai: String?) -> AITool? { ClaudeDone(at: Date(), name: "x", title: "y", ai: ai).owner }
precondition(old(nil) == .claude && old("Codex") == .codex && old("From the project chat") == .claude && old("") == nil && old("Somebody") == nil)
do { let l = ClaudeLedger(); l.open(temp.appendingPathComponent("two.json")); for (a, n) in [("Claude", "A"), ("Codex", "B"), ("", "C")] { var s = ClaudeSession(id: n, project: n); s.ai = a; l.add(s) }
  l.clear(.codex); precondition(Set(l.entries.map(\.name)) == ["A", "C"]); l.clear(.claude); precondition(l.entries.map(\.name) == ["C"]) }
// Older entries have no name in them and are Claude's.
let e0 = try! JSONDecoder().decode([ClaudeDone].self, from: Data(#"[{"id":"\#(UUID().uuidString)","at":1,"name":"x","title":"y","more":0,"done":1}]"#.utf8)); precondition(e0[0].ai == nil)
print("Codex reports sessions, plans and finished work, and only a click on the card answers it")

// MARK: The checklist from a file
let tool = URL(fileURLWithPath: files.currentDirectoryPath).appendingPathComponent("orbit-checklist").path
let source = ProcessInfo.processInfo.environment["ORBIT_CHECKLIST_TOOL"] ?? tool
let list = temp.appendingPathComponent("list/list.json"), k = c.checklist
var from = ["CLAUDECODE": "1"]
@discardableResult func helper(_ a: String...) -> Int32 { let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/python3"); p.arguments = ["-I", source] + a; p.environment = ["ORBIT_CHECKLIST": list.path].merging(from) { $1 }; p.standardError = FileHandle.nullDevice; p.standardOutput = FileHandle.nullDevice; try! p.run(); p.waitUntilExit(); return p.terminationStatus }
k.open(list); precondition(k.list == nil && mode(list.deletingLastPathComponent()) == 0o700)
precondition(helper("set", "Orbit project", "One", "Two", "Three", "Four", "Five") == 0 && mode(list) == 0o600)
spin { k.list?.steps.count == 5 }
precondition(k.list!.owner == .claude && AIWork.list(k, .claude) != nil && AIWork.list(k, .codex) == nil)
helper("done", "1"); helper("step", "2"); spin { k.list?.steps[1].state == .now }
s = k.list!.session(Date()); precondition(s.progress == "1 of 5 done, 4 left" && s.state == .working && s.title.isEmpty && s.project == "Orbit project")
precondition(k.list!.session(Date().addingTimeInterval(1801)).state == .ready)
// Nothing is read while nothing changes.
let reads = k.reads; rest(1); precondition(k.reads == reads)
// After a restart it is there again.
let again = ChecklistKeeper(); again.open(list); precondition(again.list == k.list); again.close()
for a in [["step", "9"], ["step", "x"], ["set", "T"], ["set", "T", String(repeating: "x", count: 121)], ["set", "T", "a\u{202E}b"], ["nonsense"]] { precondition(a.count == 1 ? helper(a[0]) != 0 : a.count == 2 ? helper(a[0], a[1]) != 0 : helper(a[0], a[1], a[2]) != 0, "\(a)") }
let good = k.list!
// Broken, oversized, foreign and odd files change nothing.
func o(_ change: (inout [String: Any]) -> Void) -> Data { var x: [String: Any] = ["id": "a-1", "title": "T", "source": "S", "updated": Date().timeIntervalSince1970, "steps": [["text": "x", "state": "current"]]]; change(&x); return try! JSONSerialization.data(withJSONObject: x) }
precondition(LocalList.read(o { _ in })!.owner == nil && LocalList.read(o { $0["source"] = "From the project chat" })!.owner == .claude && LocalList.read(o { $0["owner"] = "Codex"; $0["source"] = "From the project chat" })!.owner == .codex)
let bad: [Data] = [Data(), Data("{".utf8), Data("[]".utf8), o { $0["command"] = "ls" }, o { $0["title"] = "" }, o { $0["title"] = "a\nb" }, o { $0["title"] = "a\u{200B}b" }, o { $0["title"] = String(repeating: "x", count: 81) }, o { $0["title"] = 5 }, o { $0["owner"] = "Somebody" }, o { $0["owner"] = 1 },
  o { $0["updated"] = "now" }, o { $0["updated"] = Date().timeIntervalSince1970 + 9999 }, o { $0["steps"] = [Any]() }, o { $0["steps"] = Array(repeating: ["text": "x", "state": "done"], count: 41) }, o { $0["steps"] = [["text": "x", "state": "running"]] },
  o { $0["steps"] = [["text": "x", "state": "done", "url": "http://x"]] }, o { $0["id"] = "../x" }, o { $0["steps"] = [["text": String(repeating: "x", count: 40000), "state": "done"]] }, Data(repeating: 32, count: 40000)]
for (n, d) in bad.enumerated() { precondition(LocalList.read(d) == nil, "\(n)"); try! d.write(to: list); try! files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: list.path); k.look(); precondition(k.list == good, "\(n)") }
try! o { _ in }.write(to: list); try! files.setAttributes([.posixPermissions: 0o644], ofItemAtPath: list.path); k.look(); precondition(k.list == good)
try! files.moveItem(at: list, to: temp.appendingPathComponent("real.json")); try! files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: temp.appendingPathComponent("real.json").path)
try! files.createSymbolicLink(at: list, withDestinationURL: temp.appendingPathComponent("real.json")); k.look(); precondition(k.list == good); try! files.removeItem(at: list)
spin { k.list == nil }
// Once it is all done he says so, once, and it moves to the finished ones.
let before = c.ledger.entries.count; 
helper("set", "Orbit project", "One", "Two"); helper("done", "1"); spin { k.list?.steps[0].state == .done }; helper("done", "2"); spin { c.ledger.entries.count == before + 1 }
precondition(k.list == nil && c.ledger.entries[0].name == "Orbit project" && c.ledger.entries[0].total == 2 && c.ledger.entries[0].more == 1)
let told = { (m.messages.queue + m.messages.missed + (m.messages.current.map { [$0] } ?? [])).flatMap { $0.parts.isEmpty ? [$0] : $0.parts }.filter { $0.text == "Claude finished Orbit project: all 2 steps done" }.count }; precondition(told() == 1, "\(told())")
k.look(); let third = ChecklistKeeper(); third.open(list); precondition(third.list == nil && told() == 1 && c.ledger.entries.count == before + 1); third.close()
// Codex says so itself, and without a name the helper refuses.
from = [:]; precondition(helper("set", "T", "One") != 0 && helper("set", "--ai", "Somebody", "T", "One") != 0 && helper("set", "--ai", "Codex", "T", "One", "Two") == 0); spin { k.list?.owner == .codex }
precondition(AIWork.list(k, .claude) == nil && k.list!.session(Date()).ai == "Codex")
helper("clear"); precondition(!files.fileExists(atPath: list.path)); k.close()
print("A checklist from a file updates by itself, and broken, oversized or foreign files are ignored")

// MARK: Saving battery
var battery = false, low = false
Saver.onBattery = { battery }; Saver.lowPower = { low }
precondition(m.str(Saver.key) == "Automatic" && !Saver.on(m)); battery = true; precondition(Saver.on(m)); battery = false; low = true; precondition(Saver.on(m))
defaults.set("Off", forKey: Saver.key); precondition(!Saver.on(m)); defaults.set("On", forKey: Saver.key); low = false; precondition(Saver.on(m)); defaults.removeObject(forKey: Saver.key)
let noon = Date(timeIntervalSinceReferenceDate: 820_000_800.5 - 0.5 + 10)
func wait(_ saving: Bool = false, _ dark: Bool = false) -> Double { Saver.pause(m, saving: saving, dark: dark, now: noon).wait }
defaults.set("Spotify", forKey: "Player")
precondition(wait() == 10 && wait(true) == 20 && wait(false, true) == 30)
defaults.set(true, forKey: "Record clipboard"); precondition(wait() == 1 && wait(true) == 2 && wait(false, true) == 30); defaults.set(false, forKey: "Record clipboard")
// Never past a new minute, and right after a timer's second.
precondition(Saver.pause(m, saving: true, dark: true, now: noon.addingTimeInterval(45)).wait < 5.2)
m.mode = "Countdown"; m.running = true; m.deadline = noon.addingTimeInterval(20.25); precondition(abs(wait() - 0.265) < 0.001 && abs(wait(false, true) - 20.265) < 0.001); m.running = false
// The further from the top, the longer Orbit doesn't listen, but never longer than a fast hand needs.
precondition(Host.nap(0, saving: false) == 0.03 && Host.nap(350, saving: false) == 0.1 && Host.nap(5000, saving: false) == 0.25 && Host.nap(5000, saving: true) == 0.4)
print("Saves battery by itself on battery and in Low Power Mode, and still keeps every second and minute")
c.stop(); defaults.removePersistentDomain(forName: suite)

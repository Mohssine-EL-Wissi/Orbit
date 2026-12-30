// Every notification is told exactly once, also after sleep, a restart or a locked screen.
let app = NSApplication.shared
let m = host.m
let suite = "local.OrbitMessagesTest"
defaults.removePersistentDomain(forName: suite)
var said = m.messages
var told = [String]()
// Shows everything there is, as the bubble does, without a click.
func drain() -> [String] {
  var out = [String]()
  while true {
    said.next()
    guard let c = said.current else { return out }
    out.append(c.text)
    said.seen(c.seconds - 0.1)
    precondition(said.current?.id == c.id)
    said.seen(0.2)
    precondition(said.current == nil)
  }
}
func item(_ t: String, _ d: Date, _ done: Bool = false, _ kind: String = "Today") -> Item { Item(kind: kind, title: t, done: done, date: d) }
let start = Date(timeIntervalSince1970: 1_798_455_600)

// MARK: Tasks and events
let old = item("Old one", start.addingTimeInterval(-9000))
m.items = [old, item("Water the plants", start.addingTimeInterval(60)), item("Done already", start.addingTimeInterval(60), true), item("A counter", start.addingTimeInterval(60), false, "Counter")]
m.checkDue(start)
precondition(drain().isEmpty, "nothing old at the first start")
for s in stride(from: 0.5, through: 180, by: 0.5) { m.checkDue(start.addingTimeInterval(s)) }
precondition(drain() == ["It's time: Water the plants"])
precondition(said.missed.count == 1 && said.missed[0].page == "Today" && said.missed[0].short == "A task is due")
// Moved to later: told again then. Moved to earlier: not.
var moved = m.items[1]
moved.date = start.addingTimeInterval(300)
m.save(moved)
moved.id = UUID()
moved.title = "Written down late"
moved.date = start.addingTimeInterval(100)
m.save(moved)
for s in stride(from: 180.5, through: 400, by: 0.5) { m.checkDue(start.addingTimeInterval(s)) }
precondition(drain() == ["It's time: Water the plants"])
// An event, and a task that was scheduled as the same event.
let at = start.addingTimeInterval(1000)
m.items = [item("Study group", at)]
m.upcoming = [("Study group", at), ("Dentist", at.addingTimeInterval(1))]
for s in stride(from: 400.5, through: 1100, by: 0.5) { m.checkDue(start.addingTimeInterval(s)) }
precondition(drain() == ["It's time: Study group", "Starting now: Dentist"])
// The Mac slept for two hours: late ones say so, and once.
m.items = [item("Call Sam", start.addingTimeInterval(3000))]
m.upcoming = [("Lunch", start.addingTimeInterval(7000))]
m.checkDue(start.addingTimeInterval(8300))
m.checkDue(start.addingTimeInterval(8301))
let late = drain()
precondition(late.count == 2 && late[0].hasPrefix("Was due at ") && late[0].hasSuffix(": Call Sam") && late[1].hasPrefix("Started at "), "\(late)")
// Orbit was closed in between: the next start picks up from there, up to a day back.
m.items = [item("While closed", start.addingTimeInterval(9000)), item("Long gone", start.addingTimeInterval(8400))]
m.upcoming = []
let again = Model()
again.items = m.items
again.checkDue(start.addingTimeInterval(8400 + 86500))
said = again.messages
let after = drain()
precondition(after.count == 1 && after[0].hasSuffix("While closed"), "\(after)")
again.checkDue(start.addingTimeInterval(8400 + 86501))
precondition(drain().isEmpty)
// The clock set back: no old ones, and it goes on from there.
again.items = [item("Clock", start.addingTimeInterval(50))]
again.checkDue(start.addingTimeInterval(40))
again.checkDue(start.addingTimeInterval(51))
precondition(drain() == ["It's time: Clock"])
said = m.messages
print("Tasks and events are told once, also after sleep, a restart or a changed clock")

// MARK: Tasks saved by older versions still load
let saved = Data(#"[{"id":"7F0C9B9E-0000-4000-8000-000000000001","kind":"Today","title":"Old","body":"","group":"","done":false,"date":788918400,"amount":0}]"#.utf8)
defaults.set(saved, forKey: "items")
let loaded = Model()
precondition(loaded.items.count == 1 && loaded.items[0].title == "Old" && !loaded.items[0].done)
precondition(try! JSONDecoder().decode([Item].self, from: JSONEncoder().encode(loaded.items)) == loaded.items)
print("Tasks from older versions load unchanged")

// MARK: Timers
func finish(_ mode: String) {
  m.mode = mode
  m.resetTimer()
  m.toggleTimer()
  m.deadline = Date().addingTimeInterval(-1)
  m.tick()
  m.tick()
}
for k in ["Timer sound", "Session sound"] { defaults.set(false, forKey: k) }
finish("Countdown")
precondition(drain() == ["Your timer is done"] && NSApp.modalWindow == nil)
finish("Focus")
precondition(drain() == ["Focus finished. Next: short break"])
finish("Short break")
precondition(drain() == ["Short break finished. Next: focus"])
defaults.set(false, forKey: "Timer alert")
defaults.set(false, forKey: "Session alert")
finish("Countdown")
finish("Focus")
precondition(drain().isEmpty)
print("Timers and focus sessions are told once, without a blocking alert, and can be off")

// MARK: Notes, queue and bursts
said.forget()
m.notify("Copied")
m.notify("Scheduled on Family")
precondition(drain() == ["Copied", "Scheduled on Family"] && said.missed.isEmpty)
m.notify("Copied")
said.next()
said.seen(4)
m.notify("Copied")
precondition(said.queue.isEmpty)
said.seen(4)
precondition(said.current != nil)
said.close()
func post(_ kind: Message.Kind, _ n: Int, _ session: String = "") { said.post(Message(kind: kind, text: "\(kind) \(n)", short: "s", page: "Claude", session: session)) }
for n in 1...3 { post(.claude, n) }
precondition(drain() == ["3 tasks are done!"] && said.missed.map(\.text) == ["claude 3", "claude 2", "claude 1"])
said.forget()
for n in 1...6 { post(.task, n) }
post(.needs, 7, "a")
m.notify("Copied")
let all = drain()
precondition(all.count == 3 && all[0] == "needs 7" && all[1].hasPrefix("6 things happened\ntask 1\n") && all[1].hasSuffix("and 3 more") && all[2] == "Copied", "\(all)")
precondition(said.missed.count == 7 && Set(said.missed.map(\.id)).count == 7)
// Closed or opened: not missed. Answered in Claude: gone everywhere.
said.forget()
post(.claude, 1)
said.next()
said.close()
precondition(said.missed.isEmpty)
post(.needs, 1, "a")
post(.needs, 2, "b")
said.next()
said.settle("a")
precondition(said.current == nil && said.queue.map(\.session) == ["b"])
_ = drain()
precondition(said.missed.count == 1)
said.settle("b")
precondition(said.missed.isEmpty)
// Too many at once: none is lost.
for n in 0..<60 { post(.claude, n) }
precondition(said.queue.count == Messages.most && said.missed.count == 10)
_ = drain()
said.tidy(Date().addingTimeInterval(86400))
precondition(said.missed.isEmpty)
precondition(Message(kind: .needs, text: "", short: "").seconds > Message(kind: .claude, text: "", short: "").seconds)
// A finished task gets a phrase of its own, each one once before any comes again, also after a restart.
defaults.removeObject(forKey: Phrases.key); defaults.removeObject(forKey: Phrases.last)
precondition(Set(Phrases.all).count == 15 && Phrases.all.allSatisfy { $0.count <= 32 })
var phrases = [String]()
for n in 0..<60 { said.post(Message(kind: .claude, text: "Codex finished: Website", short: "x", page: "Claude", ai: n % 2 == 0 ? .codex : .claude)); said.next(); let c = said.current!
  precondition(Phrases.all.contains(c.text) && c.short == c.text && c.detail == "Codex finished: Website" && c.page == "Claude" && c.ai != nil); phrases.append(c.text); said.close(); defaults.synchronize() }
for k in 0..<4 { precondition(Set(phrases[k * 15..<k * 15 + 15]).count == 15) }
precondition(zip(phrases, phrases.dropFirst()).allSatisfy { $0 != $1 } && Array(phrases[0..<15]) != Array(phrases[15..<30]))
// Nothing else ever sounds like it, and several at once of both AIs open the page as it is.
for k in [Message.Kind.needs, .task, .event, .timer, .note] { said.post(Message(kind: k, text: "Claude stopped with an error", short: "s")); said.next(); precondition(said.current!.text == "Claude stopped with an error"); said.close() }
for a in [AITool.claude, .codex] { said.post(Message(kind: .claude, text: "t", short: "s", page: "Claude", ai: a)) }; said.next(); precondition(said.current!.text == "2 tasks are done!" && said.current!.ai == nil && said.current!.parts.count == 2); said.close(); said.forget()
print("Finished work gets a friendly phrase, never the same one twice in a round")
print("Messages wait in line, bursts become one, and missed ones are listed for the day")

// The bubble is only as wide as its text, so it takes no clicks beside itself.
func wide(_ t: String) -> CGFloat { NSHostingController(rootView: Bubble(message: Message(kind: .note, text: t, short: t), hidden: false, at: 20, open: {}, close: {})).sizeThatFits(in: CGSize(width: Bubble.most, height: 400)).width }
precondition(wide("Copied") < 120 && wide("Claude finished: photo-album") < 230 && wide(String(repeating: "long words ", count: 30)) <= Bubble.most)

// MARK: A click opens the right page, and never answers anything
host.window = Panel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
let view = NSHostingView(rootView: Root().environmentObject(m))
view.sizingOptions = []
host.window.contentView = view
for (kind, page) in [(Message.Kind.claude, "Claude"), (.needs, "Claude"), (.task, "Today"), (.event, "Calendar"), (.timer, "Timers"), (.task, "Home")] {
  m.choose("Notes")
  host.open(Message(kind: kind, text: "", short: "", page: page, app: "no.such.app", day: page == "Calendar" ? at : nil))
  precondition(m.tab == page && m.expanded && !m.island)
  if page == "Calendar" { precondition(m.day == at) }
}
// Codex's message opens Codex's page.
m.use(.claude); host.open(Message(kind: .claude, text: "", short: "", page: "Claude", ai: .codex)); precondition(AITool(m) == .codex && m.tab == "Claude"); m.use(.claude)
m.choose("Notes")
host.open(Message(kind: .note, text: "", short: ""))
precondition(m.tab == "Notes" && m.claude.requests.isEmpty)
host.window.orderOut(nil)
for f in ["Messages", "Pip", "PipBrain", "Show", "Reel", "Corner", "Camp", "Grub", "Trip", "Sky"] {
  let code = try! String(contentsOfFile: FileManager.default.currentDirectoryPath + "/" + f + ".swift", encoding: .utf8)
  for word in ["allow: true", ".answer(", "UNUserNotification", "CGWindowListCreateImage", "ScreenCaptureKit"] { precondition(!code.contains(word), f + " " + word) }
}
defaults.removePersistentDomain(forName: suite)
print("A click opens the right page, and nothing here can approve anything")

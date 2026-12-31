// A film that fills the screen hides him and the sky. An app in full screen doesn't.
let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
let suite = "local.OrbitCinemaTest"
defaults.removePersistentDomain(forName: suite)
setbuf(stdout, nil)
let m = host.m

// MARK: Shapes as the window list gave them on macOS 26.5.2, 1470 × 956 with a notch of 32
typealias Box = (Int, Double, CGFloat, CGFloat, CGFloat, CGFloat)
func win(_ s: Box, _ pid: Int32, _ n: Int, _ dx: CGFloat = 0, _ dy: CGFloat = 0) -> [String: Any] {
  [kCGWindowNumber as String: n, kCGWindowOwnerPID as String: pid, kCGWindowLayer as String: s.0, kCGWindowAlpha as String: s.1,
   kCGWindowBounds as String: ["X": s.2 + dx, "Y": s.3 + dy, "Width": s.4, "Height": s.5] as NSDictionary]
}
let menu: Box = (24, 1, 0, 0, 1470, 33)
let ids: [Int32: String] = [10: "com.brave.Browser", 11: "com.google.Chrome", 12: "com.apple.Safari", 13: "com.apple.QuickTimePlayerX", 14: "com.anthropic.claudefordesktop", 15: "some.game", 16: "org.mozilla.firefox", 17: "com.apple.dock", 18: "com.apple.TV"]
var active: Int32 = 10
var awake = false
// The app's windows, numbered from 100 × pid, and the menu bar.
func list(_ pid: Int32, _ s: [Box], icons: Bool = false, _ dx: CGFloat = 0, _ dy: CGFloat = 0) -> [[String: Any]] {
  [win((26, 1, 0, 0, 1470, 45), getpid(), 1, dx, dy)] + (icons ? [win((25, 1, 1050, 0, 33, 33), 9, 2, dx, dy), win((20, 1, 0, 0, 1470, 956), 17, 4, dx, dy)] : [])
    + [win((26, 0, 0, 0, 1470, 33), pid, 3, dx, dy), win(menu, 9, 5, dx, dy)] + s.enumerated().map { win($1, pid, Int(pid) * 100 + $0, dx, dy) }
}
func see(_ l: [[String: Any]], _ screen: CGRect = CGRect(x: 0, y: 0, width: 1470, height: 956), always: Set<String> = [], known: Int? = nil) -> Cinema.Seen {
  Cinema.read(l, screen: screen, strip: 32, own: getpid(), always: always, known: known, app: { p in ids[p].map { .init(id: $0, active: p == active) } }, awake: { awake })
}
func filled(_ s: Cinema.Seen) -> Bool { if case .filled = s.look { true } else { false } }
struct FakeBrowser { var name: String, pid: Int32, tabs, tools, tall, low: CGFloat }
let brave = FakeBrowser(name: "Brave", pid: 10, tabs: 40, tools: 41, tall: 117, low: 109), chrome = FakeBrowser(name: "Chrome", pid: 11, tabs: 41, tools: 47, tall: 124, low: 115)
extension FakeBrowser {
  var normal: [Box] { [(0, 1, 200, 120, 900, 650)] }
  // `a`: the bars were sometimes see-through.
  func full(_ a: Double = 1) -> [Box] { [(0, a, 0, 33, 1470, tabs), (0, a, 0, 33 + tabs, 1470, tools), (0, 1, 0, 33, 1470, tall), (0, 1, 0, 33 + tabs + tools, 1470, 923 - tabs - tools)] }
  func bars(_ a: Double) -> [Box] { [(0, a, 0, -32 - tabs, 1470, tabs), (0, a, 0, -32 - tools, 1470, tools)] }
  // With "Always Show Toolbar in Full Screen" off.
  func plain(_ a: Double = 1) -> [Box] { bars(a) + [(0, 1, 0, 33, 1470, tall), (0, 1, 0, 33, 1470, 923)] }
  func film(_ a: Double = 1) -> [Box] { bars(a) + [(0, 1, 0, 33, 1470, low), (0, 1, 0, 33, 1470, 923)] }
}
for b in [brave, chrome] { active = b.pid
  for playing in [true, false] { awake = playing
    precondition(!filled(see(list(b.pid, b.normal, icons: true))) && !filled(see(list(b.pid, b.normal))), b.name)
    for a in [0.0, 1.0] {
      precondition(!filled(see(list(b.pid, b.full(a)))), "\(b.name): only a full-screen window")
      precondition(!filled(see(list(b.pid, b.plain(a)))), "\(b.name): a full-screen window without its toolbar")
      precondition(filled(see(list(b.pid, b.film(a)))), "\(b.name): a film")
    }
    // "Press Esc to leave" shows, and the pointer brings the menu bar down.
    precondition(filled(see([win((999, 0.6, 555, 45, 360, 50), b.pid, 7)] + list(b.pid, b.film(), icons: true))))
    // It works the same while another app is active on another display.
    active = 14; precondition(filled(see(list(b.pid, b.film())))); active = b.pid
  }
  // With the bookmarks bar the toolbar is taller. Its parts were measured, this sum is worked out from them.
  var more = b; more.tools += 33; more.tall += 33; more.low += 33
  precondition(filled(see(list(b.pid, more.film()))) && !filled(see(list(b.pid, more.plain()))) && !filled(see(list(b.pid, more.full()))))
  // A shape nobody measured leaves him where he is.
  precondition(!filled(see(list(b.pid, [(0, 1, 0, 33, 1470, 923)]))) && !filled(see(list(b.pid, Array(b.film().dropFirst())))))
  // A Space slides past.
  let sliding = list(b.pid, b.film()).filter { ($0[kCGWindowLayer as String] as! Int) != 24 } + [win((24, 1, 903, 0, 1470, 33), 9, 5), win((24, 1, -631, 0, 1470, 33), 9, 6)]
  precondition(see(sliding).look == .moving)
}
// Brave's shape from the owner's own window that was in full screen meanwhile.
active = 10
precondition(filled(see(list(10, [(0, 1, 0, -72, 1470, 40), (0, 1, 0, -73, 1470, 41), (0, 1, 0, 33, 1470, 109), (0, 1, 0, 33, 1470, 923)]))))
print("Brave and Chrome: a film is told from a full-screen window, with and without their toolbar")

// WebKit in a window of its own, as Safari uses it.
active = 12
for (s, film) in [([(0, 0, 0, 33, 1470, 32), (0, 1, 0, 33, 1470, 923)], true), ([(0, 1, 0, 33, 1470, 66), (0, 1, 0, 33, 1470, 923)], false), ([(0, 0, 0, 33, 1470, 66), (0, 1, 0, 33, 1470, 923)], false), ([(0, 1, 200, 156, 900, 600)], false)] as [([Box], Bool)] {
  for a in [true, false] { awake = a; precondition(filled(see(list(12, s))) == film, "WebKit \(s)") } }
// The rest is worked out, not measured.
active = 14
awake = true
precondition(see(list(14, [(0, 1, 0, 33, 1470, 32), (0, 1, 0, 33, 1470, 923)])) == Cinema.Seen(), "Claude in full screen")
active = 16; precondition(!filled(see(list(16, brave.film()))), "a browser nobody measured")
let sole: [Box] = [(0, 1, 0, 33, 1470, 923)]
for p: Int32 in [13, 18] { active = p
  awake = true; precondition(see(list(p, sole)).look == .filled(Int(p) * 100) && !filled(see(list(p, sole, icons: true))))
  // Paused it stays, but a library that never played doesn't count.
  awake = false; precondition(!filled(see(list(p, sole))) && filled(see(list(p, sole, icons: true), known: Int(p) * 100))) }
active = 15; precondition(filled(see(list(15, [(0, 1, 0, 0, 1470, 956)]))) && filled(see(list(15, [(0, 1, 0, 0, 1470, 956)], icons: true))))
active = 14; precondition(!filled(see(list(15, [(0, 1, 0, 0, 1470, 956)]))) && !filled(see(list(15, [(3, 0, 0, 0, 1470, 956)]))))
active = 17; precondition(!filled(see(list(17, [(18, 1, 0, 0, 1470, 956)]))))
// Chosen by hand.
let mine: Set<String> = ["org.mozilla.firefox"]
active = 16; precondition(filled(see(list(16, brave.full()), always: mine)) && filled(see(list(16, sole), always: mine)) && !filled(see(list(16, brave.normal), always: mine)) && !filled(see(list(16, sole, icons: true), always: mine)))
// A second display: a film there is none of his business, and his own display can be anywhere.
active = 10
precondition(!filled(see(list(14, sole) + list(10, brave.film(), 1470))) && !filled(see(list(10, brave.film(), -1470, 200))))
precondition(filled(see(list(10, brave.film(), 1920, 124), CGRect(x: 1920, y: 124, width: 1470, height: 956))) && !filled(see(list(10, brave.full(), 1920, 124), CGRect(x: 1920, y: 124, width: 1470, height: 956))))
print("Other apps, players, games and displays do what they should")

// MARK: Only what lasts counts
do { var c = Curtain(), t = 10.0
  func run(_ s: Double, _ l: Cinema.Look) { for _ in 0..<Int((s / 0.1).rounded()) { t += 0.1; c.see(l, t) } }
  run(0.5, .filled(1)); precondition(!c.closed && c.unsure); run(0.2, .plain); run(0.4, .filled(1)); precondition(!c.closed); run(0.3, .filled(1)); precondition(c.closed && c.window == 1)
  run(5, .moving); run(0.8, .plain); precondition(c.closed); run(0.3, .filled(1)); run(0.8, .plain); precondition(c.closed); run(0.4, .plain); precondition(!c.closed && !c.unsure)
  run(5, .moving); precondition(!c.closed) }

// MARK: Him, the sky, the timer and messages
guard let screen = PipKeeper.screen else { print("SKIPPED: this Mac shows no built-in display with a notch right now"); exit(0) }
defaults.set(false, forKey: "Hover")
func hour(_ camp: Int, _ sleep: Int, _ wake: Int) { let c = Calendar.current.dateComponents([.hour, .minute], from: Date()), t = c.hour! * 60 + c.minute!
  for (k, d) in [("Camp from", camp), ("Sleep from", sleep), ("Wake at", wake)] { defaults.set((t + d + 1440) % 1440, forKey: k) }; m.keyRevision += 1 }
hour(-60, 300, 600)
host.window = Panel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
let view = NSHostingView(rootView: Root().environmentObject(m)); view.sizingOptions = []; host.window.contentView = view
host.status = NSStatusBar.system.statusItem(withLength: 0); host.status.isVisible = false; host.layout()
let F = screen.frame, k = host.pip, h = k.hands, cinema = host.cinema, far = NSPoint(x: F.minX + 300, y: F.minY + 300)
let topLeft = CGPoint(x: F.minX, y: NSScreen.screens[0].frame.maxY - F.maxY)
guard F.width == 1470, screen.safeAreaInsets.top == 32 else { print("SKIPPED: the recorded shapes belong to another size of the screen"); exit(0) }
var shapes = brave.full()
k.playing = { awake }; h.alone = true
k.list = { list(10, shapes, topLeft.x, topLeft.y) }; cinema.list = k.list
cinema.awake = { awake }; cinema.app = { p in ids[p].map { .init(id: $0, active: p == active) } }; cinema.changed = { k.curtain() }
var now = 1000.0, next = 0.0
// Only looks when it said it would, or when something happened.
func run(_ s: Double, _ p: NSPoint = far, _ each: () -> Void = {}) { for _ in 0..<Int((s / 0.04).rounded()) { now += 0.04
  if now >= next { next = now + (cinema.look(now) ?? 1e9) }
  k.tick(now, pointer: p); each() } }
func event() { cinema.stir(now); next = now + 0.12 }
func real(_ s: Double) { RunLoop.main.run(until: Date(timeIntervalSinceNow: s)) }
active = 10; awake = true
run(6)
let w = k.window!
var there: Bool { k.visible && w.isVisible }
var empty: Bool { w.isVisible && w.alphaValue == 0 && w.ignoresMouseEvents }
precondition(there && k.strip.sky.shown != nil && !cinema.closed, "a page plays a video in a full-screen window")
let calm = cinema.looks; run(60); precondition(there && cinema.looks - calm <= 62, "\(cinema.looks - calm)")
awake = false; run(5); let quiet = cinema.looks; run(60); precondition(cinema.looks - quiet <= 16, "\(cinema.looks - quiet)")
// Any other app in front: not a single look by itself.
active = 14; shapes = sole; k.list = { list(14, shapes, topLeft.x, topLeft.y) }; cinema.list = k.list; event(); run(3); let none = cinema.looks; run(60); precondition(cinema.looks == none && there)
k.list = { list(10, shapes, topLeft.x, topLeft.y) }; cinema.list = k.list; active = 10; shapes = brave.full(); awake = true; event(); run(3); precondition(there)

func hides(_ within: Double, _ why: String) { var t = 0.0; while !cinema.closed { run(0.04); t += 0.04; precondition(t < within, why) }; run(0.04); precondition(!k.visible && t >= 0.4, why); real(0.4)
  precondition(empty && k.strip.sky.shown == nil && k.strip.sky.layer.sublayers == nil && !host.clock.shown, why)
  for l in w.contentView!.layer!.sublayers![1].sublayers! { precondition(l.animationKeys() == nil && l.isHidden, "something still moves") } }
func shows(_ why: String) { var t = 0.0; while cinema.closed { run(0.04); t += 0.04; precondition(t < 1.9, why) }; precondition(t > 0.7, why); run(0.1); precondition(there && w.alphaValue < 1, why); real(0.6); precondition(w.alphaValue == 1 && there, why) }
// The button: a click. The key: nothing tells Orbit.
m.mode = "Countdown"; m.resetTimer(); m.toggleTimer(); host.clock.tick(now, pointer: far); real(0.3); host.clock.tick(now, pointer: far); precondition(host.clock.shown)
shapes = brave.film(); event(); hides(1.3, "by a click")
let pieces = k.pieces, plays = k.strip.plays
run(30); precondition(k.pieces == pieces && k.strip.plays == plays, "nothing is worked out for him meanwhile")
awake = false; run(30); precondition(cinema.closed && !k.visible, "paused, it still fills the screen")
awake = true; run(5); run(3, NSPoint(x: F.minX + 400, y: F.maxY - 1)); precondition(cinema.closed && !there, "the pointer at the top")
shapes = brave.full(); shows("left with a key"); host.clock.tick(now, pointer: far); precondition(host.clock.shown)
run(3); shapes = brave.film(); hides(2, "by a key")
// To another Space and back.
shapes = brave.full(); event(); shows("another Space"); shapes = brave.film(1); event(); hides(1.3, "back at the film")
// It got late meanwhile.
hour(-300, -60, 300); run(1); shapes = brave.full(); event(); shows("later that night"); run(40); precondition(k.world.night == .sleep && there)
hour(300, 600, 900); shapes = brave.film(); event(); hides(1.3, "by day"); shapes = brave.full(); event(); shows("by day"); run(8); precondition(k.world.night == .day && k.strip.sky.shown == nil && there)
print("He, the sky and the small clock fade out for a film, stay away while it is paused, and come back a moment after")

// Carried at that moment: put down first.
defaults.set("Rook", forKey: "Character"); m.keyRevision += 1; run(1); k.brain.put(F.minX + 1200, left: false, calm: true); run(0.12)
let body = NSPoint(x: k.brain.x!, y: F.maxY - k.top + 1 + 9 * k.size)
h.press(now, body); precondition(h.holding)
for n in 1...20 { now += 1 / 60; h.move(now, NSPoint(x: body.x, y: body.y - CGFloat(n) * 4), down: true) }
precondition(h.held == .he && h.window!.isVisible)
shapes = brave.film(); event(); var t = 0.0
while !cinema.closed { run(0.04); t += 0.04; precondition(t < 1.3) }
run(0.04); precondition(!h.busy && h.window?.isVisible != true && !h.over && k.brain.act != .held); real(0.4); precondition(empty)

// Messages wait, and nothing is lost. What can't wait is told below the island.
let said = m.messages
func post(_ kind: Message.Kind, _ s: String, asks: Bool = false) { said.post(Message(kind: kind, text: s, short: s, page: "Home", asks: asks)) }
post(.task, "a task"); post(.claude, "Claude finished: x"); post(.needs, "a question"); run(10); precondition(said.current == nil && said.queue.count == 3 && k.bubble.window?.isVisible != true)
post(.timer, "Your timer is done"); run(0.2); precondition(said.current?.kind == .timer && k.bubble.window!.isVisible && !there && k.bubble.window!.frame.maxY < F.maxY - host.top)
run(9); precondition(said.current == nil && said.queue.count == 3 && k.bubble.window?.isVisible != true)
post(.needs, "needs your OK", asks: true); run(0.2); precondition(said.current?.asks == true && k.bubble.window!.isVisible && cinema.closed && !there); said.close(); run(0.2)
shapes = brave.full(); event(); shows("with messages")
var told = [String](); run(90) { if let c = said.current, told.last != c.text { told.append(c.text) } }
precondition(told.count == 3 && told[0] == "a question" && told.contains("a task") && said.queue.isEmpty, "\(told)")
// One that is being told goes back in line, with its own words.
post(.claude, "Claude finished: y"); run(1); precondition(said.current?.detail == "Claude finished: y")
shapes = brave.film(); event(); hides(1.3, "while talking"); precondition(said.current == nil && said.queue.map(\.text) == ["Claude finished: y"])
print("Messages wait for the end of the film. Ended timers and permission requests don't")

// The switch in Settings, and locked meanwhile.
defaults.set(false, forKey: CinemaKeeper.key); event(); run(0.3); precondition(!cinema.closed); run(1); precondition(there); let off = cinema.looks; run(20); precondition(cinema.looks == off)
defaults.set(true, forKey: CinemaKeeper.key); event(); hides(1.3, "on again")
k.locked = true; run(5); precondition(!there); shapes = brave.full(); k.locked = false; event(); shows("unlocked")
// Sent away: only the sky was there, and only the sky returns.
hour(-60, 300, 600); defaults.set(false, forKey: "Pip"); m.keyRevision += 1; run(12); precondition(k.away == true && k.strip.sky.shown != nil && there)
shapes = brave.film(); event(); hides(1.3, "only the sky"); shapes = brave.full(); event(); shows("only the sky"); precondition(k.strip.sky.shown != nil && k.moment[.he] == nil)
precondition(m.flag(CinemaKeeper.key) && defaults.stringArray(forKey: CinemaKeeper.apps) == nil)
let code = try! String(contentsOfFile: FileManager.default.currentDirectoryPath + "/Cinema.swift", encoding: .utf8)
for word in ["kCGWindowName", "AXUIElement", "AXIsProcess", "CGWindowListCreateImage", "ScreenCaptureKit", "NSAppleScript", "keyDown"] { precondition(!code.contains(word), word) }
// The window is lost from the Space in front, as after the first version of this: visible, and yet nowhere.
@_silgen_name("CGSMainConnectionID") func connection() -> Int32
@_silgen_name("CGSGetActiveSpace") func space(_ c: Int32) -> Int
@_silgen_name("CGSRemoveWindowsFromSpaces") func lose(_ c: Int32, _ w: CFArray, _ s: CFArray)
func onScreen() -> Bool { (CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []).contains { $0[kCGWindowNumber as String] as? Int == w.windowNumber } }
active = 14; k.list = { list(14, [(0, 1, 0, 33, 1470, 32), (0, 1, 0, 33, 1470, 923)], topLeft.x, topLeft.y) }; cinema.list = k.list; event(); run(3); real(0.3); precondition(there && onScreen())
lose(connection(), [w.windowNumber] as CFArray, [space(connection())] as CFArray); real(0.3); precondition(w.isVisible && !onScreen())
let mended = w.mended; run(0.1); real(0.4); precondition(there && onScreen() && w.isOnActiveSpace && w.mended == mended + 1 && w.collectionBehavior == PipKeeper.Window.usual)
run(5); precondition(w.mended == mended + 1)
print("A window that macOS lost comes back in front of a full-screen app")
w.orderOut(nil); host.window.orderOut(nil)
defaults.removePersistentDomain(forName: suite)
print("The switch, the lock screen and the sky alone work, and it reads no titles or pictures")

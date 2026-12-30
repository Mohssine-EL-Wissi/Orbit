// Picking him or his panther up.
let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
let suite = "local.OrbitHandsTest"
defaults.removePersistentDomain(forName: suite)
setbuf(stdout, nil)
let m = host.m
final class Dice { var v: UInt64; init(_ v: UInt64) { self.v = v &* 977 &+ 3 }; func roll() -> Double { v = v &* 6364136223846793005 &+ 1442695040888963407; return Double(v >> 33) / Double(UInt64(1) << 31) } }

// MARK: Temper
do { var t = Temper(); var at = [Double]()
  for n in 1...500 { let l = t.level; t.add(0.01, moving: false); if t.level != l { at.append(Double(n) / 100) } }
  precondition(zip(at, [1, 2.5, 4]).allSatisfy { abs($0 - $1) < 0.03 } && at.count == 3, "\(at)")
  var d = Temper(); for _ in 0..<450 { d.add(0.01, moving: true) }; precondition(d.level == 0); for _ in 0..<1000 { d.add(0.01, moving: true) }; precondition(d.level == 2) }

// MARK: Pictures
var seen = 0
for who in Who.allCases { for level in 0...3 { for n in 0..<60 { for calm in [true, false] { let t = Double(n) * 0.05
  for p in [PipPose.pressed(level, t, sits: false, calm: calm), .pressed(level, t, sits: true, calm: calm), .dangling(level, t, calm: calm)] { let d = who.dots(p); seen += 1
    precondition(d.compactMap { $0 }.allSatisfy { who.colors[$0] != nil })
    for y in 0..<40 { precondition(d[y * 32] == nil && d[y * 32 + 31] == nil) }
    for x in 0..<32 { precondition(d[x] == nil && (26..<40).allSatisfy { d[$0 * 32 + x] == nil }) } } } } } }
for level in 0...3 { for b in [NyxPose.Body.sit, .hang(0), .hang(1)] { for swat in [nil, 0, 1] { var p = NyxPose(); p.body = b; p.cross = level; p.roar = level > 1; p.swat = swat; precondition(NyxArt(p).dots.compactMap { $0 }.allSatisfy { NyxArt.colors[$0] != nil }) } } }

guard let screen = PipKeeper.screen else { print("SKIPPED: this Mac shows no built-in display with a notch right now"); exit(0) }
defaults.set(false, forKey: "Hover"); do { let c = Calendar.current.dateComponents([.hour, .minute], from: Date()), t = c.hour! * 60 + c.minute!; for (k, d) in [("Camp from", 600), ("Sleep from", 700), ("Wake at", 800)] { defaults.set((t + d) % 1440, forKey: k) } }; defaults.set(false, forKey: "Peek")
host.window = Panel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
let view = NSHostingView(rootView: Root().environmentObject(m)); view.sizingOptions = []; host.window.contentView = view
host.status = NSStatusBar.system.statusItem(withLength: 0); host.status.isVisible = false; host.layout()
let island = host.window.frame, F = screen.frame, front = NSWorkspace.shared.frontmostApplication?.processIdentifier
let bar: [String: Any] = [kCGWindowBounds as String: ["X": 0, "Y": 0, "Width": 1470, "Height": 33] as NSDictionary, kCGWindowLayer as String: 24, kCGWindowOwnerPID as String: Int32(9), kCGWindowAlpha as String: 1.0]
func icon(_ x: CGFloat, _ w: CGFloat) -> [String: Any] { [kCGWindowBounds as String: ["X": x, "Y": 0, "Width": w, "Height": 33] as NSDictionary, kCGWindowLayer as String: 25, kCGWindowOwnerPID as String: Int32(9), kCGWindowAlpha as String: 1.0] }
let k = host.pip, h = k.hands
h.alone = true; k.playing = { false }; k.list = { [bar] }
var now = 1000.0
let far = NSPoint(x: F.minX + 300, y: F.minY + 300)
func run(_ s: Double, _ p: NSPoint = far) { for _ in 0..<Int((s / 0.04).rounded()) { now += 0.04; k.tick(now, pointer: p) } }
func hold(_ s: Double, _ p: NSPoint, down: Bool = true, _ each: () -> Void = {}) { for _ in 0..<Int((s * 60).rounded()) { now += 1 / 60; h.move(now, p, down: down); each() } }
var body: NSPoint { NSPoint(x: k.brain.x!, y: F.maxY - k.top + 1 + 9 * k.size) }
func put(_ x: CGFloat) { k.brain.put(x, left: false, calm: true); run(0.12) }
func settle() { var w = 0.0; while h.busy { hold(0.05, far, down: false); w += 0.05; precondition(w < 1.3, "he stays in the air") } }
func free(_ x: CGFloat) -> Bool { k.world.gaps(14 * k.size).contains { $0.lowerBound - 0.1 <= x - 7 * k.size && x + 7 * k.size <= $0.upperBound + 0.1 } }
run(2)

// MARK: Where a press counts
for who in Who.allCases { for size in ["Small", "Big"] { defaults.set(who.rawValue, forKey: "Character"); defaults.set(size, forKey: "Pip size"); run(1); put(1200)
  precondition(h.hit(now, body) == .he, "\(who)")
  let ground = F.maxY - k.top + 1; var on = 0, off = 0
  for dx in stride(from: -40.0, through: 40, by: 1) { for dy in stride(from: -14.0, through: 40, by: 1) {
    let p = NSPoint(x: 1200 + dx, y: ground + dy); let hit = h.hit(now, p) == .he
    hit ? (on += 1) : (off += 1)
    // Nothing more than two of his pixels away from him counts.
    if hit { let s = k.present(now)!.0[.he]!, d = s.cell.drawing; var best = 99.0
      for (i, c) in d.dots.enumerated() where c != nil { let x = i % d.width, X = Double(d.x + (d.flipped ? d.width - 1 - x : x)) + 0.5 - 24, Y = 26 - Double(d.y + i / d.width) - 0.5
        best = min(best, max(abs((p.x - s.x) / k.size - X), abs((p.y - ground) / k.size - Y))) }
      precondition(best <= 1.51, "\(best)") } } }
  precondition(on > 200 && off > on, "\(on) \(off)") } }
defaults.set("Rook", forKey: "Character"); defaults.set("Small", forKey: "Pip size"); run(1); put(1200)
// The small window is there only while the pointer is on him, and everything else lets clicks through.
h.touch(now, body); precondition(h.over && !h.pad!.ignoresMouseEvents && !h.pad!.canBecomeKey && h.pad!.frame.contains(body) && h.pad!.contentView!.acceptsFirstMouse(for: nil) && k.window!.ignoresMouseEvents)
h.touch(now, NSPoint(x: body.x + 40, y: body.y)); precondition(!h.over)
h.press(now, NSPoint(x: body.x + 40, y: body.y)); precondition(!h.busy)
defaults.set(false, forKey: "Pick up"); h.touch(now, body); precondition(!h.over); h.press(now, body); precondition(!h.busy); defaults.removeObject(forKey: "Pick up")
print("Only his own pixels take the press, for all three and both sizes")

// MARK: A click, and a long press
put(1200); h.press(now, body); hold(0.1, body); hold(0.02, body, down: false); precondition(!h.busy && k.brain.act == .wave && abs(k.brain.x! - 1200) < 0.1)
put(1200); var levels = [Int]()
let p0 = body; h.press(now, p0); precondition(k.brain.act == .gripped)
hold(4.3, p0) { if levels.last != k.brain.anger { levels.append(k.brain.anger) } }
precondition(levels == [0, 1, 2, 3] && k.brain.x == 1200 && h.held == nil, "\(levels)")
hold(0.02, p0, down: false); precondition(k.brain.act == .sulk && !h.busy); run(6); precondition(k.brain.act != .sulk && k.brain.alpha == 1)
print("A click gets a wave. A long press makes him cross in three steps, then he sulks and forgives")

// MARK: Every place to let go
func carry(to p: NSPoint) { put(1200); h.press(now, body); precondition(h.holding); let a = body
  for n in 1...20 { let q = NSPoint(x: a.x + (p.x - a.x) * Double(n) / 20, y: a.y + (p.y - a.y) * Double(n) / 20); hold(0.034, q) }
  precondition(h.held == .he && h.window!.isVisible && h.window!.ignoresMouseEvents && !h.window!.canBecomeKey && k.present(now)!.0[.he] == nil, "\(h.held as Any)")
  precondition(k.window!.level.rawValue <= h.window!.level.rawValue && F.insetBy(dx: -60, dy: -60).contains(NSPoint(x: h.window!.frame.midX, y: h.window!.frame.midY))) }
for x in [F.minX, F.minX + 200, 500, 640, 700, 735, 800, 830, 1000, F.maxX - 1, F.maxX + 400] { for y in [F.maxY - 1, F.maxY - 16, F.maxY - 60, F.midY, F.minY, F.minY - 200] {
  carry(to: NSPoint(x: x, y: y)); hold(0.02, NSPoint(x: x, y: y), down: false); precondition(h.busy); settle()
  precondition(!h.window!.isVisible && !h.over && k.carried == nil && free(k.brain.x!) && k.brain.alpha == 1, "\(x) \(y) \(k.brain.act)")
  let want = min(F.maxX - 13, max(F.minX + 13, x)); if !(630...840).contains(want) { precondition(abs(k.brain.x! - want) < 14, "\(x) \(k.brain.x!)") } else { precondition(k.brain.x! < 645 && k.brain.x! > 560 || k.brain.x! > 825 && k.brain.x! < 910) }
  precondition(!k.brain.speaking && (k.present(now)?.0[.he]?.alpha ?? 1) == 1); run(0.1); precondition((k.moment[.he]?.alpha ?? 0) == 1) } }
// Between the icons, across them, and with no room at all.
k.list = { [bar] + stride(from: 900.0, to: 1470, by: 60).map { icon($0, 44) } }; run(1)
do { let gap = k.brain.x!; put(gap); precondition(free(k.brain.x!) && h.hit(now, body) == .he); h.press(now, body); hold(0.2, NSPoint(x: 1310, y: F.maxY - 200)); hold(0.02, NSPoint(x: 1310, y: F.maxY - 200), down: false); settle()
  precondition(free(k.brain.x!) && abs(k.brain.x! - 1310) < 40, "\(k.brain.x!)"); run(0.1); h.press(now, body); hold(0.2, far)
  k.list = { [bar] + stride(from: 0.0, to: 1470, by: 30).map { icon($0, 40) } }; hold(0.5, far); hold(0.02, far, down: false); settle(); run(0.5); precondition(k.brain.alpha == 0)
  k.list = { [bar] }; run(4); precondition(k.brain.alpha == 1 && free(k.brain.x!)) }
print("Let go anywhere, he is back in a free place of the strip within about a second")

// MARK: Interrupted
for kind in 0..<8 { carry(to: far)
  switch kind {
  case 0: k.locked = true; hold(0.05, far); precondition(!h.busy); k.locked = false
  case 1: defaults.set(false, forKey: "Pick up"); hold(0.05, far); precondition(!h.busy); defaults.removeObject(forKey: "Pick up")
  case 2: defaults.set(false, forKey: "Pip"); run(0.7); precondition(!h.busy); defaults.set(true, forKey: "Pip"); run(6)
  case 3: k.list = { var b = bar; b[kCGWindowBounds as String] = ["X": -300, "Y": 0, "Width": 1470, "Height": 33] as NSDictionary; return [b] }; hold(1, far); precondition(h.held == .he); k.list = { [bar] }; hold(0.02, far, down: false); settle()
  case 4: hold(0.02, far, down: false); hold(0.3, far, down: false); k.locked = true; hold(0.05, far, down: false); precondition(!h.busy); k.locked = false
  case 5: defaults.set("Corin", forKey: "Character"); hold(1, far); defaults.set("Rook", forKey: "Character"); hold(1, far); hold(0.02, far, down: false); settle()
  case 6: h.cancel(); precondition(!h.busy)
  default: // Home opens while he comes back up.
    hold(0.02, NSPoint(x: 900, y: 300), down: false); m.expanded = true; host.window.setFrame(NSRect(x: F.midX - 369, y: F.maxY - 450, width: 738, height: 450), display: false); settle(); precondition(free(k.brain.x!)); m.expanded = false; host.window.setFrame(island, display: false)
  }
  run(3); precondition(k.brain.alpha == 1 && free(k.brain.x!) && !h.window!.isVisible && h.pad?.isVisible != true, "\(kind)") }
// Not during a monster scene.
put(1200); defaults.set(false, forKey: "Pip"); m.keyRevision += 1; run(0.3); precondition(k.trip != nil); for dx in -30...30 { precondition(h.hit(now, NSPoint(x: 1200 + Double(dx), y: F.maxY - 18)) == nil) }
defaults.set(true, forKey: "Pip"); m.keyRevision += 1; run(8); precondition(k.away == false && k.trip == nil)
// A message waits until he stands again.
carry(to: far); m.messages.note("Copied"); hold(3, far); precondition(k.bubble.window?.isVisible != true && m.messages.current != nil); hold(0.02, far, down: false); settle()
do { var w = 0.0; while k.bubble.window?.isVisible != true { run(0.04); w += 0.04; precondition(w < 8) }; precondition(k.brain.speaking); run(8) }
print("Locked, switched off, sent away, another Space or Home: he always comes back, and tells a message after landing")

// MARK: His panther
defaults.set("Corin", forKey: "Character"); run(3)
for x in [400.0, 1000, 1400] { var w = 0.0
  while !(k.she.alpha == 1 && k.she.resting && k.brain.act == .idle) { run(0.04); w += 0.04; precondition(w < 60) }
  k.brain.put(1200, left: false, calm: true); run(6)
  // He may walk in front of her. Whoever is in front is taken.
  func her() -> NSPoint { NSPoint(x: k.she.x ?? 0, y: F.maxY - k.top + 5) }
  w = 0; while h.hit(now, her()) != .she { run(0.04); w += 0.04; precondition(w < 60) }
  let s = her()
  h.press(now, s); precondition(k.she.act == .gripped); hold(1.2, s); precondition(k.she.anger == 1)
  hold(0.3, NSPoint(x: x, y: F.maxY - 300)); precondition(h.held == .she && k.present(now)!.0[.nyx] == nil); hold(6, NSPoint(x: x, y: F.maxY - 300))
  // He walks along below her.
  if x > 825 { hold(3, NSPoint(x: x, y: F.maxY - 300)); precondition(abs(k.brain.x! - x) < 60, "\(k.brain.x!) \(k.brain.act)") }
  hold(0.02, NSPoint(x: x, y: F.maxY - 300), down: false); settle(); precondition(k.she.alpha == 1 || k.she.act == .gone); w = 0; while !(k.she.alpha == 1 && abs(k.she.x! - k.brain.x!) < 60) { run(0.04); w += 0.04; precondition(w < 40, "\(k.she.act)") } }
// And she below him.
put(1200); run(3); put(1200); h.press(now, body); hold(0.2, NSPoint(x: 1000, y: 400)); hold(14, NSPoint(x: 1000, y: 400)); precondition(h.held == .he && k.she.alpha == 1 && abs(k.she.x! - 1000) < 60, "\(k.she.act) \(k.she.x!)")
hold(0.02, NSPoint(x: 1000, y: 400), down: false); settle(); run(2)
print("She can be picked up as well, and whoever is left walks along below")

// MARK: Out of bed
do { let c = Calendar.current.dateComponents([.hour, .minute], from: Date()), t = c.hour! * 60 + c.minute!; defaults.set((t + 1300) % 1440, forKey: "Camp from"); defaults.set((t + 1400) % 1440, forKey: "Sleep from"); defaults.set((t + 300) % 1440, forKey: "Wake at") }
m.keyRevision += 1; run(60); precondition(k.brain.act == .bag)
do { let s = k.present(now)!.0[.he]!, p = NSPoint(x: s.x, y: F.maxY - k.top + 5); precondition(h.hit(now, p) == .he); h.press(now, p); hold(0.3, far); precondition(k.present(now)!.0[.fire] == nil || k.present(now)!.0[.fire]!.alpha < 1); hold(0.02, far, down: false); settle(); precondition(k.brain.act == .sulk); run(60); precondition(k.brain.act == .bag && k.brain.camp!.lit) }
print("Woken like that he is grumpy, makes a new camp and sleeps again")
// Reduce Motion: he hangs still and is simply put back.
host.forceCalm = true; run(1); put(1200); h.press(now, body); hold(0.3, far); hold(0.02, far, down: false); hold(0.3, far, down: false); precondition(!h.busy); host.forceCalm = false
// The pointer far away: nothing is looked up for the hand.
precondition(NSWorkspace.shared.frontmostApplication?.processIdentifier == front && !NSApp.isActive)
k.strip.hide(); host.window.orderOut(nil); defaults.removePersistentDomain(forName: suite)
print("He never takes the focus (\(seen) pictures checked)")

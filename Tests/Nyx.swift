// Corin and Nyx: her manners, the door and the hand with both, names, and the one-time change.
let app = NSApplication.shared
let suite = "local.OrbitNyxTest"
defaults.removePersistentDomain(forName: suite)
let m = host.m
struct Dice { var s: UInt64; mutating func roll() -> Double { s = s &* 6364136223846793005 &+ 1442695040888963407; return Double(s >> 33) / Double(UInt64(1) << 31) } }
let dt = 0.025
let mine: CGFloat = 7, hers: CGFloat = 10
var open = PipWorld(strip: 6...1464, solid: 645...825)
final class Pair {
  var he = PipBrain(), she = NyxBrain()
  init(_ seed: Int) {
    var a = Dice(s: UInt64(seed)), b = Dice(s: UInt64(seed) &* 77 &+ 5)
    he.random = { a.roll() }
    she.random = { b.roll() }
    he.who = .corin
  }
  func step(_ given: PipWorld) {
    var w = given
    if she.resting, she.alpha == 1 { w.pal = she.x }
    he.pal = she.act != .gone && she.act != .fadeOut
    he.step(dt, w)
    she.step(dt, w, .init(x: he.x, left: he.left, alpha: he.alpha, act: he.act, roars: he.roars, door: he.door), size: 1)
  }
  func run(_ s: Double, _ w: PipWorld) { for _ in 0..<Int(s / dt) { step(w) } }
}
func free(_ x: CGFloat, _ half: CGFloat, _ w: PipWorld) -> Bool { w.gaps(2 * half).contains { $0.lowerBound - 0.1 <= x - half && x + half <= $0.upperBound + 0.1 } }

// MARK: Following
var acts = Set<String>(), his = Set<String>(), poses = Set<NyxPose>(), pictures = Set<PipPose>()
var doors = 0, sides = Set<Bool>(), petted = 0, far = 0, steps = 0
for seed in 1...8 {
  let p = Pair(seed)
  var w = open
  w.music = seed % 2 == 0
  w.peeks = true
  var before: (CGFloat, NyxBrain.Act)?
  for i in 0..<Int(1500 / dt) {
    p.step(w)
    guard let x = p.she.x else { continue }
    let a = p.she.act
    acts.insert("\(a)"); his.insert("\(p.he.act)")
    if i % 7 == 0 { poses.insert(p.she.pose(calm: false)); pictures.insert(p.he.pose(calm: false)) }
    if p.she.alpha > 0 {
      steps += 1
      // Only at the door may she be where nobody else can stand.
      if ![.enter, .leave].contains(a) { precondition(free(x, hers, w), "\(a) \(x)") }
      if [.enter, .leave].contains(a) { precondition(p.he.door != nil, "\(a)") }
      if let b = before, b.1 != .gone, b.1 != .inside { precondition(abs(b.0 - x) < 4, "\(b.1) \(a) \(b.0) \(x)") }
      if abs(x - p.he.x!) > 150 && p.he.alpha == 1 { far += 1 }
      before = (x, a)
    } else { before = nil }
    // She goes in after him, and comes out after him.
    if a == .leave { precondition(![.inside, .leave].contains(p.he.act)) }
    if a == .enter && p.she.t < dt / 2 { doors += 1 }
    if a == .petted { petted += 1; precondition(p.he.act == .pet && abs(x - p.he.x!) < 27) }
    sides.insert(x < 735)
  }
}
for a in ["stand", "sit", "lie", "stretch", "lick", "sleep", "petted", "walk", "run", "enter", "inside", "leave"] { precondition(acts.contains(a), a) }
for a in ["prop", "boot", "wrap", "hair", "pet", "warm", "nod", "stretch", "peek", "knock", "enter"] { precondition(his.contains(a), a) }
precondition(!his.contains("polish") && !his.contains("swing"))
precondition(doors > 5 && sides.count == 2 && petted > 20 && Double(far) < 0.03 * Double(steps), "\(doors) \(petted) \(far) of \(steps)")
print("Nyx follows, rests, is petted and goes through the door with him")

// MARK: Gaps
let p = Pair(3)
p.run(5, open)
precondition(p.she.alpha == 1)
// Wide enough for him alone: she goes, and is back when there is room.
func gap(_ a: CGFloat, _ b: CGFloat) -> PipWorld { var w = open; w.items = [6...a, b...1464]; return w }
let hx = p.he.x!
var tight = open
tight.items = [826...(hx - 9), (hx + 9)...1464, 6...645]
p.run(2, tight)
precondition(p.he.alpha == 1 && p.she.alpha == 0 && p.she.act == .gone)
p.run(30, tight)
precondition(p.she.act == .gone)
p.run(4, open)
precondition(p.she.alpha == 1)
// Wide enough for both: both stay in it.
let q = Pair(9)
q.run(6, open)
let c = q.he.x!
var roomy = open
roomy.items = [6...645, 826...max(827, c - 60), (c + 60)...1464]
q.run(1, roomy)
for _ in 0..<Int(200 / dt) {
  q.step(roomy)
  precondition(free(q.he.x!, mine, roomy))
  if q.she.alpha > 0 { precondition(free(q.she.x!, hers, roomy) && abs(q.she.x! - q.he.x!) < 120) }
}
precondition(q.she.alpha == 1)
print("Gaps for one leave her out, and gaps for two hold both")

// MARK: Home opens on them
for seed in 1...40 {
  let p = Pair(seed)
  p.run(Double(seed) * 4, open)
  if [.enter, .inside, .leave].contains(p.he.act) || [.enter, .inside, .leave].contains(p.she.act) { continue }
  var home = open
  home.closed = false
  home.solid = 366...1104
  let was = p.she.alpha
  for i in 0..<Int(20 / dt) {
    p.step(home)
    if p.she.alpha > 0 && p.she.act != .hop && p.she.act != .fadeOut { precondition(free(p.she.x!, hers, home), "\(p.she.act)") }
    if i > 80 { precondition(p.he.alpha == 1) }
  }
  precondition(p.she.alpha == 1 && (p.she.x! < 735) == (p.he.x! < 735) && was >= 0)
}
// Reduce Motion: she stays put.
var calm = open
calm.calm = true
let r = Pair(2)
r.run(3, calm)
for _ in 0..<Int(200 / dt) { r.step(calm); precondition([.sit, .lie, .fadeIn, .fadeOut, .gone, .petted, .roar].contains(r.she.act), "\(r.she.act)"); precondition(r.she.pose(calm: true).tail == 0) }
print("Both jump aside for Home, and Reduce Motion keeps her still")

// MARK: Before a message
var roars = 0, taps = 0
for seed in 1...60 {
  let p = Pair(seed)
  p.run(4 + Double(seed), open)
  p.he.errand = true
  var time = 0.0, roared = false, tapped = false
  while !p.he.speaking {
    p.step(open)
    time += dt
    if p.she.act == .roar { roared = true }
    if p.he.act == .ring, case .ring = p.he.pose(calm: false).lantern { tapped = true }
    precondition(time < 9)
  }
  roars += roared ? 1 : 0
  taps += tapped ? 1 : 0
  precondition(roared != tapped || !roared)
}
precondition(roars > 5 && taps > 5 && roars + taps >= 58, "\(roars) \(taps)")
print("He taps his blade or she roars before a message, never both")

// MARK: Pictures
for a in [NyxPose.Body.stand, .walk(0), .walk(1), .walk(2), .walk(3), .run(0), .run(1), .run(2), .run(3), .sit, .lie, .stretch, .sleep, .tug(0), .tug(1)] { for tail in 0...2 { poses.insert(NyxPose(body: a, tail: tail)) } }
poses.insert(NyxPose(roar: true))
for n in poses {
  let d = NyxArt(n).dots
  precondition(d.compactMap { $0 }.allSatisfy { NyxArt.colors[$0] != nil } && d.compactMap { $0 }.count > 60)
  for y in 0..<NyxArt.height { precondition(d[y * NyxArt.width] == nil && d[(y + 1) * NyxArt.width - 1] == nil, "\(n)") }
  for x in 0..<NyxArt.width { precondition(d[x] == nil && (NyxArt.ground..<NyxArt.height).allSatisfy { d[$0 * NyxArt.width + x] == nil }, "\(n)") }
}
for p in pictures {
  let d = CorinArt(p).dots
  precondition(d.compactMap { $0 }.allSatisfy { CorinArt.colors[$0] != nil })
  for y in 0..<CorinArt.height { precondition(d[y * CorinArt.width] == nil && d[(y + 1) * CorinArt.width - 1] == nil, "\(p)") }
  for x in 0..<CorinArt.width { precondition(d[x] == nil && (p.peek > 0 || (CorinArt.ground + 1..<CorinArt.height).allSatisfy { d[$0 * CorinArt.width + x] == nil }), "\(p)") }
}
print("\(pictures.count) pictures of him and \(poses.count) of her, none cut off")

// MARK: Grub with both
for begin in [30.0, 80, 110] { for mood in 0..<PipTrip.moods { for away in [true, false] { for way in [PipTrip.Way.chase, .lift] {
  var t = PipTrip(away: away, way: way, who: .corin, left: false, far: away ? 80 : 44, room: 600, mood: mood, edge: 825)
  t.nyx = away ? begin : 6
  var last = t.frame.nyx!
  precondition(away ? last.alpha == 1 && last.out == begin : last.alpha == 0)
  while !t.done {
    t.step(dt, edge: 825)
    let f = t.frame, n = f.nyx!
    if n.alpha > 0, last.alpha > 0 { precondition(abs(n.out - last.out) < 22, "\(last.out) \(n.out)") }
    precondition(n.out < 590)
    last = n
  }
  precondition(away ? last.alpha == 0 && t.length < 4 : last.alpha == 1 && last.out == 63 && last.up == 0 && t.length <= 3)
} } } }
print("Grub takes both and brings both back")

// MARK: Names and the one-time change
precondition(Who(m) == .corin && m.flag("Nyx"))
precondition(Who.clean("  Kai\nthe\u{7} second  ") == "Kaithe second" && Who.clean(String(repeating: "a", count: 80)).count == 20 && Who.clean(" \n ") == "")
precondition(Who.corin.name == "Corin")
defaults.set("Kai", forKey: Who.corin.key)
precondition(Who.corin.name == "Kai" && Who.rook.name == "Rook" && Who.pantherName == "Nyx")
defaults.set("Shadow", forKey: Who.panther)
precondition(Who.pantherName == "Shadow")
defaults.set("  ", forKey: Who.corin.key)
precondition(Who.corin.name == "Corin")
let kept: [String: Any] = ["Character": "Rook", "Pip": false, "Pip size": "Big", "Pip energy": "Calm", "Peek": false, "Hide details": true]
kept.forEach { defaults.set($1, forKey: $0) }
Who.moveIn()
precondition(Who(m) == .corin && !m.flag("Pip") && m.str("Pip size") == "Big" && m.str("Pip energy") == "Calm" && !m.flag("Peek") && m.flag("Hide details"))
defaults.set("Rook", forKey: "Character")
Who.moveIn()
precondition(Who(m) == .rook)
defaults.removePersistentDomain(forName: suite)
print("Names are plain and short, and the change to Corin happens once and keeps the rest")

// MARK: Playing together
do {
  var games = Set<String>(), poses = Set<NyxPose>(), his = Set<PipPose>(), toys = Set<Romp.Toy>()
  // Every game, in every order, at any size of gap: she never leaves her part of it, and nothing jumps.
  for far in [30.0, 41, 43, 61, 90, 300] { for both in [false, true] { for a in 0..<4 { for b in 0..<3 {
    var dice = [(Double(a) + 0.5) / 4, (Double(b) + 0.5) / 3]
    let r = Romp(right: true, begin: 24, far: far, both: both, random: { dice.isEmpty ? 0.5 : dice.removeFirst() })
    precondition(r.rounds.last!.game == .scratch && Set(r.rounds.map { "\($0.game)" }).count == r.rounds.count && r.length > 5 && r.length < 20, "\(r.length)")
    r.rounds.forEach { precondition(Romp.needs($0.game) <= far && ($0.game != .hoop || both)); games.insert("\($0.game)") }
    var last: Romp.Frame?, t = 0.0
    while t < r.length { let f = r.frame(t); t += 0.02
      precondition(f.out <= r.reach.hers + 0.01 && f.out >= -r.reach.his - 0.01 && f.up >= 0 && f.up <= 12)
      if let l = last { precondition(abs(l.out - f.out) < 4.1, "\(t) \(l.out) \(f.out) \(r.rounds)") }
      if let toy = f.toy { toys.insert(toy.0); precondition(toy.up >= 0 && toy.up <= 20 && toy.out <= far + 10) }
      poses.insert(f.hers); his.insert(f.he); last = f } } } } }
  precondition(games == ["fetch", "string", "wrestle", "hoop", "scratch"] && toys.count == 9)
  for p in his { for who in Who.allCases { precondition(who.dots(p).compactMap { $0 }.allSatisfy { who.colors[$0] != nil }) } }
  for t in toys { let d = RompArt.dots(t); precondition(d.contains { $0 != nil } && d.compactMap { $0 }.allSatisfy { RompArt.colors[$0] != nil }) }
  // In the real story: all three, by day and at the fire. Never with icons, Reduce Motion, without her, or without room.
  final class D { var v: UInt64; init(_ v: UInt64) { self.v = v &* 977 &+ 3 }; func roll() -> Double { v = v &* 6364136223846793005 &+ 1442695040888963407; return Double(v >> 33) / Double(UInt64(1) << 31) } }
  func story(_ who: Who, _ seed: UInt64, _ night: Night, _ seconds: Double, _ change: (inout Show.Input) -> Void = { _ in }, _ each: (inout Show, inout Show.Input, Moment) -> Void = { _, _, _ in }) -> Int {
    var s = Show(away: false), i = Show.Input(), n = 0, was = false; let a = D(seed), b = D(seed + 99); s.he.random = { a.roll() }; s.she.random = { b.roll() }
    i.world = PipWorld(strip: 6...1464, solid: 645...825); i.world.night = night; i.who = who; i.company = true; change(&i)
    for _ in 0..<Int(seconds / 0.04) { let m = s.step(0.04, i), on = s.he.act == .romp
      if on && !was { n += 1 }; was = on
      if on, let f = m[.nyx] { precondition(f.x - 10 >= 5.9 && f.x + 10 <= 1464.1 && (f.x + 10 <= 645.1 || f.x - 10 >= 824.9), "\(f.x)")
        if let c = s.he.camp, c.fire { precondition((f.x > s.he.x!) == c.left && m[.fire] != nil) } }
      if !on { precondition(m[.toy] == nil && s.she.act != .romp, "\(who) \(night) he \(s.he.act) \(s.he.t) she \(s.she.act) toy \(m[.toy] != nil)") }
      each(&s, &i, m) }
    return n }
  for who in Who.allCases { for night in [Night.day, .evening] { let n = (1...3).reduce(0) { $0 + story(who, UInt64($1), night, 900) }; precondition(n >= 6 && n < 45, "\(who) \(night) \(n)") } }
  precondition(story(.corin, 4, .sleep, 600) <= 1)
  precondition(story(.corin, 5, .day, 900, { $0.company = false }) == 0 && story(.corin, 5, .evening, 900, { $0.world.calm = true }) == 0 && story(.corin, 5, .day, 900, { $0.world.items = [6...645, 900...960, 1010...1464] }) == 0)
  // Broken off at once for icons, a message, being sent away, Home, and when she is picked up.
  for kind in 0..<5 { var hits = 0, since = -1
    _ = story(.corin, UInt64(kind + 20), .day, 900) { s, i, m in
      if since >= 0 { since += 1
        if since == 3 { precondition(s.he.act != .romp && m[.toy] == nil, "\(kind)") }
        if since > 200 { i.world.items = nil; i.errand = false; i.on = true; i.world.solid = 645...825; i.world.closed = true; if since > 900 { since = -1 } }
      } else if s.he.act == .romp, s.he.t > 2 { hits += 1; since = 0
        switch kind { case 0: i.world.items = [900...920]; case 1: i.errand = true; case 2: i.on = false; case 3: i.world.solid = 366...1104; i.world.closed = false; default: s.she.seize(); s.she.release() } } }
    precondition(hits > 1, "\(kind) \(hits)") }
  print("They fetch, chase the string, wrestle and jump, all three with her, and stop at once when something comes up")
}

// MARK: Their windows
let barWindow = entry(0, 1470, layer: 24)
func entry(_ x: Double, _ width: Double, layer: Int, y: Double = 0, height: Double = 33, pid: Int32 = 9, alpha: Double = 1) -> [String: Any] {
  [kCGWindowBounds as String: ["X": x, "Y": y, "Width": width, "Height": height] as NSDictionary, kCGWindowLayer as String: layer,
   kCGWindowOwnerPID as String: pid, kCGWindowAlpha as String: alpha]
}
defaults.set(false, forKey: "Hover")
do { let c = Calendar.current.dateComponents([.hour, .minute], from: Date()), t = c.hour! * 60 + c.minute!; for (k, d) in [("Camp from", 600), ("Sleep from", 700), ("Wake at", 800)] { defaults.set((t + d) % 1440, forKey: k) } } // Broad daylight, whatever the clock says.
host.window = Panel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
host.window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.statusWindow)) + 2)
let view = NSHostingView(rootView: Root().environmentObject(m))
view.sizingOptions = []
host.window.contentView = view
host.status = NSStatusBar.system.statusItem(withLength: 0)
host.status.isVisible = false
host.layout()
if let screen = PipKeeper.screen {
  let keeper = host.pip
  var now = 1000.0
  let away = NSPoint(x: 300, y: 300)
  keeper.list = { [barWindow] }
  keeper.playing = { false }
  func run(_ seconds: Double) { for _ in 0..<Int((seconds / dt).rounded()) { now += dt; keeper.tick(now, pointer: away) } }
  run(5)
  var him: Bool { keeper.visible && (keeper.moment[.he]?.alpha ?? 0) > 0 }
  var her: Bool { keeper.visible && (keeper.moment[.nyx]?.alpha ?? 0) > 0 }
  // Either may just be passing through the gate, out of sight for a moment.
  func wait(_ done: () -> Bool) { var t = 0.0; while !done() { run(0.1); t += 0.1; precondition(t < 9) } }
  wait { him && her }
  let win = keeper.window!
  precondition(him && her && win.ignoresMouseEvents && !win.canBecomeKey && !win.canBecomeMain && win.level == PipKeeper.level)
  // Same ground: her paws and his boots.
  func low(_ c: Cell) -> Int { let d = c.drawing; return d.y + d.dots.lastIndex { $0 != nil }! / d.width }
  precondition(low(.he(.corin, PipPose(), false)) == Cell.ground - 1 && low(.nyx(NyxPose(), false)) == Cell.ground - 1)
  // Off and on again.
  defaults.set(false, forKey: "Nyx")
  run(1)
  wait { him }
  precondition(him && !her && keeper.she.act == .gone)
  run(20)
  precondition(!her)
  defaults.set(true, forKey: "Nyx")
  run(4)
  wait { her }
  // Away together, and back together, on both sides.
  for side in [true, false, true, false] {
    keeper.brain.put(side ? 300 : 1200, left: !side, calm: true)
    keeper.she.put(side ? 281 : 1219, left: false)
    run(0.1)
    CharacterSwitch.toggle(m)
    run(0.1)
    precondition(keeper.trip?.nyx != nil)
    run(5)
    precondition(!him && !her && keeper.away == true && keeper.moment[.door] == nil)
    CharacterSwitch.toggle(m)
    run(0.1)
    precondition(keeper.trip?.nyx != nil)
    var time = 0.1
    while keeper.trip != nil { run(0.05); time += 0.05; precondition(time < 3.5) }
    precondition(him && her && (keeper.brain.x! < 735) == side && (keeper.she.x! < 735) == side)
    run(2)
  }
  // A message once, with her there.
  m.messages.post(Message(kind: .claude, text: "Claude finished: photo-album", short: "Claude finished", page: "Claude"))
  var shows = 0, was = false
  for _ in 0..<400 { run(0.1); let on = keeper.bubble.window?.isVisible == true; if on && !was { shows += 1 }; was = on }
  precondition(shows == 1 && m.messages.missed.count == 1 && m.messages.current == nil)
  // She keeps the others company as well.
  defaults.set("Rook", forKey: "Character")
  run(1)
  wait { him && her }
  defaults.set("Corin", forKey: "Character")
  defaults.set("Big", forKey: "Pip size")
  run(5)
  wait { her }
  precondition(her && win.frame.height == screen.safeAreaInsets.top + 20 && !NSApp.isActive)
  keeper.locked = true
  run(0.2)
  precondition(!him && !her)
  print("Clicks pass through her too, and she comes and goes with him")
} else {
  print("SKIPPED: their windows, because this Mac shows no built-in display with a notch right now")
}
host.window.orderOut(nil)
defaults.removePersistentDomain(forName: suite)

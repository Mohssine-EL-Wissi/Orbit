// The character: his gaps, his manners and his window.
let app = NSApplication.shared
// Also after a run that stopped halfway.
defaults.removePersistentDomain(forName: "local.OrbitPipTest")
let m = host.m
struct Dice { var s: UInt64; mutating func roll() -> Double { s = s &* 6364136223846793005 &+ 1442695040888963407; return Double(s >> 33) / Double(UInt64(1) << 31) } }
func pip(_ seed: UInt64) -> PipBrain {
  var d = Dice(s: seed)
  var b = PipBrain()
  b.random = { d.roll() }
  return b
}
let dt = 0.025
let half: CGFloat = 7
// The real strip: 1470 points, notch from 645 to 825, and 13 marks that touch each other.
let edges: [CGFloat] = [852, 892, 936, 974, 1012, 1049, 1082, 1126, 1164, 1206, 1238, 1280, 1311, 1472]
let marks = zip(edges, edges.dropFirst()).map { a, b in a + min(8, (b - a) * 0.22)...b - min(8, (b - a) * 0.22) }
let menuNames: [ClosedRange<CGFloat>] = [18...32, 50...100, 118...150, 168...200]
var open = PipWorld(strip: 6...1464, solid: 645...825)
var busy = open
busy.items = marks + [0...645]
var named = open
named.items = marks + menuNames

// MARK: Gaps
precondition(open.gaps(14) == [6...645, 825...1464])
precondition(open.gaps(700).isEmpty)
let g = busy.gaps(14)
precondition(g.count == 13 && g[0] == 825...860 && g.allSatisfy { $0.lowerBound >= 825 }, "\(g)")
precondition(named.gaps(14).contains(200...645) && named.gaps(14).contains(32...50))
precondition(PipWorld(strip: 0...100, solid: 40...60, items: [10...30, 20...45, 90...200]).gaps(1) == [0...10, 60...90])
precondition(PipWorld(strip: 0...100, solid: 40...60, items: [-5...200]).gaps(1).isEmpty)
print("Gaps between items are found, and overlaps are joined")

// Never on the island, and in the strip, whatever happens.
func fits(_ x: CGFloat, _ w: PipWorld) -> Bool { w.gaps(14).contains { $0.lowerBound <= x - half + 0.1 && x + half - 0.1 <= $0.upperBound } }

// MARK: Free
var visited = Set<Int>()
var sides = Set<Bool>()
var acts = Set<String>()
var behind = 0
for seed in 1...12 {
  var b = pip(UInt64(seed))
  var before: CGFloat?
  var w = open
  w.music = seed % 2 == 0
  w.peeks = true
  b.who = Who.allCases[seed % 3]
  for _ in 0..<Int(900 / dt) {
    b.step(dt, w)
    let x = b.x!
    if !fits(x, w) {
      precondition([.enter, .inside, .leave].contains(b.act), "\(b.act) at \(x)")
      // Out of sight only once the door hides him.
      if x > 646 + half && x < 824 - half { precondition(b.alpha == 0) }
    }
    if [.knock, .opening, .enter, .leave].contains(b.act) { precondition(b.door != nil) }
    // Out of sight behind the open gate, on his way through.
    if b.act == .inside { precondition(b.alpha == 0); behind += 1 }
    precondition(x >= 13 - 0.1 && x <= 1457.1)
    if let p = before, b.alpha > 0, b.act != .leave { precondition(abs(x - p) < 3) }
    before = b.alpha > 0 ? x : nil
    visited.insert(Int(x / 100))
    sides.insert(x < 645)
    acts.insert("\(b.act)")
  }
}
precondition(sides.count == 2 && behind > 0 && visited.count >= 12, "\(visited.count)")
for a in ["walk", "run", "idle", "turn", "stop", "sit", "wave", "yawn", "sleep", "jump", "look", "swing", "dance", "against", "polish", "warm", "nod", "stretch", "peek", "stare", "knock", "opening", "enter", "inside", "leave"] { precondition(acts.contains(a), a) }
print("Roams both sides, stops at the island, uses the door, and does everything he knows")

// MARK: Items
for (n, w) in [busy, named].enumerated() {
  var moves = 0
  for seed in 1...20 {
    var b = pip(UInt64(seed * 7 + n))
    for _ in 0..<Int(Double(seed) * 9 / dt) { b.step(dt, open) }
    let was = b.x!
    let stays = fits(was, w)
    b.step(dt, w)
    var gap: ClosedRange<CGFloat>?
    var settled = 0.0
    for i in 0..<Int(240 / dt) {
      b.step(dt, w)
      if [.hop, .fadeOut, .gone].contains(b.act) {
        precondition(Double(i) * dt < 1.5, "still moving after \(Double(i) * dt) s")
        precondition(!stays, "left a place that fits")
        continue
      }
      precondition(fits(b.x!, w) && b.door == nil, "\(b.act) on an item at \(b.x!)")
      let now = w.gaps(14).first { $0.contains(b.x!) }!
      if gap == nil { gap = now; settled = Double(i) * dt }
      precondition(gap == now, "crossed an item")
      if b.act == .walk { moves += 1 }
    }
    precondition(settled < 1.5 && (!stays || gap!.contains(was)))
    // And free again afterwards.
    var far: CGFloat = 0
    let start = b.x!
    for _ in 0..<Int(240 / dt) { b.step(dt, open); far = max(far, abs(b.x! - start)) }
    precondition(far > 60, "still stuck")
  }
  precondition(moves > 0)
}
print("Stays between the same two items until they are gone, then roams again")

// MARK: Something appears where he stands
func standing(_ x: CGFloat, in w: PipWorld) -> PipBrain {
  for seed in 1...4000 {
    var b = pip(UInt64(seed))
    for _ in 0..<Int(40 / dt) { b.step(dt, w); if abs(b.x! - x) < 2 && b.act == .idle { return b } }
  }
  fatalError("never there")
}
var b = standing(900, in: open)
var w = open
w.items = [890...905]
b.step(dt, w)
precondition(b.act == .hop)
var top = 0
var time = 0.0
while b.act == .hop { b.step(dt, w); time += dt; top = max(top, b.pose(calm: false).lift) }
precondition(time < 0.4 && top >= 4 && fits(b.x!, w) && abs(b.x! - 900) < 25)
// The gap he hops to closes too, and then nothing is left.
b = standing(900, in: open)
b.step(dt, w)
var none = open
none.items = [0...1470]
for _ in 0..<20 { b.step(dt, none) }
precondition(b.act == .gone && b.alpha == 0)
for _ in 0..<400 { b.step(dt, none); precondition(b.alpha == 0) }
for _ in 0..<80 { b.step(dt, open) }
precondition(b.alpha == 1 && fits(b.x!, open))
// Far away or on the other side he fades instead of flying over things.
b = standing(900, in: open)
w.items = [0...645, 700...1300]
b.step(dt, w)
precondition(b.act == .fadeOut)
for _ in 0..<40 { b.step(dt, w); precondition(b.alpha == 0 || fits(b.x!, w) || b.act == .fadeOut) }
precondition(b.alpha > 0 && b.x! >= 1307)
// The island grows for music while he stands beside it.
b = standing(850, in: open)
var wide = open
wide.solid = 603...867
b.step(dt, wide)
precondition(b.act == .hop)
for _ in 0..<40 { b.step(dt, wide) }
precondition(fits(b.x!, wide))
// Always between items, as on the desktop: once to a much bigger gap on the same side.
b = pip(3)
var desk = open
desk.items = [830...836, 852...900, 1100...1464, 0...645]
b.step(dt, desk)
desk.steady = true
for _ in 0..<Int(60 / dt) { b.step(dt, desk) }
precondition((900...1100).contains(b.x!) && b.alpha == 1)
print("Hops aside, fades when nothing fits and comes back, and makes room for the island")

// MARK: Home and the island are solid
for seed in 1...30 {
  // It opens while he is anywhere, also right where he stands.
  for half in [260.0, 369.0] {
    var b = pip(UInt64(seed * 31))
    b.heavy = seed % 2 == 0
    for _ in 0..<Int(Double(seed) * 6 / dt) { b.step(dt, open) }
    if [.enter, .inside, .leave].contains(b.act) { continue }
    var home = open
    home.closed = false
    home.solid = CGFloat(735 - half)...CGFloat(735 + half)
    let was = b.x!
    let free = fits(was, home)
    var out = 0.0
    for i in 0..<Int(120 / dt) {
      b.step(dt, home)
      precondition(b.alpha == 1, "vanished while \(b.act)")
      precondition(b.door == nil && ![.knock, .enter, .inside].contains(b.act))
      if !fits(b.x!, home) { precondition(b.act == .hop); out = Double(i) * dt }
    }
    precondition(free ? out == 0 : out < 0.6, "\(free) \(out)")
    // Off to the nearer side.
    if !free && abs(was - 735) > 20 { precondition((b.x! < 735) == (was < 735)) }
  }
}
// Running straight at it: he brakes right beside it, stands, looks, and is never out of sight.
var braked = 0
for seed in 1...3000 {
  var b = pip(UInt64(seed * 13))
  for _ in 0..<Int(60 / dt) where b.act != .run { b.step(dt, open) }
  guard b.act == .run, b.x! > 830, b.left else { continue }
  var home = open
  home.closed = false
  home.solid = 366...max(830, b.x! - 30)
  let wall = home.solid.upperBound
  while b.act == .run { b.step(dt, home); precondition(b.alpha == 1 && b.x! - half >= wall - 0.1) }
  if abs(b.x! - half - wall) < 0.5 {
    precondition(b.act == .stop && b.left)
    while b.act == .stop { b.step(dt, home) }
    precondition(b.act == .stare && b.left || b.act == .against && !b.left, "\(b.act)")
    braked += 1
  }
}
precondition(braked > 3, "\(braked)")
// Home over the whole width: nowhere to go, so only then he fades.
var full = open
full.solid = 0...1470
full.closed = false
b = standing(900, in: open)
for _ in 0..<40 { b.step(dt, full) }
precondition(b.act == .gone)
print("Brakes and stops at Home and the island, jumps aside when they open on him, and stays in sight")

// MARK: The door
func until(_ a: PipBrain.Act, _ w: PipWorld) -> PipBrain {
  for seed in 1...400 {
    var b = pip(UInt64(seed * 3))
    for _ in 0..<Int(200 / dt) { b.step(dt, w); if b.act == a { return b } }
  }
  fatalError("never \(a)")
}
b = until(.knock, open)
let startSide = b.x! < 645
precondition(b.left == !startSide && abs(startSide ? 645 - half - PipBrain.doorWidth - b.x! : b.x! - 825 - half - PipBrain.doorWidth) < 1.5)
var order = [PipBrain.Act]()
while b.act != .idle { b.step(dt, open); if order.last != b.act { order.append(b.act) } }
precondition(order == [.knock, .opening, .enter, .inside, .leave, .idle], "\(order)")
precondition((b.x! < 645) != startSide && fits(b.x!, open) && b.alpha == 1 && b.door != nil)
for _ in 0..<20 { b.step(dt, open) }
precondition(b.door == nil)
// Home, the island or menu items get in the way at every stage.
for stage in [PipBrain.Act.knock, .opening, .enter, .inside, .leave] {
  var home = open
  home.closed = false
  home.solid = 366...1104
  for w in [home, busy] {
    var b = until(stage, open)
    b.step(dt, w)
    for _ in 0..<80 { b.step(dt, w); precondition(![.knock, .opening, .enter, .inside, .leave].contains(b.act)) }
    precondition(b.alpha == 1 && fits(b.x!, w) && b.door == nil, "\(stage)")
  }
}
for step in 0...4 { precondition(DoorArt.dots(step).count == DoorArt.width * DoorArt.height && DoorArt.dots(step).compactMap { $0 }.allSatisfy { DoorArt.colors[$0] != nil }) }
print("Knocks, goes in, and comes out on the other side, but only at the closed island")

// MARK: Peek, pointer and messages
var peeking = open
peeking.peeks = true
b = until(.peek, peeking)
var depth = 0
var looks = Set<Int>()
var closedEyes = false
var length = 0.0
while b.act == .peek { let p = b.pose(calm: false); depth = max(depth, p.peek); looks.insert(p.glance); if p.eyes == .closed { closedEyes = true }; b.step(dt, peeking); length += dt }
precondition(depth == 9 && looks == [-1, 0, 1] && closedEyes && length < 4)
b = until(.peek, peeking)
b.step(dt, open)
precondition(b.act != .peek)
b = pip(9)
for _ in 0..<Int(1800 / dt) { b.step(dt, open); precondition(b.act != .peek) }
var nearby = open
b = standing(900, in: open)
nearby.near = 930
var watched = false
for _ in 0..<Int(20 / dt) { b.step(dt, nearby); if b.act == .watch { watched = true } }
precondition(watched)
var asking = open
asking.solid = 475...995
asking.closed = false
asking.request = true
b = pip(4)
var pointed = false
for _ in 0..<Int(30 / dt) { b.step(dt, asking); if b.act == .point { pointed = true; precondition(b.left == (b.x! > 735)) } }
precondition(pointed)
// Told from wherever he is, whatever he is doing, within a few seconds.
for seed in 1...60 {
  for w in [open, busy, asking, calmWorld()] {
    var b = pip(UInt64(seed * 5))
    for _ in 0..<Int(Double(seed) * 3 / dt) { b.step(dt, w) }
    b.errand = true
    var time = 0.0
    var rang = false
    while !b.speaking { b.step(dt, w); time += dt; if b.act == .ring { rang = true }; precondition(time < 9, "\(b.act)") }
    precondition(rang && b.alpha == 1 && fits(b.x!, w))
    let spot = b.x!
    for _ in 0..<200 { b.step(dt, w); precondition(b.speaking && b.x == spot) }
    b.errand = false
    b.step(dt, w)
    precondition(b.act != .tell && b.act != .ring)
  }
}
func calmWorld() -> PipWorld { open.with(calm: true) }
print("Peeks only when allowed, looks at the pointer, points at requests, and rings before he speaks")

// MARK: Reduce Motion
b = pip(5)
var calm = open
calm.calm = true
for _ in 0..<40 { b.step(dt, calm) }
let place = b.x!
var emotes = 0
var poses = Set<PipPose>()
var prior = b.act
for _ in 0..<Int(1200 / dt) {
  b.step(dt, calm)
  precondition(b.x == place && [.idle, .look, .sit, .wave, .yawn, .fadeIn].contains(b.act))
  if b.act != prior && b.act != .idle { emotes += 1 }
  prior = b.act
  if b.act == .idle { poses.insert(b.pose(calm: true)) }
}
precondition(poses.count == 1 && (15...80).contains(emotes), "\(poses.count) \(emotes)")
b.step(dt, busy.with(calm: true))
print("With Reduce Motion he stands still, with a rare quiet emote")

// MARK: Pictures
var all = Set<PipPose>()
for seed in 1...3 {
  var b = pip(UInt64(seed + 50))
  for i in 0..<Int(900 / dt) {
    var w = i % 60000 < 5000 ? busy : open
    w.music = true
    w.peeks = true
    b.errand = i % 9000 < 300
    b.step(dt, w)
    all.insert(b.pose(calm: false))
  }
}
for p in all { for (dots, colors) in Who.allCases.map({ ($0.dots(p), $0.colors) }) {
  let a = (dots: dots, 0)
  let used = a.dots.filter { $0 != nil }.count
  precondition(used > 40 && a.dots.compactMap { $0 }.allSatisfy { colors[$0] != nil })
  // Only a peek goes below the strip.
  precondition(p.peek > 0 || (PipArt.ground + 1..<PipArt.height).allSatisfy { y in (0..<PipArt.width).allSatisfy { a.dots[y * PipArt.width + $0] == nil } }, "\(p)")
  // Nothing is cut off at the edge of the picture.
  for y in 0..<PipArt.height { precondition(a.dots[y * PipArt.width] == nil && a.dots[(y + 1) * PipArt.width - 1] == nil, "\(p)") }
  for x in 0..<PipArt.width { precondition(a.dots[x] == nil && a.dots[(PipArt.height - 1) * PipArt.width + x] == nil, "\(p)") }
} }
// Standing, he is as wide as the gap he asks for.
for stand in Who.allCases.map({ $0.dots(PipPose()) }) {
  let columns = (0..<PipArt.width).filter { x in (0..<PipArt.height).contains { stand[$0 * PipArt.width + x] != nil } }
  precondition(columns.count == 14 && columns.first! == PipArt.width - 1 - columns.last!, "\(columns)")
}
precondition(all.count > 40)
print("\(all.count) different pictures, none cut off")

// MARK: The menu bar, from the window list
func entry(_ x: Double, _ width: Double, layer: Int, y: Double = 0, height: Double = 33, pid: Int32 = 9, alpha: Double = 1) -> [String: Any] {
  [kCGWindowBounds as String: ["X": x, "Y": y, "Width": width, "Height": height] as NSDictionary, kCGWindowLayer as String: layer,
   kCGWindowOwnerPID as String: pid, kCGWindowAlpha as String: alpha]
}
let display = CGRect(x: 0, y: 0, width: 1470, height: 956)
func read(_ l: [[String: Any]]) -> PipBar { PipBar.read(l, screen: display, strip: 32, own: 1) }
let barWindow = entry(0, 1470, layer: 24)
let iconWindows = zip(edges, edges.dropFirst()).map { entry($0, $1 - $0, layer: 25) }
precondition(read([barWindow, entry(0, 1470, layer: 26, alpha: 0), entry(603, 264, layer: 27, pid: 1)]) == .hidden)
precondition(read([barWindow] + iconWindows) == .showing(marks))
precondition(read([entry(-300, 1470, layer: 24), entry(1234, 1470, layer: 24)] + iconWindows) == .moving)
precondition(read([barWindow, entry(900, 40, layer: 25, pid: 1), entry(900, 300, layer: 25, height: 400), entry(2000, 40, layer: 25), entry(900, 40, layer: 25, y: 500), entry(900, 40, layer: 25, alpha: 0)]) == .hidden)
let name = PipMenus.name(100, 60, "File", bold: false)
precondition(name.lowerBound > 105 && name.upperBound < 155 && abs(name.lowerBound + name.upperBound - 260) < 0.1)
print("Knows from the window list when items show, and waits while a Space slides")

// MARK: Grub
var tripPictures = Set<PipPose>(), grubs = Set<GrubArt.Look>()
for who in Who.allCases { for left in [true, false] { for mood in 0..<PipTrip.moods { for away in [true, false] { for way in [PipTrip.Way.chase, .lift] {
  for (far, room) in away ? [(8.0, 600.0), (24, 600), (60, 90), (300, 600), (590, 600)] : [(44.0, 600.0), (70, 600)] {
  func fresh() -> PipTrip { PipTrip(away: away, way: way, who: who, left: left, far: far, room: room, mood: mood, edge: 645) }
  var t = fresh()
  var frames = [t.frame]
  while !t.done { t.step(0.025, edge: 645); frames.append(t.frame) }
  precondition(t.stays == !away)
  precondition(way == .lift ? (1...1.4).contains(t.length) : (2.6...4.4).contains(t.length), "\(t.length)")
  // Starts and ends where he stands, with the gate shut, and nothing left over.
  let here = away ? frames.first! : frames.last!, gone = away ? frames.last! : frames.first!
  precondition(here.he.alpha == 1 && here.he.out == far && here.he.up == 0 && gone.he.alpha == 0)
  for f in [frames.first!, frames.last!] { precondition(f.door == 0 && f.grub == nil && f.dust == nil && (way == .lift || f.arm == nil)) }
  for (a, b) in zip(frames, frames.dropFirst()) {
    // Smooth, never past the end of the strip, and gone only behind the gate or above the screen.
    precondition(abs(a.he.out - b.he.out) < 20, "\(mood) \(a.he.out) \(b.he.out)")
    if let x = a.grub, let y = b.grub, a.look != .eyes(0), a.look != .eyes(1) { precondition(abs(x.out - y.out) < 24, "\(x.out) \(y.out)") }
    precondition(b.he.out <= max(far, room - 10) + 1 && b.he.up >= 0 && b.most <= max(far, room) + 12)
    if a.he.alpha != b.he.alpha { precondition(way == .lift ? max(a.he.up, b.he.up) > 28 : min(a.he.out, b.he.out) < -7 && a.door == 1, "\(a.he) \(b.he)") }
  }
  for f in frames { tripPictures.insert(f.pose); if f.grub != nil { grubs.insert(f.look) } }
  if way == .chase {
    let seen = Set(frames.filter { $0.grub != nil }.map(\.look))
    precondition(seen.contains(.eyes(0)) && seen.contains(.eyes(1)))
    if away {
      // He trips once, gets up, catches him and carries him home.
      precondition(seen.isSuperset(of: [.run(0), .trip(0), .trip(1), .grab, .carry(0)]))
      let falls = frames.indices.filter { if case .trip = frames[$0].look { frames[$0].grub != nil } else { false } }
      precondition(falls.last! - falls.first! == falls.count - 1)
      precondition(frames.contains { if case .hold = $0.grip { $0.he.up == 5 } else { false } })
    } else { precondition(seen.contains(.push(0)) && !seen.contains(.grab)) }
  } else { precondition(frames.allSatisfy { $0.grub == nil && $0.door == 0 } && frames.contains { $0.grip == .reach(1) }) }
  // Backwards from anywhere: the same way back.
  for turn in stride(from: 0.1, to: t.length, by: 0.37) {
    var t = fresh()
    while t.t < turn { t.step(0.025, edge: 645) }
    var last = t.frame.he.out
    t.forward = false
    while !t.done { t.step(0.025, edge: 645); precondition(abs(t.frame.he.out - last) < 20); last = t.frame.he.out }
    precondition(t.stays == away && t.t == 0)
  }
} } } } } }
for p in tripPictures { for (d, colors) in Who.allCases.map({ ($0.dots(p), $0.colors) }) {
  precondition(d.compactMap { $0 }.allSatisfy { colors[$0] != nil })
  for y in 0..<PipArt.height { precondition(d[y * PipArt.width] == nil && d[(y + 1) * PipArt.width - 1] == nil, "\(p)") }
  for x in 0..<PipArt.width { precondition(d[x] == nil && (PipArt.ground + 1..<PipArt.height).allSatisfy { d[$0 * PipArt.width + x] == nil }, "\(p)") }
} }
// Grub is never cut off, and has every colour he needs.
for d in grubs.map(GrubArt.dots) + [GrubArt.hold(0), GrubArt.hold(1), GrubArt.reach(0), GrubArt.reach(1), GrubArt.dust(0), GrubArt.dust(1), GrubArt.dust(2)] {
  precondition(d.count == 48 * 26 && d.compactMap { $0 }.allSatisfy { GrubArt.colors[$0] != nil })
  for y in 0..<26 { precondition(d[y * 48] == nil && d[y * 48 + 47] == nil) }
}
// Reduce Motion: he only fades where he stands.
var fading = PipTrip(away: true, way: .fade, who: .rook, left: true, far: 200, mood: 0, edge: 645)
while !fading.done { let a = fading.frame; precondition(a.he.out == 200 && a.grub == nil && a.door == 0 && a.arm == nil); fading.step(0.05, edge: 645); precondition(fading.frame.he.alpha < a.he.alpha) }
precondition(fading.frame.he.alpha == 0 && fading.t < 0.31)
// The edge follows an opening island without a jump.
var follow = PipTrip(away: true, who: .rook, left: true, far: 50, mood: 0, edge: 645)
for _ in 0..<20 { let e = follow.edge; follow.step(0.025, edge: 475); precondition(abs(follow.edge - e) <= 40.01) }
precondition(follow.edge == 475)
// With icons around, nobody is ever drawn on one of them, whenever they come up.
do {
  let marks: [ClosedRange<CGFloat>] = [300...380, 900...930, 1000...1100, 1130...1464]
  for at in [-1.0, 0.3, 0.9, 1.3, 2.2, 3.0] { for x in [CGFloat(960), 860, 200, 500] { for back in [true, false] {
    var s = Show(away: back), i = Show.Input(); i.world = open; i.company = true; i.on = true
    s.he.random = { 0.4 }; s.she.random = { 0.4 }
    if back { i.on = false; _ = s.step(0.02, i); i.on = true } else { s.he.put(x, left: false, calm: true); _ = s.step(0.02, i); i.on = false }
    if at < 0 { i.world.items = marks }
    var t = 0.0, since = 0.0
    repeat {
      let m = s.step(0.02, i); t += 0.02
      if t > at { i.world.items = marks; since += 0.02 }
      precondition(t < 6)
      if since > 0.3, s.trip != nil || m.front { for k in [Moment.Slot.he, .grub, .nyx] { if let q = m[k], q.alpha > 0, x != 200 || k != .he { precondition(!marks.contains { $0.contains(q.x) }, "\(at) \(x) \(back) \(t) \(s.trip.map { ($0.frame.most, $0.frame.he) } as Any) \(k) \(q.x)") } } }
    } while s.trip != nil
    precondition(s.away == !i.on)
  } } }
}
print("Grub fetches him and brings him back, from both sides, four ways, and backwards from anywhere (\(tripPictures.count) pictures of him, \(grubs.count) of Grub)")

// MARK: His window
defaults.set(false, forKey: "Hover")
do { let c = Calendar.current.dateComponents([.hour, .minute], from: Date()), t = c.hour! * 60 + c.minute!; for (k, d) in [("Camp from", 600), ("Sleep from", 700), ("Wake at", 800)] { defaults.set((t + d) % 1440, forKey: k) } } // Broad daylight, whatever the clock says.
defaults.set("Rook", forKey: "Character")
host.window = Panel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
host.window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.statusWindow)) + 2)
let view = NSHostingView(rootView: Root().environmentObject(m))
view.sizingOptions = []
host.window.contentView = view
host.status = NSStatusBar.system.statusItem(withLength: 0)
host.status.isVisible = false
host.layout()
if let screen = PipKeeper.screen {
  let island = host.window.frame
  let keeper = host.pip
  let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
  var now = 1000.0
  let away = NSPoint(x: 300, y: 300)
  keeper.list = { [barWindow] }
  keeper.playing = { false }
  func run(_ seconds: Double, _ at: NSPoint = away, _ each: () -> Void = {}) { for _ in 0..<Int(seconds / dt) { now += dt; keeper.tick(now, pointer: at); each() } }
  run(3)
  let win = keeper.window!
  var seen: Bool { keeper.visible && win.isVisible && (keeper.moment[.he]?.alpha ?? 0) > 0 }
  var tube: Bool { keeper.visible && keeper.moment[.grub] != nil }
  precondition(win.isVisible && win.ignoresMouseEvents && !win.canBecomeKey && !win.canBecomeMain && !win.hasShadow && !win.isOpaque)
  precondition(win.level.rawValue < host.window.level.rawValue && win.level.rawValue > Int(CGWindowLevelForKey(.statusWindow)))
  precondition(win.collectionBehavior.contains([.ignoresCycle, .canJoinAllSpaces, .stationary, .fullScreenAuxiliary]) && win.isExcludedFromWindowsMenu)
  // One window for everything, as wide as the screen, and only as deep as a peek.
  precondition(win.frame.width == screen.frame.width && win.frame.maxY == screen.frame.maxY && win.frame.height == screen.safeAreaInsets.top + 13, "\(win.frame)")
  run(120) {
    // Out of sight only behind his own door.
    precondition(win.isVisible && (seen || [.enter, .inside, .leave].contains(keeper.brain.act)) && host.window.frame == island)
  }
  // Items show: he stays, and the closed island doesn't move.
  keeper.list = { [barWindow] + iconWindows }
  let up = NSPoint(x: 1000, y: screen.frame.maxY - 1)
  run(2, up)
  let kept = keeper.brain.x!
  run(30, up) { precondition(abs(keeper.brain.x! - kept) < 40 && host.window.frame == island) }
  keeper.list = { [barWindow] }
  run(1)
  m.expanded = true
  // Home at its usual size: he is beside it, in sight, and never on it.
  let homeFrame = NSRect(x: screen.frame.midX - 369, y: screen.frame.maxY - 450, width: 738, height: 450)
  host.window.setFrame(homeFrame, display: false)
  run(1)
  run(20) {
    let b = keeper.brain
    precondition(seen && (b.x! + half <= homeFrame.minX || b.x! - half >= homeFrame.maxX), "\(b.act) \(b.x!)")
    precondition(keeper.moment[.door] == nil)
  }
  m.expanded = false
  host.window.setFrame(island, display: false)
  run(1)
  precondition(win.isVisible)
  // A Space sliding past: nothing changes.
  keeper.list = { [entry(-300, 1470, layer: 24)] }
  run(0.6)
  run(3) { precondition(seen || [.enter, .inside, .leave].contains(keeper.brain.act)) }
  keeper.list = { [barWindow] }
  run(1)
  // A message: one bubble under him, and only the bubble takes clicks.
  let said = m.messages
  said.post(Message(kind: .claude, text: "Claude finished: photo-album", short: "Claude finished", page: "Claude"))
  var time = 0.0
  while keeper.bubble.window?.isVisible != true { run(0.05); time += 0.05; precondition(time < 9) }
  let bubble = keeper.bubble.window!
  precondition(!bubble.ignoresMouseEvents && win.ignoresMouseEvents && !bubble.canBecomeKey && !bubble.canBecomeMain)
  precondition(bubble.contentView!.acceptsFirstMouse(for: nil))
  precondition(bubble.frame.width <= 264 && bubble.frame.height < 80 && screen.frame.contains(bubble.frame), "\(bubble.frame)")
  precondition(bubble.frame.minX <= keeper.brain.x! && bubble.frame.maxX >= keeper.brain.x! && bubble.frame.maxY <= screen.frame.maxY - 32)
  // The pointer on it keeps it. Otherwise it goes after its time, once, and is listed on Home.
  run(20, NSPoint(x: bubble.frame.midX, y: bubble.frame.midY))
  precondition(bubble.isVisible && said.missed.isEmpty)
  run(9)
  precondition(!bubble.isVisible && said.missed.count == 1 && said.current == nil)
  run(30)
  precondition(!bubble.isVisible && said.missed.count == 1)
  // Locked: held, not lost.
  keeper.locked = true
  said.note("Copied")
  run(60)
  precondition(!bubble.isVisible && !seen && !win.isVisible && said.queue.count == 1)
  keeper.locked = false
  run(5)
  precondition(bubble.isVisible)
  run(6)
  precondition(!bubble.isVisible && said.missed.count == 1)
  // No character: the same bubble under the island, and under Home when that is open.
  defaults.set(false, forKey: "Pip")
  run(4)
  said.note("Under the island")
  run(1)
  precondition(bubble.isVisible && !win.isVisible && abs(bubble.frame.midX - screen.frame.midX) <= 1 && bubble.frame.maxY <= island.minY)
  m.expanded = true
  host.window.setFrame(homeFrame, display: false)
  run(1)
  precondition(bubble.isVisible && bubble.frame.maxY <= homeFrame.minY)
  m.expanded = false
  host.window.setFrame(island, display: false)
  run(6)
  precondition(!bubble.isVisible)
  // No room for him anywhere: the same.
  defaults.set(true, forKey: "Pip")
  keeper.list = { [barWindow] + stride(from: 0.0, to: 1470, by: 30).map { entry($0, 40, layer: 25) } }
  run(2)
  precondition(!seen)
  said.note("No room")
  run(2.5)
  precondition(bubble.isVisible && !seen)
  said.close()
  run(0.2)
  precondition(!bubble.isVisible)
  keeper.list = { [barWindow] }
  run(3)
  // The other character, without a restart.
  defaults.set("Pip", forKey: "Character")
  run(1)
  precondition(keeper.brain.who == .pip)
  defaults.set("Rook", forKey: "Character")
  run(1)
  precondition(keeper.brain.who == .rook)
  // Sent away and back by Grub: both characters, both sides, with the island closed, open and as Home.
  func press() { CharacterSwitch.toggle(m) }
  let quiet = said.missed.count
  for name in ["Rook", "Pip", "Corin"] { for side in [true, false] { for place in 0..<3 {
    defaults.set(name, forKey: "Character")
    m.expanded = place > 0
    m.island = place == 1
    let wide = NSRect(x: screen.frame.midX - 260, y: screen.frame.maxY - 232, width: 520, height: 232)
    // Without music the closed island is invisible, and only the notch counts.
    let there = place == 0 ? NSRect(x: 645, y: island.minY, width: 180, height: island.height) : place == 1 ? wide : homeFrame
    host.window.setFrame(place == 0 ? island : there, display: false)
    run(1)
    keeper.brain.put(side ? 200 : 1300, left: side, calm: true)
    run(0.1)
    press()
    precondition(!m.flag("Pip") && Who(m).name == name)
    var time = 0.05, saw = false
    run(0.05)
    precondition(keeper.trip != nil)
    repeat {
      run(0.025)
      time += 0.025
      precondition(time < 5)
      if tube, let t = keeper.moment.tube {
        saw = true
        precondition(win.ignoresMouseEvents && win.level == PipKeeper.front && t.left == side && abs(t.edge - (side ? there.minX : there.maxX)) < 3, "\(t) \(there)")
      }
      if place == 0 { precondition(host.window.frame == island) }
    } while keeper.trip != nil
    precondition(saw && time > 1.7 && !win.isVisible && !tube && keeper.moment.empty && keeper.away == true)
    // While he is away nothing is looked up or drawn for him.
    var looked = 0
    keeper.list = { looked += 1; return [barWindow] }
    run(10)
    precondition(looked == 0 && !win.isVisible)
    press()
    time = 0.05
    run(0.05)
    precondition(keeper.trip != nil)
    repeat { run(0.025); time += 0.025; precondition(time < 4) } while keeper.trip != nil
    precondition(time > 1.2 && keeper.brain.act == .wave && (keeper.brain.x! < 735) == side && !tube)
    run(0.05)
    let b = keeper.brain
    precondition(b.x! + half <= there.minX + 0.5 || b.x! - half >= there.maxX - 0.5, "\(b.x!)")
    keeper.list = { [barWindow] }
  } } }
  m.expanded = false
  m.island = false
  host.window.setFrame(island, display: false)
  defaults.set("Rook", forKey: "Character")
  run(1)
  // Pressed again midway, twice.
  keeper.brain.put(1200, left: false, calm: true)
  press(); run(1.2)
  precondition(keeper.trip?.away == true)
  press(); run(0.4)
  precondition(keeper.trip?.forward == false && m.flag("Pip"))
  press(); run(0.3)
  precondition(keeper.trip?.forward == true)
  press(); run(2)
  precondition(keeper.trip == nil && keeper.away == false && win.isVisible && abs(keeper.brain.x! - 1200) < 60)
  press(); run(5)
  press(); run(0.6); press(); run(1)
  precondition(keeper.trip == nil && keeper.away == true && !win.isVisible)
  // The switch in Settings writes the same key.
  let toggle: Binding<Bool> = setting("Pip")
  toggle.wrappedValue = true
  run(0.1)
  precondition(keeper.trip?.away == false)
  run(3)
  precondition(keeper.away == false)
  // The island opens and closes during the trip.
  keeper.brain.put(900, left: false, calm: true)
  press(); run(0.5)
  m.expanded = true
  host.window.setFrame(homeFrame, display: false)
  run(0.5)
  m.expanded = false
  host.window.setFrame(island, display: false)
  run(5)
  precondition(keeper.trip == nil && keeper.away == true)
  // The menu bar shows: two arms from above set him down in a free place, and fetch him there.
  keeper.list = { [barWindow] + zip(edges, edges.dropFirst()).map { entry(Double($0), Double($1 - $0), layer: 25) } }
  press(); run(4)
  precondition(keeper.away == false && win.isVisible)
  let gap = keeper.brain.x!
  press(); run(0.6)
  precondition(keeper.trip?.way == .lift && !tube && gap > 825 && keeper.moment[.arm] != nil)
  run(3)
  precondition(keeper.away == true)
  keeper.list = { [barWindow] }
  // A bubble he is showing goes on under the island, and new ones appear there.
  press(); run(5)
  said.post(Message(kind: .claude, text: "Claude finished: photo-album", short: "Claude finished", page: "Claude"))
  time = 0
  while !keeper.brain.speaking { run(0.05); time += 0.05; precondition(time < 9) }
  run(1)
  let telling = said.current!.id
  press(); run(0.1)
  precondition(said.current?.id == telling && bubble.isVisible && bubble.frame.maxY <= island.minY)
  run(4.5)
  precondition(said.current?.id == telling && keeper.away == true && bubble.isVisible)
  run(6)
  precondition(said.missed.count == quiet + 1 && !bubble.isVisible)
  said.note("Copied"); run(1)
  precondition(bubble.isVisible && !win.isVisible)
  run(6)
  // Locked while it plays, or no display: it counts at once.
  press(); run(5); press(); run(0.5)
  keeper.locked = true
  run(0.1)
  precondition(keeper.trip == nil && keeper.away == true && !win.isVisible)
  keeper.locked = false
  // After a restart it stays as it was, and nothing plays.
  let second = PipKeeper()
  second.list = { [barWindow] }
  second.playing = { false }
  for _ in 0..<200 { now += dt; second.tick(now, pointer: away); precondition(second.trip == nil && second.window == nil && second.away == true) }
  press()
  let third = PipKeeper()
  third.list = { [barWindow] }
  third.playing = { false }
  for _ in 0..<200 { now += dt; third.tick(now, pointer: away); precondition(third.trip == nil) }
  precondition(third.window?.isVisible == true && third.away == false)
  third.window?.orderOut(nil)
  now += 1
  run(4)
  precondition(keeper.away == false && win.isVisible)
  // A video plays, in a window or full screen, with or without music: he stays, and doesn't peek.
  var asked = 0
  keeper.playing = { asked += 1; return true }
  for music in [true, false] { for list in [[[String: Any]](), [barWindow]] {
    m.track = "x"; m.playing = music
    keeper.list = { list }
    var here = 0, n = 0
    for _ in 0..<1200 { now += dt; keeper.tick(now, pointer: away); n += 1
      precondition(keeper.brain.act != .peek, "peeks into a video")
      if win.isVisible && (seen || [.enter, .inside, .leave].contains(keeper.brain.act)) { here += 1 } }
    precondition(here > n * 97 / 100, "gone during a video: \(here) of \(n), music \(music)")
  } }
  precondition(asked > 100)
  m.playing = false; keeper.playing = { false }; keeper.list = { [barWindow] }
  // Saving battery never hides him either.
  keeper.saving = true; run(20); precondition(win.isVisible && keeper.away == false); keeper.saving = false; run(1)
  print("He stays during a video, with and without music, and while saving battery")
  print("The switch sends him away and brings him back from both sides, in any state, and no message is lost")
  // Locked, size and off.
  defaults.set("Big", forKey: "Pip size")
  run(2)
  precondition(win.frame.height == screen.safeAreaInsets.top - 1 + 21 && keeper.brain.width == 21)
  defaults.set("Small", forKey: "Pip size")
  defaults.set(false, forKey: "Pip")
  run(6)
  precondition(!win.isVisible)
  let off = keeper.pieces
  run(5)
  precondition(!win.isVisible && keeper.pieces == off)
  defaults.set(true, forKey: "Pip")
  run(4)
  precondition(win.isVisible && NSWorkspace.shared.frontmostApplication?.processIdentifier == front && !NSApp.isActive)
  win.orderOut(nil)
  print("Clicks pass through, he never takes focus, stands beside Home and speaks through the bubble")
} else {
  print("SKIPPED: his window, because this Mac shows no built-in display with a notch right now")
}
host.window.orderOut(nil)
// On unless switched off, and in Settings.
defaults.removePersistentDomain(forName: "local.OrbitPipTest")
precondition(Model().flag("Pip") && Model().str("Pip size") == "Small" && Model().str("Pip energy") == "Normal" && Model().str("Character") == "Corin" && Model().flag("Nyx") && Model().flag("Peek") && !Model().flag("Hide details"))
print("On by default, with size and energy in Settings")
extension PipWorld { func with(calm: Bool) -> PipWorld { var w = self; w.calm = calm; return w } }

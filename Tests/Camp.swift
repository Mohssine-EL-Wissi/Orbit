
import EventKit
// Night, camp, the film, the trackpad corner and the week view.
let suite = "local.OrbitCampTest"
defaults.removePersistentDomain(forName: suite)
setbuf(stdout, nil)
let dt = 0.04
final class Dice { var v: UInt64; init(_ v: UInt64) { self.v = v &* 977 &+ 3 }; func roll() -> Double { v = v &* 6364136223846793005 &+ 1442695040888963407; return Double(v >> 33) / Double(UInt64(1) << 31) } }
func show(_ seed: Int, away: Bool = false) -> Show { var s = Show(away: away); let a = Dice(UInt64(seed)), b = Dice(UInt64(seed + 7000)); s.he.random = { a.roll() }; s.she.random = { b.roll() }; return s }
func input(_ who: Who, _ night: Night) -> Show.Input { var i = Show.Input(); i.world = PipWorld(strip: 6...1464, solid: 645...825); i.world.night = night; i.who = who; i.company = true; return i }

// MARK: The clock
func at(_ h: Int, _ m: Int = 0) -> Night { Night.at(h * 60 + m, camp: 1200, sleep: 1380, wake: 420) }
precondition(at(19, 59) == .day && at(20) == .evening && at(22, 59) == .evening && at(23) == .sleep && at(0) == .sleep && at(6, 59) == .sleep && at(7) == .day && at(12) == .day)
precondition(Night.at(30, camp: 1380, sleep: 60, wake: 540) == .evening && Night.at(60, camp: 1380, sleep: 60, wake: 540) == .sleep && Night.at(1379, camp: 1380, sleep: 60, wake: 540) == .day)
precondition(Night.at(1300, camp: 1200, sleep: 1200, wake: 420) == .sleep && Night.at(1300, camp: 1200, sleep: 1380, wake: 1380) == .evening)
// Bedtime at 11:30 in the morning instead of the evening: he never sleeps by that, at no minute of the day.
precondition((0..<1440).allSatisfy { Night.at($0, camp: 1110, sleep: 690, wake: 420) != .sleep } && Night.at(1145, camp: 1110, sleep: 690, wake: 420) == .evening)
for h in 0..<24 { let n = Night.at(h * 60 + 30, camp: 1110, sleep: 1410, wake: 420); precondition(n == (h == 23 || h < 7 ? .sleep : h >= 18 ? .evening : .day), "\(h) \(n)") }
do { // Such a time is explained, with the one that was meant, and isn't saved.
  let why = Night.problem([1110, 690, 420], changed: 1)!; precondition(why.contains(Night.text(690)) && why.contains("in the morning") && why.contains("Did you mean " + Night.text(1410)), why)
  precondition(Night.problem([1110, 1410, 420], changed: 1) == nil && Night.problem([1200, 1380, 420], changed: 0) == nil && Night.problem([1380, 60, 540], changed: 1) == nil)
  for (t, i) in [([480, 1380, 420], 0), ([1200, 1380, 1140], 2), ([1200, 1200, 420], 1), ([1200, 1380, 1080], 2)] { precondition(Night.problem(t, changed: i) != nil, "\(t)") }
  NightTimes.save([1110, 690, 420], host.m); precondition(host.m.num("Sleep from") == 1380 && host.m.num("Camp from") == 1200)
  NightTimes.save([1110, 1410, 420], host.m); precondition(host.m.num("Sleep from") == 1410 && host.m.num("Camp from") == 1110)
  for k in Night.names { defaults.removeObject(forKey: k) } }
let model = host.m
var paris = Calendar(identifier: .gregorian); paris.timeZone = TimeZone(identifier: "Europe/Paris")!
var tokyo = paris; tokyo.timeZone = TimeZone(identifier: "Asia/Tokyo")!
let noon = Date(timeIntervalSince1970: 1_798_545_600)
precondition(Night.now(model, noon, paris) == .day && Night.now(model, noon, tokyo) == .evening)
precondition(Night.wait(model, noon, paris) == 7 * 3600 || (1...86400).contains(Night.wait(model, noon, paris)))
// The old switch for the night becomes the one for the sky, once. What was on stays on.
defaults.set(true, forKey: "Camp"); Night.moveIn(); precondition(model.flag("Night sky") && defaults.object(forKey: "Camp") == nil)
defaults.set(false, forKey: "Camp"); Night.moveIn(); precondition(!model.flag("Night sky")); defaults.removeObject(forKey: "Night sky"); Night.moveIn(); precondition(model.flag("Night sky"))
print("Evening and night follow the local clock, past midnight and in another time zone")

// MARK: A whole night, for all three
var pictures = Set<PipPose>()
for who in Who.allCases { for seed in 1...6 {
  var s = show(seed), i = input(who, .day), order = [PipBrain.Act](), cells = Set<Cell>()
  func run(_ seconds: Double, _ each: (Moment) -> Void = { _ in }) { for _ in 0..<Int(seconds / dt) {
    let m = s.step(dt, i)
    if order.last != s.he.act { order.append(s.he.act) }
    for c in m.shots.compactMap({ $0?.cell }) { cells.insert(c) }
    if case .he(_, let p, _)? = m[.he]?.cell { pictures.insert(p) }
    if let f = m[.fire] { precondition(f.x > 6 && f.x < 1464 && !(639...831).contains(f.x), "\(f.x)") }
    each(m)
  } }
  run(5); i.world.night = .evening; run(800)
  precondition(s.he.camp?.lit == true && s.he.camp?.fire == true)
  for a in [PipBrain.Act.gather, .light, .toast, .camp, .gaze] { precondition(order.contains(a), "\(who) \(a)") }
  precondition(s.she.act == .romp || s.she.alpha == 1 && abs(s.she.x! - s.he.x!) < 60)
  i.world.night = .sleep; order = []; run(60)
  precondition(s.he.act == .bag && s.he.camp!.embers && order.contains(.unroll))
  // For hours: he stays asleep where he is.
  let bed = s.he.x!
  run(600) { _ in precondition(s.he.act == .bag && s.he.x == bed) }
  // A message: up, told, and back to bed.
  i.errand = true; var wait = 0.0
  while !s.he.speaking { _ = s.step(dt, i); wait += dt; precondition(wait < 5) }
  run(8) { m in precondition(m.speaking) }
  i.errand = false; run(12); precondition(s.he.act == .bag && s.he.x == bed)
  i.world.night = .day; order = []; run(20)
  precondition(order.starts(with: [.wake, .pack]) || order.dropFirst().starts(with: [.wake, .pack]), "\(order)")
  precondition(s.he.camp == nil)
  run(5) { m in precondition(m[.fire] == nil) }
} }
do {
  // The guitar and the cooking: often enough, never twice running, all of it put away for sleep.
  for who in Who.allCases { var count = [PipBrain.Act: Int](), stages = Set<String>(), last = PipBrain.Act.idle, twice = 0, before = PipBrain.Act.idle, bites = 0
    for seed in 1...4 { var s = show(seed + 40), i = input(who, .evening)
      for n in 0..<Int(1500 / dt) { let m = s.step(dt, i)
        if s.he.act != last { last = s.he.act; if PipBrain.doings.contains(last) { count[last, default: 0] += 1; if before == last { twice += 1 }; before = last } else if [.camp, .toast, .gaze, .poke].contains(last) { before = last } }
        if let g = s.he.stage { stages.insert("\(g)") }
        if s.he.stage == .share, s.she.act == .lick { bites += 1 }
        if m[.pot] != nil { precondition(m[.fire] != nil && abs(m[.pot]!.x - m[.fire]!.x) < 0.01) }
        if let k = m[.note] { precondition(s.he.act == .guitar && k.up >= 0 && k.up <= 6) }
        if n % 3 == 0, case .he(_, let p, _)? = m[.he]?.cell { pictures.insert(p) } }
      i.world.night = .sleep; for _ in 0..<Int(45 / dt) { let m = s.step(dt, i); _ = m }
      precondition(s.he.act == .bag && s.step(dt, i)[.pot] == nil) }
    precondition(PipBrain.doings.allSatisfy { count[$0, default: 0] >= 3 } && twice == 0, "\(who) \(count) \(twice)")
    precondition(["stir", "add", "taste", "eat", "hold", "bite(1)"].allSatisfy(stages.contains), "\(stages)")
    precondition(bites > 10) }
  // A message, icons, being sent away, Home and Reduce Motion, in the middle of each.
  for a in [PipBrain.Act.guitar, .cook, .grill] { for kind in 0..<5 {
    var s = show(77), i = input(.corin, .evening); i.demo = true; var t = 0.0
    while s.he.act != a || s.he.t < 5 { _ = s.step(dt, i); t += dt; precondition(t < 120, "\(a)") }
    switch kind {
    case 0: i.errand = true; var w = 0.0; while !s.he.speaking { _ = s.step(dt, i); w += dt; precondition(w < 3) }
      if a == .cook { precondition(s.step(dt, i)[.pot] != nil) }
      i.errand = false; w = 0; while s.he.act != a { _ = s.step(dt, i); w += dt; precondition(w < 8, "back to \(a)") }; precondition(s.he.t > 4)
    case 1: let f = s.he.fire(calm: true)!.x; i.world.items = [f - 4...f + 4]
      for n in 0..<200 { let m = s.step(dt, i); if n > 25 { precondition(m[.pot] == nil && (m[.fire] == nil || abs(m[.fire]!.x - f) > 9)) } }
    case 2: i.on = false; for _ in 0..<150 { _ = s.step(dt, i) }; precondition(s.away && s.step(dt, i).empty)
    case 3: i.world.solid = 0...1470; i.world.closed = false; for _ in 0..<30 { _ = s.step(dt, i) }; precondition(s.step(dt, i)[.pot] == nil && s.he.alpha == 0)
    default: i.world.night = .day; for _ in 0..<Int(12 / dt) { _ = s.step(dt, i) }; precondition(s.he.camp == nil && s.step(dt, i)[.pot] == nil)
    } } }
  // The button in Settings: all three within its time.
  for who in Who.allCases { for seed in 1...8 { var s = show(seed), i = input(who, .evening), saw = Set<String>(); i.demo = true
    for _ in 0..<Int(PipKeeper.preview / dt) { _ = s.step(dt, i); saw.insert("\(s.he.act)") }
    precondition(saw.isSuperset(of: ["guitar", "cook", "grill", "romp"]), "\(who) \(seed) \(saw)") } }
  // Awake until bedtime, for hours, and he does something. By day only short naps, and never the bag.
  for who in Who.allCases { for seed in 1...3 { var s = show(seed + 300), i = input(who, .evening), busy = 0
    for n in 0..<Int(3600 / dt) { _ = s.step(dt, i); precondition(![.sleep, .bag, .unroll].contains(s.he.act)); if PipBrain.doings.contains(s.he.act) || s.he.act == .romp { busy += 1 }; if n % 9000 == 0 { i.world.music.toggle() } }
    precondition(Double(busy) * dt / 3600 > 0.3, "\(Double(busy) * dt / 3600)")
    i.world.night = .day; var nap = 0.0; for _ in 0..<Int(1800 / dt) { _ = s.step(dt, i); precondition(![.bag, .unroll].contains(s.he.act)); if s.he.act == .sleep { nap += dt; precondition(nap < 10) } else { nap = 0 } } } }
  print("Plays the guitar, cooks and shares it, puts it down for a message and goes on, and puts it away for the night")
}
for p in pictures { for who in Who.allCases { let d = who.dots(p)
  precondition(d.compactMap { $0 }.allSatisfy { who.colors[$0] != nil })
  for y in 0..<PipArt.height { precondition(d[y * PipArt.width] == nil && d[(y + 1) * PipArt.width - 1] == nil, "\(p)") }
  for x in 0..<PipArt.width { precondition(d[x] == nil && (p.peek > 0 || (PipArt.ground + 1..<PipArt.height).allSatisfy { d[$0 * PipArt.width + x] == nil }), "\(p)") }
} }
print("Camps, sleeps, gets up for a message and packs up in the morning, all three (\(pictures.count) pictures)")

// MARK: Something in the way
for seed in 1...20 { for kind in 0..<4 {
  var s = show(seed), i = input(.rook, seed % 2 == 0 ? .evening : .sleep)
  for _ in 0..<Int(80 / dt) { _ = s.step(dt, i) }
  let x = s.he.x!, c = s.he.camp!, sign: CGFloat = c.left ? -1 : 1
  switch kind {
  case 0: i.world.items = [(x + sign * 19 - 4)...(x + sign * 19 + 4)] // only the fire is covered
  case 1: i.world.items = [(x - 5)...(x + 5)]
  case 2: i.world.solid = 0...1470; i.world.closed = false
  default: i.world.solid = 366...1104; i.world.closed = false
  }
  func clear(_ f: CGFloat, _ r: CGFloat) -> Bool { ([i.world.solid] + (i.world.items ?? [])).allSatisfy { f + r <= $0.lowerBound || f - r >= $0.upperBound } }
  var late = 0.0
  for n in 0..<Int(40 / dt) { let m = s.step(dt, i)
    if let f = m[.fire], case .fire(let look, _) = f.cell, look != .smoke, f.alpha == 1, !clear(f.x, 5) { late = Double(n) * dt }
    if n > 40, let h = m[.he], ![.fadeIn, .fadeOut].contains(s.he.act) { precondition(clear(h.x, 6.5), "\(kind) \(s.he.act)") }
  }
  precondition(late < 1, "\(late)")
  if kind == 0 { precondition(s.he.alpha == 1) }
  if kind == 2 { precondition(s.he.alpha == 0) }
  i.world.items = nil; i.world.solid = 645...825; i.world.closed = true
  for _ in 0..<Int(60 / dt) { _ = s.step(dt, i) }
  precondition(s.he.alpha == 1 && s.he.camp?.lit == true)
} }
// Only room for the bag.
var narrow = show(4), slot = input(.pip, .sleep)
slot.world.items = [6...645, 825...1000, 1032...1464]
for _ in 0..<Int(80 / dt) { let m = narrow.step(dt, slot); precondition(m[.fire] == nil) }
precondition(narrow.he.act == .bag && (1000...1032).contains(narrow.he.x!))
// Reduce Motion: straight to the end of it, and nothing moves.
for night in [Night.evening, .sleep] {
  var s = show(8), i = input(.corin, night); i.world.calm = true
  for _ in 0..<Int(120 / dt) { _ = s.step(dt, i) }
  precondition(s.he.camp?.lit == true)
  let x = s.he.x!
  for _ in 0..<5000 { let m = s.step(dt, i); precondition(s.he.x == x); if case .fire(_, let n)? = m[.fire]?.cell { precondition(n == 0) } }
}
// Sent away in the middle of the night, and back.
var sent = show(3), bed = input(.corin, .sleep)
for _ in 0..<Int(60 / dt) { _ = sent.step(dt, bed) }
bed.on = false
// The whole chase is under the sky, which stays afterwards. Without the switch there is neither.
for _ in 0..<Int(5 / dt) { let m = sent.step(dt, bed); precondition(m.sky != nil) }
precondition(sent.away && !sent.still(bed) && sent.step(dt, bed).empty)
bed.sky = false; precondition(sent.still(bed) && sent.step(dt, bed).sky == nil); bed.sky = true
bed.on = true
for _ in 0..<Int(40 / dt) { _ = sent.step(dt, bed) }
precondition(!sent.away && sent.he.act == .bag)
// All four combinations, at night and by day.
for on in [true, false] { for sky in [true, false] { for night in [Night.day, .evening, .sleep] {
  var s = show(5, away: !on), i = input(.corin, night); i.on = on; i.sky = sky; var m = Moment(), stars = 0
  for _ in 0..<Int(90 / dt) { m = s.step(dt, i); stars += m.sky == nil ? 0 : 1 }
  precondition((stars > 0) == (sky && night != .day) && (stars == 0 || stars == Int(90 / dt)) && (m[.he] != nil) == on && (m[.fire] != nil) == (on && night != .day) && s.still(i) == (!on && !(sky && night != .day)))
} } }
// Chased away from the fire, the guitar and the pot: they stay behind, the fire is run over, and all of it fades. Both sides, on time.
for a in [PipBrain.Act.guitar, .cook, .grill, .toast, .bag] { for seed in 1...6 { for sky in [true, false] {
  var s = show(seed), i = input(Who.allCases[seed % 3], a == .bag ? .sleep : .evening), t = 0.0; i.sky = sky; i.demo = PipBrain.doings.contains(a)
  while s.he.act != a || s.he.t < 3 { _ = s.step(dt, i); t += dt; precondition(t < 200) }
  let x = s.he.fire(calm: true)!.x; i.on = false; i.demo = false
  var burned = 0, smoke = 0, left = Set<String>(), after = 0; t = 0
  while !s.away || !s.step(dt, i).empty { let m = s.step(dt, i); t += dt; precondition(t < 8 && (m.sky != nil) == sky)
    if let f = m[.fire] { precondition(f.x == x); if case .fire(.smoke, _) = f.cell { smoke += 1; if s.away { after += 1 } } else { burned += 1; precondition(smoke == 0) } }
    if case .left(let l, _)? = m[.relic]?.cell { left.insert("\(l)") }; if m[.pot] != nil { precondition(burned > 0 && smoke == 0) } }
  precondition(burned > 5 && smoke > 5 && left == ([.guitar: ["guitar"], .cook: ["pot"], .grill: ["skewer"]][a] ?? []), "\(a) \(seed) \(left) \(burned) \(smoke)")
  // Back under the same sky, with a new camp.
  i.on = true; t = 0; while s.he.camp?.lit != true { let m = s.step(dt, i); t += dt; precondition(t < 60 && (m.sky != nil) == sky) }
} } }
print("Character and sky work alone and together, and the monster comes under the stars")
print("Packs up for items, the island and Home, keeps what fits, and stays still with Reduce Motion")

// MARK: The film
let line = Cut.line([0, 1, 2, 3, 3, 3, 9, 10], jumps: [6])
precondition(line.values == [0, 3, 3, 9, 10] && line.times.first == 0 && line.times.last == 1 && zip(line.times, line.times.dropFirst()).allSatisfy { $0 <= $1 }, "\(line)")
precondition(Cut.line([5, 5, 5, 5]).values == [5, 5])
let steps = Cut.steps([1, 1, 2, 2, 3])
precondition(steps.values == [1, 2] && steps.times == [0, 0.5, 1])
let cells = Set([Cell.door(4, 1, true), .fire(.flame, 0), .fire(.embers, 1), .grub(.trip(1), false), .hold(1, true), .reach(1), .dust(1), .comet(false), .nyx(NyxPose(), true), .toy(.stick(2), true), .toy(.string(1), false), .left(.guitar, true), .left(.pot, false), .left(.skewer, false)] + pictures.prefix(80).map { .he(.corin, $0, false) })
for c in cells {
  let bitmap = NSBitmapImageRep(cgImage: c.picture), d = c.drawing
  var used = 0
  precondition(bitmap.pixelsWide == Cell.width && bitmap.pixelsHigh == Cell.height)
  for y in 0..<40 { for x in 0..<48 where bitmap.colorAt(x: x, y: y)!.alphaComponent > 0.5 { used += 1 } }
  precondition(used == d.dots.compactMap { $0 }.count, "\(c)")
}
// A film keeps only the pictures it needs, and goes on after they were given back.
do {
  let reel = StripKeeper()
  func film(_ from: Int) -> [Moment] { (0..<100).map { n in var p = PipPose(), m = Moment(); p.lift = from + n; m[.he] = Shot(cell: .he(.pip, p, false), x: 300); return m } }
  func play(_ n: Int) { reel.play(film(n), step: 0.04, ago: 0, size: 1, screen: NSScreen.screens[0], top: 32) }
  for n in 0..<8 { play(n * 100); precondition((100...StripKeeper.most + 100).contains(reel.pictures.count), "\(reel.pictures.count)") }
  reel.forget(); precondition(reel.pictures.isEmpty); play(0); precondition(reel.pictures.count == 100)
  reel.hide(); precondition(reel.pictures.isEmpty)
}
print("Movement is a few keyframes, and every pose is one small picture")

// MARK: The night sky
do {
  // Known moons, in seconds since 1970.
  for (at, phase) in [(1_798_075_680.0, 0.5), (1_704_970_620, 0), (1_712_600_400, 0), (1_706_205_240, 0.5), (1_705_546_380, 0.25)] {
    let p = Sky.phase(Date(timeIntervalSince1970: at)), off = min(abs(p - phase), 1 - abs(p - phase))
    precondition(off < 0.03, "\(at) \(p)")
  }
  func lit(_ p: Double, _ side: Range<Int>) -> Int { let d = Sky.moon(p); return (0..<11).reduce(0) { n, y in n + side.filter { ["m", "c"].contains(d[y * 11 + $0]) }.count } }
  precondition(lit(0.5, 0..<11) > 85 && lit(0.01, 0..<11) == 0 && lit(0.25, 6..<11) > 35 && lit(0.25, 0..<5) == 0 && lit(0.75, 0..<5) > 35 && lit(0.75, 6..<11) == 0 && lit(0.1, 0..<11) < lit(0.4, 0..<11))
  for d in [Sky.moon(0.3), Sky.comet] { precondition(d.compactMap { $0 }.allSatisfy { Sky.colors[$0] != nil }) }
  // Over the whole width of any screen, uneven, in several sizes, and only a few twinkle.
  for wide in [1280.0, 1470, 1512, 1728, 2056] { for size in [1.0, 1.5] {
    let all = Sky.stars(wide, top: 32, size: size), xs = all.map(\.x), gaps = zip(xs, xs.dropFirst()).map { $1 - $0 }
    precondition(all == Sky.stars(wide, top: 32, size: size) && xs.first! < 60 && xs.last! > wide - 80 && gaps.max()! < 90 && gaps.max()! > 3 * gaps.min()!, "\(wide) \(gaps.max()!)")
    for n in 0..<8 { precondition(xs.contains { $0 > wide * Double(n) / 8 && $0 < wide * Double(n + 1) / 8 }) }
    precondition(Set(all.map(\.size)).count >= 4 && Set(all.map(\.light)).count > 20 && (3...14).contains(all.filter { $0.beat != nil }.count))
    precondition(all.allSatisfy { $0.y >= 3 && $0.y < 26 && $0.x > 4 && $0.x < wide - 5 && abs($0.x - Sky.moonAt(wide)) >= 5.5 * size })
  } }
  let sky = Sky(strip: 90...1464, solid: 366...1104)
  precondition(!sky.shows(60, 1) && sky.shows(200, 1) && !sky.shows(365, 1) && !sky.shows(700, 1) && !sky.shows(1105, 1) && sky.shows(1200, 1) && sky.shows(Sky.moonAt(1470), 5.5))
  do { let b = NSBitmapImageRep(cgImage: sky.image(1470, left: 0, top: 32, size: 1, still: true)); var lit = 0
    for x in 0..<b.pixelsWide { for y in 0..<b.pixelsHigh where b.colorAt(x: x, y: y)!.alphaComponent > 0 { lit += 1; let p = Double(x) / 2; precondition(p >= 90 && p <= 1464 && !(366...1104).contains(p)) } }
    precondition(lit > 60) }
  var s = Show(away: false), i = input(.corin, .evening); let dice = Dice(5); s.he.random = { dice.roll() }
  var first: Double?, comets = 0, was = false, t = 0.0, west = 0, east = 0, places = Set<String>()
  while t < 3000 {
    t += 0.04
    let m = s.step(0.04, i)
    if let sky = m.sky {
      if first == nil { first = t; precondition(t < 0.1) }
      places.insert("\(sky)")
    }
    if let c = m[.comet] { precondition(c.x > 6 && c.x < 1464 && !(645...825).contains(c.x))
      if !was { comets += 1; c.x < 645 ? (west += 1) : (east += 1) } }
    was = m[.comet] != nil
  }
  // It stays put while he moves about, and shooting stars come on both sides.
  precondition(first != nil && places.count == 1 && (8...60).contains(comets) && west > 0 && east > 0, "\(first ?? -1) \(comets) \(places.count)")
  // Icons and morning take it away. Reduce Motion and saving battery leave the shooting stars out.
  i.world.items = [900...1000]; precondition(s.step(0.04, i).sky == nil); i.world.items = nil; precondition(s.step(0.04, i).sky != nil)
  i.world.strip = 90...1464; precondition(s.step(0.04, i).sky!.strip.lowerBound == 90)
  i.saving = true; for _ in 0..<9000 { precondition(s.step(0.04, i)[.comet] == nil) }
  i.world.night = .sleep; precondition(s.step(0.04, i).sky != nil); i.world.night = .day; precondition(s.step(0.04, i).sky == nil)
  print("The moon has tonight's shape, and the stars keep clear of icons, the island and the small clock")
}

if let screen = PipKeeper.screen {
  host.window = Panel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
  let view = NSHostingView(rootView: Root().environmentObject(model)); view.sizingOptions = []; host.window.contentView = view
  host.status = NSStatusBar.system.statusItem(withLength: 0); host.status.isVisible = false; host.layout()
  let keeper = PipKeeper()
  keeper.list = { [[kCGWindowBounds as String: ["X": 0, "Y": 0, "Width": 1470, "Height": 33] as NSDictionary, kCGWindowLayer as String: 24, kCGWindowOwnerPID as String: Int32(9), kCGWindowAlpha as String: 1.0]] }
  keeper.playing = { false }
  var now = 500.0
  for _ in 0..<200 { now += 0.1; keeper.tick(now, pointer: NSPoint(x: 300, y: 300)) }
  let before = keeper.strip.plays
  for _ in 0..<600 { now += 0.1; keeper.tick(now, pointer: NSPoint(x: 300, y: 300)) }
  // A minute, handed over in a few pieces, whatever happens in it.
  precondition(keeper.strip.plays - before <= 25 && keeper.strip.plays > before && keeper.strip.keys < 3000, "\(keeper.strip.plays - before) \(keeper.strip.keys)")
  precondition(keeper.window!.contentView!.layer!.sublayers!.count == 2 && keeper.window!.frame.width == screen.frame.width)
  print("A minute took \(keeper.strip.plays - before) hand-overs to Core Animation")
  keeper.strip.hide(); host.window.orderOut(nil)
}

// MARK: The trackpad corner
typealias T = CornerTaps.Touch
struct Pad { var taps = CornerTaps(); var time = 0.0; var hits = 0
  mutating func press(_ x: Double = 0.07, _ y: Double = 0.93, hold: Double = 0.1, move: Double = 0, size: Double = 8, others: Int = 0) {
    for n in 0...Int(hold / 0.01) { let t = T(id: 1, x: x + move * Double(n) / max(1, hold / 0.01), y: y, size: size); if taps.frame(time, [t] + (0..<others).map { T(id: 2 + $0, x: 0.5, y: 0.5, size: 8) }) { hits += 1 }; time += 0.01 }
    if taps.frame(time, []) { hits += 1 } }
  mutating func wait(_ s: Double) { time += s } }
func pad(_ f: (inout Pad) -> Void) -> Int { var p = Pad(); f(&p); return p.hits }
extension Pad {
  // The finger goes down, clicks the trackpad at these times, and leaves.
  mutating func hold(_ clicks: [Double], until end: Double, at x: Double = 0.1, _ y: Double = 0.9, slide: Double = 0, others: Int = 0) {
    var left = clicks
    for n in 0...Int(end / 0.01) { let t = Double(n) * 0.01
      if taps.frame(time, [T(id: 1, x: x + slide * t / end, y: y, size: 11)] + (0..<others).map { T(id: 2 + $0, x: 0.5, y: 0.5, size: 8) }) { hits += 1 }
      if let c = left.first, t >= c { left.removeFirst(); if taps.click(time) { hits += 1 } }
      time += 0.01 }
    if taps.frame(time, []) { hits += 1 }
  }
}
// Light taps.
precondition(pad { $0.press(); $0.wait(0.15); $0.press() } == 1 && pad { $0.press(); $0.wait(0.45); $0.press() } == 1)
precondition(pad { $0.press() } == 0 && pad { $0.press(); $0.wait(0.7); $0.press() } == 0)
precondition(pad { $0.press(0.18, 0.82); $0.wait(0.2); $0.press(0.02, 0.98, hold: 0.35, move: 0.05) } == 1)
precondition(pad { $0.press(0.3); $0.wait(0.1); $0.press(0.3) } == 0 && pad { $0.press(0.07, 0.5); $0.wait(0.1); $0.press(0.07, 0.5) } == 0 && pad { $0.press(0.93); $0.wait(0.1); $0.press(0.93) } == 0)
precondition(pad { $0.press(); $0.wait(0.1); $0.press(0.6, 0.4) } == 0 && pad { $0.press(); $0.wait(0.05); $0.press(0.6, 0.4); $0.wait(0.05); $0.press() } == 0)
precondition(pad { $0.press(hold: 0.6); $0.wait(0.1); $0.press(hold: 0.6) } == 0)
precondition(pad { $0.press(move: 0.12); $0.wait(0.1); $0.press(move: 0.12) } == 0)
precondition(pad { $0.press(size: 28); $0.wait(0.1); $0.press(size: 28) } == 0)
precondition(pad { $0.press(others: 1); $0.wait(0.1); $0.press(others: 1) } == 0)
precondition(pad { p in for _ in 0..<4 { p.press(); p.wait(0.1) } } == 1)
precondition(pad { p in for _ in 0..<3 { p.press(); p.wait(0.1); p.press(); p.wait(1.5) } } == 3)
// Real clicks: the finger rests in the corner and presses twice without leaving. This is what went unnoticed.
precondition(pad { $0.hold([0.5, 0.8], until: 1.5) } == 1 && pad { $0.hold([2, 2.5], until: 4) } == 1 && pad { $0.hold([0.05, 0.35], until: 0.5) } == 1)
precondition(pad { $0.hold([0.5], until: 1.5) } == 0 && pad { $0.hold([0.5, 1.6], until: 3) } == 0 && pad { $0.hold([], until: 2) } == 0)
// Or lifts in between. A click and its own touch are one press.
precondition(pad { $0.hold([0.05], until: 0.2) } == 0 && pad { $0.hold([0.05], until: 0.2); $0.wait(0.15); $0.hold([0.05], until: 0.2) } == 1)
precondition(pad { $0.hold([0.05], until: 0.2); $0.wait(0.1); $0.press() } == 1)
precondition(pad { p in for _ in 0..<3 { p.hold([0.3, 0.6], until: 1); p.wait(1) } } == 3 && pad { $0.hold([0.3, 0.5, 0.7, 0.9], until: 1.2) } == 1)
// Not in the corner, sliding out of it, or with a second finger.
precondition(pad { $0.hold([0.5, 0.8], until: 1.5, at: 0.5) } == 0 && pad { $0.hold([0.5, 0.8], until: 1.5, at: 0.1, 0.1) } == 0)
precondition(pad { $0.hold([0.5, 0.8], until: 1, slide: 0.6) } == 0 && pad { $0.hold([0.5, 0.8], until: 1.5, others: 1) } == 0)
func why(_ f: (inout Pad) -> Void) -> CornerTaps.Reason? { var p = Pad(); f(&p); return p.taps.refused }
precondition(why { $0.press(hold: 0.6) } == .slow && why { $0.press(move: 0.12) } == .moved && why { $0.press(others: 1) } == .fingers && why { $0.press(size: 28) } == .palm)
precondition(why { $0.press(); $0.wait(1); $0.press() } == .late && why { $0.press(); $0.wait(0.1); $0.press() } == nil && why { $0.press(0.5) } == nil)
// As the keeper sees it: the character switches wherever this happens, also right after Settings was open.
let hand = CornerKeeper(); var switched = 0; hand.pressed = { switched += 1 }
let finger = [T(id: 3, x: 0.08, y: 0.92, size: 10)]
var clockNow = 100.0
for n in 0..<120 { hand.hear(finger, clockNow); if n == 40 || n == 70 { hand.clicked(clockNow) }; clockNow += 0.01 }
hand.hear([], clockNow)
RunLoop.main.run(until: Date().addingTimeInterval(0.05))
precondition(switched == 1 && hand.seen.pairs == 1 && hand.seen.touch && hand.seen.corners == 1 && hand.seen.presses == 2 && hand.seen.refused == nil, "\(hand.seen)")
// One odd frame changes nothing.
for _ in 0..<(CornerKeeper.most - 1) { hand.hear(nil, clockNow) }
hand.hear([], clockNow); for _ in 0..<(CornerKeeper.most - 1) { hand.hear(nil, clockNow) }
RunLoop.main.run(until: Date().addingTimeInterval(0.05)); precondition(hand.state == .off && hand.seen.pairs == 1)
precondition(CornerSettings.hint(.init()).hasPrefix("Try it here") && CornerSettings.hint(.init(refused: .late)).contains("too late") && CornerSettings.hint(.init(pairs: 1)).hasPrefix("It works"))
// The numbers as they come in, and a layout that isn't what Orbit knows.
var raw = [UInt8](repeating: 0, count: 96 * 2)
raw.withUnsafeMutableBytes { b in
  b.storeBytes(of: 7, toByteOffset: 16, as: Int32.self); b.storeBytes(of: 4, toByteOffset: 20, as: Int32.self)
  b.storeBytes(of: 0.05, toByteOffset: 32, as: Float.self); b.storeBytes(of: 0.95, toByteOffset: 36, as: Float.self); b.storeBytes(of: 9, toByteOffset: 60, as: Float.self)
  b.storeBytes(of: 7, toByteOffset: 96 + 20, as: Int32.self)
  let read = CornerKeeper.read(b.baseAddress, 2)!
  precondition(read.count == 1 && read[0].id == 7 && abs(read[0].x - 0.05) < 0.001 && abs(read[0].y - 0.95) < 0.001)
  b.storeBytes(of: 900, toByteOffset: 32, as: Float.self)
  precondition(CornerKeeper.read(b.baseAddress, 1) == nil && CornerKeeper.read(nil, 1) == nil && CornerKeeper.read(b.baseAddress, 99) == nil && CornerKeeper.read(nil, 0)!.isEmpty)
}
let missing = CornerKeeper()
missing.follow(true, path: "/nowhere/Gone.framework/Gone")
precondition(missing.state == .missing)
missing.follow(false); precondition(missing.state == .off)
let code = try! String(contentsOfFile: FileManager.default.currentDirectoryPath + "/Corner.swift", encoding: .utf8)
for word in ["CGEventTap", "tapCreate", "print(", "NSLog", "write(", "AXIsProcess"] { precondition(!code.contains(word), word) }
let was = model.flag("Pip"); CharacterSwitch.toggle(model); precondition(model.flag("Pip") != was); CharacterSwitch.toggle(model); precondition(model.flag("Pip") == was)
print("Taps and resting clicks in the corner count, everything else says why not, and a changed macOS only turns it off")

// MARK: The week
let c = Calendar.current
let week = Model.week(of: noon)
precondition(week.count == 7 && week[0] <= noon && c.component(.weekday, from: week[0]) == c.firstWeekday && week.allSatisfy { $0 == c.startOfDay(for: $0) })
let store = EKEventStore(), e = EKEvent(eventStore: store)
e.startDate = c.date(bySettingHour: 23, minute: 0, second: 0, of: week[1])!; e.endDate = e.startDate.addingTimeInterval(7200)
let de = DayEvent(e)
precondition(WeekView.span(de, week[1]) == (23, 24) && WeekView.span(de, week[2]) == (0, 1))
model.accounts = [.init(id: "1", title: "Google", synced: true, calendars: ["Family", "someone@gmail.com", "x@group.calendar.google.com"]), .init(id: "2", title: "iCloud", synced: true, calendars: ["Home"])]
precondition(model.googleName == "someone@gmail.com", model.googleName)
model.calendarMode = "Week"; precondition(!model.monthView && Model().calendarMode == "Week")
model.calendarMode = "Month"; precondition(model.monthView); model.monthView = false; precondition(model.calendarMode == "Day")
print("The week starts on the right day, and the page knows whose calendars it shows")
defaults.removePersistentDomain(forName: suite)

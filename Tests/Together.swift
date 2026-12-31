// Several characters at once.
let suite = "local.OrbitTogetherTest"
defaults.removePersistentDomain(forName: suite)
setbuf(stdout, nil)
let dt = 0.04
// Says why, also in an optimised build.
func precondition(_ ok: @autoclosure () -> Bool, _ why: @autoclosure () -> String = "", line: Int = #line) { if !ok() { print("FAILED", line, why()); exit(1) } }
final class Dice { var v: UInt64; init(_ v: UInt64) { self.v = v &* 977 &+ 3 }; func roll() -> Double { v = v &* 6364136223846793005 &+ 1442695040888963407; return Double(v >> 33) / Double(UInt64(1) << 31) } }
func show(_ seed: Int) -> Show { var s = Show(away: false); let a = Dice(UInt64(seed)), b = Dice(UInt64(seed + 7000)); s.he.random = { a.roll() }; s.she.random = { b.roll() }; return s }
func input(_ cast: [Who], _ night: Night, pet: Bool = true) -> Show.Input { var i = Show.Input(); i.world = PipWorld(strip: 6...1464, solid: 645...825); i.world.night = night; i.who = cast[0]; i.mates = Array(cast.dropFirst()); i.company = pet; return i }
let people: [Moment.Slot] = [.he] + Moment.others
precondition(Moment.others.count == Who.allCases.count - 1)
// How close two bodies are, in pixels, while nobody jumps or fades.
func apart(_ m: Moment, _ i: Show.Input) -> CGFloat {
  let x = people.compactMap { m[$0] }.filter { $0.alpha == 1 && $0.up == 0 }.map(\.x).sorted()
  return zip(x, x.dropFirst()).map { ($1 - $0) / i.size }.min() ?? 100
}
let all = Who.allCases
// Its parts side by side: this program starts itself once for each.
let part = ProcessInfo.processInfo.environment["ORBIT_PART"].flatMap(Int.init)
if part == nil {
  let runs = (0..<4).map { n -> Process in let p = Process(); p.executableURL = URL(fileURLWithPath: CommandLine.arguments[0]).absoluteURL; p.environment = ProcessInfo.processInfo.environment.merging(["ORBIT_PART": "\(n)"]) { $1 }; try! p.run(); return p }
  runs.forEach { $0.waitUntilExit() }
  precondition(runs.allSatisfy { $0.terminationStatus == 0 }, "a part failed")
  print("Together passes"); exit(0)
}

// MARK: By day
if part == 0 {
var games = Set<String>(), closest: CGFloat = 100, tight = 0, steps = 0, romps = Set<Who>(), doors = 0
for (n, cast) in [[all[0], all[1]], [all[1], all[2]], all, [all[2], all[0], all[1]]].enumerated() { for size in [CGFloat(1), 1.5] { for pet in [true, false] {
  var s = show(n * 10 + Int(size * 2) + (pet ? 100 : 0)), i = input(cast, .day, pet: pet), was: Moment?; i.size = size
  for k in 0..<Int(1800 / dt) {
    if k % 5000 == 0 { i.world.music.toggle() }
    let m = s.step(dt, i); steps += 1
    if let g = s.meet { games.insert("\(g.kind)") }
    if let r = s.all.first(where: { $0.act == .romp }) { romps.insert(r.who) }
    if s.mates.contains(where: { $0.act == .inside }) { doors += 1 }
    if !s.all.contains(where: { [.hop, .fadeIn, .fadeOut].contains($0.act) }) { let a = apart(m, i); closest = min(closest, a); if a < 13.9 { tight += 1; print("tight", k, size, s.all.map { "\($0.who) \($0.act) \($0.x!)" }, s.she.act, s.she.x ?? 0) } }
    for p in people { if let x = m[p]?.x { precondition(x > 6 && x < 1464, "\(x)") } }
    // Nobody jumps from one place to another in sight.
    if let was { for p in people { if let a = was[p], let b = m[p], a.alpha == 1, b.alpha == 1, case .he(let v, _, _) = a.cell, case .he(let w, _, _) = b.cell, v == w { precondition(abs(a.x - b.x) < 40 * size, "\(v) \(a.x) \(b.x) \(s.all.map(\.act))") } } }
    was = m
  }
  precondition(Set(s.all.map(\.who)) == Set(cast) && s.he.who == cast[0])
} } }
print("By day: games \(games.sorted()), panther with \(romps.map(\.rawValue).sorted()), doors \(doors > 0), closest \(closest), too close \(tight) of \(steps)")
precondition(games.count == 5 && tight == 0 && doors > 0)

exit(0) }

// MARK: A whole night
if part == 1 {
for (n, cast) in [[all[0], all[1]], all, [all[2], all[1], all[0]]].enumerated() { for size in [CGFloat(1), 1.5] { for pet in [true, false] { for seed in 1...3 {
  var s = show(n * 31 + seed + Int(size * 4)), i = input(cast, .day, pet: pet); i.size = size
  func run(_ sec: Double, _ each: (Moment) -> Void = { _ in }) { for _ in 0..<Int(sec / dt) { each(s.step(dt, i)) } }
  run(60); i.world.night = .evening; run(240)
  let tag = "\(cast) \(size) \(pet) \(seed)"
  precondition(s.he.camp?.fire == true && s.he.camp?.lit == true, tag)
  precondition(s.mates.allSatisfy { $0.camp?.guest == true }, "\(tag) \(s.mates.map { "\($0.who) \($0.act) \($0.x ?? 0) \($0.seat?.seat ?? 0)" }) he \(s.he.x!) \(s.he.act)")
  var acts = Set<String>(), low: CGFloat = 100, players = 0
  run(900) { m in for b in s.mates { acts.insert("\(b.act)") }; players = max(players, s.all.filter { $0.act == .guitar }.count)
    low = min(low, apart(m, i)); precondition(m[.fire] != nil) }
  precondition(low > 24 && players == 1, "\(tag) \(low) \(players)")
  precondition(acts.isSuperset(of: ["camp", "gaze", "listen"]), "\(tag) \(acts)")
  i.world.night = .sleep; run(60)
  precondition(s.all.allSatisfy { $0.act == .bag }, "\(tag) \(s.all.map(\.act))")
  let beds = s.all.map { $0.x! }; run(300) { _ in precondition(s.all.map { $0.x! } == beds) }
  // Only one gets up for a message.
  i.errand = true; run(4); precondition(s.he.speaking && s.mates.allSatisfy { $0.act == .bag && !$0.speaking }); i.errand = false; run(30)
  precondition(s.all.allSatisfy { $0.act == .bag }, "\(tag) back to bed \(s.all.map(\.act))")
  i.world.night = .day; run(30); precondition(s.all.allSatisfy { $0.camp == nil && $0.act != .bag })
} } } }
print("One fire, a seat for each, one guitar at a time, asleep beside each other, and only one gets up for a message")

exit(0) }

// MARK: Messages by day, too little room, Home, icons, Reduce Motion
if part == 2 {
do { var s = show(5), i = input(all, .day); for _ in 0..<2000 { _ = s.step(dt, i) }
  i.errand = true; var looks = Set<Who>(); for _ in 0..<Int(12 / dt) { let m = s.step(dt, i); precondition(!s.mates.contains { $0.speaking || $0.act == .ring || $0.act == .tell }); if m.speaking { for b in s.mates where b.act == .watch { looks.insert(b.who) } } }
  precondition(s.he.speaking && !looks.isEmpty, "\(s.he.act) \(s.he.x!) \(looks) \(s.mates.map { "\($0.act) \($0.x!)" })"); i.errand = false
  i.world.closed = false; i.world.solid = 300...1170; for _ in 0..<50 { _ = s.step(dt, i) }
  for b in s.all where b.alpha == 1 { precondition(!i.world.solid.contains(b.x!), "\(b.who)") }
  // Room for one and a half.
  i.world.strip = 1100...1202; i.world.solid = 1000...1172
  for n in 0..<Int(20 / dt) { let m = s.step(dt, i); if n > 60 { precondition(people.filter { m[$0]?.alpha == 1 }.count <= 1) } }
  i = input(all, .day); for _ in 0..<Int(5 / dt) { _ = s.step(dt, i) }; precondition(s.all.allSatisfy { $0.alpha > 0 || $0.act == .inside }, "back \(s.all.map(\.act))")
  i.world.items = [900...930, 960...990, 1040...1100, 1200...1290]; for n in 0..<Int(60 / dt) { let m = s.step(dt, i); if n > 60 { for p in people { if let x = m[p], x.alpha == 1, x.up == 0 { precondition(!i.world.items!.contains { $0.contains(x.x) }) } } } } }
for size in [CGFloat(1), 1.5] { var s = show(8), i = input(all, .day); i.size = size; i.world.calm = true; for _ in 0..<Int(30 / dt) { _ = s.step(dt, i) }
  i.world.night = .evening; for _ in 0..<Int(300 / dt) { _ = s.step(dt, i) }; precondition(s.all.allSatisfy { $0.camp != nil }, "calm \(s.all.map { "\($0.act) \($0.t) \($0.length) \($0.x ?? 0) \($0.seat?.seat ?? 0)" }) \(s.she.act) \(s.she.x ?? 0)")
  i.world.night = .sleep; for _ in 0..<Int(120 / dt) { _ = s.step(dt, i) }; precondition(s.all.allSatisfy { $0.act == .bag }, "calm \(s.all.map(\.act))") }
do { // A narrow strip in the evening: who has no seat rests, nobody piles up.
  var s = show(3), i = input(all, .evening); i.world.strip = 6...740; i.world.solid = 90...645; for _ in 0..<Int(300 / dt) { let m = s.step(dt, i); if !s.all.contains(where: { [.hop, .fadeIn, .fadeOut].contains($0.act) }) { precondition(apart(m, i) > 13.9) } }
  precondition(s.ring?.seats.count ?? 0 < 2); print("Too little room: \(s.all.map { "\($0.who.rawValue) \($0.act)" })") }

// MARK: One more, one less, another first
do { var s = show(4), i = input([all[0]], .day); for _ in 0..<500 { _ = s.step(dt, i) }; precondition(s.mates.isEmpty)
  i.mates = [all[1], all[2]]; for _ in 0..<Int(4 / dt) { _ = s.step(dt, i) }; precondition(s.mates.count == 2 && s.mates.allSatisfy { $0.alpha == 1 })
  // He leaves, the next one takes over where he stands.
  while !s.all.allSatisfy({ $0.alpha == 1 }) { _ = s.step(dt, i) }
  let x = s[all[1]]!.x!; i.who = all[1]; i.mates = [all[2]]; let m = s.step(dt, i); precondition(s.he.who == all[1] && abs(s.he.x! - x) < 6 && s.mates.contains { $0.farewell }, "\(s.he.who) \(s.he.x!) \(x) \(s.he.act) \(s.mates.map { "\($0.who) \($0.act)" }) \(m[.he] != nil)")
  for _ in 0..<Int(3 / dt) { _ = s.step(dt, i) }; precondition(s.mates.map(\.who) == [all[2]]) 
  i.world.night = .evening; for _ in 0..<Int(120 / dt) { _ = s.step(dt, i) }; precondition(s.mates[0].camp != nil)
  i.who = all[2]; i.mates = [all[1]]; for _ in 0..<Int(120 / dt) { _ = s.step(dt, i) }; precondition(s.he.who == all[2] && s.he.camp?.fire == true && s.mates[0].camp?.guest == true) }

exit(0) }

// MARK: Grub
var several = 0
for night in [Night.day, .evening, .sleep] { for seed in 1...12 { for pet in [true, false] {
  var s = show(seed), i = input(all, night, pet: pet); for _ in 0..<Int(Double(seed) * 9 / dt) { _ = s.step(dt, i) }
  i.on = false; var t = 0.0, most = 0
  while !s.away { let m = s.step(dt, i); t += dt; precondition(t < 9, "never gone"); if s.trip != nil { most = max(most, Moment.others.filter { m[$0]?.alpha ?? 0 > 0 }.count) } }
  if most > 0 { several += 1 }
  precondition(s.step(dt, i).shots.enumerated().allSatisfy { $1 == nil || $1!.alpha == 0 || [.fire, .relic, .pot].contains(Moment.Slot(rawValue: $0)!) })
  i.on = true; t = 0; while s.away || s.trip != nil { _ = s.step(dt, i); t += dt; precondition(t < 9) }
  for _ in 0..<Int(3 / dt) { _ = s.step(dt, i) }; precondition(s.all.allSatisfy { $0.x != nil && $0.alpha > 0 || $0.act == .inside }, "\(s.all.map(\.act))")
  // Changed his mind in the middle.
  i.on = false; for _ in 0..<40 { _ = s.step(dt, i) }; i.on = true; for _ in 0..<Int(6 / dt) { _ = s.step(dt, i) }; precondition(!s.away && s.trip == nil && s.mates.count == 2)
} } }
precondition(several > 40, "\(several)"); print("Grub takes them, the others run after him, and everyone comes back")

// MARK: The setting
let m = host.m
defaults.set("Rook", forKey: "Character"); precondition(Who.cast(m) == [.rook])
Who.save([.rook, .pip], m); precondition(Who.cast(m) == [.rook, .pip]); Who.save([], m); precondition(Who.cast(m).count == 2)
Who.save([.pip], m); precondition(Who.cast(m) == [.pip] && m.str("Character") == "Pip")
defaults.set("Corin,Nobody,Pip", forKey: Who.castKey); precondition(Who.cast(m) == [.pip, .corin])

// MARK: In the hand
if let screen = PipKeeper.screen {
  Who.save([.corin, .rook, .pip], m); defaults.set(false, forKey: "Peek"); for (k, v) in [("Camp from", 0), ("Sleep from", 1), ("Wake at", 2)] { defaults.set(v, forKey: k) }
  let far = NSPoint(x: screen.frame.minX + 300, y: screen.frame.minY + 300), k = host.pip, h = k.hands; h.alone = true; k.playing = { false }; k.list = { [] }
  host.window = Panel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
  host.status = NSStatusBar.system.statusItem(withLength: 0); host.status.isVisible = false; host.layout()
  var now = 1000.0; func run(_ s: Double) { for _ in 0..<Int(s / 0.04) { now += 0.04; k.tick(now, pointer: far) } }
  run(3); precondition(k.mates.count == 2 && k.visible)
  for who in [Who.rook, .pip] {
    var p = NSPoint.zero, tries = 0
    repeat { run(0.2); tries += 1; let b = k[.mate(who)]; p = NSPoint(x: b.x ?? 0, y: screen.frame.maxY - k.top + 1 + 9 * k.size) } while h.hit(now, p) != .mate(who) && tries < 200
    precondition(tries < 200, "\(who) can't be reached")
    h.press(now, p); precondition(h.holding)
    for n in 0..<200 { now += 1 / 60; h.move(now, NSPoint(x: p.x - CGFloat(n), y: p.y - CGFloat(n)), down: true) }
    precondition(h.held == .mate(who) && k[.mate(who)].act == .held)
    if who == .pip { h.cancel() } else { h.move(now + 0.02, NSPoint(x: p.x - 200, y: p.y - 200), down: false); for _ in 0..<90 { now += 1 / 60; h.move(now, far, down: false) } }
    precondition(!h.busy); run(1.5); precondition(k[.mate(who)].alpha > 0)
  }
  // Another one is first, or he is switched off, while he is in the hand.
  for (held, next) in [(Held.he, [Who.rook, .corin, .pip]), (.mate(.corin), [.pip, .rook]), (.he, [.rook]), (.he, [.corin, .rook, .pip]), (.mate(.pip), [.corin])] {
    var p = NSPoint.zero, tries = 0
    repeat { run(0.2); tries += 1; p = NSPoint(x: k[held].x ?? 0, y: screen.frame.maxY - k.top + 1 + 9 * k.size) } while h.hit(now, p) != held && tries < 300
    h.press(now, p); for n in 0..<60 { now += 1 / 60; h.move(now, NSPoint(x: p.x - CGFloat(n), y: p.y - CGFloat(n)), down: true) }
    precondition(h.held == held, "\(held)"); Who.save(next, m)
    for _ in 0..<60 { now += 1 / 60; h.move(now, far, down: true) }; h.move(now + 0.02, far, down: false); for _ in 0..<90 { now += 1 / 60; h.move(now, far, down: false) }
    run(5); precondition(!h.busy && k.brain.who == next[0] && k.mates.count == next.count - 1 && ([k.brain] + k.mates).allSatisfy { $0.act != .held && $0.act != .gripped }, "\(next) \(k.brain.act) \(k.mates.map(\.act))") }
  print("The others can be picked up too, and land again")
} else { print("SKIPPED the hand: no built-in display with a notch right now") }
defaults.removePersistentDomain(forName: suite)
exit(0)

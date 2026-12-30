import Foundation

// Everything that lives in the strip: him, Nyx, the gate, the camp, Grub and the night sky. It only counts
// time, so a few seconds can be worked out ahead and played by Core Animation.
struct Show {
  // Everything it has to know from outside. The same input means the same story goes on.
  struct Input: Equatable {
    var world = PipWorld()
    var on = true
    // The night sky, with or without him.
    var sky = true
    var who = Who.corin
    var company = false
    var size: CGFloat = 1
    var energy = 1.0
    // Something has to be told.
    var errand = false
    // Fewer moves and pictures.
    var saving = false
    // The night from Settings, with everything he does at the fire.
    var demo = false
    // Where the pointer carries one of them.
    var carried: CGFloat?
  }
  var he = PipBrain()
  var she = NyxBrain()
  // Grub is taking him away or bringing him back.
  var trip: PipTrip?
  // Sent away.
  var away = false
  // The side he left on.
  private var side: Bool?
  // A camp he had to leave: the fire goes out when somebody runs through it, or by itself.
  private struct Ghost {
    var x: CGFloat?
    var embers = false
    var age = 0.0
    // Seconds since it went out.
    var out: Double?
    // Where he dropped what he had in his hands.
    var litter: FireArt.Left?
    var at: CGFloat = 0
    var left = false
  }
  private var ghost: Ghost?
  // The next shooting star: how long until then, and its way.
  private var wish = 60.0
  private var trail: (from: CGFloat, to: CGFloat)?
  // Everyone fades because icons came up in the middle of it.
  private var hush = 1.0

  init(away: Bool) { self.away = away }
  // Nothing will ever happen until something changes.
  func still(_ i: Input) -> Bool { alone(i) && ghost == nil && !(i.sky && i.world.night != .day) }
  // Only the sky can be there.
  func alone(_ i: Input) -> Bool { away && !i.on && trip == nil }

  mutating func step(_ dt: Double, _ i: Input) -> Moment {
    if he.who != i.who { he.who = i.who }
    if he.width != 14 * i.size { he.width = 14 * i.size }
    he.energy = i.energy * (i.saving ? 0.45 : 1)
    if he.demo != i.demo { he.demo = i.demo }
    he.errand = i.errand && i.on && !away && trip == nil
    if !i.company { she.vanish() }
    var m = Moment()
    let before = he.camp?.fire == true ? he.fire(calm: true)?.x : nil
    if trip == nil && away == i.on { begin(i) }
    if trip != nil {
      carry(dt, i, &m)
    } else if !away {
      live(dt, i, &m)
    }
    heavens(dt, i, &m)
    if let before, he.camp?.fire != true, ghost == nil { ghost = Ghost(x: before, out: 0) }
    haunt(dt, i, &m)
    return m
  }
  private static let fade = 0.9
  private mutating func haunt(_ dt: Double, _ i: Input, _ m: inout Moment) {
    guard var g = ghost else { return }
    let solid = i.world.solid
    // Home opened over it.
    if [g.x, g.litter == nil ? nil : g.at].contains(where: { $0.map(solid.contains) ?? false }) { return ghost = nil }
    if g.out == nil {
      func near(_ s: Shot?) -> Bool { s.map { $0.alpha > 0 && abs($0.x - (g.x ?? g.at)) < 7 * i.size } ?? false }
      // Running off, he or Grub goes right through it.
      if trip == nil || near(m[.grub]) || g.age > 0.6 && near(m[.he]) || trip!.t > trip!.length * 0.6 { g.out = 0 }
    }
    let alpha = g.out.map { max(0, 1 - $0 / Self.fade) } ?? 1
    if let x = g.x, m[.fire] == nil {
      m[.fire] = g.out == nil ? Shot(cell: g.embers ? .fire(.embers, Int(g.age / 0.9) % 3) : .fire(.flame, Int(g.age / 0.16) % 4), x: x)
        : Shot(cell: .fire(.smoke, Int(g.age / 0.15) % 3), x: x, alpha: alpha)
    }
    if let l = g.litter, m[.relic] == nil {
      // The pot hangs there until somebody runs into it.
      if l == .pot, g.out == nil { m[.pot] = Shot(cell: .pot(.steam(Int(g.age / 0.45) % 3), g.left), x: g.at) } else {
        m[.relic] = Shot(cell: .left(l, g.left), x: g.at, alpha: alpha)
      }
    }
    g.age += dt
    if let o = g.out { g.out = o + dt }
    ghost = g.out.map { $0 < Self.fade } ?? true ? g : nil
  }
  private mutating func live(_ dt: Double, _ i: Input, _ m: inout Moment) {
    var w = i.world
    if i.company, she.resting, she.alpha == 1 { w.pal = she.x }
    he.pal = i.company && ![.gone, .fadeOut, .held].contains(she.act)
    he.lost = she.act == .held ? i.carried : nil
    // He is in the air: she stays below him.
    let up = he.act == .held
    let below = up ? he.places(w).map { min($0.upperBound, max($0.lowerBound, i.carried ?? 0)) }.min { abs($0 - (i.carried ?? 0)) < abs($1 - (i.carried ?? 0)) } : he.x
    she.looksUp = up
    he.step(dt, w)
    let fire = he.fire(calm: w.calm)
    var game: Romp.Frame?
    if he.act == .romp, let r = he.romp, let x = he.x {
      if i.company, she.joins {
        let f = r.frame(he.t), way: CGFloat = r.right ? 1 : -1
        game = f
        she.romp(x + way * CGFloat(f.out) * i.size, left: (r.right == (f.out > 0)) != f.away, f.hers)
        m[.nyx] = Shot(cell: .nyx(she.pose(calm: false), she.left), x: she.x!, up: f.up * Double(i.size))
        if let t = f.toy { m[.toy] = Shot(cell: .toy(t.0, !r.right), x: x + way * CGFloat(t.out) * i.size, up: t.up * Double(i.size)) }
        if let d = f.dust { m[.dust] = Shot(cell: .dust(min(2, d.n)), x: x + way * CGFloat(d.out) * i.size) }
      } else {
        he.quit()
      }
    }
    if game == nil, she.act == .romp { she.part() }
    if i.company, game == nil {
      she.step(
        dt, w, .init(x: below, left: he.left, alpha: up ? 1 : he.alpha, act: up ? .stare : he.act, roars: he.roars, shares: he.stage == .share, door: he.door, fire: fire?.x), size: i.size)
      if let x = she.x, she.alpha > 0 { m[.nyx] = Shot(cell: .nyx(she.pose(calm: w.calm), she.left), x: x, alpha: she.alpha) }
    }
    if let x = he.x, he.alpha > 0 { m[.he] = Shot(cell: .he(i.who, he.pose(calm: w.calm), he.left != (game?.turned ?? false)), x: x, alpha: he.alpha) }
    if let fire { m[.fire] = Shot(cell: .fire(fire.look, fire.n), x: fire.x) }
    if let p = he.pot(calm: w.calm) { m[.pot] = Shot(cell: .pot(p.look, p.left), x: p.x) }
    if let x = he.x, let n = he.note(calm: w.calm, saving: i.saving) {
      m[.note] = Shot(cell: .note(n.n % 3), x: x + (he.left ? -1 : 1) * 9 * i.size, alpha: min(1, n.p * 5, (1 - n.p) * 2.5), up: Double(i.size) * 6 * n.p)
    }
    if he.alpha > 0 || he.act == .inside, let d = he.door {
      m[.door] = Self.door(d.left, d.open, d.left ? w.solid.lowerBound : w.solid.upperBound, i.size, w.calm ? 0 : Int(he.t / 0.16) % 2)
    }
    m.front = he.act == .hop || she.act == .hop
    m.speaking = he.speaking
  }
  private static func door(_ left: Bool, _ open: Double, _ edge: CGFloat, _ size: CGFloat, _ flame: Int) -> Shot {
    Shot(cell: .door(Int((open * Double(DoorArt.steps - 1)).rounded()), flame, left), x: edge + (left ? -1 : 1) * CGFloat(DoorArt.width) / 2 * size)
  }
  // Over the whole strip from the evening until morning, whether he is there, away or being chased. It
  // never moves. Menu names and icons cover it.
  private mutating func heavens(_ dt: Double, _ i: Input, _ m: inout Moment) {
    let w = i.world
    guard i.sky, w.night != .day, w.items == nil else { return }
    m.sky = Sky(strip: w.strip, solid: w.solid)
    m.still = w.calm
    guard !w.calm, !i.saving else { return }
    wish -= dt
    let long = 0.8
    if wish < long, trail == nil {
      // On either side of the island, down to the left or to the right.
      let sides = [w.strip.lowerBound...max(w.strip.lowerBound, w.solid.lowerBound), w.solid.upperBound...max(w.solid.upperBound, w.strip.upperBound)]
        .filter { $0.upperBound - $0.lowerBound > 190 }
      if let s = sides.isEmpty ? nil : sides[min(sides.count - 1, Int(he.random() * Double(sides.count)))] {
        let a = s.lowerBound + 14 + (s.upperBound - s.lowerBound - 168) * CGFloat(he.random())
        trail = he.random() < 0.5 ? (a, a + 140) : (a + 140, a)
      }
    }
    if let r = trail, wish < long {
      let p = CGFloat(1 - wish / long), x = r.from + (r.to - r.from) * p
      if w.strip.contains(x - 11), w.strip.contains(x + 11), x + 11 < w.solid.lowerBound || x - 11 > w.solid.upperBound {
        m[.comet] = Shot(cell: .comet(r.to > r.from), x: x, alpha: sin(Double(p) * .pi), up: -6 * Double(p))
      }
    }
    if wish <= 0 {
      wish = 50 + 160 * he.random()
      trail = nil
    }
  }
  // Sends Grub, or switches without it when he can't be seen or there is no room.
  private mutating func begin(_ i: Input) {
    let w = i.world, size = Double(i.size)
    let mood = min(PipTrip.moods - 1, Int(he.random() * Double(PipTrip.moods)))
    if !i.on {
      guard let x = he.x, he.alpha > 0 else { return settle(present: false) }
      let left = x < (w.solid.lowerBound + w.solid.upperBound) / 2
      let edge = left ? w.solid.lowerBound : w.solid.upperBound
      // Icons between him and the gate: no way along the strip.
      let way: PipTrip.Way = w.calm ? .fade : w.items == nil ? .chase : .lift
      var t = PipTrip(
        away: true, way: way, who: i.who, left: left, far: Double(left ? edge - x : x - edge) / size,
        room: Double(left ? edge - w.strip.lowerBound : w.strip.upperBound - edge) / size, mood: mood, edge: edge)
      if w.calm { t.skip((1 - he.alpha) * t.length) }
      if let d = he.door, d.left == left { t.ajar = d.open }
      // Nyx comes along if she is on his side.
      if i.company, she.alpha > 0, let n = she.x, way == .lift || (n < w.solid.lowerBound) == left {
        t.nyx = Double(left ? edge - n : n - edge) / size
        if way == .chase { t.nyx = max(t.nyx!, 6) }
      }
      side = left
      trip = t
      if let c = he.camp {
        // No time to pack. Everything stays where it is.
        let fire = c.lit ? he.fire(calm: true)?.x : nil, litter = he.litter()
        if fire != nil || litter != nil {
          ghost = Ghost(x: fire, embers: c.embers, out: w.calm ? 0 : nil, litter: litter, at: litter == .pot ? fire ?? x : x, left: litter == .pot ? c.left : he.left)
        }
      }
      he.breakCamp()
      if he.act == .romp { he.quit() }
      if she.act == .romp { she.part() }
    } else {
      // Beside the island where there is room, and on the side he left if he can.
      let half = he.width / 2
      let spots: [(left: Bool, far: CGFloat, most: CGFloat)] = he.places(w).compactMap { p in
        let left = p.upperBound < w.solid.lowerBound
        let gap = left ? w.solid.lowerBound - p.upperBound : p.lowerBound - w.solid.upperBound
        guard gap < half + 60 else { return nil }
        let most = left ? w.solid.lowerBound - p.lowerBound : p.upperBound - w.solid.upperBound
        return (left, min(most, max(gap, CGFloat(PipTrip.clear) * i.size)), most)
      }
      guard !w.calm, let spot = spots.first(where: { $0.left == side }) ?? spots.last else { return settle(present: true) }
      trip = PipTrip(
        away: false, way: w.items == nil && spot.far >= CGFloat(PipTrip.clear) * i.size - 1 ? .chase : .lift, who: i.who, left: spot.left,
        far: Double(spot.far) / size, mood: mood, edge: spot.left ? w.solid.lowerBound : w.solid.upperBound)
      // Only with room for both. Otherwise she comes when there is.
      if i.company, spot.most >= spot.far + (CGFloat(PipTrip.beside) + NyxBrain.wide / 2 - 7) * i.size { trip?.nyx = 6 }
      side = spot.left
    }
  }
  mutating func settle(present: Bool) {
    trip = nil
    hush = 1
    away = !present
    he.vanish()
    she.vanish()
  }
  private mutating func carry(_ dt: Double, _ i: Input, _ m: inout Moment) {
    guard var t = trip else { return }
    let w = i.world, size = i.size
    // Pressed again midway: the same way back.
    t.forward = i.on != t.away
    t.step(dt, edge: t.left ? w.solid.lowerBound : w.solid.upperBound)
    trip = t
    let f = t.frame
    func at(_ out: Double) -> CGFloat { t.edge + (t.left ? -1 : 1) * CGFloat(out) * size }
    func shot(_ c: Cell, _ p: PipTrip.Part) -> Shot { Shot(cell: c, x: at(p.out), alpha: p.alpha * hush, up: p.up * Double(size)) }
    if t.done {
      settle(present: t.stays)
      guard t.stays else { return }
      he.put(at(f.he.out), left: t.left, calm: w.calm)
      if i.company, let n = f.nyx { she.put(at(n.out), left: t.left) }
      return live(0, i, &m)
    }
    // Icons came up: whoever is in their way fades, and it is done.
    if hush < 1 || t.way == .chase && w.items != nil {
      let near = w.gaps(1).first { t.left ? abs($0.upperBound - w.solid.lowerBound) < 1 : abs($0.lowerBound - w.solid.upperBound) < 1 }
      let free = near.map { Double(t.left ? t.edge - $0.lowerBound : $0.upperBound - t.edge) / Double(size) } ?? 0
      if hush < 1 || f.most + 30 > free { hush -= dt / 0.16 }
      if hush <= 0 {
        settle(present: i.on)
        return
      }
    }
    if f.he.alpha > 0 { m[.he] = shot(.he(i.who, t.way == .fade ? he.pose(calm: true) : f.pose, f.he.left), f.he) }
    if i.company, let n = f.nyx, n.alpha > 0 { m[.nyx] = shot(.nyx(f.hers, n.left), n) }
    if f.door > 0 {
      m[.door] = Self.door(t.left, f.door, t.edge, size, f.flame)
      m[.door]!.alpha = hush
    }
    if let g = f.grub { m[.grub] = shot(.grub(f.look, g.left), g) }
    if let a = f.arm, let grip = f.grip { m[.arm] = shot(grip, a) }
    if let d = f.dust { m[.dust] = Shot(cell: .dust(d.n), x: at(d.out), alpha: hush) }
    if t.way == .chase { m.tube = .init(left: t.left, edge: t.edge) }
    m.front = true
  }
}

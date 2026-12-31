import SwiftUI

// Several characters at once. Each has a mind of his own (PipBrain). Here is what they need of each other:
// where the others stand, one campfire with a seat for each, and the games two of them play.

// Something two of them do. Everything follows from the time alone. `a` stands on the left.
struct Meet {
  enum Kind: CaseIterable { case greet, chat, dance, clap, ball }
  let kind: Kind
  let a: Who, b: Who
  // Where they are when it begins, how far apart in pixels, and how big one is.
  let xa: CGFloat, xb: CGFloat
  let size: CGFloat
  // How often the ball flies.
  var throwing = 5
  var t = 0.0
  var apart: Double { Double((xb - xa) / size) }
  static let close = 20.0
  static let flight = 0.95
  var length: Double {
    switch kind {
    case .greet: 2.4
    case .chat: 8
    case .dance: 6.4
    case .clap: 3.6
    case .ball: 0.5 + Double(throwing) * Self.flight + 1.6
    }
  }
  static func fits(_ k: Kind, _ apart: Double) -> Bool {
    switch k {
    case .greet: (18...62).contains(apart)
    case .chat: (18...34).contains(apart)
    case .dance: (18...50).contains(apart)
    case .clap: (18...44).contains(apart)
    case .ball: (28...80).contains(apart)
    }
  }
  struct Frame {
    var a = PipPose(), b = PipPose()
    // How far each has come towards the other.
    var step = 0.0
    var ball: (n: Int, out: Double, up: Double)?
  }
  var frame: Frame {
    var f = Frame()
    func beat(_ s: Double, _ n: Int) -> Int { Int(t / s) % n }
    func part(_ a: Double, _ b: Double) -> Double { min(1, max(0, (t - a) / (b - a))) }
    f.a.scarf = .hang(beat(0.9, 2))
    f.b.scarf = .hang(1 - beat(0.9, 2))
    switch kind {
    case .greet:
      if t > 0.25, t < 1.7 { f.a.hand = .up(beat(0.17, 2)) }
      if t > 0.6, t < 2.1 { f.b.hand = .up(beat(0.17, 2)) }
      if t > 1.75 { f.a.sink = 1 }
      f.a.mouth = t > 0.3 && t < 0.8
      f.b.mouth = t > 0.8 && t < 1.3
    case .chat:
      // One tells, the other listens. Then the other way around.
      let first = t < 2.4 || t > 4.9 && t < 6.4
      var one = PipPose(), two = PipPose()
      one.legs = .sit
      two.legs = .sit
      one.mouth = beat(0.22, 3) != 0
      one.hand = [.point, .rest, .up(0), .rest][beat(0.55, 4)]
      two.sink = beat(0.7, 3) == 2 ? 1 : 0
      two.eyes = beat(1.9, 2) == 1 ? .up : .open
      f.a = first ? one : two
      f.b = first ? two : one
      if t > 7.2 { (f.a.mouth, f.b.mouth) = (true, true); (f.a.sink, f.b.sink) = (beat(0.12, 2), beat(0.12, 2)) }
    case .dance:
      let n = beat(0.24, 4)
      func step(_ n: Int) -> PipPose {
        var p = PipPose()
        p.facesYou = true
        p.legs = n % 2 == 0 ? .stand : .step(n)
        p.sink = n % 2
        p.lean = [0, 1, 0, -1][n]
        p.hand = .up(n / 2)
        p.lantern = n < 2 ? .high : .hold
        return p
      }
      f.a = step(n)
      f.b = step((n + (t < 3.2 ? 0 : 2)) % 4)
      if t > 5.7 { for k in [\Frame.a, \Frame.b] { f[keyPath: k].lift = t < 6.05 ? 4 : 0; f[keyPath: k].legs = t < 6.05 ? .tuck : .stand } }
    case .clap:
      let way = max(0, (apart - Self.close) / 2)
      f.step = way * part(0, 0.6)
      if t < 0.6, way > 1 { (f.a.legs, f.b.legs) = (.step(beat(0.12, 4)), .step(beat(0.12, 4))) }
      // Three times, and the last one with a jump.
      for (k, at) in [0.9, 1.5, 2.2].enumerated() where t >= at - 0.25 && t < at + 0.2 {
        let high = k == 2 && t > at - 0.18
        for s in [\Frame.a, \Frame.b] {
          f[keyPath: s].hand = t < at ? .up(0) : .point
          if high { f[keyPath: s].legs = .tuck; f[keyPath: s].lift = 4 }
        }
      }
      if t > 2.6 { (f.a.mouth, f.b.mouth) = (true, true); (f.a.sink, f.b.sink) = (beat(0.13, 2), beat(0.13, 2)) }
    case .ball:
      let u = t - 0.5, n = Int((u / Self.flight).rounded(.down)), far = apart - 14
      if u < 0 {
        f.a.hand = .up(0)
        f.ball = (0, 7, 15)
        f.b.mouth = true
      } else if n < throwing {
        let p = u / Self.flight - Double(n), right = n % 2 == 0, last = n == throwing - 1
        let k = min(1, max(0, (p - 0.12) / 0.76)), way = right ? k : 1 - k
        // The last one goes over the hands and bounces off his head.
        f.ball = (beat(0.07, 4), 7 + far * way, 14 + 10 * sin(k * .pi) * (last ? 1.3 : 1))
        var from = PipPose(), to = PipPose()
        from.hand = p < 0.15 ? .up(0) : p < 0.4 ? .point : .rest
        from.lean = p < 0.3 ? 1 : 0
        to.eyes = .up
        to.hand = p > 0.45 ? .up(last ? beat(0.08, 2) : 0) : .rest
        f.a = right ? from : to
        f.b = right ? to : from
      } else {
        let p = u - Double(throwing) * Self.flight, right = throwing % 2 == 1
        let out = min(6, p * 9), hop = p < 0.35 ? 14 * (1 - pow(p / 0.35, 2)) : p < 0.7 ? 4 * sin((p - 0.35) / 0.35 * .pi) : 0
        f.ball = (p < 0.7 ? beat(0.09, 4) : 0, right ? 7 + far - out : 7 + out, hop)
        // Both laugh.
        for s in [\Frame.a, \Frame.b] {
          f[keyPath: s].mouth = true
          f[keyPath: s].eyes = .closed
          f[keyPath: s].sink = beat(0.13, 2)
        }
      }
    }
    return f
  }
}

// One fire for all of them, and who sits where. Places are middles, in points.
struct Gathering: Equatable {
  var seat: CGFloat
  // The fire is on his left.
  var left: Bool
  var seats = [Who: PipBrain.Camp]()
  // Everything they need, from one end to the other.
  var span: ClosedRange<CGFloat>
  // From his seat to the first and between the next ones: past the fire, and behind him with or without the panther.
  static let front: CGFloat = 38, next: CGFloat = 27
  static func back(_ company: Bool) -> CGFloat { company ? 48 : 27 }
  private static func front(_ n: Int) -> CGFloat { n == 0 ? PipBrain.away + PipBrain.hearth : front + next * CGFloat(n - 1) + PipBrain.half }
  private static func back(_ n: Int, _ company: Bool) -> CGFloat { n == 0 ? (company ? 34 : PipBrain.half) : back(company) + next * CGFloat(n - 1) + PipBrain.half }

  // `lefts` and `rights` are the others on each side of him, the nearest first. `more` come from elsewhere. An
  // `old` one stays where it is. nil when not even he has room.
  static func make(
    _ gap: ClosedRange<CGFloat>, x: CGFloat, facing: Bool, lefts: [Who], rights: [Who], more: [Who], company: Bool, size s: CGFloat, old: (seat: CGFloat, left: Bool)?
  ) -> Gathering? {
    let left = old?.left ?? (lefts.count == rights.count ? facing : lefts.count > rights.count)
    var ahead = left ? lefts : rights, behind = left ? rights : lefts
    let wide = gap.upperBound - gap.lowerBound
    func room(_ a: Int, _ b: Int) -> Bool {
      let f = front(a) * s, r = back(b, company) * s
      guard let o = old else { return f + r <= wide }
      return left ? o.seat - f >= gap.lowerBound - 0.01 && o.seat + r <= gap.upperBound + 0.01 : o.seat - r >= gap.lowerBound - 0.01 && o.seat + f <= gap.upperBound + 0.01
    }
    // The ones furthest away have no room first.
    while !room(ahead.count, behind.count) {
      if behind.isEmpty && ahead.isEmpty { break }
      if behind.count > 0, behind.count >= ahead.count || !room(ahead.count, 0) { behind.removeLast() } else if !ahead.isEmpty { ahead.removeLast() } else { behind.removeLast() }
    }
    if !room(ahead.count, behind.count) {
      // The panther can go elsewhere, he can't.
      guard front(0) * s + PipBrain.half * s <= wide else { return nil }
    }
    for w in more {
      if room(ahead.count + 1, behind.count) { ahead.append(w) } else if room(ahead.count, behind.count + 1) { behind.append(w) }
    }
    let f = front(ahead.count) * s, r = min(back(behind.count, company) * s, wide - f)
    let low = gap.lowerBound + (left ? f : r), high = gap.upperBound - (left ? r : f)
    let calm = max(0, min(30 * s, (high - low) / 2))
    let seat = old?.seat ?? min(high - calm, max(low + calm, x)), way: CGFloat = left ? -1 : 1
    var c = Gathering(seat: seat, left: left, span: left ? seat - f...seat + r : seat - r...seat + f)
    for (n, w) in ahead.enumerated() {
      c.seats[w] = .init(seat: seat + way * (front + next * CGFloat(n)) * s, left: !left, lit: true, fire: false, guest: true, near: n == 0)
    }
    for (n, w) in behind.enumerated() {
      c.seats[w] = .init(seat: seat - way * (back(company) + next * CGFloat(n)) * s, left: left, lit: true, fire: false, guest: true, near: false)
    }
    return c
  }
}

extension Show {
  // 0 is the one who brings messages.
  var all: [PipBrain] { [he] + mates }
  subscript(_ w: Who) -> PipBrain? {
    get { he.who == w ? he : mates.first { $0.who == w } }
    set {
      guard let newValue else { return }
      if he.who == w { he = newValue } else if let k = mates.firstIndex(where: { $0.who == w }) { mates[k] = newValue }
    }
  }
  // Someone was switched on or off, or somebody else brings the messages now.
  mutating func cast(_ i: Input) {
    if he.who != i.who {
      if let k = mates.firstIndex(where: { $0.who == i.who }) {
        for w in [he.who, i.who] { self[w]?.leaveFire() }
        if he.act == .romp { he.quit() }
        swap(&he, &mates[k])
        ring = nil
        he.guest = false
        he.seat = nil
        he.attend = nil
        he.farewell = false
        mates[k].pal = false
        mates[k].errand = false
        mates[k].lost = nil
        mates[k].demo = false
      } else {
        he.who = i.who
      }
    }
    if mates.isEmpty, i.mates.isEmpty { return }
    for w in i.mates where w != he.who {
      if let k = mates.firstIndex(where: { $0.who == w }) {
        mates[k].farewell = false
      } else {
        var b = PipBrain()
        b.who = w
        b.random = he.random
        b.arrive(near: he.x)
        mates.append(b)
      }
    }
    for k in mates.indices.reversed() {
      if !i.mates.contains(mates[k].who) {
        if away || trip != nil || mates[k].alpha == 0 { mates.remove(at: k) } else if !mates[k].farewell { mates[k].bye() }
      }
    }
    he.party = !mates.isEmpty
    if mates.isEmpty { (he.seat, he.friend, he.attend, he.tune, he.barred, ring, meet) = (nil, nil, nil, false, false, nil, nil) }
    for k in mates.indices {
      mates[k].party = true
      mates[k].guest = true
      mates[k].width = he.width
      mates[k].energy = he.energy
    }
  }

  // MARK: Where the others are
  // How much of the strip this one has to himself, as this other one sees it.
  private func reserve(_ b: PipBrain, _ me: PipBrain?, _ i: Input) -> PipWorld.Span? {
    guard let x = b.x, ![.gone, .held].contains(b.act) else { return nil }
    let s = i.size, solid = i.world.solid
    switch b.act {
    case .hop: return b.goal - 12 * s...b.goal + 12 * s
    case .inside: return nil
    case .romp:
      guard let r = b.romp else { break }
      let (hers, his) = r.reach, a = CGFloat(r.right ? his : hers) + 11, c = CGFloat(r.right ? hers : his) + 11
      return x - a * s...x + c * s
    default: break
    }
    guard !solid.contains(x) else { return nil }
    let away = me?.x.map { abs($0 - x) / s } ?? 100
    var half: CGFloat = 12
    if let me {
      let mine = me.camp != nil || me.seat != nil
      if b.camp != nil { half = mine ? 13 : 18 }
      // Whoever stands closer already isn't sent away.
      if me.camp == nil, me.alpha > 0 { half = min(half, max(7, away - 7)) }
    } else {
      // For the panther.
      half = b.camp != nil ? 13 : 9
    }
    return x - half * s...x + half * s
  }
  // Behind a door someone comes out of, with room for the panther, and the way in while he is still outside.
  private func doorway(_ b: PipBrain, _ i: Input) -> [PipWorld.Span] {
    guard [.knock, .opening, .enter, .inside, .leave].contains(b.act), let x = b.x else { return [] }
    let solid = i.world.solid, here = x < (solid.lowerBound + solid.upperBound) / 2
    // Once he is out of sight he is at the side where he comes out.
    let out = [.inside, .leave].contains(b.act), left = out ? here : !here, wide = (!b.guest && i.company ? 52 : 33) * i.size
    let far = left ? solid.lowerBound - wide...solid.lowerBound : solid.upperBound...solid.upperBound + wide
    return out ? [far] : [far, here ? min(x, solid.lowerBound)...solid.lowerBound : solid.upperBound...max(x, solid.upperBound)]
  }
  private func inside(_ s: PipWorld.Span, _ w: PipWorld) -> PipWorld.Span? {
    let a = max(s.lowerBound, w.strip.lowerBound), b = min(s.upperBound, w.strip.upperBound)
    return a < b ? a...b : nil
  }
  // What one of them can use. Alone it is all of it.
  func world(_ me: PipBrain, _ i: Input) -> PipWorld {
    var w = i.world
    guard !mates.isEmpty else { return w }
    let s = i.size
    var taken = [PipWorld.Span]()
    for b in all where b.who != me.who {
      if let r = reserve(b, me, i) { taken.append(r) }
      taken += doorway(b, i)
    }
    if me.guest {
      w.request = false
      if let f = he.camp?.fire == true ? he.fire(calm: true)?.x : nil { taken.append(f - PipBrain.hearth * s...f + PipBrain.hearth * s) }
      if let c = ring, me.seat == nil, me.camp == nil { taken.append(c.span) }
      if i.company, she.alpha > 0, she.act != .hop, me.act != .romp, let n = she.x, !w.solid.contains(n) {
        let half = min(me.seat != nil || me.camp != nil ? 10 : 12, max(0, abs((me.x ?? n + 100) - n) / s - 7)) * s
        if half > 0 { w.pet = n - half...n + half }
      }
    }
    w.taken = taken.compactMap { inside($0, w) }
    return w
  }
  // And what the panther can use beside him.
  func hers(_ i: Input) -> PipWorld {
    var w = i.world
    w.taken = mates.compactMap { reserve($0, nil, i).flatMap { inside($0, w) } }
    return w
  }

  // MARK: The evening
  mutating func gather(_ i: Input) {
    guard !mates.isEmpty else { return }
    defer {
      he.seat = ring.map { PipBrain.Camp(seat: $0.seat, left: $0.left) }
      for k in mates.indices { mates[k].seat = ring?.seats[mates[k].who] }
    }
    guard i.world.night != .day else { return ring = nil }
    // While he is in the air or on his way through the island, the others keep their seats.
    guard let x = he.x, ![.gone, .held, .fadeOut, .fadeIn, .hop, .enter, .inside, .leave].contains(he.act) else { return }
    guard let gap = i.world.gaps(he.width).first(where: { $0.contains(x) }) else { return ring = nil }
    let there = mates.filter { !$0.farewell && $0.act != .held }
    let near = there.filter { b in b.x.map { gap.contains($0) && b.act != .gone } ?? false }
    let lefts = near.filter { $0.x! < x }.sorted { $0.x! > $1.x! }.map(\.who), rights = near.filter { $0.x! >= x }.sorted { $0.x! < $1.x! }.map(\.who)
    let more = there.map(\.who).filter { !lefts.contains($0) && !rights.contains($0) }
    func make(_ old: (CGFloat, Bool)?) -> Gathering? {
      Gathering.make(gap, x: x, facing: he.left, lefts: lefts, rights: rights, more: more, company: i.company, size: i.size, old: old)
    }
    if let c = he.camp { return ring = make((c.seat, c.left)) }
    if let c = ring, gap.lowerBound <= c.span.lowerBound + 0.01, c.span.upperBound <= gap.upperBound + 0.01 {
      ring = make((c.seat, c.left))
    } else {
      ring = make(nil)
    }
  }

  // MARK: Together
  // Before anybody moves: what each of them knows of the others.
  mutating func notice(_ i: Input) {
    guard !mates.isEmpty else { return }
    let all = all, s = i.size, solid = i.world.solid
    let player = all.firstIndex { $0.act == .guitar }
    let feast = he.stage == .eat || he.stage == .share
    let telling = he.errand && [.ring, .tell].contains(he.act) ? he.x : nil
    let up = all.contains { $0.act == .held } || she.act == .held ? i.carried : nil
    let games = meet.map { ($0.xa + $0.xb) / 2 }
    for k in all.indices {
      var b = all[k]
      b.friend = nil
      if let x = b.x {
        // The nearest one on this side of the island with a way to him.
        b.friend = all.enumerated().compactMap { n, o -> CGFloat? in
          guard n != k, !o.farewell, o.alpha == 1, let y = o.x, (y < solid.lowerBound) == (x < solid.lowerBound), abs(y - x) > 18 * s else { return nil }
          return y
        }.min { abs($0 - x) < abs($1 - x) }
      }
      b.attend = k > 0 && telling != nil ? telling : b.act == .held ? nil : up ?? (b.act == .meet ? nil : games)
      b.urgent = telling != nil && k > 0 || up != nil
      b.tune = player != nil && player != k
      b.feast = k > 0 && feast
      // One at a time through the island, and only where nobody stands behind it.
      b.barred = b.x.map { x in
        let left = x < solid.lowerBound, wide = 33 * s
        return all.enumerated().contains { n, o in
          guard n != k, let y = o.x else { return false }
          if [.knock, .opening, .enter, .inside, .leave].contains(o.act) { return true }
          return o.alpha > 0 && (left ? y > solid.upperBound && y < solid.upperBound + wide : y < solid.lowerBound && y > solid.lowerBound - wide)
        }
      } ?? false
      if k == 0 { he = b } else { mates[k - 1] = b }
    }
  }
  // After everybody has moved: goes on with what two of them do, or lets them begin something.
  mutating func mingle(_ dt: Double, _ i: Input, _ m: inout Moment) {
    guard !mates.isEmpty else { return }
    alone += dt
    for k in met.keys { met[k]! += dt }
    if var k = meet {
      k.t += dt
      guard k.t < k.length, let a = self[k.a], let b = self[k.b], a.act == .meet, b.act == .meet else {
        for w in [k.a, k.b] where self[w]?.act == .meet { self[w]?.quit() }
        if k.kind != .greet { alone = 0 }
        meet = nil
        return
      }
      meet = k
      let f = k.frame
      self[k.a]?.stage(k.xa + CGFloat(f.step) * i.size, left: false, f.a)
      self[k.b]?.stage(k.xb - CGFloat(f.step) * i.size, left: true, f.b)
      if let b = f.ball { m[.toy] = Shot(cell: .toy(.ball(b.n), false), x: k.xa + CGFloat(b.out) * i.size, up: b.up * Double(i.size)) }
      return
    }
    let w = i.world
    guard !w.calm, w.items == nil, !w.pointer, !i.errand, !all.contains(where: { [.romp, .held, .gripped].contains($0.act) }), she.act != .romp else { return }
    let row = all.filter { $0.x != nil && $0.alpha == 1 }.sorted { $0.x! < $1.x! }
    for (a, b) in zip(row, row.dropFirst()) where a.open && b.open {
      let (xa, xb) = (a.x!, b.x!), apart = Double((xb - xa) / i.size)
      guard xb < w.solid.lowerBound || xa > w.solid.upperBound, apart >= 18, apart <= 80 else { continue }
      let pair = [a.who.rawValue, b.who.rawValue].sorted().joined()
      if Meet.fits(.greet, apart), met[pair] ?? 1000 > 90 {
        met[pair] = 0
        return begin(.greet, a.who, b.who, xa, xb, i)
      }
      // The panther would be in the middle of it.
      if i.company, she.alpha > 0, let n = she.x, n > xa, n < xb { continue }
      guard alone > (i.saving ? 60 : 16), he.random() < dt * 0.6 * min(1.4, i.energy) else { continue }
      var can = Meet.Kind.allCases.filter { $0 != .greet && Meet.fits($0, apart) && $0 != played }
      if can.contains(.dance), w.music { can += [.dance, .dance] }
      guard !can.isEmpty else { continue }
      return begin(can[min(can.count - 1, Int(he.random() * Double(can.count)))], a.who, b.who, xa, xb, i)
    }
  }
  private mutating func begin(_ k: Meet.Kind, _ a: Who, _ b: Who, _ xa: CGFloat, _ xb: CGFloat, _ i: Input) {
    var g = Meet(kind: k, a: a, b: b, xa: xa, xb: xb, size: i.size)
    if k == .ball { g.throwing = 4 + Int(he.random() * 4) }
    if k != .greet { played = k }
    meet = g
    self[a]?.meet(g.length + 1)
    self[b]?.meet(g.length + 1)
    let f = g.frame
    self[a]?.stage(xa, left: false, f.a)
    self[b]?.stage(xb, left: true, f.b)
  }
}

// Everyone Orbit has, each with a switch. The number out is how many are on.
struct CastSettings: View {
  @EnvironmentObject var m: Model
  private static let pictures: [Who: NSImage] = Dictionary(uniqueKeysWithValues: Who.allCases.map { w in
    var p = PipPose()
    p.facesYou = true
    return (w, NSImage(cgImage: PipKeeper.picture(w, p, false), size: NSSize(width: PipArt.width, height: PipArt.height)))
  })
  private func set(_ w: Who, _ on: Bool) {
    let all = Who.cast(m)
    Who.save(on ? all + (all.contains(w) ? [] : [w]) : all.filter { $0 != w }, m)
  }
  var body: some View {
    let all = Who.cast(m)
    HStack {
      Text("Who is out")
      Spacer()
      Text(m.flag("Pip") ? "\(all.count) out" : "\(all.count) chosen").monospacedDigit().foregroundStyle(UI.dim)
    }
    ForEach(Who.allCases, id: \.self) { w in
      HStack(spacing: 10) {
        // Only the part above the ground.
        Image(nsImage: Self.pictures[w]!).interpolation(.none).frame(width: 32, height: 27, alignment: .top).clipped().accessibilityHidden(true)
        NameField(title: w.rawValue, key: w.key, usual: w.rawValue)
        Toggle(w.rawValue, isOn: Binding(get: { all.contains(w) }, set: { set(w, $0) })).labelsHidden().fixedSize()
          .disabled(all == [w]).help(all == [w] ? "At least one stays. Turn off Character to have nobody out." : "")
      }
    }
    Toggle("All", isOn: Binding(get: { all.count == Who.allCases.count }, set: { Who.save($0 ? all + Who.allCases.filter { !all.contains($0) } : [all[0]], m) }))
    if all.count > 1 {
      entry("Brings the messages") {
        Dropdown("Brings the messages", all.map { ($0.rawValue, $0.name) }, Binding(get: { all[0].rawValue }, set: { v in
          guard let w = Who(rawValue: v) else { return }
          Who.save([w] + all.filter { $0 != w }, m)
        }))
      }
      Text("Together they play, sit around one campfire and sleep beside each other. Only one brings messages. Whoever finds no room beside the island rests until there is some.")
        .font(UI.note).foregroundStyle(UI.dim).fixedSize(horizontal: false, vertical: true)
    }
  }
}

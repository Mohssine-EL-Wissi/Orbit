import AppKit

// Nyx keeps Corin company. She decides for herself when to follow and what to do meanwhile, and she
// lives by the same rules: the island and Home are solid, and she stays in the gap he is in.
struct NyxBrain {
  enum Act {
    case gone, fadeIn, fadeOut, stand, sit, lie, stretch, lick, sleep, roar, petted, tug, walk, run, hop, enter, inside, leave
    // The pointer.
    case gripped, held, purr, sulk
    // Playing with him. Romp says where she is and how she looks.
    case romp
  }
  // What she can see of him.
  struct Friend {
    var x: CGFloat?
    var left = false
    var alpha = 0.0
    var act = PipBrain.Act.gone
    var roars = false
    var shares = false
    var door: PipBrain.Door?
    // The fire he sits at, which is no place for her.
    var fire: CGFloat?
    // Others sit on the far side of it, so she stays on his.
    var party = false
  }
  static let wide: CGFloat = 20
  // From his middle to hers when she stands beside him, in pixels.
  static let beside: CGFloat = 19
  private(set) var x: CGFloat?
  private(set) var left = false
  private(set) var act = Act.gone
  private(set) var t = 0.0
  private(set) var length = 0.0
  private var from: CGFloat = 0
  private var goal: CGFloat = 0
  // Until she gets up and follows, and until she may show again.
  private var wait: Double?
  private var last = Act.stand
  var random: () -> Double = { Double.random(in: 0..<1) }
  var resting: Bool { [.stand, .sit, .lie, .lick, .sleep, .petted].contains(act) }
  var alpha: Double {
    switch act {
    case .gone, .inside, .held: return 0
    case .fadeIn: return min(1, t / length)
    case .fadeOut: return max(0, 1 - t / length)
    case .enter, .leave: return near
    default: return 1
    }
  }
  // Fades only within the doorway.
  private var near = 1.0

  private mutating func start(_ a: Act, _ seconds: Double) {
    act = a
    t = 0
    length = seconds
  }
  private func between(_ a: Double, _ b: Double) -> Double { a + (b - a) * random() }
  mutating func put(_ at: CGFloat, left side: Bool) {
    x = at
    left = side
    wait = nil
    start(.sit, between(2, 5))
  }
  private var staged = NyxPose()
  var joins: Bool { act == .romp || resting && alpha == 1 }
  mutating func romp(_ at: CGFloat, left side: Bool, _ pose: NyxPose) {
    x = at
    left = side
    staged = pose
    if act != .romp { start(.romp, .infinity) }
  }
  mutating func part() {
    wait = nil
    start(.stand, 0.8)
  }
  // How cross she is, 0 to 3, and whether she looks up at him.
  var anger = 0
  var looksUp = false
  mutating func seize() {
    wait = nil
    anger = 0
    start(.gripped, .infinity)
  }
  mutating func release() { anger > 0 ? offended() : start(.purr, 1.4) }
  mutating func lift() { start(.held, .infinity) }
  mutating func land(_ at: CGFloat?, left side: Bool) {
    guard let at else { return vanish() }
    put(at, left: side)
    if anger > 0 { offended() }
  }
  private mutating func offended() {
    left.toggle()
    start(.sulk, 2.6 + Double(anger) * 0.8)
    anger = 0
  }
  mutating func vanish() {
    wait = nil
    start(.gone, 0)
  }
  private func reach(_ a: CGFloat, _ b: CGFloat) -> CGFloat { abs(a - b) }

  // `size` is how big one pixel is, in points.
  mutating func step(_ dt: Double, _ w: PipWorld, _ he: Friend, size: CGFloat) {
    t += dt
    let half = Self.wide * size / 2, his = 7 * size
    // The gap he is in, if it holds both. While he jumps or fades there is none.
    let span = he.x.flatMap { x in
      w.gaps(his * 2).first { $0.lowerBound - 0.01 <= x - his && x + his <= $0.upperBound + 0.01 }
    }
    let range = span.flatMap { s in
      s.upperBound - s.lowerBound >= 2 * half ? s.lowerBound + half...s.upperBound - half : nil
    }
    // Behind him if there is room, otherwise in front.
    var target: CGFloat?
    if let hx = he.x, let range {
      let off = Self.beside * size
      let side = he.fire.map { $0 > hx ? -1.0 : 1.0 } ?? (he.left ? 1 : -1)
      // Close to the fire he may lie in his bag, which is longer.
      let wide = he.fire == nil ? off : 24 * size
      let other = he.fire == nil ? off : 37 * size
      target = [hx + CGFloat(side) * wide, hx - CGFloat(side) * other].prefix(he.party && he.fire != nil ? 1 : 2).first { range.contains($0) }
    }
    let doorway = { (left: Bool) -> CGFloat in left ? w.solid.lowerBound - 6 * size : w.solid.upperBound + 6 * size }
    // How far out of the door she is, from 0 to 1.
    func out(_ x: CGFloat, _ left: Bool) -> Double { min(1, max(0, Double(reach(x, doorway(left)) / size - 1) / 13)) }

    // Through the door after him.
    if act == .inside || act == .gone || act == .fadeIn && t < 0.1, let d = he.door, d.open > 0.9, ![.enter, .inside, .opening, .leave].contains(he.act), w.closed,
      w.items == nil, target != nil
    {
      x = doorway(d.left)
      left = d.left
      near = 0
      return start(.leave, .infinity)
    }
    guard let here = x else {
      if let target, he.alpha == 1, !w.calm || t > 0.3 {
        x = target
        left = he.left
        start(.fadeIn, 0.3)
      }
      return
    }
    switch act {
    case .held: return
    case .gripped, .purr, .sulk:
      if t < length, w.gaps(2 * half).contains(where: { $0.lowerBound <= here - half + 0.01 && here + half <= $0.upperBound + 0.01 }) { return }
    case .gone, .inside:
      // Shows again beside him once there has been room for a moment.
      guard let target, he.alpha == 1 else {
        wait = nil
        return
      }
      wait = (wait ?? 0.5) - dt
      if wait! <= 0 {
        wait = nil
        x = target
        left = he.left
        start(.fadeIn, 0.3)
      }
      return
    case .fadeOut:
      if t >= length { vanish() }
      return
    case .enter:
      guard w.closed, w.items == nil, let d = he.door, d.open > 0.5 else { return start(.fadeOut, 0.15) }
      let to = doorway(d.left), move = 85 * CGFloat(dt) * size
      left = to < here
      if reach(to, here) <= move { return start(.inside, .infinity) }
      x = here + (to > here ? move : -move)
      near = out(x!, d.left)
      return
    case .leave:
      guard w.closed, w.items == nil, let target else { return start(.fadeOut, 0.15) }
      let move = 46 * CGFloat(dt) * size
      let side = here < w.solid.lowerBound
      left = target < here
      if reach(target, here) <= move { return put(target, left: he.left) }
      x = here + (target > here ? move : -move)
      near = out(x!, side)
      return
    case .hop:
      let p = min(1, t / length)
      x = from + (goal - from) * CGFloat(p)
      if p == 1 { start(.stand, between(0.8, 1.6)) }
      return
    default: break
    }
    if let d = he.door, he.act == .inside || he.act == .enter && he.alpha < 0.7, d.open > 0.9, w.closed, (here < w.solid.lowerBound) == d.left {
      near = 1
      return start(.enter, .infinity)
    }
    // Home opened where she is: aside with him, always in sight.
    if here + half > w.solid.lowerBound + 0.01 && here - half < w.solid.upperBound - 0.01 {
      let spots = w.gaps(2 * half).map { min($0.upperBound - half, max($0.lowerBound + half, here)) }
      guard !w.calm, let to = spots.min(by: { reach($0, here) < reach($1, here) }) else { return start(.fadeOut, 0.2) }
      from = here
      goal = to
      left = to < here
      wait = nil
      return start(.hop, min(0.5, 0.2 + Double(reach(to, here)) / 260))
    }
    // He is jumping aside, or busy with the door.
    if he.act == .hop || he.act == .knock || he.act == .opening || he.act == .leave {
      if w.gaps(2 * half).contains(where: { $0.lowerBound <= here - half + 0.01 && here + half <= $0.upperBound + 0.01 }) { return rest(w, he) }
    }
    // Something is where she stands, he is elsewhere, or it is too narrow for two.
    guard let hx = he.x, let range, let target, range.contains(min(range.upperBound, max(range.lowerBound, here))),
      here >= range.lowerBound - 0.01, here <= range.upperBound + 0.01, he.alpha > 0
    else {
      wait = nil
      return start(.fadeOut, 0.2)
    }
    if he.act == .pet, reach(hx, here) < 26 * size {
      if act != .petted { start(.petted, .infinity) }
      left = hx < here
      return
    }
    if act == .petted { return start(.sit, between(2, 6)) }
    // A bite for her.
    if he.shares, reach(hx, here) < 34 * size {
      left = hx < here
      if act != .lick { start(.lick, 3.2) }
      return
    }
    if he.act == .ring, he.roars, act != .roar {
      left = hx < here
      return start(.roar, 0.9)
    }
    let d = reach(hx, here) / size
    let close = d < 15 || he.fire.map { reach($0, here) < 15 * size } ?? false
    if act == .walk || act == .run {
      if w.calm { return start(.sit, 5) }
      let gone = reach(target, here)
      if act == .walk && gone > 70 * size { act = .run }
      let speed = (act == .run ? 74 : w.items == nil ? 25 : 12) * Double(size)
      let move = CGFloat(speed * dt)
      if gone <= move {
        x = target
        left = he.left
        if ![.walk, .run].contains(he.act) { start(.stand, between(0.8, 2.5)) }
      } else {
        left = target < here
        x = here + (target > here ? move : -move)
      }
      return
    }
    // Her own time to notice that he left, or stands on her tail.
    let across = he.party && he.fire.map { ($0 < hx) == (here < hx) } ?? false
    if d > (he.fire == nil ? 34 : 44) || across || close && ![.walk, .run].contains(he.act) {
      if w.calm {
        if d > 60 || close { return start(.fadeOut, 0.3) }
      } else {
        wait = (wait ?? (act == .sleep ? between(0.6, 1.2) : between(0.15, 0.7))) - dt
        if wait! <= 0 || d > 120 {
          wait = nil
          return start(d > 75 ? .run : .walk, .infinity)
        }
      }
    } else {
      wait = nil
    }
    rest(w, he)
  }
  private mutating func rest(_ w: PipWorld, _ he: Friend) {
    guard t >= length || !resting && act != .stretch && act != .roar && act != .fadeIn else { return }
    if w.calm { return start(random() < 0.5 ? .sit : .lie, between(15, 40)) }
    // Up from a sleep she stretches first.
    if act == .sleep { return start(.stretch, 1.4) }
    let quiet = [.sit, .sleep, .against, .camp, .toast, .gaze, .guitar, .cook, .grill].contains(he.act)
    var options: [(Act, Double)] = [(.stand, 1), (.sit, 1.6), (.lie, quiet ? 1.8 : 0.9), (.stretch, 0.5), (.lick, 0.9), (.sleep, quiet ? 1.6 : 0.3)]
    // He sleeps in his bag, so she does too.
    if he.act == .bag { options = [(.sleep, 6), (.lie, 1), (.stretch, 0.4)] }
    options = options.filter { $0.0 != last || he.act == .bag }
    var r = random() * options.reduce(0) { $0 + $1.1 }
    last = options.first { r -= $0.1; return r < 0 }?.0 ?? .sit
    if random() < 0.4, let hx = he.x, let x { left = hx < x }
    switch last {
    case .stand: start(.stand, between(1.5, 4))
    case .lie: start(.lie, between(5, 14))
    case .stretch: start(.stretch, 1.4)
    case .lick: start(.lick, between(2, 4))
    case .sleep: start(.sleep, he.act == .bag ? between(60, 300) : between(9, 25))
    default: start(.sit, between(3, 9))
    }
  }
  func pose(calm: Bool, leaping: Bool = false) -> NyxPose {
    if act == .romp { return staged }
    func beat(_ s: Double, _ n: Int) -> Int { calm ? 0 : Int(t / s) % n }
    var p = NyxPose()
    p.tail = [0, 0, 0, 1, 2, 1][beat(0.35, 6)]
    let blink = !calm && t.truncatingRemainder(dividingBy: 3.9) > 3.75
    if blink { p.eyes = .closed }
    switch act {
    case .walk, .leave: p.body = .walk(beat(0.13, 4))
    case .run, .enter:
      p.body = .run(beat(0.08, 4))
      p.lift = beat(0.08, 4) % 2 == 0 ? 1 : 0
    case .sit: p.body = .sit
    case .lie: p.body = .lie
    case .stretch:
      p.body = .stretch
      p.eyes = .closed
    case .lick:
      p.body = .sit
      p.eyes = .closed
      p.lick = beat(0.25, 2)
    case .sleep:
      p.body = .sleep
      p.eyes = .closed
    case .roar: p.roar = t > 0.15 && t < 0.75
    case .petted:
      p.body = .sit
      p.eyes = .closed
    case .tug: p.body = .tug(beat(0.1, 2))
    case .hop:
      p.body = .leap
      p.lift = Int((sin(min(1, t / length) * .pi) * 5).rounded())
    case .gripped:
      p.body = .sit
      p.cross = anger
      p.roar = anger > 1
      if anger > 2 { p.swat = beat(0.12, 2) }
      if anger == 0 { p.eyes = .up }
    case .purr:
      p.body = .sit
      p.eyes = .closed
    case .sulk:
      p.body = .sit
      p.eyes = .closed
      p.cross = 1
    case .stand, .gone, .fadeIn, .fadeOut, .inside, .held, .romp: break
    }
    if looksUp, act == .sit || act == .stand || act == .walk { p.eyes = .up }
    return p
  }
}


import Foundation

// Grub fetches the character, or brings him back. Everything follows from the time alone, so played
// backwards it is the same story the other way around. Places are counted from the island's edge,
// in his own pixels.
struct PipTrip {
  enum Way {
    // Reduce Motion: only a short fade.
    case fade
    // Out of the gate, along the free strip and back.
    case chase
    // Icons are in the way, so two long arms come down from above right where he is.
    case lift
  }
  // Sending him away. false brings him back.
  let away: Bool
  let way: Way
  let who: Who
  // On the left of the island. Everything is mirrored there.
  let left: Bool
  // Where he starts or ends, and how much of the strip is free.
  let far: Double
  let room: Double
  // He runs, freezes first, laughs too early, or hides behind his hands. On the way back: what Grub does then.
  let mood: Int
  static let moods = 4
  // Where Nyx is when it begins, if she comes along.
  var nyx: Double?
  static let beside = 19.0
  // The others who are out, and where they are when it begins or where they end up. They run after Grub to
  // get him back, and come home the same way.
  struct Other: Equatable {
    var who: Who
    var out: Double
  }
  var others = [Other]()
  // How far away he has to be set down, so that Grub has room.
  static let clear = 44.0
  // Where the gate is open from the start, as while he knocked.
  var ajar = 0.0
  var forward = true
  private(set) var t = 0.0
  private(set) var edge: CGFloat

  init(away: Bool, way: Way = .chase, who: Who, left: Bool, far: Double, room: Double = 10000, mood: Int, edge: CGFloat) {
    self.away = away
    self.way = way
    self.who = who
    self.left = left
    self.far = far
    self.room = room
    // Right beside the gate there is no time to freeze.
    self.mood = mood == 1 && far < 45 ? 0 : mood
    self.edge = edge
  }
  // MARK: When what happens
  private static let go = 0.62, stumble = 0.42, clutch = 0.28
  // Where he and she get to before they are caught, and where Grub stands then.
  var end: Double { max(far, min(room - 12, far + (mood == 1 ? 40 : 75))) }
  var hersEnd: Double { end + 20 <= room - 13 ? end + 20 : max(8, end - 20) }
  private var reach: Double { min(end, nyx == nil ? end : hersEnd) - 15 }
  private var chase: Double { 1 + end * 0.0008 }
  private var falls: Double { Self.go + chase * 0.5 }
  private var caught: Double { Self.go + chase + Self.stumble }
  private var inside: Double { caught + Self.clutch + 0.5 + max(0, reach) * 0.0009 }
  private var more: Double { 0.3 * Double(others.count) }
  private var hers: Double { nyx == nil ? 0 : 0.35 }
  var length: Double {
    switch way {
    case .fade: 0.3
    case .lift: (away ? (nyx == nil ? 1.05 : 1.9) : (nyx == nil ? 1.3 : 1.9)) + 0.9 * Double(others.count)
    case .chase: away ? inside + 0.28 + 0.1 * Double(others.count) : 2.65 + hers + more
    }
  }
  var done: Bool { forward ? t >= length : t <= 0 }
  // Whether he is here once it is done.
  var stays: Bool { away != forward }
  mutating func skip(_ to: Double) { t = min(length, max(0, to)) }
  mutating func step(_ dt: Double, edge now: CGFloat) {
    t = min(length, max(0, t + (forward ? dt : -dt)))
    // The island can open or close meanwhile. The gate goes along, without a jump.
    guard way == .chase else { return }
    let most = CGFloat(1600 * dt)
    edge += min(most, max(-most, now - edge))
  }

  struct Part {
    var out: Double
    var alpha = 1.0
    var up = 0.0
    var left = false
  }
  struct Frame {
    var he: Part
    var pose = PipPose()
    var nyx: Part?
    var hers = NyxPose()
    var others = [(part: Part, pose: PipPose)]()
    var door = 0.0
    var flame = 0
    var grub: Part?
    var look = GrubArt.Look.stand(0)
    // His arms in front of the ones he carries, or coming from above.
    var arm: Part?
    var grip: Cell?
    var dust: (out: Double, n: Int)?
    // The part of the strip that is in use, from the edge.
    var most: Double {
      max(he.alpha > 0 ? he.out + 8 : 0, nyx.map { $0.alpha > 0 ? $0.out + 10 : 0 } ?? 0, grub.map { $0.out + 12 } ?? 0, others.map { $0.part.alpha > 0 ? $0.part.out + 10 : 0 }.max() ?? 0)
    }
  }
  private static func part(_ t: Double, _ a: Double, _ b: Double) -> Double { min(1, max(0, (t - a) / (b - a))) }
  private static func soft(_ p: Double) -> Double { p * p * (3 - 2 * p) }
  private static func mix(_ a: Double, _ b: Double, _ p: Double) -> Double { a + (b - a) * p }
  private func beat(_ s: Double, _ n: Int) -> Int { Int(t / s) % n }

  var frame: Frame {
    var f = Frame(he: Part(out: far, left: left))
    switch way {
    case .fade:
      f.he.alpha = away ? 1 - t / length : t / length
      if let nyx { f.nyx = Part(out: nyx, alpha: f.he.alpha, left: left) }
      f.others = others.map { (Part(out: $0.out, alpha: f.he.alpha, left: left), PipPose()) }
    case .lift: away ? lift(&f) : lower(&f)
    case .chase:
      f.flame = beat(0.13, 2)
      f.door = max(away && t < 0.2 ? ajar : 0, Self.part(t, 0, 0.2)) * (1 - Self.part(t, length - 0.2, length - 0.04))
      away ? hunt(&f) : bring(&f)
    }
    return f
  }
  // Two eyes in the dark of the gate. They blink once.
  private func eyes(_ f: inout Frame, until: Double) {
    guard t > 0.15, t < until else { return }
    f.grub = Part(out: 8, left: left)
    f.look = .eyes(t > 0.34 && t < 0.42 ? 1 : 0)
  }

  // MARK: Away
  private func hunt(_ f: inout Frame) {
    let go = mood == 1 ? Self.go + 0.3 : Self.go
    let running = 0.45 + (end - far) * 0.004
    let run = Self.part(t, go, go + running)
    let shake = Double(beat(0.05, 2)) - 0.5
    // Grub.
    let halfway = min(reach * 0.55, far - 4)
    var g = 0.0
    if t < Self.go {
      eyes(&f, until: Self.go)
    } else if t < falls {
      g = Self.mix(-16, halfway, pow(Self.part(t, Self.go, falls), 1.3))
      f.look = .run(beat(0.08, 4))
    } else if t < falls + Self.stumble {
      // He falls over his own feet and slides on a little.
      let p = Self.part(t, falls, falls + Self.stumble)
      g = halfway + min(8, max(0, reach - halfway)) * (1 - (1 - p) * (1 - p))
      f.look = .trip(p < 0.25 ? 0 : 1 + beat(0.1, 2))
      if p < 0.6 { f.dust = (g + 4, Int(p * 5)) }
    } else if t < caught {
      let p = Self.part(t, falls + Self.stumble, caught)
      g = Self.mix(halfway + min(8, max(0, reach - halfway)), reach, p * (0.6 + 0.4 * p))
      f.look = .run(beat(0.07, 4))
    } else if t < caught + Self.clutch {
      g = reach
      f.look = .grab
    } else {
      g = Self.mix(reach, -30, pow(Self.part(t, caught + Self.clutch, inside), 1.15))
      f.look = .carry(beat(0.09, 4))
    }
    let home = t >= caught + Self.clutch
    if t >= Self.go, t < inside { f.grub = Part(out: g, left: home ? !left : left) }
    if home, t < inside {
      f.arm = Part(out: g, left: !left)
      f.grip = .hold(beat(0.09, 2), !left)
    }
    // He.
    f.he.out = far + (end - far) * (1 - (1 - run) * (1 - run))
    f.pose.scarf = .hang(0)
    switch t {
    case ..<0.26: break
    case ..<0.4: f.pose.eyes = .behind
    case ..<go:
      f.pose.facesYou = t < 0.55
      f.pose.mouth = true
      f.pose.lift = t < 0.52 ? 2 : 0
      f.pose.legs = t < 0.52 ? .tuck : .brace
      if t > 0.58 { f.he.out += shake }
    case ..<caught where run < 1:
      f.pose.legs = .run(beat(0.06, 4))
      f.pose.scarf = .fly(beat(0.08, 3))
      f.pose.lean = 2
      f.pose.lantern = .forward
      f.pose.mouth = beat(0.24, 2) == 0
    case ..<caught:
      waiting(&f, shake)
    case ..<(caught + Self.clutch):
      let p = Self.part(t, caught, caught + Self.clutch)
      f.he.out = Self.mix(end, reach + 13, Self.soft(p))
      f.he.up = 5 * p + 6 * sin(p * .pi)
      f.pose.legs = .tuck
      f.pose.mouth = true
    default:
      f.he = Part(out: g + 13, up: 5, left: left)
      f.pose.legs = .run(beat(0.06, 4))
      f.pose.scarf = .fly(beat(0.08, 3))
      f.pose.mouth = beat(0.3, 2) == 0
      f.pose.hand = .up(beat(0.12, 2))
      if t >= inside { f.he.alpha = 0 }
    }
    f.others = others.enumerated().map { after($1.out, $0, t < inside ? g : -30 - 240 * (t - inside)) }
    guard let begin = nyx else { return }
    // She.
    let p = Self.part(t, Self.go, Self.go + 0.75)
    var she = Part(out: begin + (hersEnd - begin) * Self.soft(p), left: hersEnd >= begin ? left : !left)
    if t < 0.3 {
      f.hers.body = .sit
    } else if t < Self.go {
      f.hers.body = .stand
      f.hers.eyes = .up
      she.left = !left
    } else if p < 1 {
      f.hers.body = .run(beat(0.07, 4))
    } else if t < caught {
      she.left = !left
      f.hers.body = .stand
      f.hers.roar = beat(0.4, 2) == 0
      f.hers.tail = beat(0.15, 3)
    } else if t < caught + Self.clutch {
      let p = Self.part(t, caught, caught + Self.clutch)
      she.out = Self.mix(hersEnd, reach - 13, Self.soft(p))
      she.up = 5 * p + 9 * sin(p * .pi)
      f.hers.body = .leap
    } else {
      she = Part(out: g - 13, alpha: t >= inside ? 0 : 1, up: 5, left: !left)
      f.hers.body = .run(beat(0.08, 4))
    }
    f.nyx = she
  }
  // One of the others: away from Grub first, and then after him.
  private func after(_ begin: Double, _ k: Int, _ g: Double) -> (part: Part, pose: PipPose) {
    let n = Double(k + 1), last = max(end, nyx == nil ? 0 : hersEnd) + 19 * n
    let to = last <= room - 10 ? last : max(10, end - 20 - 19 * n)
    let p = Self.part(t, Self.go + 0.06 * n, Self.go + 0.8), home = caught + Self.clutch
    var part = Part(out: begin + (to - begin) * Self.soft(p), left: to >= begin ? left : !left)
    var pose = PipPose()
    switch t {
    case ..<0.3: break
    case ..<Self.go:
      pose.facesYou = true
      pose.mouth = true
      pose.legs = t < 0.45 ? .tuck : .brace
      pose.lift = t < 0.45 ? 2 : 0
    case ..<home where p < 1:
      pose.legs = .run(Int(t / 0.065 + n) % 4)
      pose.scarf = .fly(beat(0.08, 3))
      pose.lean = 2
      pose.lantern = .forward
    case ..<home:
      part.left = !left
      pose.legs = .brace
      pose.mouth = true
    default:
      let behind = min(to, g + 13 + 19 * n)
      part.out = Self.mix(to, behind, Self.soft(Self.part(t, home, home + 0.3)))
      part.left = !left
      part.alpha = part.out < -14 ? 0 : 1
      pose.legs = behind < to ? .run(Int(t / 0.065 + n) % 4) : .brace
      pose.scarf = .fly(beat(0.08, 3))
      pose.hand = .point
      pose.mouth = Int(t / 0.2 + n) % 2 == 0
    }
    return (part, pose)
  }
  // He has nowhere left to go, or thinks he is safe.
  private func waiting(_ f: inout Frame, _ shake: Double) {
    let safe = t < falls + Self.stumble + 0.1
    switch mood {
    case 2 where safe:
      f.he.left = !left
      f.pose.hand = .up(beat(0.12, 2))
      f.pose.lift = beat(0.12, 2) * 2
      f.pose.mouth = true
    case 3:
      f.pose.legs = .sit
      f.pose.eyes = .closed
      f.pose.hand = .mouth
      f.he.out += shake
    default:
      f.he.left = !left
      f.pose.legs = .brace
      f.pose.lean = -1
      f.pose.mouth = !safe
      f.he.out += safe ? 0 : shake
    }
  }

  // MARK: Back
  private func bring(_ f: inout Frame) {
    let out = 0.95, back = 1.95 + hers + more, gone = back + 0.42
    eyes(&f, until: 0.48)
    if t >= 0.48, t < gone {
      let p = Self.soft(Self.part(t, 0.48, out))
      f.grub = Part(out: Self.mix(-30, 14, p) - 44 * pow(Self.part(t, back, gone), 1.2), left: t < back ? left : !left)
      if t < out + 0.12 + hers + more {
        f.look = .push(beat(0.11, 2))
      } else if t < back {
        f.look = [.wave(beat(0.16, 2)), .dust(beat(0.14, 2)), .sorry, .wave(beat(0.16, 2))][mood % 4]
      } else {
        f.look = .run(beat(0.09, 4))
      }
    }
    // Pushed out in front of Grub, a small hop, and he sits there.
    func hop(_ a: Double, _ to: Double) -> (Part, Double)? {
      guard t >= 0.48 else { return nil }
      if t < a { return (Part(out: f.grub!.out + 14, up: 1.5 * Double(beat(0.1, 2)), left: left), -1) }
      let p = Self.part(t, a, a + 0.38)
      return (Part(out: Self.mix(28, to, 1 - (1 - p) * (1 - p)), up: p < 1 ? sin(p * .pi) * 8 : 0, left: left), t - a - 0.38)
    }
    f.he.alpha = 0
    f.he.out = -16
    if let (part, since) = hop(out, far) {
      f.he = part
      f.pose.scarf = .trail(beat(0.1, 2))
      switch since {
      case ..<(-0.38):
        f.pose.legs = .brace
        f.pose.lean = -1
      case ..<0:
        f.pose.legs = .tuck
        f.pose.mouth = true
      case ..<0.3:
        f.pose.legs = .sit
        f.pose.facesYou = true
        f.pose.eyes = beat(0.12, 2) == 0 ? .up : .closed
        if since < 0.24 { f.dust = (far, Int(since / 0.08)) }
      case ..<0.85:
        let n = beat(0.06, 4)
        f.pose.lean = [0, 1, 0, -1][n]
        f.pose.facesYou = n % 2 == 0
        f.pose.eyes = .closed
      case ..<1.25:
        f.he.left = !left
        f.pose.scarf = .hang(0)
      default:
        f.pose.scarf = .hang(0)
        f.pose.facesYou = true
      }
    }
    // The others jump out over him, one after the other.
    f.others = others.enumerated().map { k, o in
      let a = out + hers + 0.3 * Double(k + 1), p = Self.part(t, a - 0.1, a + 0.36)
      var pose = PipPose()
      pose.legs = p < 1 ? .tuck : .stand
      pose.mouth = p < 1
      if p == 1 {
        pose.facesYou = true
        pose.hand = .up(beat(0.18, 2))
      }
      return (Part(out: Self.mix(16, o.out, 1 - (1 - p) * (1 - p)), alpha: Self.part(t, a - 0.1, a - 0.02), up: p < 1 ? sin(p * .pi) * 9 : 0, left: left), pose)
    }
    guard nyx != nil else { return }
    f.nyx = Part(out: -16, alpha: 0, left: left)
    let a = out + hers
    guard t >= a - 0.1 else { return }
    let p = Self.part(t, a - 0.1, a + 0.34)
    f.nyx = Part(
      out: Self.mix(20, far + Self.beside, 1 - (1 - p) * (1 - p)), alpha: Self.part(t, a - 0.1, a - 0.02), up: p < 1 ? sin(p * .pi) * 9 : 0, left: left)
    f.hers.body = p < 1 ? .leap : t < a + 0.6 ? .stretch : .sit
    f.hers.tail = beat(0.3, 3)
  }

  // MARK: From above
  // Up and out over the top of the screen.
  private static let top = 31.0
  private func lift(_ f: inout Frame) {
    func one(_ a: Double) -> (up: Double, arm: Double, shut: Bool) {
      let down = Self.soft(Self.part(t, a, a + 0.32)), rise = Self.part(t, a + 0.45, a + 0.85)
      return (Self.top * rise * rise, Self.top * (1 - down) + Self.top * rise * rise, t > a + 0.36)
    }
    let him = one(0)
    f.he.up = him.up
    f.he.alpha = him.up >= Self.top ? 0 : 1
    f.pose.eyes = t > 0.12 ? .up : .open
    if t > 0.36 {
      f.pose.legs = .run(beat(0.07, 4))
      f.pose.mouth = true
    }
    if t < 0.86 {
      f.arm = Part(out: far, up: him.arm)
      f.grip = .reach(him.shut ? 1 : 0)
    }
    for (k, o) in others.enumerated() {
      let a = 0.9 * Double(k + (nyx == nil ? 1 : 2)), his = one(a)
      var pose = PipPose()
      pose.eyes = .up
      if t > a + 0.36 {
        pose.legs = .run(beat(0.07, 4))
        pose.mouth = true
      }
      f.others.append((Part(out: o.out, alpha: his.up >= Self.top ? 0 : 1, up: his.up, left: left), pose))
      if t >= a - 0.02, t < a + 0.86 {
        f.arm = Part(out: o.out, up: his.arm)
        f.grip = .reach(his.shut ? 1 : 0)
      }
    }
    guard let nyx else { return }
    let her = one(0.9)
    f.nyx = Part(out: nyx, alpha: her.up >= Self.top ? 0 : 1, up: her.up, left: left)
    f.hers.body = t < 0.9 ? .sit : t < 1.26 ? .stand : .run(beat(0.08, 4))
    f.hers.eyes = t > 0.3 && t < 1.2 ? .up : .open
    if t >= 0.88, t < 1.78 || others.isEmpty {
      f.arm = Part(out: nyx, up: her.arm)
      f.grip = .reach(her.shut ? 1 : 0)
    }
  }
  // Set down again, gently.
  private func lower(_ f: inout Frame) {
    func one(_ a: Double) -> (up: Double, arm: Double, shut: Bool) {
      let down = Self.top * (1 - Self.soft(Self.part(t, a, a + 0.42)))
      return (down, down + Self.top * Self.soft(Self.part(t, a + 0.52, a + 0.82)), t < a + 0.47)
    }
    let him = one(0)
    f.he.up = him.up
    f.he.alpha = t <= 0 ? 0 : 1
    if t < 0.42 {
      f.pose.legs = .tuck
      f.pose.eyes = .up
    } else if t < 0.95 {
      f.pose.lean = [0, 1, 0, -1][beat(0.06, 4)]
      f.pose.eyes = .closed
    } else {
      f.pose.facesYou = true
    }
    if t < 0.84 {
      f.arm = Part(out: far, up: him.arm)
      f.grip = .reach(him.shut ? 1 : 0)
    }
    for (k, o) in others.enumerated() {
      let a = 0.88 * Double(k + (nyx == nil ? 1 : 2)), his = one(a)
      var pose = PipPose()
      pose.legs = t < a + 0.42 ? .tuck : .stand
      pose.eyes = .up
      f.others.append((Part(out: o.out, alpha: t <= a ? 0 : 1, up: his.up, left: left), pose))
      if t >= a, t < a + 0.88 {
        f.arm = Part(out: o.out, up: his.arm)
        f.grip = .reach(his.shut ? 1 : 0)
      }
    }
    guard nyx != nil else { return }
    let her = one(0.88)
    f.nyx = Part(out: far + Self.beside, alpha: t <= 0.88 ? 0 : 1, up: her.up, left: left)
    f.hers.body = t < 1.3 ? .leap : .sit
    if t >= 0.88, t < 1.76 || others.isEmpty {
      f.arm = Part(out: far + Self.beside, up: her.arm)
      f.grip = .reach(her.shut ? 1 : 0)
    }
  }
}

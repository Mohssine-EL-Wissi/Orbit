import Foundation

// He and the panther play. Everything follows from the time alone, so both always do the same thing at
// the same moment. Places are counted from his middle towards her side, in his own pixels.
struct Romp: Equatable {
  enum Game: Equatable, CaseIterable {
    // Throws a stick and she brings it back, trails a string she pounces on, wrestles gently, and holds
    // out an arm she jumps over. A scratch behind the ears ends it.
    case fetch, string, wrestle, hoop, scratch
  }
  struct Round: Equatable {
    var game: Game
    var from: Double
    var length: Double
  }
  // She is on his right.
  let right: Bool
  // Where she is when it begins, and how far from him she can go.
  let begin: Double
  let far: Double
  private(set) var rounds = [Round]()
  var length: Double { rounds.last.map { $0.from + $0.length } ?? 0 }
  // Where she waits between two games, and how much room the smallest and each other game takes.
  static let near = 21.0
  static let least = 30.0
  static func needs(_ g: Game) -> Double { g == .fetch ? 60 : g == .string ? 42 : g == .hoop ? 34 : near }
  private var throwTo: Double { min(far, 96) }
  private static let settle = 0.45

  // `both`: there is room on his other side as well, and no fire.
  init(right: Bool, begin: Double, far: Double, both: Bool, random: () -> Double) {
    self.right = right
    self.begin = begin
    self.far = far
    var left = Game.allCases.filter { $0 != .scratch && Self.needs($0) <= far && ($0 != .hoop || both) }
    var t = Self.settle
    func add(_ g: Game) {
      let long: Double = switch g {
      case .fetch: 0.75 + (throwTo - Self.near) * (1 / 85 + 1 / 72) + 0.35 + 0.7
      case .string: 5.2
      case .wrestle: 3.8
      case .hoop: 3.4
      case .scratch: 3
      }
      rounds.append(Round(game: g, from: t, length: long))
      t += long
    }
    for _ in 0..<2 where !left.isEmpty { add(left.remove(at: min(left.count - 1, Int(random() * Double(left.count))))) }
    add(.scratch)
  }
  // How far out she gets on each side.
  var reach: (hers: Double, his: Double) {
    let g = rounds.map(\.game)
    return (max(begin, g.contains(.fetch) ? throwTo : g.map(Self.needs).max() ?? Self.near), g.contains(.hoop) ? Self.near : 0)
  }

  enum Toy: Hashable { case stick(Int), string(Int), ball(Int) }
  struct Frame {
    var he = PipPose()
    // He looks to his other side.
    var turned = false
    var out = Romp.near
    var up = 0.0
    // She looks away from him.
    var away = false
    var hers = NyxPose()
    var toy: (Toy, out: Double, up: Double)?
    var dust: (out: Double, n: Int)?
  }
  private static func part(_ t: Double, _ a: Double, _ b: Double) -> Double { min(1, max(0, (t - a) / (b - a))) }
  private static func mix(_ a: Double, _ b: Double, _ p: Double) -> Double { a + (b - a) * p }

  func frame(_ t: Double) -> Frame {
    var f = Frame()
    func beat(_ s: Double, _ n: Int) -> Int { Int(t / s) % n }
    f.he.scarf = .hang(beat(0.9, 2))
    f.hers.tail = beat(0.16, 3)
    guard let r = rounds.last(where: { $0.from <= t }) else {
      let p = Self.part(t, 0, Self.settle)
      f.out = Self.mix(begin, Self.near, p)
      f.away = begin < Self.near
      f.hers.body = abs(begin - Self.near) < 2 ? .stand : .walk(beat(0.1, 4))
      return f
    }
    let u = min(t - r.from, r.length)
    // A jump from here to there.
    func leap(_ a: Double, _ b: Double, _ p: Double, high: Double) {
      f.out = Self.mix(a, b, p)
      f.up = high * sin(p * .pi)
      f.hers.body = .leap
    }
    switch r.game {
    case .fetch:
      let there = 0.75 + (throwTo - Self.near) / 85, back = there + 0.35, home = back + (throwTo - Self.near) / 72
      switch u {
      case ..<0.6:
        f.he.hand = .up(beat(0.14, 2))
        f.toy = (.stick(1 + beat(0.14, 2)), -6, 15)
        f.hers.eyes = .up
        f.hers.lift = beat(0.15, 2)
      case ..<there:
        let p = Self.part(u, 0.6, 1.3)
        f.he.hand = u < 1 ? .point : .rest
        f.he.lean = u < 0.9 ? 1 : 0
        f.toy = (.stick(p < 1 ? beat(0.07, 4) : 0), Self.mix(-2, throwTo + 6, p), max(0, Self.mix(14, 0, p * p) + 4 * sin(p * .pi)))
        f.away = true
        f.out = Self.mix(Self.near, throwTo, Self.part(u, 0.75, there))
        f.hers.body = u < 0.75 ? .stand : .run(beat(0.07, 4))
      case ..<back:
        f.away = true
        f.out = throwTo
        f.hers.body = .stretch
        f.toy = (.stick(0), throwTo + 6, 0)
      case ..<home:
        f.out = Self.mix(throwTo, Self.near, Self.part(u, back, home))
        f.hers.body = .run(beat(0.08, 4))
        f.toy = (.stick(0), f.out - 9, 5)
        if u > home - 0.4 { f.he.legs = .kneel }
      default:
        f.he.legs = .kneel
        f.he.hand = .pet(beat(0.2, 2))
        f.hers.body = .sit
        f.hers.eyes = .closed
      }
    case .string:
      f.he.legs = .kneel
      f.he.hand = .point
      f.toy = (.string(beat(0.16, 3)), 22, 0)
      switch u {
      case ..<0.4: leap(Self.near, 40, u / 0.4, high: 4)
      case ..<1.4, 2...2.9:
        f.out = 40
        f.hers.body = .stretch
        f.hers.eyes = .open
      case ..<1.75:
        leap(40, 31, Self.part(u, 1.4, 1.75), high: 8)
        if u > 1.55 { f.toy!.0 = .string(3) }
      case ..<2:
        leap(31, 40, Self.part(u, 1.75, 2), high: 3)
        f.toy!.0 = .string(3)
        f.he.mouth = true
      case ..<3.2: leap(40, 38, Self.part(u, 2.9, 3.2), high: 8)
      case ..<4.5:
        // Got it. Both pull.
        f.out = 38 + Double(beat(0.1, 2))
        f.hers.body = .tug(beat(0.1, 2))
        f.toy!.0 = .string(4)
        f.he.lean = beat(0.2, 2) == 0 ? -1 : 0
        f.he.mouth = beat(0.6, 2) == 0
      default:
        f.toy = nil
        f.he.hand = .rest
        f.out = Self.mix(38, Self.near, Self.part(u, 4.5, 5.1))
        f.hers.body = u < 5.1 ? .walk(beat(0.1, 4)) : .sit
      }
    case .wrestle:
      f.he.legs = .kneel
      switch u {
      case ..<0.4:
        f.out = Self.near + 2 * Self.part(u, 0, 0.3)
        f.hers.body = .stretch
        f.hers.eyes = .open
      case ..<0.75: leap(Self.near + 2, 14, Self.part(u, 0.4, 0.75), high: 6)
      case ..<3:
        let over = u > 1.8
        f.he.legs = over ? .sit : .kneel
        f.he.lean = [0, -1, 0, 1][beat(0.11, 4)]
        f.he.hand = .pet(beat(0.13, 2))
        f.he.mouth = beat(0.5, 3) != 0
        f.he.eyes = beat(0.4, 2) == 0 ? .closed : .open
        f.out = 14 + Double(beat(0.13, 2)) * (over ? -1 : 1)
        f.up = Double(beat(0.22, 2)) * (over ? 2 : 0)
        f.hers.body = over ? .leap : .tug(beat(0.12, 2))
        f.hers.eyes = beat(0.35, 3) == 0 ? .closed : .open
        if u < 1.2 || over && u < 2.2 { f.dust = (18, Int((u < 1.2 ? u - 0.75 : u - 1.8) / 0.15)) }
      default:
        leap(14, Self.near, Self.part(u, 3, 3.3), high: 4)
        if u >= 3.3 { f.hers.body = .sit }
        f.he.eyes = .closed
      }
    case .hoop:
      f.he.legs = .kneel
      f.he.hand = .point
      switch u {
      case ..<0.4:
        f.out = Self.mix(Self.near, 34, Self.part(u, 0, 0.35))
        f.away = u < 0.35
        f.hers.body = u < 0.35 ? .run(beat(0.08, 4)) : .stretch
        f.hers.eyes = .open
      case ..<1.35:
        leap(34, -Self.near, Self.part(u, 0.55, 1.35), high: 10)
        if u < 0.55 { f.hers.body = .stretch }
      case ..<1.9:
        f.turned = true
        f.out = -Self.near
        f.he.hand = u > 1.6 ? .point : .rest
        f.hers.body = .sit
      case ..<2.65:
        f.turned = true
        leap(-Self.near, Self.near, Self.part(u, 1.9, 2.65), high: 10)
        f.away = true
      default:
        f.he.legs = .stand
        f.he.hand = .up(beat(0.15, 2))
        f.hers.body = .sit
      }
    case .scratch:
      f.he.legs = .kneel
      f.he.hand = .pet(beat(0.22, 2))
      f.out = Self.mix(Self.near, 18, Self.part(u, 0, 0.3))
      f.hers.body = .sit
      f.hers.eyes = .closed
      f.hers.tail = beat(0.5, 3)
    }
    return f
  }
}

// The stick and the string, drawn for Orbit from pixels.
enum RompArt {
  static let colors: [Character: UInt32] = ["b": 0x9A6A3C, "B": 0xC58F58, "r": 0xE4604A, "R": 0xF08A6A, "u": 0x3FA7A0, "U": 0x7FD6CC, "w": 0xFFF3C4]
  static func size(_ t: Romp.Toy) -> (width: Int, height: Int) {
    switch t {
    case .stick: (11, 9)
    case .string: (28, 13)
    case .ball: (7, 7)
    }
  }
  static func dots(_ t: Romp.Toy) -> [Character?] {
    let (w, h) = size(t)
    var d = [Character?](repeating: nil, count: w * h)
    func set(_ x: Int, _ y: Int, _ c: Character) { if (0..<w).contains(x), (0..<h).contains(y) { d[y * w + x] = c } }
    switch t {
    case .ball(let n):
      // A small ball with a stripe that turns.
      for (y, row) in [".uUu.", "uUUuu", "uuuuu", "uuuuu", ".uuu."].enumerated() { for (x, c) in row.enumerated() where c != "." { set(x + 1, y + 2, c) } }
      for k in 0..<5 {
        let (x, y) = [(k, 2), (k, k), (2, k), (4 - k, k)][n % 4]
        if d[(y + 2) * w + x + 1] != nil { set(x + 1, y + 2, "w") }
      }
    case .stick(let n):
      // Lying, and three ways to spin.
      switch n % 4 {
      case 0: for x in 1..<10 { set(x, 8, x % 3 == 0 ? "b" : "B"); if x == 7 { set(x + 1, 7, "b") } }
      case 1: for i in 0..<7 { set(2 + i, 7 - i, i % 3 == 0 ? "b" : "B"); set(3 + i, 7 - i, "b") }
      case 2: for y in 1..<9 { set(5, y, y % 3 == 0 ? "b" : "B"); set(6, y, "b") }
      default: for i in 0..<7 { set(2 + i, 1 + i, i % 3 == 0 ? "b" : "B"); set(3 + i, 1 + i, "b") }
      }
    case .string(let n):
      var last: Int?
      for x in 0..<w - 2 {
        let p = Double(x) / Double(w - 3), y: Double = switch n {
        case 3: 4 - 3 * sin(p * .pi) + p
        case 4: 4 + p * 2
        default: x < 8 ? 4 + Double(x) : 11 - 1.4 * (1 + sin(Double(x) * 0.8 + Double(n) * 2.1)) / 2 * 1.4
        }
        let at = Int(y.rounded())
        // No holes where it falls steeply.
        for k in min(last ?? at, at)...max(last ?? at, at) where k != last || k == at { set(x, k, "r") }
        last = at
      }
      // A small tassel.
      for (x, y) in [(0, 0), (1, 0), (0, 1), (1, 1)] { set(w - 2 + x, (last ?? 0) - 1 + y, "R") }
    }
    return d
  }
}

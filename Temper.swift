import Foundation

// How they look while someone holds them, and how they show that they have had enough. He says nothing.
extension PipPose {
  // What his arms do when they hold nothing.
  enum Arms: Hashable { case crossed, fist(Int), loose(Int) }

  // Pressed where he stands: surprised, then a frown, then stomping, then a tantrum.
  static func pressed(_ level: Int, _ t: Double, sits: Bool, calm: Bool) -> PipPose {
    func beat(_ s: Double, _ n: Int) -> Int { calm ? 0 : Int(t / s) % n }
    var p = PipPose()
    p.facesYou = true
    p.lantern = .away
    p.hand = .busy
    p.legs = sits && level < 2 ? .sit : .stand
    p.mood = level
    switch level {
    case 0:
      p.arms = .loose(0)
      p.mouth = true
    case 1: p.arms = .crossed
    case 2:
      p.arms = .crossed
      p.legs = calm ? .stand : .step([1, 0, 3, 0][beat(0.12, 4)])
      p.steam = beat(0.22, 3)
    default:
      p.arms = .fist(beat(0.09, 2))
      p.legs = calm ? .stand : .step([1, 3][beat(0.14, 2)])
      p.sink = beat(0.14, 2)
      p.mouth = true
      p.steam = beat(0.16, 3)
    }
    return p
  }
  // Hanging from the hand, with kicking legs.
  static func dangling(_ level: Int, _ t: Double, calm: Bool) -> PipPose {
    let pace = [0.16, 0.12, 0.09, 0.07][min(3, level)]
    func beat(_ s: Double, _ n: Int) -> Int { calm ? 0 : Int(t / s) % n }
    var p = PipPose()
    p.lantern = .away
    p.hand = .busy
    p.legs = calm ? .tuck : .run(beat(pace, 4))
    p.scarf = .fly(beat(0.12, 3))
    p.mood = level
    p.arms = level == 3 ? .fist(beat(0.09, 2)) : level > 0 ? .crossed : .loose(beat(0.2, 2))
    p.mouth = level == 0 && t < 0.8 || level == 3
    if level > 1 { p.steam = beat(0.2, 3) }
    return p
  }

  func temper(_ who: Who, _ d: inout [Character?]) {
    guard mood > 0 || arms != nil else { return }
    let w = PipArt.width, ground = PipArt.ground
    func set(_ x: Int, _ y: Int, _ c: Character) {
      if (1..<w - 1).contains(x), (1...ground).contains(y) { d[y * w + x] = c }
    }
    func stamp(_ rows: [String], _ x: Int, _ y: Int) {
      for (j, row) in rows.enumerated() { for (i, c) in row.enumerated() where c != "." { set(x + i, y + j, c) } }
    }
    let sits = legs == .sit || legs == .against, floor = ground - lift, left = 9 + lean
    // The top of his head, his eyes, and his chest.
    let top: Int, eyes: [Int], row: Int, chest: Int
    switch who {
    case .corin:
      top = floor - (sits ? 15 : legs == .kneel ? 17 : 19) + sink
      eyes = [left + (facesYou ? 5 : 7), left + (facesYou ? 8 : 10)]
      row = top + 4
      chest = top + 9
    case .rook:
      top = floor - (sits ? 15 : 17) + sink
      eyes = [left + (facesYou ? 3 : 5), left + (facesYou ? 6 : 8)]
      row = top + 5
      chest = top + 10
    case .pip:
      top = floor - (sits ? 13 : 14) + sink
      eyes = [left + (facesYou ? 3 : 5), left + (facesYou ? 6 : 8)]
      row = top + 3
      chest = top + 9
    }
    if mood > 1 {
      // His face goes red.
      let (from, to): (Character, Character) = who == .corin ? ("s", "<") : who == .rook ? ("m", ">") : ("k", "?")
      for y in top + 3...top + 8 { for x in left...left + 12 where y >= 0 && d[y * w + x] == from { d[y * w + x] = to } }
    }
    if mood > 0 {
      switch who {
      case .corin:
        set(eyes[0] - 1, row - 1, "#"); set(eyes[0], row, "#")
        set(eyes[1] + 1, row - 1, "#"); set(eyes[1], row, "#")
      case .rook:
        set(eyes[0], row - 1, "#"); set(eyes[0] + 1, row, "#")
        set(eyes[1] + 1, row - 1, "#"); set(eyes[1], row, "#")
      case .pip: for e in eyes where self.eyes != .closed { set(e, row, "?"); set(e, row + 1, "e") }
      }
    }
    let skin: String = who == .corin ? "s" : who == .rook ? "W" : "C"
    let sleeve: String = who == .corin ? "S" : who == .rook ? "q" : "d"
    func dress(_ rows: [String]) -> [String] { rows.map { $0.replacingOccurrences(of: "h", with: skin).replacingOccurrences(of: "v", with: sleeve) } }
    let far = who == .pip ? left + 1 : left, near = who == .pip ? left + 9 : left + 11
    switch arms {
    case .crossed: stamp(dress(["vhhvvvv", "vvvvhhv"]), left + (who == .pip ? 2 : 3), chest + 1)
    case .fist(let n):
      stamp(dress(["vvh"]), far, chest + 2)
      stamp(dress(["hh", "hh", "vv", "v."]), near + 1 + n, chest - 5 + n)
    case .loose(let n):
      stamp(dress(n == 0 ? ["v.", "v.", "hh"] : [".v", "v.", "h."]), near, chest)
      if who != .corin || facesYou { stamp(dress(n == 0 ? [".v", ".v", "hh"] : ["v.", ".v", ".h"]), far - (who == .pip ? 1 : 0), chest) }
    case nil: break
    }
    if let n = steam {
      let y = top + 2 - n
      stamp(n == 2 ? ["^.", ".^"] : ["^^", "^^"], left - 3 - n, max(1, y))
      stamp(n == 2 ? [".^", "^."] : ["^^", "^^"], left + 13 + n, max(1, y))
    }
  }
}

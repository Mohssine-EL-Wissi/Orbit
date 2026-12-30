import Foundation

// What he does at the fire: a small wooden guitar, a pot of soup, and something on a stick. All of it
// drawn for Orbit from pixels. None of it makes a sound.
extension PipPose {
  // One hand strums, the other goes up and down the neck, and a foot keeps time. `tune` turns a peg.
  struct Play: Hashable {
    var strum = 0
    var fret = 0
    var tap = false
    var tune = false
  }
  enum Meal: Hashable { case stir(Int), taste, add(Int), eat(Int), share, skewer(Int), bite(Int) }

  static let fireColors: [Character: UInt32] = [
    "+": 0xD9914A, "*": 0x7B431F, "=": 0x4A2B1A, "@": 0xF0B877, "#": 0x2A1812, "%": 0xD8C9A8, "&": 0xC8573A, "~": 0x8FB75A, "!": 0xE9DFC8,
    "<": 0xE8735A, ">": 0xD9785A, "?": 0x7A2430, "^": 0xDDE3EC,
  ]
  // Drawn over his own picture. He faces right.
  func fireside(_ who: Who, _ d: inout [Character?]) {
    guard play != nil || meal != nil else { return }
    let w = PipArt.width, ground = PipArt.ground
    func set(_ x: Int, _ y: Int, _ c: Character) {
      if (1..<w - 1).contains(x), (0...ground).contains(y) { d[y * w + x] = c }
    }
    func line(_ a: (Int, Int), _ b: (Int, Int), _ c: Character, thick: Bool = false) {
      let n = max(abs(b.0 - a.0), abs(b.1 - a.1), 1)
      for i in 0...n {
        let x = a.0 + Int((Double((b.0 - a.0) * i) / Double(n)).rounded()), y = a.1 + Int((Double((b.1 - a.1) * i) / Double(n)).rounded())
        set(x, y, c)
        if thick { set(x, y + 1, c) }
      }
    }
    func stamp(_ rows: [String], _ x: Int, _ y: Int) {
      for (j, row) in rows.enumerated() { for (i, c) in row.enumerated() where c != "." { set(x + i, y + j, c) } }
    }
    let (skin, sleeve): (Character, Character) = who == .corin ? ("s", "S") : who == .rook ? ("W", "r") : ("C", "s")
    let near = who == .corin ? (19, 19) : who == .rook ? (20, 20) : (17, 21)
    let mouth = who == .corin ? (20, 17) : who == .rook ? (21, 17) : (19, 17)
    func hand(_ x: Int, _ y: Int) { stamp([String(repeating: skin, count: 2), String(repeating: skin, count: 2)], x, y) }

    if let p = play {
      // The toe of the front boot comes up.
      if p.tap {
        let toe = who == .corin ? 22...23 : who == .rook ? 18...19 : 17...18
        for x in toe { d[(ground - 1) * w + x] = d[ground * w + x]; d[ground * w + x] = nil }
      }
      let ox = who == .pip ? -1 : 0
      // The neck, with the arm that holds it behind.
      let grip = p.tune ? (27 + ox, 13) : (22 + ox + p.fret * 2, 17 - p.fret)
      line((near.0, near.1), (grip.0 - 1, grip.1 + 2), sleeve, thick: true)
      line((18 + ox, 19), (27 + ox, 14), "=", thick: true)
      stamp(["*=*", "==.", "*.."], 27 + ox, 11)
      // The body: two round halves with a waist.
      stamp(
        [
          "......***..", ".....*+@+*.", "..****++++*", ".*+@+++##+*", "*+@++++##*.", "*+++=+++*..", "*+++=++*...", ".*++++*....", "..****.....",
        ], 9 + ox, 17)
      hand(grip.0, grip.1)
      if !p.tune {
        // The strumming arm comes from the back and lies over it.
        let y = 20 + p.strum
        line((11 + ox, 20), (13 + ox, 23), sleeve, thick: true)
        line((13 + ox, 23), (15 + ox, y + 1), skin)
        hand(15 + ox, y)
      }
    }
    switch meal {
    case .stir(let n):
      let y = 13 + n % 2
      line((near.0, near.1), (25, y + 1), sleeve, thick: true)
      hand(25, y)
      line((27, y), (30, 16), "*")
      set(24, y - 1, "*")
    case .taste:
      line((near.0, near.1 + 1), (mouth.0 + 4, mouth.1 + 2), sleeve, thick: true)
      stamp(["!!***"], mouth.0, mouth.1)
      hand(mouth.0 + 4, mouth.1)
    case .add(let n):
      line((near.0, near.1), (27, 12), sleeve, thick: true)
      hand(27, 11)
      set(30, 13 + n % 2, "~")
      set(29, 15 - n % 2, "&")
    case .eat(let n):
      stamp(["!&&&!", "*!!!*", ".***."], near.0 + 2, near.1 + 1)
      hand(near.0 + 1, near.1 + 2)
      if n % 2 == 0 {
        line((near.0 + 2, near.1 - 1), (mouth.0 + 3, mouth.1 + 1), sleeve)
        stamp(["&!**"], mouth.0, mouth.1)
        hand(mouth.0 + 3, mouth.1)
      } else {
        hand(near.0 + 5, near.1 - 1)
        set(near.0 + 4, near.1, "*")
      }
    case .share:
      line((near.0, near.1), (27, 20), sleeve, thick: true)
      hand(26, 20)
      stamp(["&&", "**"], 28, 20)
    case .skewer(let n):
      line((near.0, near.1 + 1), (24, 20 - n % 2), sleeve, thick: true)
      line((22, 20 - n % 2), (30, 17), "*")
      hand(24, 19 - n % 2)
    case .bite(let left):
      line((near.0, near.1 + 1), (mouth.0 + 5, mouth.1 + 2), sleeve, thick: true)
      line((mouth.0, mouth.1 + 1), (mouth.0 + 9, mouth.1 + 1), "*")
      for i in 0..<left { stamp(["&&", "=&"], mouth.0 + i * 3 - (left == 3 ? 0 : 0), mouth.1) }
      hand(mouth.0 + 6 + (left > 2 ? 1 : 0), mouth.1 + 1)
    case nil: break
    }
  }
}

// What stands or hangs over the fire, and the notes that rise from the strings.
enum FireArt {
  enum Pot: Hashable { case sticks, hung, steam(Int), skewer(Int, Bool) }
  static let width = 16
  static let height = 20
  static let colors: [Character: UInt32] = [
    "b": 0x7A4E2B, "B": 0xA9743F, "p": 0x4B5260, "P": 0x6C7686, "q": 0x2F343F, "s": 0xD07A3C, "g": 0xB9C2CF, "G": 0x7F8998,
    "r": 0xD98A6A, "R": 0xA84F32, "d": 0x6A2E20, "n": 0xFFE9B0, "N": 0xBFD0FF, "c": 0x8FB75A,
  ]
  static func pot(_ p: Pot) -> [Character?] {
    var d = [Character?](repeating: nil, count: width * height)
    func stamp(_ rows: [String], _ x: Int, _ y: Int) {
      for (j, row) in rows.enumerated() { for (i, c) in row.enumerated() where c != "." { d[(y + j) * width + x + i] = c } }
    }
    if case .skewer(let n, let brown) = p {
      // Comes in from his side, over the flames.
      let c = brown ? ["RR", "dR"] : ["rr", "Rr"], turned = brown ? ["dR", "RR"] : ["Rr", "rr"]
      for x in 0..<13 { d[10 * width + x] = "b" }
      for x in [3, 6, 9] { stamp(n % 2 == 0 ? c : turned, x, 9 + (n % 2 == 0 ? 0 : 0)) }
      if brown { stamp(n % 2 == 0 ? ["G.", ".G"] : [".G", "G."], 7, 5) }
      return d
    }
    // Three sticks, tied at the top.
    for y in 5..<height {
      let off = (y - 5) * 6 / (height - 6)
      d[y * width + 7 - off] = y % 4 == 0 ? "B" : "b"
      d[y * width + 8 + off] = y % 4 == 2 ? "B" : "b"
    }
    stamp(["b..b", ".BB."], 6, 3)
    guard p != .sticks else { return d }
    stamp(["..qq..", ".q..q.", "q....q"], 5, 7)
    stamp(["PssssssP", "qPPppppq", ".pPppppq", ".qpppqq."], 4, 10)
    if case .steam(let n) = p {
      stamp([["..g....", "...G.g.", "..G..G."], [".g...g.", "..G..G.", "..G.G.."], ["...g...", "..g..G.", "...G.g."]][n % 3], 4, [6, 5, 4][n % 3])
    }
    return d
  }
  // What stays on the ground when he has to run.
  enum Left: Hashable { case guitar, pot, skewer }
  static let leftWidth = 26
  static let leftColors = colors.merging(PipPose.fireColors) { a, _ in a }
  static func left(_ l: Left) -> [Character?] {
    let rows: [String] = switch l {
    case .guitar: ["", "", "", "..***..***............", ".*+++**+++*.........*=", "*@+++++##+*=========**", "*+++=++##+*=========*=", ".*+++**+++*.........*.", "..***..***............"]
    case .pot: ["", "", "", "", "...ppPPs", "..pppppPs", "..qppppps.r", "..qpppPPsrrs.c", "...qqppsssssssss"]
    case .skewer: ["", "", "", "", "", "", "....rr.rr.rr", "bbbbRrbRrbRrbbb", "....RR.RR.RR"]
    }
    var d = [Character?](repeating: nil, count: leftWidth * 10)
    for (j, row) in rows.enumerated() { for (i, c) in row.enumerated() where c != "." { d[(j + 1) * leftWidth + i + 2] = c } }
    return d
  }
  static let noteWidth = 12
  static func note(_ n: Int) -> [Character?] {
    var d = [Character?](repeating: nil, count: noteWidth * 10)
    func stamp(_ rows: [String], _ x: Int, _ y: Int) {
      for (j, row) in rows.enumerated() { for (i, c) in row.enumerated() where c != "." { d[(y + j) * noteWidth + x + i] = c } }
    }
    switch n % 3 {
    case 0: stamp([".nn", ".n.", ".n.", "nn.", "nn."], 1, 4)
    case 1:
      stamp(["NNNN", "N..N", "N..N", "N.NN", "N..."], 5, 1)
      stamp(["NN"], 4, 5)
    default:
      stamp([".nn", ".n.", ".n.", "nn."], 0, 5)
      stamp([".NN", ".N.", ".N.", "NN."], 7, 1)
    }
    return d
  }
}

import AppKit

// Nyx, a sleek black panther with yellow eyes and a long curling tail. A cool grey line around her
// keeps her visible on black.
struct NyxPose: Hashable {
  enum Body: Hashable { case stand, walk(Int), run(Int), sit, lie, stretch, sleep, tug(Int), leap, hang(Int) }
  var body = Body.stand
  // 0 to 2: how the end of the tail lies.
  var tail = 0
  var eyes = PipPose.Eyes.open
  // Licking a paw, 0 and 1.
  var lick: Int?
  var roar = false
  var lift = 0
  // How cross she is: 0 to 3. From 1 on her ears lie flat.
  var cross = 0
  // Swats at the air, 0 and 1.
  var swat: Int?
}
struct NyxArt {
  static let width = 34
  static let height = 20
  static let ground = 18
  static let colors: [Character: UInt32] = [
    "n": 0x20232D, "N": 0x343A49, "u": 0x8391A8, "y": 0xFFD93B, "k": 0x0B0C10, "p": 0xE07A86, "w": 0xFFFFFF, "z": 0xFFFFFF,
  ]
  private(set) var dots = [Character?](repeating: nil, count: width * height)
  private mutating func set(_ x: Int, _ y: Int, _ c: Character) {
    guard (0..<Self.width).contains(x), (0..<Self.height).contains(y) else { return }
    dots[y * Self.width + x] = c
  }
  private mutating func stamp(_ rows: [String], _ x: Int, _ y: Int) {
    for (j, row) in rows.enumerated() {
      for (i, c) in row.enumerated() where c != "." { set(x + i, y + j, c) }
    }
  }
  // Standing, she covers 20 pixels in the middle.
  init(_ p: NyxPose) {
    let g = Self.ground - 1 - p.lift
    var head = (x: 20, y: g - 11)
    var tail = [(Int, Int)]()
    func curl(_ x: Int, _ y: Int) {
      tail = [
        [(0, 0), (-1, -1), (-2, -2), (-2, -3), (-2, -4), (-1, -5), (0, -5)],
        [(0, 0), (-1, 0), (-2, -1), (-3, -2), (-3, -3), (-3, -4), (-2, -5)],
        [(0, 0), (-1, -1), (-1, -2), (-2, -3), (-3, -4), (-3, -5), (-2, -6)],
      ][p.tail % 3].map { (x + $0.0, y + $0.1) }
    }
    func leg(_ x: Int, _ y: Int, _ h: Int, _ c: String = "nn") { stamp(Array(repeating: c, count: h), x, y) }
    switch p.body {
    case .stand, .walk, .tug:
      stamp([".nnnnnnnnnnn.", "nnnnnnnnnnnnn", "nnnnnnnnnnnnn", ".nnnnnnnnnnn."], 9, g - 8)
      curl(9, g - 7)
      switch p.body {
      case .walk(let n):
        let s = [[0, 3, 8, 10], [1, 2, 9, 9], [3, 0, 10, 8], [2, 1, 9, 9]][n % 4]
        for (i, d) in s.enumerated() { leg(9 + d, g - 4, i == n % 4 ? 4 : 5, i % 2 == 0 ? "nn" : "NN") }
      case .tug(let n):
        for x in [8 - n, 11, 18, 21] { leg(x, g - 4, 5, x == 11 || x == 21 ? "NN" : "nn") }
        head = (21, g - 10)
      default: for (x, c) in [(9, "nn"), (12, "NN"), (17, "nn"), (20, "NN")] { leg(x, g - 4, 5, c) }
      }
    case .run(let n):
      stamp(["..nnnnnnnnnnn", "nnnnnnnnnnnnn", "nnnnnnnnnnnnn", ".nnnnnn......"], 9, g - 8)
      head = (21, g - 10)
      tail = [(8, g - 7), (7, g - 8), (6, g - 8), (5, g - 8), (4, g - 9), (3, g - 9), (2, g - 10)]
      switch n % 4 {
      case 0:
        stamp(["nnn..........nnn", ".nnn........nnnn", "nn............nn"], 7, g - 4)
      case 1:
        stamp([".nnn....nnn.", "..nn....nn..", "..nn....nn.."], 9, g - 4)
        stamp(["..NN....NN.."], 10, g - 1)
      case 2: stamp(["..nnnn.nnnn.", "...nnnnnnn..", "....nn.nn..."], 9, g - 4)
      default: stamp([".nnn....nnn.", ".nn......nn.", "nn........nn", "n..........n"], 9, g - 4)
      }
    case .leap:
      stamp(["..nnnnnnnnnnn", "nnnnnnnnnnnnn", "nnnnnnnnnnnnn", "nnnn.....nnnn", ".nn.......nnn"], 9, g - 8)
      curl(9, g - 7)
    case .sit:
      stamp(
        [
          ".....nnnn..", "....nnnnnn.", "...nnnnnnn.", "..nnnnnnnn.", ".nnnnnnnnn.", ".nnnnnNnnn.", "nnnnnnNnNn.",
          "nnnnnnNnNn.", "nnnnnnnnnnn",
        ], 10, g - 8)
      head = (17, g - 14)
      tail = [
        [(9, g), (8, g), (7, g), (6, g - 1), (6, g - 2), (7, g - 3)], [(9, g), (8, g), (7, g), (6, g), (5, g - 1), (5, g - 2)],
        [(9, g), (8, g), (7, g - 1), (7, g - 2), (7, g - 3), (8, g - 4)],
      ][p.tail % 3]
    case .lie:
      stamp([".nnnnnnnnnn..", "nnnnnnnnnnnnn", "nnnnnnnnnnnnnnnn", "nnnNnnnnnnnnnnnnn"], 8, g - 3)
      head = (19, g - 9)
      tail = [
        [(7, g), (6, g), (5, g), (4, g - 1), (4, g - 2)], [(7, g), (6, g), (5, g - 1), (5, g - 2), (6, g - 3)],
        [(7, g), (6, g), (5, g), (4, g), (3, g - 1)],
      ][p.tail % 3]
    case .stretch:
      stamp(
        ["nnnn.........", "nnnnnn.......", "nnnnnnnn.....", ".nnnnnnnnnn..", ".nn.nnnnnnnnnn", ".nn...nnnnnnnn", ".nn.....nnnnnn", ".nn....nnnnnnnnn"],
        8, g - 7)
      head = (20, g - 7)
      curl(8, g - 7)
    case .hang(let n):
      // Limp, held by the scruff, everything hangs down.
      stamp(
        ["..nnnn....", ".nnnnnn...", ".nnnnnnnn.", "nnnnnnn.nn", "nnnnnnn..n", "nnnnnnn...", ".nnnnnn...", ".nn.nNN...", ".nn..NN...", "..n...N..."], 12, 6)
      head = (16, 2)
      tail = [(11, 11), (10, 12), (10, 13), (9, 14), (9, 15), (9 + n, 16)]
    case .sleep:
      stamp(
        ["....nnnnnn....", "..nnnnnnnnnn..", ".nnnnnnnnnnnn.", "nnnnnnnnnnnnnn", "nnNNNNNNNnnnnn", ".nnnnnnnnnnnn."],
        10, g - 5)
      head = (18, g - 6)
      tail = [(10, g), (11, g), (12, g), (13, g), (14, g), (15, g), (16, g)]
    }
    for (x, y) in tail { stamp(["n"], x, y) }
    if p.lick != nil { head.y += 1 }
    // Round head with two ears, a short muzzle and the eyes.
    let h = head
    stamp([p.cross > 0 ? "......" : "n..n..", "nnnnn.", "nnnnnn", "nnnnnn", ".nnnnn", "..nnn."], h.x, h.y)
    if p.cross > 0 { stamp(["n"], h.x - 1, h.y + 1) }
    if let n = p.swat { stamp(n == 0 ? ["nnnn", "..nn"] : ["..nn", "nnn."], h.x + 4, h.y + 7 - n) }
    outline(p)
    switch p.eyes {
    case .closed: stamp(["u.u"], h.x + 2, h.y + 3)
    default:
      stamp(["y.y"], h.x + 2, h.y + (p.eyes == .up ? 1 : 2))
      if p.eyes != .up, p.cross == 0 { stamp(["y.y"], h.x + 2, h.y + 3) }
    }
    if p.roar {
      stamp(["wpw", "ppp", "wnw"], h.x + 3, h.y + 4)
    } else {
      set(h.x + 5, h.y + 4, "p")
    }
    if let n = p.lick {
      stamp(["nn", "Nn"], h.x + 5, h.y + 5 + n)
      set(h.x + 5, h.y + 5 + n, "p")
    }
  }
  private mutating func outline(_ p: NyxPose) {
    let old = dots
    for y in 0..<Self.height {
      for x in 0..<Self.width where old[y * Self.width + x] == nil {
        func at(_ dx: Int, _ dy: Int) -> Bool {
          let (a, b) = (x + dx, y + dy)
          return a >= 0 && b >= 0 && a < Self.width && b < Self.height && old[b * Self.width + a] != nil
        }
        // Nothing between two legs that stand close together.
        if y > Self.ground - 6 - p.lift, at(1, 0), at(-1, 0), !at(0, 1) { continue }
        // Above, beside and in front, but not under her paws.
        if at(0, 1) || at(1, 0) || at(-1, 0) { set(x, y, "u") }
      }
    }
  }
}

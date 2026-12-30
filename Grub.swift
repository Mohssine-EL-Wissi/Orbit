import Foundation

// The gate in the side of the island: a rough stone arch with a torch and an iron portcullis that
// rises and drops. Drawn for Orbit from pixels, as seen on the right of the island.
enum DoorArt {
  static let width = 16
  static let height = 26
  static let colors: [Character: UInt32] = [
    "s": 0x8D9099, "S": 0x6C707B, "d": 0x474B56, "l": 0xABAEB5, "w": 0xC2A273, "W": 0x97795A, "k": 0x120F16, "K": 0x241A1E,
    "i": 0x5D6472, "I": 0x8F98A8, "b": 0x6B4526, "o": 0xFF8A2B, "y": 0xFFD76A, "r": 0xD4552A,
  ]
  // From shut to open, and two pictures of the torch.
  static let steps = 5
  static func dots(_ step: Int, _ flame: Int = 0) -> [Character?] {
    let rows = [
      ".....lsslss.....", "...lssSSssSsl...", "..lsSdsssdsSsl..", ".lsSdkkkkkkdSsl.", ".sSdkkkkkkkkdSs.", "lsdkkkkkkkkkkdsS",
      "ssSkkkkkkkkkkSss", "sSdkkkkkkkkkkdsS", "dddkkkkkkkkkkddd", "lsskkkkkkkkkklss", "ssSkkkkkkkkkkssS", "sSSkkkkkkkkkksSS",
      "dddkkkkkkkkkkddd", "lsSkkkkkkkkkklsS", "ssskkkkkkkkkksss", "sSSkkkkkkkkkksSd", "dddkkkkkkkkkkddd", "slskkkkkkkkkksls",
      "sssSkkkkkkkkSsss", "SsSkkkkkkkkkkSsS", "dddkkkkkkkkkkddd", "lsskkkkkkkkkklss", "sssKkkkkkkkkKsss", "sSSkKkkKkkKkkSsS",
      "ddsKKkKKKkKKKsdd", "sssKKKKKKKKKKsss",
    ]
    var d = rows.joined().map { $0 == "." ? nil : Optional($0) }
    // The bars hang from the arch and end in points.
    let end = height - 1 - [0, 6, 11, 15, 19][min(steps - 1, max(0, step))]
    for y in 3...max(3, end) {
      for x in 3..<13 where d[y * width + x] == "k" || d[y * width + x] == "K" {
        let bar = x % 3 == 1, rail = (end - y) % 5 == 3
        if bar { d[y * width + x] = rail ? "I" : "i" } else if rail && y < end - 1 { d[y * width + x] = "i" }
      }
    }
    // The torch on the outer side, and its faint glow on the stones.
    for (y, x) in [(9, 13), (10, 13), (11, 13), (12, 15), (8, 12), (13, 14)] where d[y * width + x] != "k" && d[y * width + x] != "i" { d[y * width + x] = flame == 0 ? "W" : "w" }
    let torch: [String] = flame == 0 ? [".y.", "oyo", ".r.", ".b.", ".b."] : ["y..", ".yo", "or.", ".b.", ".b."]
    for (y, r) in torch.enumerated() {
      for (x, c) in r.enumerated() where c != "." { d[(8 + y) * width + 13 + x] = c }
    }
    return d
  }
}

// Grub: a round, shaggy, moss-brown cave beast with two odd horns, one big lower tooth, tiny legs
// and arms that are far too long. Clumsy, and he means no harm. He looks to the right.
enum GrubArt {
  enum Look: Hashable {
    // Two eyes in the dark, open or shut.
    case eyes(Int)
    case stand(Int), run(Int), trip(Int), grab, carry(Int), push(Int), wave(Int), dust(Int), sorry
  }
  static let width = 48
  static let height = 26
  static let colors: [Character: UInt32] = [
    "m": 0x7C733C, "M": 0x5B532B, "b": 0x5F4631, "B": 0x42301F, "u": 0xAC9C62, "h": 0xE9DDB8, "H": 0xBBA878, "y": 0xFFE680, "Y": 0xE8B23A,
    "k": 0x1A130F, "t": 0xFFF8E2, "c": 0x8C3B33, "n": 0x2E2418, "d": 0xA99F8C, "D": 0x7F776A, "x": 0xFFD34E,
  ]
  private struct Paper {
    var d = [Character?](repeating: nil, count: width * height)
    mutating func set(_ x: Int, _ y: Int, _ c: Character) {
      if (0..<GrubArt.width).contains(x), (0..<GrubArt.height).contains(y) { d[y * GrubArt.width + x] = c }
    }
    mutating func stamp(_ rows: [String], _ x: Int, _ y: Int) {
      for (j, r) in rows.enumerated() { for (i, c) in r.enumerated() where c != "." { set(x + i, y + j, c) } }
    }
    // A long floppy arm through these points, with a heavy paw at the end.
    mutating func arm(_ p: [(Int, Int)], paw: Bool = true, dark: Bool = false) {
      for (a, b) in zip(p, p.dropFirst()) {
        let n = max(abs(b.0 - a.0), abs(b.1 - a.1), 1)
        for i in 0...n {
          let x = a.0 + (b.0 - a.0) * i / n, y = a.1 + (b.1 - a.1) * i / n
          for (dx, dy) in [(0, 0), (1, 0), (0, 1), (1, 1)] { set(x + dx, y + dy, dark ? "M" : (x + y + dx) % 4 == 0 ? "M" : dy == 1 ? "b" : "m") }
        }
      }
      guard paw, let e = p.last else { return }
      stamp([".bbb.", "bbbbb", "bBbBb", ".h.h."], e.0 - 2, e.1 - 1)
    }
  }
  // The round body with its fur. `x` and `y` are its middle.
  private static func body(_ p: inout Paper, _ x: Int, _ y: Int, wide: Double = 9.5, tall: Double = 8.5, stir: Int = 0) {
    for dy in -10...10 { for dx in -12...12 {
      let q = pow(Double(dx) / wide, 2) + pow(Double(dy) / tall, 2)
      // Tufts stick out all around.
      let tuft = (dx * 7 + dy * 5 + stir * 3).magnitude % 4 == 0
      guard q <= (tuft ? 1.22 : 1) else { continue }
      let c: Character
      if q > 0.92 { c = tuft ? "b" : "M" } else if dy > 3 && abs(dx - 1) < 5 && q < 0.75 { c = (dx + dy) % 3 == 0 ? "m" : "u" }
      else if (dx * 3 + dy * 5 + 60) % 7 == 0 { c = "M" } else if (dx * 5 - dy * 3 + 90) % 11 == 0 { c = "b" } else { c = "m" }
      p.set(x + dx, y + dy, c)
    } }
  }
  // Two horns of different lengths, wide-set eyes, a flat nose, and the tooth.
  private static func face(_ p: inout Paper, _ x: Int, _ y: Int, eyes: Int = 0, open: Bool = false) {
    p.stamp(["h..", "hh.", ".hh", ".HH"], x - 7, y - 10)
    p.stamp([".h", "hh", "HH"], x + 6, y - 8)
    switch eyes {
    case 1: p.stamp(["nnn..nnn"], x - 1, y - 3)
    case 2: p.stamp([".yy..yy.", "ykyyyyky", "yyyyyyyy", ".yy..yy."], x - 1, y - 5)
    case 3: p.stamp(["n.n..n.n", ".n....n.", "n.n..n.n"], x - 1, y - 5)
    default: p.stamp(["yyy..yyy", "yyk..yyk", "YYk..YYk"], x - 1, y - 5)
    }
    p.stamp(["BB"], x + 2, y - 2)
    if open {
      p.stamp(["nnnnnnnn", "nkkkkkkn", "nkccctkn", ".nnnntt."], x - 1, y)
      p.set(x + 4, y + 1, "t")
    } else {
      p.stamp(["......t.", "nnnnnntn", "......tt"], x - 1, y - 1)
    }
  }
  private static func feet(_ p: inout Paper, _ x: Int, _ a: (Int, Int), _ b: (Int, Int)) {
    for (dx, up) in [a, b] { p.stamp(["bbb", "bbbb", "BhBh"], x + dx, height - 3 - up) }
  }
  static func dots(_ look: Look) -> [Character?] {
    var p = Paper()
    let x = 24
    switch look {
    case .eyes(let n):
      if n == 0 { p.stamp(["yy...yy", "yk...yk", "yy...yy"], 21, 11) } else { p.stamp(["YY...YY"], 21, 12) }
    case .stand(let n):
      feet(&p, x, (-6, 0), (2, 0))
      p.arm([(x - 7, 12), (x - 11, 17), (x - 11, 21)], dark: true)
      body(&p, x, 14 + n, stir: n)
      face(&p, x, 14 + n)
      p.arm([(x + 6, 13 + n), (x + 10, 17), (x + 10, 21)])
    case .run(let n):
      let s = [((-9, 2), (3, 0)), ((-5, 0), (0, 2)), ((2, 0), (-8, 1)), ((-1, 2), (-4, 0))][n % 4]
      let up = n % 2
      feet(&p, x, s.0, s.1)
      p.arm([(x - 7, 13 - up), (x - 14, 11 + n % 2 * 4), (x - 18, 10 + n % 2 * 7)], dark: true)
      body(&p, x, 13 - up, stir: n)
      face(&p, x, 13 - up, open: true)
      p.arm([(x + 6, 12 - up), (x + 13, 9 + n % 2 * 3), (x + 18, 11 - n % 2 * 4)])
    case .trip(let n):
      // Flat on his face, feet in the air.
      if n == 0 {
        p.arm([(x + 4, 13), (x + 14, 10), (x + 19, 14)], dark: true)
        body(&p, x, 15, wide: 11, tall: 7.5)
        face(&p, x + 5, 17, eyes: 2, open: true)
        p.stamp(["bb..bb", "Bbb.Bbb", ".bb..bb"], x - 13, 5)
        p.arm([(x + 6, 17), (x + 14, 18), (x + 18, 21)])
      } else {
        p.arm([(x + 5, 19), (x + 14, 21), (x + 19, 22)], dark: true)
        body(&p, x - 1, 20, wide: 12, tall: 5.5, stir: n)
        face(&p, x + 5, 22, eyes: 3)
        p.stamp(n % 2 == 0 ? ["bbb.bbb", "Bbb.Bbb"] : [".bbb.bbb", ".Bbb.Bbb"], x - 13, 13)
        p.stamp(n % 2 == 0 ? ["x....d.", "...x..."] : ["..d...x", "x......"], x + 2, 8)
      }
    case .grab:
      feet(&p, x, (-7, 0), (3, 0))
      p.arm([(x - 6, 11), (x - 2, 4), (x + 8, 3), (x + 15, 7)], dark: true)
      body(&p, x, 14)
      face(&p, x, 14, open: true)
      p.arm([(x + 6, 15), (x + 12, 19), (x + 17, 19)])
    case .carry(let n):
      let s = [((-7, 1), (3, 0)), ((-4, 0), (0, 0)), ((-7, 0), (3, 1)), ((-4, 0), (0, 0))][n % 4]
      feet(&p, x, s.0, s.1)
      body(&p, x, 13 - n % 2, stir: n)
      face(&p, x, 13 - n % 2)
    case .push(let n):
      feet(&p, x, n % 2 == 0 ? (-8, 0) : (-5, 0), n % 2 == 0 ? (2, 0) : (0, 1))
      body(&p, x, 14, stir: n)
      face(&p, x, 14)
      p.arm([(x + 5, 10), (x + 12, 10 + n % 2), (x + 16, 11)], dark: true)
      p.arm([(x + 5, 15), (x + 12, 16 - n % 2), (x + 16, 16)])
    case .wave(let n):
      feet(&p, x, (-6, 0), (2, 0))
      p.arm([(x - 7, 12), (x - 11, 17), (x - 11, 21)], dark: true)
      body(&p, x, 14, stir: n)
      face(&p, x, 14, eyes: 1, open: true)
      p.arm([(x + 6, 12), (x + 12, 9), (x + (n == 0 ? 11 : 16), 3)])
    case .dust(let n):
      feet(&p, x, (-6, 0), (2, 0))
      body(&p, x, 14)
      face(&p, x, 14, eyes: 1)
      p.arm([(x - 5, 14), (x + 2, 20 - n), (x + 8, 17 + n * 2)], dark: true)
      p.arm([(x + 6, 14), (x + 13, 17), (x + 9, 19 - n * 2)])
      if n == 1 { p.stamp(["d..d", ".d.."], x + 12, 13) }
    case .sorry:
      feet(&p, x, (-6, 0), (2, 0))
      p.arm([(x - 7, 12), (x - 11, 17), (x - 11, 21)], dark: true)
      body(&p, x, 14)
      face(&p, x, 14, eyes: 2)
      p.arm([(x + 7, 13), (x + 11, 7), (x + 4, 3)])
    }
    return p.d
  }
  // What goes in front of the ones he carries: an arm around each.
  static func hold(_ n: Int) -> [Character?] {
    var p = Paper()
    let y = 13 - n % 2
    p.arm([(20, y - 2), (12, y + 1), (9, y + 5), (14, y + 7)])
    p.arm([(29, y - 2), (37, y + 1), (40, y + 5), (34, y + 7)])
    return p.d
  }
  // Two long arms from above, where there is no way along the strip. Open and closed.
  static func reach(_ n: Int) -> [Character?] {
    var p = Paper()
    for y in 0..<(n == 0 ? 12 : 14) { for x in [15, 16, 17, 30, 31, 32] {
      let in_ = n == 1 && y > 8 ? (x < 24 ? y - 8 : 8 - y) : 0
      p.set(x + in_ / 2, y, (x + y) % 4 == 0 ? "M" : x == 17 || x == 32 ? "b" : "m")
    } }
    let y = n == 0 ? 11 : 13
    p.stamp([".bbb.", "bbbbb", "bBbBb", ".h.h."], n == 0 ? 14 : 17, y)
    p.stamp([".bbb.", "bbbbb", "bBbBb", ".h.h."], n == 0 ? 29 : 26, y)
    return p.d
  }
  // A little dust where someone falls, runs or lands.
  static func dust(_ n: Int) -> [Character?] {
    var p = Paper()
    p.stamp([["..........", "...d..d...", "..dDd.dd.."], ["..d....d..", ".dDd..dDd.", "dd.d..d.dd"], ["d...d...d.", "..........", ".d......d."]][min(2, max(0, n))], 19, 23)
    return p.d
  }
}

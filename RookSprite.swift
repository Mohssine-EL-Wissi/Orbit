import AppKit

// Rook, a weathered bell-warden: stocky and hunched under a rust-red hood and a long ragged coat,
// with a carved wooden mask, two round amber eyes, bone-coloured hand wraps and a crooked staff
// that carries a small brass bell.
struct RookArt {
  static let width = PipArt.width
  static let height = PipArt.height
  static let ground = PipArt.ground
  static let colors: [Character: UInt32] = [
    "R": 0xB5472F, "r": 0x86301F, "H": 0xD2663F, "q": 0x5E2A20, "m": 0xE6D2A8, "n": 0xB89C70,
    "k": 0x2B211C, "a": 0xFFB733, "A": 0xFFE09A, "W": 0xEFE7D3, "w": 0xC9BDA3, "b": 0x96704A,
    "t": 0x6E5034, "g": 0xE8B93F, "G": 0xA97B22, "o": 0x6B5548, "z": 0xFFFFFF,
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
  init(_ p: PipPose) {
    if p.peek > 0 {
      peek(p)
      return
    }
    // Standing, he covers 14 pixels, in the middle of the picture.
    let left = 9 + p.lean
    let floor = Self.ground - p.lift
    let sitting = p.legs == .sit || p.legs == .against
    let top = floor - (sitting ? 15 : 17) + p.sink

    // Boots, wide apart.
    func foot(_ x: Int, _ y: Int) { stamp(["qq.", "qq.", "ooo"], x, y - 2) }
    switch p.legs {
    case .stand:
      foot(10, floor)
      foot(15, floor)
    case .step(let n):
      let (a, b) = [(9, 16), (11, 14), (13, 12), (11, 15)][n % 4]
      foot(a, floor - (n == 1 ? 1 : 0))
      foot(b, floor - (n == 3 ? 1 : 0))
    case .run(let n):
      switch n % 4 {
      case 0:
        stamp(["oo", "o."], 8, floor - 2)
        stamp(["ooo"], 17, floor - 1)
      case 1: foot(13, floor)
      case 2:
        stamp(["ooo"], 16, floor - 1)
        stamp(["oo"], 9, floor - 2)
      default:
        foot(12, floor)
        stamp(["oo"], 9, floor - 1)
      }
    case .sit, .against, .kneel: stamp(["ooo"], 17, floor)
    case .tuck:
      stamp(["oo"], 11, floor - 1)
      stamp(["oo"], 15, floor - 1)
    case .brace:
      foot(9, floor)
      foot(17, floor)
    }

    // Long coat with a torn hem that swings behind his steps.
    let hem: [String]
    switch p.scarf {
    case .hang(let n):
      hem = n == 0
        ? [".RRRRRRRRrr.", "RRRRrRRRRrr.", "RRRrrRRRrrr.", "RRrrRRRrrqr.", "r.rrr.rrq.q."]
        : [".RRRRRRRRrr.", "RRRRrRRRRrr.", "RRRrrRRRrrr.", "RRrrRRRrrqr.", ".rr.rrr.qq.q"]
    case .trail(let n):
      hem = n == 0
        ? [".RRRRRRRRrr.", "RRRRrRRRRrr.", "RRRrrRRRrrr.", "RRrrRRRrrq..", "r.rr.rrq.q.."]
        : [".RRRRRRRRrr.", "RRRRrRRRRrr.", "RRRrrRRRrrr.", ".RrrRRRrrqr.", ".r.rrr.rq.q."]
    case .fly(let n):
      hem = [
        ["..RRRRRRRRrr.", "RRRRRrRRRRrr.", "RRRRrrRRRrr..", "rrRrrRRrrq...", "r.r.rrq......"],
        ["..RRRRRRRRrr.", ".RRRRrRRRRrr.", "RRRRrrRRRrr..", "RrRrrRRrrq...", ".r.rr.q......"],
        ["..RRRRRRRRrr.", "RRRRRrRRRRrr.", "RRRRrrRRRrr..", "Rr.rrRRrrq...", ".r..rrq......"],
      ][n % 3]
    }
    let wide = hem[0].count - 12
    let body = top + 9
    // Sitting, the coat spreads on the ground.
    if sitting {
      stamp([".RRRRRRRRrr.", "RRRRrRRRRrrr", "RRRrrRRRrrrrr", "RRrrRRRrrqrrrr", "rrrrrrrrqqqqqq"], left, body + 1)
    } else {
      stamp(hem, left - wide, body + 1)
    }
    stamp([".RRRRRRRRRr."], left, body)

    // Humped back and a broad hood, bent forward over the mask.
    stamp(
      p.facesYou
        ? [
          "...HHHHH....", ".HRRRRRRr...", ".RRRRRRRRr..", "RRrqqqqqrRr.", "RRqmmmmmqRr.", "RRmmmmmmmRr.",
          "RRmmmmmmmRr.", "RRqmmnmmqRr.", ".RRqnnnqRRr.", "..rRRRRRrr..",
        ]
        : [
          "....HHHHH...", "..HRRRRRRr..", ".RRRRRRRRRr.", "RRRRrqqqqqR.", "RRRrqmmmmmq.", "RRRrmmmmmmm.",
          "RRRRmmmmmmm.", "RRRRqmmmnmq.", ".RRRRqnnnq..", "..rRRRRRrr..",
        ], left, top)
    let face = p.facesYou ? left + 2 : left + 4
    let shift = p.eyes == .behind ? -1 : 0
    let row = top + (p.eyes == .up ? 4 : 5)
    for x in [face + 1 + shift, face + 4 + shift] {
      if p.eyes == .closed {
        stamp(["kk"], x, row + 1)
      } else {
        // Round and a little sunken, with a glint.
        stamp(["Aa", "aa"], x, row)
        stamp(["kk"], x, row - 1)
      }
    }
    if p.mouth { stamp(["kkk", "kkk"], face + 2, top + 7) }

    // Wrapped hand that is free.
    switch p.hand {
    case .rest, .hair, .wrap, .boot, .busy: break
    case .pet(let n): stamp(["RRWW", "..WW"], left + 9, body + 1 + n)
    case .up(let n): stamp(n == 0 ? ["WW", "Ww", ".R"] : [".WW", ".Ww", ".RR"], left - 1, top + (n == 0 ? 4 : 6))
    case .mouth: stamp(["WWw"], face + 2, top + 8)
    case .rub(let n): stamp(["WW", "ww"], left + 6 + n, body + 1)
    case .point: stamp(["RWWW"], left + 8, body + 1)
    }

    // The staff, bent at the top, with the bell under the bend.
    let hand = (x: left + 11, y: body + 2)
    func bell(_ x: Int, _ y: Int, _ swing: Int = 0) {
      set(x, y, "G")
      stamp([".g.", "ggg", "gGg"], x - 1 + swing, y + 1)
      set(x + swing * 2, y + 4, "G")
    }
    // Down to the ground from the hand, and up to the bend.
    func staff(_ x: Int, _ up: Int, _ swing: Int = 0, floats: Int = 0) {
      let end = Self.ground - max(p.lift, floats)
      if hand.y - up < end { for y in (hand.y - up)...end { set(x + (y < hand.y - 5 ? -1 : 0), y, y % 4 == 0 ? "t" : "b") } }
      stamp(["bb"], x - 1, hand.y - up)
      stamp(["bb"], x, hand.y - up - 1)
      set(x + 1, hand.y - up, "b")
      bell(x + 1, hand.y - up + 1, swing)
    }
    let sway: Int
    switch p.scarf {
    case .hang: sway = 0
    case .trail(let n): sway = n == 0 ? -1 : 0
    case .fly(let n): sway = n - 1
    }
    switch p.lantern {
    case .away: break
    case .hold, .prop: staff(hand.x, 13, sway)
    case .back: staff(hand.x, 13, -1)
    case .forward:
      // Carried low and level.
      for i in -5...6 { set(hand.x + i, hand.y - (i > 2 ? 1 : 0), i % 4 == 0 ? "t" : "b") }
      bell(hand.x + 6, hand.y, sway)
    case .high: staff(hand.x, min(15, hand.y - 2), 0, floats: 3)
    case .ring(let n): staff(hand.x, 14, n, floats: 1)
    case .polish(let n):
      staff(hand.x - 1, 6, 0)
      stamp(["WW"], hand.x - 1 + n, hand.y - 3)
    }
    if p.lantern != .away { stamp(["WW", "ww"], hand.x - 1, hand.y) }

    if p.dream > 0 {
      stamp(p.dream == 2 ? ["zz", "zz"] : ["z"], left + 9 + p.dream, top - 1 - p.dream)
    }
  }
  // Lying on the strip, holding its lower edge, with his head hanging out below.
  private mutating func peek(_ p: PipPose) {
    let g = Self.ground
    stamp(["....HRRR....", "..RRRRRRRR..", "oorRRRRRRRr.", "oorrrRRRrrrr"], 10, g - 3)
    let open = [-1: ["qAammAammmq", "qaammaammmq"], 0: ["qmAammAammq", "qmaammaammq"], 1: ["qmmAammAamq", "qmmaammaamq"]][p.glance]!
    let eyes = p.eyes == .closed ? ["qmmmmmmmmmq", "qmkkmmkkmmq"] : open
    let head = [
      "RRRRRRRRRRR", "RRqnnnnnqRR", "RqmmmnmmmqR", eyes[0], eyes[1], "RqmmmmmmmqR", "RRqqqqqqqRR",
      ".RRRRRRRRr.", "...rrrrr...",
    ]
    for (j, row) in head.enumerated() {
      let y = j - (head.count - p.peek)
      if y >= 0 { stamp([row], 10, g + 1 + y) }
    }
    stamp(["WW", "ww"], 8, g)
    stamp(["WW", "ww"], 21, g)
  }
}

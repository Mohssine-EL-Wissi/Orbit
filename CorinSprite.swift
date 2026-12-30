import AppKit

// Corin, a wanderer: shaggy blue hair with a white streak and a thin braid, a bare chest with one
// long scar, a short torn wrap around the shoulders, a pale sash, olive trousers, and a short
// chipped blade that he carries low.
struct CorinArt {
  static let width = PipArt.width
  static let height = PipArt.height
  static let ground = PipArt.ground
  static let colors: [Character: UInt32] = [
    "h": 0x294A9E, "H": 0x182C62, "i": 0x4C78D6, "W": 0xF4F7FF, "s": 0xEBB78F, "S": 0xC58A65,
    "k": 0x18203A, "e": 0x7FA6CC, "m": 0x8E3F35, "g": 0xF4C552, "r": 0xA33F38, "c": 0x434A5A,
    "C": 0x7F99BC, "l": 0x74482A, "b": 0xF1E8D6, "B": 0x82522C, "P": 0xA8713F, "a": 0xE0D3B2,
    "t": 0x76853F, "T": 0x525F2C, "o": 0x8A5A34, "O": 0x5E3B20, "x": 0xC3CED8, "X": 0x84919E, "z": 0xFFFFFF,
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
    let left = 9 + p.lean
    let floor = Self.ground - p.lift
    let low = p.legs == .sit || p.legs == .against
    let kneel = p.legs == .kneel
    let top = floor - (low ? 15 : kneel ? 17 : 19) + p.sink
    let hips = top + 14

    // The torn end of the wrap, behind everything.
    switch p.scarf {
    case .hang(let n): stamp(n == 0 ? ["cc", "Cc", "Cc", "C."] : ["cc", "Cc", ".C", "C."], left, top + 9)
    case .trail(let n): stamp(n == 0 ? ["..cccc", ".Cccc.", "C.C..."] : [".ccccc", "Ccc...", ".C...."], left - 3, top + 9)
    case .fly(let n):
      stamp(
        [
          ["..cc..ccc", "Ccccccccc", "C..CC...."], ["cc...cccc", "CCccccccc", "...CC...."],
          [".ccc..ccc", "C.Ccccccc", "....CC..."],
        ][n % 3], left - 6, top + 9)
    }

    // Baggy trousers down to brown laced boots.
    func leg(_ x: Int, _ up: Int, _ dark: Bool = false) {
      let end = floor - up
      let c = dark ? "TTTT" : "tttT"
      if hips <= end - 2 { for y in hips...(end - 2) { stamp([y == end - 2 ? String(c.prefix(3)) + "." : c], x, y) } }
      stamp(["ob.", "ooO"], x, end - 1)
    }
    switch p.legs {
    case .stand:
      leg(left + 3, 0)
      leg(left + 7, 0, true)
    case .step(let n):
      let (a, b) = [(2, 8), (4, 6), (6, 4), (4, 7)][n % 4]
      leg(left + b, n == 3 ? 1 : 0, true)
      leg(left + a, n == 1 ? 1 : 0)
    case .run(let n):
      switch n % 4 {
      case 0:
        stamp(["..tttTTTT.", ".ttt..TTT.", "ttt....TTo", "oo......OO"], left + 1, hips)
      case 1: leg(left + 5, 0)
      case 2:
        stamp([".TTTTttt..", "TTTT.tttt.", "TT....tto.", "OO.....oo."], left + 1, hips)
      default:
        stamp([".TTTTttt", "TTT..ttt", "OO...ttt", ".....ob.", ".....ooO"], left + 1, hips)
      }
    case .sit, .against:
      stamp([".tttttttt...", "tttttttttobb", "TTTTTTTTTooO"], left + 3, floor - 2)
    case .kneel: stamp(["..tttttttt.", "TTTttt.ttt.", "TTTT...ob..", "OO.....ooO."], left + 2, floor - 3)
    case .tuck: stamp(["..tttTTT", "..tttTTT", ".oo..OO."], left + 2, hips)
    case .brace:
      leg(left + 1, 0)
      leg(left + 9, 0, true)
    }

    // Bare chest with a long scar, the belt with its pouches, and the sash.
    stamp(
      p.facesYou
        ? ["ssssssrs", "SsssSrss", ".sssrsS.", ".SsrssS.", ".BPgBPB."]
        : ["Sssssrss", "SssssrsS", ".SssrsS.", ".SsrssS.", ".BPBgPB."], left + 3, top + 9)
    if !low && !kneel && p.legs != .tuck { stamp(["aa", "a.", "a."], left + 9, top + 13) }

    // The far arm in its leather wrap, unless he uses it.
    let free: Bool
    switch p.hand {
    case .rest: free = false
    case .up(let n):
      stamp(n == 0 ? ["ss", "ll", "ll", ".s", ".s"] : [".ss", ".ll", "ll.", "ss."], left - (n == 0 ? 0 : 1), top + (n == 0 ? 4 : 5))
      free = true
    default: free = true
    }
    if !free { stamp(["ss", "sS", "ll", "ll", "ss"], left + 1, top + 9) }

    // The blade, short and broad, with a chip in its edge.
    let hand = (x: left + 12, y: top + 13)
    func arm() { stamp(["s.", "ss", "bb", "bb"], left + 11, top + 9) }
    func down(_ x: Int, _ y: Int) {
      let rows = ["ll", "xX", "xX", "xX", ".X", "xX", "x."]
      stamp(Array(rows.prefix(max(0, floor - y + 1))), x, y)
    }
    switch p.lantern {
    case .away: break
    case .hold, .back:
      arm()
      low ? stamp(["lxxxxxx", ".XX.XX."], left + 6, hips - 1) : down(hand.x, hand.y)
    case .forward:
      stamp(["ss..", ".sbb"], left + 10, top + 10)
      stamp(["xxxxxl", ".X.XX."], left - 4, top + 13)
    case .high:
      stamp(["ssbb", ".sbbs"], left + 11, top + 9)
      stamp(["lxxx", ".X.X"], left + 16, top + 10)
    case .polish(let n):
      arm()
      stamp(["lxxxxxx", ".XX.XX."], left + 5, top + 12)
      stamp(["ss"], left + 7 + n, top + 11)
    case .ring(let n):
      // Taps the ground with the flat of it.
      arm()
      let up = n == 0 ? 0 : 2
      for i in 0..<6 {
        let y = hand.y + (i * (floor - hand.y - up)) / 5
        stamp([i == 0 ? "ll" : i == 3 ? "x" : "xX"], hand.x + i - 1, y)
      }
      if n == 0 { stamp(["z"], hand.x + 6, floor - 1) }
    case .prop:
      // Both hands on the hilt, the point on the ground.
      stamp(["s...", "sbb.", ".bbb", "..ss"], left + 9, top + 10)
      down(left + 12, floor - 6)
    }

    // The wrap around his neck.
    stamp(["CccccccccC", "cc......cc"], left + 2, top + 8)

    // Shaggy hair with a white streak, the braid, and a ring in his ear.
    stamp(
      p.facesYou
        ? [
          "...hihhih...", ".hhihhhhWWh.", "hhihhhhWWhhh", "hihhHhhWWhhh", "hhHssssssWhh", "hhHssssssWhh",
          ".hgssssssHh.", ".Hi.SssS.Hh.",
        ]
        : [
          "...hihhih...", ".hhihhhhhWW.", "hhihhhhhWWWh", "hhihhhHhhWWh", "hihhHhssssWh", "hhhhHssssssW",
          "hhhHgsssssS.", ".hH.iSsss...",
        ], left + 1, top)
    let face = p.facesYou ? left + 5 : left + 7
    let shift = p.eyes == .behind ? -1 : 0
    for x in [face + shift, face + 3 + shift] {
      switch p.eyes {
      case .closed: stamp(["k"], x, top + 5)
      case .up: stamp(["e", "s"], x, top + 4)
      default: stamp(["k", "e"], x, top + 4)
      }
    }
    if p.mouth {
      stamp(["mm", "mm"], face + 1, top + 6)
    } else {
      // Half a smile.
      stamp(["mm"], face + 1, top + 7)
      stamp(["m"], face + 3, top + 6)
    }
    stamp(["i"], left + (p.facesYou ? 3 : 5), top + 8)
    stamp(["h"], left + (p.facesYou ? 3 : 5), top + 9)

    // What the free hand does.
    switch p.hand {
    case .rest, .up, .busy: break
    case .mouth: stamp([".ss", "ll."], face - 1, top + 7)
    case .rub(let n): stamp(["ll.ss", ".sss."], left + 5 + n, top + 11)
    case .point: stamp(["llsss"], left + 9, top + 9)
    case .hair(let n):
      stamp(["ss", "ll", "ls"], left + 9 - n, top + 2)
      stamp(["s"], left + 10, top + 5)
    case .wrap(let n): stamp(["ss", "ll", ".s"], left + 4 + n * 2, top + 8)
    case .boot(let n):
      stamp(["ss..", ".ll.", "..ss"], left + 7, floor - 5)
      stamp(["b"], left + 9 + n * 2, floor - 1)
    case .pet(let n): stamp(["ss......", ".sllllss", ".....sss"], left + 10, top + 8 + n)
    }

    if p.dream > 0 { stamp(p.dream == 2 ? ["zz", "zz"] : ["z"], left + 10 + p.dream, top - 1 - p.dream) }
  }
  // Lying on the strip, holding its lower edge, with his head and hair hanging out below.
  private mutating func peek(_ p: PipPose) {
    let g = Self.ground
    stamp(["...ttcccc...", "ootttBcccccc", "OoTTTBccccCC"], 10, g - 2)
    let look = [-1: ("sksskss", "sesses."), 0: ("sskskss", "ssesess"), 1: ("sskssks", "ssesses")][p.glance]!
    let shut = p.eyes == .closed
    let rows = [
      "..cSsssSc..", ".hSsmmmsSh.", "hhssssssshh", "hhssEEEEshh", "hhssLLLLshh", "hhhhhhhWWhh", ".hihhhhWWh.",
      ".hhihhWWih.", "..h.hh.W.h.",
    ]
    for (j, row) in rows.enumerated() {
      let y = j - (rows.count - p.peek)
      guard y >= 0 else { continue }
      stamp([row.replacingOccurrences(of: "E", with: "s").replacingOccurrences(of: "L", with: "s")], 10, g + 1 + y)
      if j == 3 || j == 4 {
        let line = shut ? (j == 3 ? "sssssss" : "skksskk") : j == 3 ? look.1.replacingOccurrences(of: ".", with: "s") : look.0
        stamp([line], 12, g + 1 + y)
      }
    }
    stamp(["ss", "bb"], 8, g)
    stamp(["ss", "ll"], 21, g)
  }
}

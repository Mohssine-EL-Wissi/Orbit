import AppKit

// One moment of a character. Both know every pose and draw it in their own way.
// Pip is a small wandering lamplighter: round cream helmet with a short feather, long orange scarf,
// slate and cream body, and a lantern on a stick. Rook is in RookSprite.swift. Every picture is put
// together here from pixels.
struct PipPose: Hashable {
  enum Legs: Hashable { case stand, step(Int), run(Int), sit, tuck, brace, against, kneel }
  enum Scarf: Hashable { case hang(Int), trail(Int), fly(Int) }
  enum Hand: Hashable { case rest, up(Int), mouth, rub(Int), point, hair(Int), wrap(Int), boot(Int), pet(Int), busy }
  // The lantern, the bell staff or the blade.
  enum Lantern: Hashable { case hold, forward, high, back, polish(Int), ring(Int), prop, away }
  enum Eyes: Hashable { case open, closed, up, behind }
  var legs = Legs.stand
  var scarf = Scarf.hang(0)
  var hand = Hand.rest
  var lantern = Lantern.hold
  var eyes = Eyes.open
  var mouth = false
  var facesYou = false
  // Pixels the body sinks, leans forward and is off the ground.
  var sink = 0
  var lean = 0
  var lift = 0
  // Sleeping: 1 to 3 rising marks.
  var dream = 0
  // Hanging his head below the strip: 0 to 9 pixels of it show, and which way he looks.
  var peek = 0
  var glance = 0
  // The camp: in the bag, with sticks in his arms, a stick in the fire, and the bag being rolled.
  var bag: Int?
  var sticks = 0
  var poke: Int?
  var roll: Int?
  // The guitar, and cooking.
  var play: Play?
  var meal: Meal?
  // How cross he is, 0 to 3, and what goes with it.
  var mood = 0
  var arms: Arms?
  var steam: Int?
}

struct PipArt {
  static let width = 32
  static let height = 40
  // The row his feet stand on. Below it is only for peeking out under the strip.
  static let ground = 25
  static let colors: [Character: UInt32] = [
    "C": 0xF6EACB, "c": 0xD9C59A, "k": 0x232B3D, "e": 0xFFF6DC, "s": 0x7D93B8, "d": 0x57698C,
    "O": 0xF58B2A, "o": 0xCF6718, "f": 0xA9DCEB, "b": 0xA8764A, "g": 0xC99B3F, "y": 0xFFE48A,
    "w": 0xFFFFFF, "n": 0x4A3A35, "r": 0xC4574E,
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
  // The same picture upside down, cut off at the edge he holds on to.
  private mutating func dangle(_ rows: [String], _ x: Int, _ depth: Int) {
    for (j, row) in rows.reversed().enumerated() {
      let y = j - (rows.count - depth)
      if y >= 0 { stamp([row], x, Self.ground + 1 + y) }
    }
  }
  init(_ p: PipPose) {
    if p.peek > 0 {
      let g = Self.ground
      stamp(["...ssss.....", ".sssssssOO..", "nddddsssOOOO", "nndddddsooOO"], 10, g - 3)
      let eyes = [-1: "CkekkekkCC", 0: "CCkekkekCC", 1: "CCkkekkekC"][p.glance]!
      dangle(
        [
          "..CCCCCC..", "CCCCCCCCCC", "CCkkkkkkCC", p.eyes == .closed ? "CCkskkskCC" : eyes,
          p.eyes == .closed ? "CCkkkkkkCC" : eyes, "CCkkkkkkCC", ".CCCCCCCc.", "..cccccc..", "OOOOOOOOOO",
        ], 11, p.peek)
      stamp(["CC"], 9, g + 1)
      stamp(["CC"], 21, g + 1)
      return
    }
    // Standing, he covers 14 pixels, in the middle of the picture.
    let mid = 14
    // The row his feet stand on.
    let floor = Self.ground - p.lift
    let sitting = p.legs == .sit || p.legs == .against
    let hips = floor - (sitting ? 1 : 2)
    let chest = hips - 3 + p.sink
    let neck = chest - 2
    let head = neck - 7
    let hx = mid - 5 + p.lean

    // Scarf ends, behind everything.
    let sx = mid - 4 + p.lean
    switch p.scarf {
    case .hang(let n):
      stamp(n == 0 ? ["OO", "Oo", "Oo", ".o"] : ["OO", "Oo", "oO", "o."], sx - 1, neck + 1)
    case .trail(let n):
      stamp(n == 0 ? ["..OOO", "OOOo.", "oo..."] : [".OOOO", "OOo..", "o...."], sx - 4, neck + 1)
    case .fly(let n):
      let wave = [
        ["..OO..OOO", "OOOOOOOoo", "oo..oo..."], ["OO...OOOO", "OOOOOOooo", ".ooo....."],
        [".OOO..OOO", "OOoOOOOoo", "o...ooo.."],
      ]
      stamp(wave[n % 3], sx - 8, neck)
    }

    // Boots.
    func boot(_ x: Int, _ y: Int, _ leg: Int = 1) {
      for i in 0..<max(0, leg) {
        set(x, y - 1 - i, "d")
        set(x + 1, y - 1 - i, "d")
      }
      stamp(["nnn"], x, y)
    }
    switch p.legs {
    case .stand:
      boot(mid - 3, floor)
      boot(mid + 1, floor)
    case .step(let n):
      let (back, front) = [(-4, 2), (-2, 0), (-1, 0), (-3, 1)][n % 4]
      boot(mid + back, floor - (n == 1 ? 1 : 0))
      boot(mid + front, floor - (n == 3 ? 1 : 0))
    case .run(let n):
      switch n % 4 {
      case 0:
        boot(mid - 6, floor - 1, 0)
        stamp(["dd"], mid - 4, floor - 2)
        boot(mid + 3, floor - 1, 1)
      case 1: boot(mid, floor)
      case 2:
        boot(mid + 3, floor - 1, 1)
        stamp(["nn"], mid - 5, floor - 2)
      default:
        boot(mid - 1, floor)
        stamp(["nn"], mid - 4, floor - 1)
      }
    case .sit, .against, .kneel: stamp(["ddddnn", ".dddnn"], mid - 1, floor - 1)
    case .tuck: stamp([".nnn.nnn"], mid - 4, floor - 1)
    case .brace:
      boot(mid - 2, floor)
      boot(mid + 3, floor)
    }

    // Round body: slate coat, cream front.
    stamp(
      p.facesYou
        ? [".ssCCss.", "sssCCsss", "ddsCCsdd", ".dddddd."]
        : [".sssCCs.", "ssssCCCs", "dsssCCcs", ".dddddd."], mid - 4 + p.lean / 2, chest)

    // Helmet with a dark opening for the eyes.
    stamp(
      [
        "...CCCC...", ".CCCCCCCC.", "CCCCCCCCCC", "CCCCCCCCCC", "CCCCCCCCCC", "cCCCCCCCCC",
        ".cCCCCCCc.", "..cccccc..",
      ], hx, head)
    let opening = p.facesYou ? hx + 2 : p.eyes == .behind ? hx + 1 : hx + 4
    stamp(["kkkkkk", "kkkkkk", "kkkkkk"], opening, head + 3)
    let look = p.facesYou ? 1 : p.eyes == .behind ? 0 : 1
    let row = head + (p.eyes == .up ? 3 : 4)
    for x in [opening + look, opening + look + 3] {
      switch p.eyes {
      case .closed: stamp(["s"], x, row)
      default: stamp(["e", "e"], x, p.eyes == .up ? row : row - (p.mouth ? 1 : 0))
      }
    }
    if p.mouth { stamp(["rr"], opening + look + 1, head + 5) }
    // One short feather at the back.
    stamp(["ff.", ".ff"], hx, head - 1)

    // Scarf around the neck.
    stamp(["OOOOOOOO", ".oooooo."], mid - 4 + p.lean, neck)

    // Hand without the lantern.
    switch p.hand {
    case .rest, .hair, .wrap, .boot, .busy: break
    case .pet(let n): stamp(["ssCC", "..CC"], mid + 3 + p.lean, chest + n)
    case .up(let n): stamp(n == 0 ? ["CC", "Cs", ".s"] : [".CC", ".Cs", "..s"], mid - 7 + p.lean, neck - (n == 0 ? 2 : 1))
    case .mouth: stamp(["CC"], opening + 2, head + 6)
    case .rub(let n): stamp(["CC"], mid + 1 + n, chest)
    case .point: stamp(["sCC"], mid + 3 + p.lean, chest)
    }

    // Lantern on its stick.
    let lamp = ["g", "gyg", "yyy", "gyg"]
    func hang(_ x: Int, _ y: Int) {
      set(x, y, "g")
      stamp(Array(lamp.dropFirst()), x - 1, y + 1)
    }
    let hand = (x: mid + 4 + p.lean, y: chest + 1)
    if p.lantern != .away { stamp(["C"], hand.x, hand.y) }
    switch p.lantern {
    case .away: break
    case .hold, .prop:
      for i in 1...3 { set(hand.x + (i > 1 ? 1 : 0), hand.y - i, "b") }
      set(hand.x + 2, hand.y - 4, "b")
      hang(hand.x + 3, hand.y - 3)
    case .forward:
      for i in 1...4 { set(hand.x + i, hand.y - (i + 1) / 2, "b") }
      hang(hand.x + 5, hand.y - 2)
    case .high:
      for i in 1...6 { set(hand.x + (i + 1) / 3, hand.y - i, "b") }
      set(hand.x + 3, hand.y - 7, "b")
      hang(hand.x + 4, hand.y - 6)
    case .back:
      for i in 1...3 { set(hand.x + 1, hand.y - i, "b") }
      hang(hand.x + 1, hand.y - 3)
    case .polish(let n):
      for i in 1...3 { set(hand.x + (i > 1 ? 1 : 0), hand.y - i, "b") }
      hang(hand.x + 2, hand.y - 3)
      stamp(["C"], hand.x + 2 + n, hand.y - 1)
    case .ring(let n):
      for i in 1...6 { set(hand.x + (i + 1) / 3, hand.y - i, "b") }
      hang(hand.x + 2 + n, hand.y - 6)
    }

    // Small rising marks while he sleeps.
    if p.dream > 0 {
      let y = head - 1 - p.dream
      stamp(p.dream == 2 ? ["ww", "ww"] : ["w"], hx + 9 + p.dream, y)
    }
  }
}

enum PixelArt {
  static func image(_ dots: [Character?], _ colors: [Character: UInt32], width: Int, flipped: Bool) -> CGImage {
    let height = dots.count / width
    var data = [UInt8](repeating: 0, count: width * height * 4)
    for y in 0..<height {
      for x in 0..<width {
        guard let c = dots[y * width + (flipped ? width - 1 - x : x)],
          let v = colors[c]
        else { continue }
        let i = (y * width + x) * 4
        data[i] = UInt8(v >> 16 & 255)
        data[i + 1] = UInt8(v >> 8 & 255)
        data[i + 2] = UInt8(v & 255)
        data[i + 3] = 255
      }
    }
    return CGImage(
      width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
      bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
      bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
      provider: CGDataProvider(data: Data(data) as CFData)!, decode: nil, shouldInterpolate: false,
      intent: .defaultIntent)!
  }
}

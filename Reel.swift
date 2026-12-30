import AppKit

// The character's film. Orbit works out a few seconds ahead what happens in the strip, and hands it
// to Core Animation as one picture sheet and a handful of keyframes. The system plays them, so Orbit
// sleeps until something has to be decided.

// Every picture that can appear, on one common canvas with one common ground.
enum Cell: Hashable {
  case he(Who, PipPose, Bool)
  case nyx(NyxPose, Bool)
  case door(Int, Int, Bool)
  case fire(CampArt.Fire, Int)
  case grub(GrubArt.Look, Bool)
  case hold(Int, Bool)
  case reach(Int)
  case dust(Int)
  case comet(Bool)
  case pot(FireArt.Pot, Bool)
  case note(Int)
  case toy(Romp.Toy, Bool)
  case left(FireArt.Left, Bool)
  static let width = 48
  static let height = 40
  // Rows down to the ground. The rest is only for looking out below the strip.
  static let ground = 26
  // Where the layers are held.
  static let middle = 18
  // What it looks like, how wide that is, and where its top left goes.
  var drawing: (dots: [Character?], colors: [Character: UInt32], width: Int, x: Int, y: Int, flipped: Bool) {
    switch self {
    case .he(let who, let pose, let left): return (who.dots(pose), who.colors, PipArt.width, 8, 0, left)
    case .nyx(let pose, let left): return (NyxArt(pose).dots, NyxArt.colors, NyxArt.width, 7, Self.ground - NyxArt.ground, left)
    case .door(let step, let flame, let left): return (DoorArt.dots(step, flame), DoorArt.colors, DoorArt.width, 24 - DoorArt.width / 2, 0, left)
    case .fire(let f, let n): return (CampArt.fire(f, n), CampArt.colors, CampArt.width, 24 - CampArt.width / 2, Self.ground - CampArt.height, false)
    case .grub(let look, let left): return (GrubArt.dots(look), GrubArt.colors, GrubArt.width, 0, 0, left)
    case .hold(let n, let left): return (GrubArt.hold(n), GrubArt.colors, GrubArt.width, 0, 0, left)
    case .reach(let n): return (GrubArt.reach(n), GrubArt.colors, GrubArt.width, 0, 0, false)
    case .dust(let n): return (GrubArt.dust(n), GrubArt.colors, GrubArt.width, 0, 0, false)
    case .pot(let p, let left): return (FireArt.pot(p), FireArt.colors, FireArt.width, 24 - FireArt.width / 2, Self.ground - FireArt.height, left)
    case .note(let n): return (FireArt.note(n), FireArt.colors, FireArt.noteWidth, 24 - FireArt.noteWidth / 2, 4, false)
    case .toy(let t, let left):
      let s = RompArt.size(t)
      return (RompArt.dots(t), RompArt.colors, s.width, 24 - s.width / 2, Self.ground - s.height, left)
    case .left(let l, let left): return (FireArt.left(l), FireArt.leftColors, FireArt.leftWidth, 24 - FireArt.leftWidth / 2, Self.ground - 10, left)
    case .comet(let left): return (Sky.comet, Sky.colors, Sky.tail, 24 - Sky.tail / 2, 0, left)
    }
  }
}

// One big image that grows by whole batches and stays with the system.
final class Sheet {
  static let columns = 24
  static let rows = 28
  private var data = [UInt8](repeating: 0, count: columns * Cell.width * rows * Cell.height * 4)
  private(set) var places = [Cell: Int]()
  private(set) var image: CGImage?
  // How often a new image had to be made. For tests.
  private(set) var uploads = 0
  func add(_ cells: Set<Cell>) {
    let new = cells.filter { places[$0] == nil }
    guard !new.isEmpty else { return }
    if places.count + new.count > Self.columns * Self.rows {
      // Full, which takes several characters. Start over with what is on screen.
      places = [:]
      data = [UInt8](repeating: 0, count: data.count)
      cells.forEach(draw)
    } else {
      new.forEach(draw)
    }
    uploads += 1
    image = CGImage(
      width: Self.columns * Cell.width, height: Self.rows * Cell.height, bitsPerComponent: 8, bitsPerPixel: 32,
      bytesPerRow: Self.columns * Cell.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
      bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
      provider: CGDataProvider(data: Data(data) as CFData)!, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
  }
  private func draw(_ c: Cell) {
    let place = places.count
    places[c] = place
    let d = c.drawing
    let left = place % Self.columns * Cell.width + d.x, top = place / Self.columns * Cell.height + d.y
    for (i, dot) in d.dots.enumerated() {
      guard let dot, let v = d.colors[dot] else { continue }
      let x = i % d.width
      let at = ((top + i / d.width) * Self.columns * Cell.width + left + (d.flipped ? d.width - 1 - x : x)) * 4
      data[at] = UInt8(v >> 16 & 255)
      data[at + 1] = UInt8(v >> 8 & 255)
      data[at + 2] = UInt8(v & 255)
      data[at + 3] = 255
    }
  }
  // In the layer's own units, counted from the bottom as Core Animation does on the Mac.
  func rect(_ c: Cell) -> CGRect {
    let p = places[c] ?? 0
    let w = 1 / CGFloat(Self.columns), h = 1 / CGFloat(Self.rows)
    return CGRect(x: CGFloat(p % Self.columns) * w, y: 1 - CGFloat(p / Self.columns + 1) * h, width: w, height: h)
  }
}

// One thing at one moment. `x` is its middle on the screen, in points.
struct Shot: Equatable {
  var cell: Cell
  var x: CGFloat
  var alpha = 1.0
  // Off the ground, in points.
  var up = 0.0
}
struct Moment: Equatable {
  // From the back to the front.
  enum Slot: Int, CaseIterable { case comet, door, fire, relic, pot, grub, nyx, he, toy, arm, dust, note }
  var shots = [Shot?](repeating: nil, count: Slot.allCases.count)
  subscript(_ s: Slot) -> Shot? {
    get { shots[s.rawValue] }
    set { shots[s.rawValue] = newValue }
  }
  // In front of the island and Home, as while he jumps aside.
  var front = false
  var speaking = false
  // The gate's side and edge while Grub is out. Nobody shows on the island itself.
  var tube: Tube?
  var sky: Sky?
  // Reduce Motion.
  var still = false
  struct Tube: Equatable {
    var left: Bool
    var edge: CGFloat
  }
  var empty: Bool { shots.allSatisfy { $0 == nil || $0!.alpha == 0 } }
}

// Turns moments at even steps into as few keyframes as possible.
enum Cut {
  struct Line: Equatable {
    var times = [Double]()
    var values = [CGFloat]()
  }
  // Straight pieces, with a sudden change wherever `jumps` says so.
  static func line(_ v: [CGFloat], jumps: Set<Int> = []) -> Line {
    guard v.count > 1 else { return Line(times: [0], values: v) }
    let end = Double(v.count - 1)
    var points = [(Double, CGFloat)]()
    for i in v.indices {
      if i > 0, jumps.contains(i) { points.append((Double(i), v[i - 1])) }
      points.append((Double(i), v[i]))
    }
    var out = [points[0]]
    for i in 1..<points.count {
      let p = points[i]
      if i + 1 < points.count {
        let a = out.last!, b = points[i + 1]
        // On the way from the last kept point to the next one: not needed.
        if a.0 < p.0, p.0 < b.0, abs(a.1 + (b.1 - a.1) * CGFloat((p.0 - a.0) / (b.0 - a.0)) - p.1) < 0.02 { continue }
      }
      out.append(p)
    }
    return Line(times: out.map { $0.0 / end }, values: out.map(\.1))
  }
  // Holds each value until the next one. Core Animation wants one more time than values.
  static func steps<T: Equatable>(_ v: [T]) -> (times: [Double], values: [T]) {
    var times = [0.0], values = [v[0]]
    for i in v.indices.dropFirst() where v[i] != values.last! {
      times.append(Double(i) / Double(max(1, v.count - 1)))
      values.append(v[i])
    }
    // The last moment only marks the end.
    if times.count > 1, times.last! >= 1 {
      times.removeLast()
      values.removeLast()
    }
    return (times + [1], values)
  }
}

// The one window all of it happens in: as wide as the screen, and clicks go through it.
final class StripKeeper {
  private(set) var window: PipKeeper.Window?
  let sheet = Sheet()
  private let actors = Moment.Slot.allCases.map { _ in CALayer() }
  // Grub comes out of the gate, so what is still inside is cut off at the edge of this.
  private let stage = CALayer()
  let sky = SkyKeeper()
  // Keyframes handed over the last time. For tests.
  private(set) var keys = 0
  private(set) var plays = 0

  private func make() -> PipKeeper.Window {
    let w = PipKeeper.Window.make()
    let v = NSView()
    v.wantsLayer = true
    v.setAccessibilityElement(false)
    w.contentView = v
    v.layer?.addSublayer(sky.layer)
    v.layer?.addSublayer(stage)
    for s in Moment.Slot.allCases {
      let l = actors[s.rawValue]
      l.magnificationFilter = .nearest
      l.minificationFilter = .nearest
      l.anchorPoint = CGPoint(x: 0.5, y: 1 - CGFloat(Cell.middle) / CGFloat(Cell.height))
      l.isHidden = true
      stage.addSublayer(l)
    }
    window = w
    return w
  }
  // Plays these moments, `step` seconds apart. The first one was `ago` seconds before now.
  func play(_ film: [Moment], step: Double, ago: Double, size: CGFloat, screen: NSScreen, top: CGFloat, saving: Bool = false) {
    guard let first = film.first else { return hide() }
    let w = window ?? make()
    let below = CGFloat(Cell.height - Cell.ground) * size
    let f = screen.frame
    let frame = NSRect(x: f.minX, y: f.maxY - top + 1 - below, width: f.width, height: top - 1 + below)
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    if w.frame != frame { w.setFrame(frame, display: false) }
    let level = first.front ? PipKeeper.front : PipKeeper.level
    if w.level != level { w.level = level }
    var cells = Set<Cell>()
    for m in film { for s in m.shots { if let s { cells.insert(s.cell) } } }
    let old = sheet.uploads
    sheet.add(cells)
    var box = CGRect(origin: .zero, size: frame.size)
    let t = film.lazy.compactMap(\.tube).last
    if let t {
      let edge = t.edge - f.minX
      box = t.left ? CGRect(x: 0, y: 0, width: edge - size, height: frame.height) : CGRect(x: edge + size, y: 0, width: frame.width - edge - size, height: frame.height)
    }
    stage.masksToBounds = t != nil
    // The same numbers count inside and outside.
    if stage.frame != box { stage.frame = box }
    if stage.bounds != box { stage.bounds = box }
    sky.show(first.sky, size: size, screen: f, top: top, height: frame.height, still: saving || first.still)
    let begin = CACurrentMediaTime() - ago
    let length = Double(film.count - 1) * step
    keys = 0
    plays += 1
    for s in Moment.Slot.allCases {
      let l = actors[s.rawValue]
      let shots = film.map { $0[s] }
      guard shots.contains(where: { $0 != nil && $0!.alpha > 0 }) else {
        if !l.isHidden {
          l.isHidden = true
          l.removeAllAnimations()
        }
        continue
      }
      l.isHidden = false
      if old != sheet.uploads || l.contents == nil { l.contents = sheet.image }
      let box = CGSize(width: CGFloat(Cell.width) * size, height: CGFloat(Cell.height) * size)
      if l.bounds.size != box {
        l.bounds.size = box
        l.contentsScale = screen.backingScaleFactor
      }
      act(l, shots, begin: begin, length: length, left: f.minX, dot: 1 / screen.backingScaleFactor, size: size, most: saving ? 24 : t != nil ? 60 : 30)
    }
    CATransaction.commit()
    if !w.isVisible {
      w.alphaValue = left ? 0 : 1
      w.orderFrontRegardless()
    }
    if left {
      left = false
      turn(w, 1, Self.back)
    }
  }
  // Fades everything out, and stops it once nobody sees it. The next play fades it in again. The empty
  // window stays, because macOS may not show it everywhere again once it was gone.
  static let gone = 0.25, back = 0.5
  private(set) var left = false
  func leave() {
    guard !left, let w = window, w.isVisible else { return left = true }
    left = true
    turn(w, 0, Self.gone) { [weak self] in if self?.left == true { self?.clear() } }
  }
  private func turn(_ w: NSWindow, _ to: CGFloat, _ time: Double, _ done: @escaping () -> Void = {}) {
    NSAnimationContext.runAnimationGroup({ c in
      c.duration = time
      w.animator().alphaValue = to
    }, completionHandler: done)
  }
  private func act(_ l: CALayer, _ given: [Shot?], begin: Double, length: Double, left: CGFloat, dot: CGFloat, size: CGFloat, most: Float) {
    // While it is gone it keeps its last look, and is invisible.
    var shots = [Shot](), known = given.first { $0 != nil }!!, jumps = Set<Int>()
    for (i, s) in given.enumerated() {
      if var s {
        if i > 0, given[i - 1] == nil || abs(s.x - given[i - 1]!.x) > 40 * size { jumps.insert(i) }
        s.x = ((s.x - left) / dot).rounded() * dot
        known = s
        shots.append(s)
      } else {
        if i > 0, given[i - 1] != nil { jumps.insert(i) }
        known.alpha = 0
        shots.append(known)
      }
    }
    let level = CGFloat(Cell.height - Cell.middle) * size
    func move(_ path: String, _ v: [CGFloat], rate: Float) {
      l.setValue(v.last!, forKeyPath: path)
      let line = Cut.line(v, jumps: jumps)
      guard Set(line.values).count > 1 else { return l.removeAnimation(forKey: path) }
      let a = CAKeyframeAnimation(keyPath: path)
      a.values = line.values
      a.keyTimes = line.times.map { NSNumber(value: $0) }
      a.calculationMode = .linear
      add(a, path, rate)
    }
    func add(_ a: CAKeyframeAnimation, _ key: String, _ rate: Float) {
      a.beginTime = l.convertTime(begin, from: nil)
      a.duration = max(0.001, length)
      a.fillMode = .both
      a.isRemovedOnCompletion = false
      a.preferredFrameRateRange = CAFrameRateRange(minimum: min(10, rate), maximum: max(30, rate), preferred: rate)
      keys += a.values?.count ?? 0
      l.add(a, forKey: key)
    }
    // Points a second at the fastest place. Slow walks need fewer pictures than runs.
    let fast = zip(shots, shots.dropFirst()).enumerated().filter { !jumps.contains($0.offset + 1) }
      .map { abs($0.element.1.x - $0.element.0.x) }.max() ?? 0
    move("position.x", shots.map(\.x), rate: Double(fast) / (length / Double(max(1, shots.count - 1))) > 40 ? most : min(most, 30))
    move("position.y", shots.map { level + CGFloat($0.up) }, rate: most)
    move("opacity", shots.map { CGFloat($0.alpha) }, rate: 30)
    do {
      let path = "contentsRect", values = shots.map { NSValue(rect: sheet.rect($0.cell)) }
      l.setValue(values.last!, forKeyPath: path)
      let s = Cut.steps(values)
      guard s.values.count > 1 else {
        l.removeAnimation(forKey: path)
        return
      }
      let a = CAKeyframeAnimation(keyPath: path)
      a.values = s.values
      a.keyTimes = s.times.map { NSNumber(value: $0) }
      a.calculationMode = .discrete
      add(a, path, 15)
    }
  }
  func hide() {
    guard window?.isVisible == true else { return }
    window?.orderOut(nil)
    clear()
  }
  private func clear() {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    defer { CATransaction.commit() }
    sky.clear()
    for l in actors {
      l.removeAllAnimations()
      l.isHidden = true
    }
  }
}

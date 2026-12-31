import AppKit

// Picking him or his panther up with the pointer. A small window takes the click, and it is only there
// while the pointer is on one of their own pixels. Everywhere else clicks reach the menu bar and apps.
enum Held: Equatable { case he, she, mate(Who) }

// How cross someone gets while held. Being carried around annoys far more slowly than being pressed.
struct Temper {
  static let steps = [1.0, 2.5, 4.0]
  private(set) var sum = 0.0
  var level: Int { Self.steps.filter { sum >= $0 }.count }
  mutating func add(_ dt: Double, moving: Bool) { sum += moving ? dt * 0.2 : dt }
}

final class CarryKeeper {
  // The closed hand's window takes the press, and gets everything until the button is up.
  private final class Pad: NSView {
    unowned let keeper: CarryKeeper
    let hand = CALayer()
    init(_ k: CarryKeeper) {
      keeper = k
      super.init(frame: .zero)
      wantsLayer = true
      layer?.backgroundColor = CGColor(gray: 0, alpha: 0.01)
      layer?.addSublayer(hand)
      setAccessibilityElement(false)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func updateTrackingAreas() {
      super.updateTrackingAreas()
      trackingAreas.forEach(removeTrackingArea)
      addTrackingArea(NSTrackingArea(rect: .zero, options: [.activeAlways, .inVisibleRect, .cursorUpdate, .mouseEnteredAndExited], owner: self))
    }
    override func cursorUpdate(with event: NSEvent) { keeper.cursor() }
    override func mouseEntered(with event: NSEvent) { keeper.cursor() }
    override func mouseDown(with event: NSEvent) { keeper.press(ProcessInfo.processInfo.systemUptime, NSEvent.mouseLocation) }
    override func mouseUp(with event: NSEvent) { keeper.move(ProcessInfo.processInfo.systemUptime, NSEvent.mouseLocation, down: false) }
  }
  private struct Press {
    var who: Held
    var start: CGPoint
    var began: Double
    var last: CGPoint
    var at: Double
    // From the pointer to where he is held, when he left the ground.
    var off = CGPoint.zero
    var lifted: Double?
    var temper = Temper()
    var speed = CGPoint.zero
    var angle = 0.0
    var spin = 0.0
    var looked = 0.0
  }
  private struct Flight {
    var who: Held
    var from: CGPoint
    var began: Double
    // How far down he falls before he comes back up. nil when he is let go in the strip.
    var low: CGFloat?
    var bounce = false
    var level: Int
    var angle: Double
    var length: Double { low == nil ? (bounce ? 0.5 : 0.28) : 1.0 }
  }
  static let near = 44.0
  // Pixels around him that still count.
  static let margin = 1
  unowned let pip: PipKeeper
  init(_ p: PipKeeper) { pip = p }
  private(set) var pad: PipKeeper.Window?
  private(set) var window: PipKeeper.Window?
  private let body = CALayer(), fist = CALayer()
  private var press: Press?
  private var flight: Flight?
  private var timer: Timer?
  // Tests move time on their own.
  var alone = false
  private var pictures = [Cell: CGImage]()

  var holding: Bool { press != nil }
  var busy: Bool { press != nil || flight != nil }
  // The pointer is on someone.
  var over: Bool { pad?.isVisible == true }
  var level: Int { press?.temper.level ?? flight?.level ?? 0 }
  var held: Held? { press?.lifted != nil ? press?.who : flight?.who }
  private var on: Bool { host.m.flag("Pick up") }

  // MARK: The pointer near them
  func touch(_ now: Double, _ p: CGPoint) {
    guard !busy else { return }
    guard on, hit(now, p) != nil else {
      if over { pad?.orderOut(nil); NSCursor.arrow.set() }
      return
    }
    let w = pad ?? {
      let w = PipKeeper.Window.make(clicks: true)
      w.contentView = Pad(self)
      pad = w
      return w
    }()
    let half = Self.near / 2
    if !w.isVisible || hypot(w.frame.midX - p.x, w.frame.midY - p.y) > 0.6 {
      w.setFrame(NSRect(x: p.x - half, y: p.y - half, width: 2 * half, height: 2 * half), display: false)
    }
    if !w.isVisible {
      w.alphaValue = 1
      w.orderFrontRegardless()
      cursor()
      host.attend()
    }
  }
  // macOS shows another app's pointer while that app is in front, so the hand is also drawn beside it.
  func cursor() {
    let c = holding ? NSCursor.closedHand : .openHand
    c.set()
    guard let pad = pad?.contentView as? Pad else { return }
    Self.show(c, on: pad.hand, at: CGPoint(x: Self.near / 2 + 9, y: Self.near / 2 - 9))
  }
  private static func show(_ c: NSCursor, on l: CALayer, at p: CGPoint) {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    l.contentsScale = 2
    l.contents = c.image.layerContents(forContentsScale: 2)
    l.bounds.size = CGSize(width: 20, height: 20)
    l.contentsGravity = .resizeAspect
    l.position = p
    CATransaction.commit()
  }
  // Who has a pixel right there.
  func hit(_ now: Double, _ p: CGPoint) -> Held? {
    guard pip.visible, pip.trip == nil, pip.away == false, let screen = pip.stage, let (m, he, she) = pip.present(now) else { return nil }
    let ground = screen.frame.maxY - pip.top + 1, size = pip.size
    func on(_ s: Shot?) -> Bool {
      guard let s, s.alpha == 1 else { return false }
      let c = Int((Double(p.x - s.x) / Double(size) + Double(Cell.width) / 2).rounded(.down))
      let r = Int((Double(Cell.ground) - Double(p.y - ground - s.up) / Double(size)).rounded(.down))
      guard (0..<Cell.width).contains(c), (0..<Cell.height).contains(r) else { return false }
      let d = s.cell.drawing, rows = d.dots.count / d.width
      for y in r - Self.margin...r + Self.margin { for x in c - Self.margin...c + Self.margin {
        let (i, j) = (d.flipped ? d.width - 1 - (x - d.x) : x - d.x, y - d.y)
        if (0..<d.width).contains(i), (0..<rows).contains(j), d.dots[j * d.width + i] != nil { return true }
      } }
      return false
    }
    if ![.hop, .fadeIn, .fadeOut, .gone, .enter, .inside, .leave, .held].contains(he), on(m[.he]) { return .he }
    for (b, slot) in zip(pip.mates, Moment.others) where ![.hop, .fadeIn, .fadeOut, .gone, .enter, .inside, .leave, .held].contains(b.act) && !b.farewell && on(m[slot]) { return .mate(b.who) }
    if ![.hop, .fadeIn, .fadeOut, .gone, .enter, .inside, .leave, .held].contains(she), on(m[.nyx]) { return .she }
    return nil
  }

  // MARK: Held
  func press(_ now: Double, _ p: CGPoint) {
    guard !busy, on, let who = hit(now, p) else { return }
    pip.reach(now)
    if who == .she { pip.she.seize() } else { pip[who].seize() }
    press = Press(who: who, start: p, began: now, last: p, at: now)
    pip.look(at: now)
    // While he only stands there the pointer keeps its window. In the air the hand is drawn with him.
    cursor()
    run()
  }
  private func run() {
    guard !alone, timer == nil else { return }
    let t = Timer(timeInterval: 1 / 60, repeats: true) { [weak self] _ in
      self?.move(ProcessInfo.processInfo.systemUptime, NSEvent.mouseLocation, down: NSEvent.pressedMouseButtons & 1 != 0)
    }
    timer = t
    RunLoop.main.add(t, forMode: .common)
  }
  private func rest() {
    press = nil
    flight = nil
    timer?.invalidate()
    timer = nil
    window?.orderOut(nil)
    pad?.orderOut(nil)
    pictures = [:]
    pip.carried = nil
    pip.look(at: ProcessInfo.processInfo.systemUptime)
    NSCursor.arrow.set()
  }
  // Is he still in the hand? Home may have pushed him aside, or he was sent away.
  private func mine(_ who: Held) -> Bool {
    let up = held != nil
    return who == .she ? pip.she.act == (up ? .held : .gripped) : pip[who].act == (up ? .held : .gripped)
  }
  func move(_ now: Double, _ p: CGPoint, down: Bool) {
    if flight != nil { return fly(now) }
    guard var h = press else { return }
    guard on, mine(h.who), pip.stage != nil, !pip.dark else { return cancel() }
    let dt = min(0.1, now - h.at)
    guard dt > 0.001 || !down else { return }
    if dt > 0 {
      let v = CGPoint(x: (p.x - h.last.x) / dt, y: (p.y - h.last.y) / dt)
      h.speed = CGPoint(x: h.speed.x * 0.7 + v.x * 0.3, y: h.speed.y * 0.7 + v.y * 0.3)
      let before = h.temper.level
      h.temper.add(dt, moving: hypot(h.speed.x, h.speed.y) > 25)
      if h.temper.level != before { h.who == .she ? (pip.she.anger = h.temper.level) : (pip[h.who].anger = h.temper.level) }
      // He swings behind the hand and settles.
      if host.calm { h.angle = 0 } else {
        let goal = max(-0.9, min(0.9, -Double(h.speed.x) * 0.0011))
        h.spin += ((goal - h.angle) * 90 - h.spin * 7) * dt
        h.angle += h.spin * dt
      }
    }
    h.last = p
    h.at = now
    if h.lifted == nil, hypot(p.x - h.start.x, p.y - h.start.y) > 4 {
      h.off = CGPoint(x: place(h.who).x - p.x, y: place(h.who).y - p.y)
      h.lifted = now
      pad?.alphaValue = 0
      if h.who == .she { pip.she.lift() } else { pip[h.who].lift() }
    }
    press = h
    if let up = h.lifted {
      let k = max(0, 1 - (now - up) / 0.15)
      draw(h.who, inside(CGPoint(x: p.x + h.off.x * k, y: p.y + h.off.y * k)), h.angle, now - up, h.temper.level, moving: true)
      follow(p.x)
    }
    if now - h.looked > 0.1 {
      press?.looked = now
      pip.tick(now, pointer: p)
    }
    if !down { release(now, p) }
  }
  private func follow(_ x: CGFloat) {
    let to = (x / 24).rounded() * 24
    if pip.carried != to { pip.carried = to }
  }
  private func inside(_ p: CGPoint) -> CGPoint {
    let f = pip.stage!.frame
    return CGPoint(x: min(f.maxX - 8, max(f.minX + 8, p.x)), y: min(f.maxY - 2, max(f.minY + 24, p.y)))
  }
  private func release(_ now: Double, _ p: CGPoint) {
    guard let h = press else { return }
    guard h.lifted != nil else {
      if h.who == .she { pip.she.release() } else { pip[h.who].release() }
      return rest()
    }
    let f = pip.stage!.frame, at = inside(p)
    var g = Flight(who: h.who, from: at, began: now, level: h.temper.level, angle: h.angle)
    if at.y < f.maxY - pip.top - 26 * pip.size { g.low = max(f.minY + 24, at.y - 44) }
    g.bounce = pip.world.solid.contains(at.x)
    press = nil
    flight = g
    NSCursor.arrow.set()
    pad?.orderOut(nil)
    fly(now)
  }
  // Where he is held when he stands at his place in the strip.
  private func place(_ who: Held) -> CGPoint {
    let (x, left) = who == .she ? (pip.she.x ?? 0, pip.she.left) : (pip[who].x ?? 0, pip[who].left)
    return stand(who, x, left)
  }
  private func stand(_ who: Held, _ x: CGFloat, _ left: Bool) -> CGPoint {
    let g = Self.grip(who, pip.name(who)), side = (CGFloat(g.x) + 0.5 - CGFloat(g.width) / 2) * pip.size
    return CGPoint(x: x + (left ? -side : side), y: pip.stage!.frame.maxY - pip.top + 1 + (CGFloat(g.ground) - 0.5 - CGFloat(g.y)) * pip.size)
  }
  // The pixel the hand holds: the wrap, the hood, the scarf, and the scruff of her neck.
  static func grip(_ h: Held, _ who: Who) -> (x: Int, y: Int, width: Int, height: Int, ground: Int) {
    if h == .she { return (16, 5, NyxArt.width, NyxArt.height, NyxArt.ground) }
    switch who {
    case .corin: return (12, 15, PipArt.width, PipArt.height, 26)
    case .rook: return (14, 9, PipArt.width, PipArt.height, 26)
    case .pip: return (13, 18, PipArt.width, PipArt.height, 26)
    }
  }
  // The nearest free place to where he was let go.
  private func goal(_ g: Flight) -> CGFloat? {
    if g.who == .she { return pip.spot(she: g.from.x) }
    return pip.spot(g.who, g.from.x)
  }
  private func fly(_ now: Double) {
    guard let g = flight else { return }
    guard on, mine(g.who), let screen = pip.stage, !pip.dark else { return cancel() }
    let to = goal(g)
    let t = now - g.began
    let left = (to ?? g.from.x) < g.from.x
    if t >= g.length || host.calm && t >= 0.25 { return land(g, to, left) }
    pip.tick(now, pointer: CGPoint(x: g.from.x, y: screen.frame.minY))
    guard flight != nil else { return }
    let end = stand(g.who, to ?? g.from.x, left)
    var at = end
    func mix(_ a: CGFloat, _ b: CGFloat, _ k: Double) -> CGFloat { a + (b - a) * CGFloat(k) }
    if host.calm {
      let k = t / 0.25
      at = CGPoint(x: mix(g.from.x, end.x, k), y: mix(g.from.y, end.y, k))
    } else if let low = g.low {
      let fall = 0.24
      if t < fall {
        at = CGPoint(x: g.from.x, y: mix(g.from.y, low, pow(t / fall, 2)))
      } else {
        let k = (t - fall) / (g.length - fall), ease = 1 - pow(1 - k, 2)
        at = CGPoint(x: mix(g.from.x, end.x, k), y: mix(low, end.y, ease))
      }
    } else {
      let k = t / g.length
      at = CGPoint(x: mix(g.from.x, end.x, k), y: mix(g.from.y, end.y, k) - CGFloat(sin(k * .pi)) * (g.bounce ? 30 : 5))
    }
    draw(g.who, at, g.angle * max(0, 1 - t / 0.2), t, g.level, moving: false, left: left)
    window?.alphaValue = to == nil ? max(0, 1 - t / 0.3) : 1
  }
  private func land(_ g: Flight, _ to: CGFloat?, _ left: Bool) {
    if g.who != .she {
      pip[g.who].land(to ?? g.from.x, left: left, room: to != nil, calm: host.calm)
    } else {
      pip.she.land(to, left: left)
    }
    rest()
  }
  // Stops at once and puts them down. Nobody stays in the air, whatever happens.
  func cancel() {
    guard let who = press?.who ?? flight?.who else { return }
    if mine(who) {
      if held != nil {
        let x = flight?.from.x ?? press!.last.x
        let g = Flight(who: who, from: CGPoint(x: x, y: 0), began: 0, level: 0, angle: 0)
        let to = goal(g)
        if who != .she { pip[who].land(to ?? x, left: false, room: to != nil, calm: host.calm) } else { pip.she.land(to, left: false) }
      } else if who != .she { pip[who].release() } else { pip.she.release() }
    }
    rest()
  }

  // MARK: Pictures
  static func cell(_ h: Held, _ who: Who, _ level: Int, _ t: Double, calm: Bool, moving: Bool, left: Bool) -> Cell {
    if h == .she {
      var p = NyxPose()
      p.body = moving ? .hang(calm ? 0 : Int(t / (level > 2 ? 0.12 : 0.6)) % 2) : .leap
      p.cross = level
      p.roar = level > 1 && moving
      return .nyx(p, left)
    }
    var p = PipPose.dangling(level, t, calm: calm)
    if !moving { p.legs = .tuck; p.mouth = false }
    return .he(who, p, left)
  }
  private func draw(_ h: Held, _ at: CGPoint, _ angle: Double, _ t: Double, _ level: Int, moving: Bool, left: Bool = false) {
    let size = pip.size, side = 110 * size
    let w = window ?? {
      let w = PipKeeper.Window.make()
      w.level = PipKeeper.front
      let v = NSView()
      v.wantsLayer = true
      v.setAccessibilityElement(false)
      body.magnificationFilter = .nearest
      v.layer?.addSublayer(body)
      v.layer?.addSublayer(fist)
      w.contentView = v
      window = w
      return w
    }()
    let c = Self.cell(h, pip.name(h), level, t, calm: host.calm, moving: moving, left: left)
    let g = Self.grip(h, pip.name(h))
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    let d = c.drawing
    let image = pictures[c] ?? PixelArt.image(d.dots, d.colors, width: d.width, flipped: d.flipped)
    pictures[c] = image
    body.contents = image
    body.bounds = CGRect(x: 0, y: 0, width: CGFloat(g.width) * size, height: CGFloat(g.height) * size)
    let x = (CGFloat(g.x) + 0.5) / CGFloat(g.width)
    body.anchorPoint = CGPoint(x: left ? 1 - x : x, y: 1 - (CGFloat(g.y) + 0.5) / CGFloat(g.height))
    body.position = CGPoint(x: side / 2, y: side / 2)
    fist.isHidden = !moving
    if moving, fist.contents == nil { Self.show(.closedHand, on: fist, at: CGPoint(x: side / 2 + 9, y: side / 2 - 9)) }
    body.setAffineTransform(CGAffineTransform(rotationAngle: angle))
    CATransaction.commit()
    let frame = NSRect(x: (at.x - side / 2).rounded(), y: (at.y - side / 2).rounded(), width: side, height: side)
    w.frame.size == frame.size ? w.setFrameOrigin(frame.origin) : w.setFrame(frame, display: false)
    if !w.isVisible {
      w.alphaValue = 1
      w.orderFrontRegardless()
    }
  }
}

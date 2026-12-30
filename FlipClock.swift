import SwiftUI

// A flip clock, drawn for Orbit: square tiles with two condensed digits each, one for the hours, one
// for the minutes and one for the seconds. Core Animation folds them, so a second costs one hand-over.

// Hours only where they are needed, or always.
func flipText(_ seconds: Int, hours: Bool = false) -> String {
  let s = max(0, seconds)
  let rest = String(format: "%02d:%02d", s / 60 % 60, s % 60)
  return hours || s >= 3600 ? String(format: "%02d:", s / 3600) + rest : rest
}
func flipText(_ date: Date, twelve: Bool, _ calendar: Calendar = .autoupdatingCurrent) -> String {
  let c = calendar.dateComponents([.hour, .minute, .second], from: date)
  let h = c.hour ?? 0
  return String(format: "%02d:%02d:%02d", twelve ? (h + 11) % 12 + 1 : h, c.minute ?? 0, c.second ?? 0)
}

struct FlipSize: Hashable {
  // One tile. Everything else follows from it.
  var tile: CGFloat
  static let large = FlipSize(tile: 104)
  // Where the page is narrow.
  static let medium = FlipSize(tile: 78)
  static let small = FlipSize(tile: 20)
  var gap: CGFloat { max(2, (tile * 0.09).rounded()) }
  var corner: CGFloat { tile * 0.13 }
  func size(_ text: String) -> CGSize {
    let n = CGFloat(text.split(separator: ":").count)
    return CGSize(width: tile * n + gap * max(0, n - 1), height: tile)
  }
}

// The tiles of one size and colour. Each is drawn once.
enum FlipArt {
  private struct Key: Hashable {
    let text: String
    let size: FlipSize
    let scale: CGFloat
    let color: NSColor
  }
  private static var cards = [Key: CGImage]()
  static func card(_ text: String, _ size: FlipSize, _ scale: CGFloat, _ color: NSColor) -> CGImage {
    let key = Key(text: text, size: size, scale: scale, color: color)
    if let c = cards[key] { return c }
    if cards.count > 90 { cards = [:] }
    let side = size.tile, w = Int((side * scale).rounded()), h = w
    let ctx = CGContext(
      data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.scaleBy(x: scale, y: scale)
    let box = CGRect(origin: .zero, size: CGSize(width: side, height: side))
    ctx.addPath(CGPath(roundedRect: box, cornerWidth: size.corner, cornerHeight: size.corner, transform: nil))
    ctx.clip()
    // Each half is lit a little from above.
    func grey(_ v: CGFloat) -> CGColor { CGColor(srgbRed: v, green: v, blue: v * 1.03, alpha: 1) }
    for (low, tones) in [(side / 2, [grey(0.17), grey(0.145)]), (0, [grey(0.19), grey(0.15)])] {
      ctx.saveGState()
      ctx.clip(to: CGRect(x: 0, y: low, width: side, height: side / 2))
      ctx.drawLinearGradient(
        CGGradient(colorsSpace: nil, colors: tones as CFArray, locations: [0, 1])!, start: CGPoint(x: 0, y: low + side / 2),
        end: CGPoint(x: 0, y: low), options: [])
      ctx.restoreGState()
    }
    // As tall as it gets, unless two wide digits need more room.
    func line(_ points: CGFloat) -> (CTLine, NSFont, CGFloat) {
      let font = NSFont.systemFont(ofSize: points, weight: .bold, width: .condensed)
      let l = CTLineCreateWithAttributedString(
        NSAttributedString(string: text, attributes: [.font: font.digits, .foregroundColor: color.usingColorSpace(.sRGB) ?? .white, .kern: -points * 0.015]))
      return (l, font, CTLineGetTypographicBounds(l, nil, nil, nil))
    }
    var (l, font, wide) = line(side * 1.08)
    if wide > side * 0.88 { (l, font, wide) = line(side * 1.08 * side * 0.88 / wide) }
    ctx.textPosition = CGPoint(x: (side - wide) / 2, y: (side - font.capHeight) / 2)
    CTLineDraw(l, ctx)
    let image = ctx.makeImage()!
    cards[key] = image
    return image
  }
}

private extension NSFont {
  // Every digit equally wide, so nothing jumps.
  var digits: NSFont {
    let d = fontDescriptor.addingAttributes([.featureSettings: [[NSFontDescriptor.FeatureKey.typeIdentifier: kNumberSpacingType, .selectorIdentifier: kMonospacedNumbersSelector]]])
    return NSFont(descriptor: d, size: pointSize) ?? self
  }
}

final class FlipView: NSView {
  static let fold = 0.32
  private final class Card {
    let box = CALayer()
    let top = CALayer(), bottom = CALayer(), falling = CALayer(), landing = CALayer(), line = CALayer()
    var text = ""
  }
  private var cards = [Card]()
  private var text = ""
  private var size = FlipSize.small
  private var color = NSColor.white
  private var scale: CGFloat = 0
  // Hand-overs to Core Animation. For tests.
  private(set) var folds = 0

  override init(frame: NSRect) {
    super.init(frame: frame)
    wantsLayer = true
    layer = CALayer()
    layerContentsRedrawPolicy = .never
  }
  required init?(coder: NSCoder) { nil }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }
  override var intrinsicContentSize: NSSize { size.size(text) }
  override func viewDidChangeBackingProperties() {
    super.viewDidChangeBackingProperties()
    show(text, size, color, still: true)
  }

  func show(_ new: String, _ size: FlipSize, _ color: NSColor, still: Bool = false) {
    let scale = window?.backingScaleFactor ?? NSScreen.screens.first?.backingScaleFactor ?? 2
    let parts = new.split(separator: ":").map(String.init)
    let same = size == self.size && color == self.color && scale == self.scale && parts.count == cards.count
    if same && new == text { return }
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    if !same {
      self.size = size
      self.color = color
      self.scale = scale
      build(parts)
    } else {
      for (c, t) in zip(cards, parts) where c.text != t { turn(c, to: t, still: still || window == nil) }
    }
    text = new
    CATransaction.commit()
    if !same { invalidateIntrinsicContentSize() }
  }
  private func build(_ parts: [String]) {
    layer?.sublayers = nil
    cards = []
    var x: CGFloat = 0
    let side = size.tile, half = side / 2
    for t in parts {
      let c = Card()
      c.box.frame = CGRect(x: x, y: 0, width: side, height: side)
      var depth = CATransform3DIdentity
      depth.m34 = -1 / (side * 5)
      c.box.sublayerTransform = depth
      for (l, upper) in [(c.top, true), (c.bottom, false), (c.falling, true), (c.landing, false)] {
        l.contentsScale = scale
        l.contentsRect = CGRect(x: 0, y: upper ? 0.5 : 0, width: 1, height: 0.5)
        l.anchorPoint = CGPoint(x: 0.5, y: upper ? 0 : 1)
        l.bounds = CGRect(x: 0, y: 0, width: side, height: half)
        l.position = CGPoint(x: half, y: half)
        l.isDoubleSided = false
        c.box.addSublayer(l)
      }
      c.falling.opacity = 0
      c.landing.opacity = 0
      c.line.backgroundColor = CGColor(gray: 0, alpha: side > 40 ? 0.8 : 0.6)
      let thin = max(1 / scale, (side * 0.014 * scale).rounded() / scale)
      c.line.frame = CGRect(x: x, y: half - thin / 2, width: side, height: thin)
      let card = FlipArt.card(t, size, scale, color)
      c.top.contents = card
      c.bottom.contents = card
      c.text = t
      // Outside the box, so that the depth doesn't stretch it.
      layer?.addSublayer(c.box)
      layer?.addSublayer(c.line)
      cards.append(c)
      x += side + size.gap
    }
  }
  private func turn(_ c: Card, to t: String, still: Bool) {
    let old = FlipArt.card(c.text, size, scale, color), new = FlipArt.card(t, size, scale, color)
    c.text = t
    c.top.contents = new
    c.bottom.contents = new
    for l in [c.bottom, c.falling, c.landing] { l.removeAllAnimations() }
    c.falling.opacity = 0
    c.landing.opacity = 0
    guard !still, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, !host.forceCalm else { return }
    folds += 1
    c.falling.contents = old
    c.landing.contents = new
    func add(_ l: CALayer, _ path: String, _ values: [Any], _ times: [NSNumber], _ mode: CAAnimationCalculationMode, _ curves: [CAMediaTimingFunctionName] = []) {
      let a = CAKeyframeAnimation(keyPath: path)
      a.values = values
      a.keyTimes = times
      a.calculationMode = mode
      a.timingFunctions = curves.isEmpty ? nil : curves.map(CAMediaTimingFunction.init(name:))
      a.duration = Self.fold
      l.add(a, forKey: path)
    }
    // The old lower half waits until the new one has landed on it.
    add(c.bottom, "contents", [old, new], [0, 0.97, 1], .discrete)
    add(c.falling, "opacity", [1, 0], [0, 0.5, 1], .discrete)
    add(c.falling, "transform.rotation.x", [0, Double.pi / 2, Double.pi / 2], [0, 0.5, 1], .linear, [.easeIn, .linear])
    add(c.landing, "opacity", [0, 1], [0, 0.5, 1], .discrete)
    add(c.landing, "transform.rotation.x", [-Double.pi / 2, -Double.pi / 2, 0], [0, 0.5, 1], .linear, [.linear, .easeOut])
  }
}

struct FlipClock: NSViewRepresentable {
  let text: String
  let label: String
  var size = FlipSize.small
  var color = Color.white
  init(seconds: Int, size: FlipSize = .small, color: Color = .white) {
    text = flipText(seconds, hours: size != .small)
    label = formatTime(seconds)
    self.size = size
    self.color = color
  }
  init(time: Date, twelve: Bool, size: FlipSize = .large, color: Color = .white) {
    text = flipText(time, twelve: twelve)
    label = clockText(time, twelve)
    self.size = size
    self.color = color
  }
  func makeNSView(context: Context) -> FlipView {
    let v = FlipView(frame: .zero)
    v.setAccessibilityElement(true)
    v.setAccessibilityRole(.staticText)
    return v
  }
  func updateNSView(_ v: FlipView, context: Context) {
    v.show(text, size, NSColor(color))
    v.setAccessibilityLabel(label)
  }
  func sizeThatFits(_ proposal: ProposedViewSize, nsView: FlipView, context: Context) -> CGSize? { size.size(text) }
}
// The big one on its own dark panel, with a line underneath: the date, or what is being timed.
struct FlipPanel<Clock: View>: View {
  let line: String
  @ViewBuilder let clock: Clock
  var body: some View {
    VStack(spacing: 12) {
      clock
      Text(verbatim: line).font(.system(size: 14, weight: .bold)).foregroundStyle(.white).lineLimit(1)
    }
    .padding(.horizontal, 22).padding(.top, 20).padding(.bottom, 13).frame(maxWidth: .infinity)
    .background(Color(white: 0.035), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
  }
}

extension Model {
  // Stopped somewhere in the middle.
  var paused: Bool { !running && (mode == "Stopwatch" ? seconds > 0 : seconds > 0 && seconds < num(mode) * 60) }
  // The small clock at the top left takes the timer out of the closed island.
  var stripTimer: Bool { flag("Strip timer") && PipKeeper.screen != nil }
  var islandTimer: Bool { running && !stripTimer }
  // Until the shown second changes.
  func nextSecond(_ now: Date = Date()) -> Double {
    let t = abs(deadline.timeIntervalSince(now)), part = t - t.rounded(.down)
    return mode == "Stopwatch" ? 1 - part : part
  }
}

// What the public window list says about the menu bar, shared by everyone who has to know.
final class BarReader {
  var list: () -> [[String: Any]] = {
    CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
  }
  private var at = -10.0
  private(set) var bar = PipBar.moving
  // Looks again only if the last look is older than `age` seconds.
  func read(_ now: Double, age: Double, screen: NSScreen, strip: CGFloat) -> PipBar {
    if now - at < age && now >= at { return bar }
    at = now
    let main = NSScreen.screens[0].frame, f = screen.frame
    bar = PipBar.read(
      list(), screen: CGRect(x: f.minX, y: main.maxY - f.maxY, width: f.width, height: f.height), strip: strip, own: getpid())
    return bar
  }
}

// The small clock at the top left of the strip, while a timer runs and nothing else is up there.
final class TimerKeeper {
  static let left: CGFloat = 12
  // The dark panel around the tiles.
  static let rim: CGFloat = 3
  private(set) var window: PipKeeper.Window?
  private(set) var shown = false
  private(set) var view = FlipView(frame: .zero)
  // The part of the strip it needs. Nobody walks there, from a moment before it appears.
  private(set) var span: ClosedRange<CGFloat>?
  private var waited: Double?
  private var again = false
  static let fade = 0.16

  func tick(_ now: Double = ProcessInfo.processInfo.systemUptime, pointer: NSPoint = NSEvent.mouseLocation) {
    let m = host.m
    guard m.stripTimer, m.running || m.paused, let screen = PipKeeper.screen else {
      set(nil)
      return hide()
    }
    let f = screen.frame, top = screen.safeAreaInsets.top
    let tiles = FlipSize.small.size(flipText(m.seconds))
    let size = CGSize(width: tiles.width + 2 * Self.rim, height: tiles.height + 2 * Self.rim)
    set(f.minX + Self.left - 4...f.minX + Self.left + size.width + 4)
    let near = pointer.x >= f.minX && pointer.x <= f.maxX && pointer.y > f.maxY - top - 30 && pointer.y <= f.maxY + 1
    let bar = host.pip.reader.read(now, age: near ? 0.08 : 0.9, screen: screen, strip: top)
    if bar == .moving { later(0.1) }
    let free = bar == .hidden || bar == .moving && shown
    guard free, !host.cinema.closed, !m.expanded, host.motion == nil, !(near && pointer.y >= f.maxY - 3) else { return hide() }
    // Someone still stands there. He is already on his way.
    if !shown, host.pip.covers(span!, now) {
      if waited == nil { waited = now }
      if now - waited! < 3 {
        host.pip.poke()
        return later(0.15)
      }
    }
    waited = nil
    show(size, screen, top)
  }
  private func set(_ new: ClosedRange<CGFloat>?) {
    guard new != span else { return }
    span = new
    host.pip.poke()
  }
  private func later(_ s: Double) {
    guard !again else { return }
    again = true
    DispatchQueue.main.asyncAfter(deadline: .now() + s) { [weak self] in
      self?.again = false
      self?.tick()
    }
  }
  private func show(_ size: CGSize, _ screen: NSScreen, _ top: CGFloat) {
    let m = host.m
    let w = window ?? {
      let w = PipKeeper.Window.make()
      let v = NSView()
      v.wantsLayer = true
      v.layer?.backgroundColor = CGColor(gray: 0.035, alpha: 1)
      v.layer?.cornerRadius = 6
      v.layer?.cornerCurve = .continuous
      v.addSubview(view)
      w.contentView = v
      w.alphaValue = 0
      window = w
      return w
    }()
    let frame = NSRect(x: screen.frame.minX + Self.left, y: (screen.frame.maxY - (top + size.height) / 2).rounded(), width: size.width, height: size.height)
    if w.frame != frame {
      w.setFrame(frame, display: false)
      view.frame = NSRect(origin: .zero, size: size).insetBy(dx: Self.rim, dy: Self.rim)
    }
    view.show(flipText(m.seconds), .small, NSColor(m.timerTint), still: !shown)
    if shown { w.keep() }
    let dim: CGFloat = m.running ? 1 : 0.4
    if view.alphaValue != dim { view.alphaValue = dim }
    if !shown {
      shown = true
      w.orderFrontRegardless()
      turn(w, 1)
    }
  }
  private func hide() {
    waited = nil
    guard shown, let w = window else { return }
    shown = false
    turn(w, 0) { [weak self] in if self?.shown == false { w.orderOut(nil) } }
  }
  private func turn(_ w: NSWindow, _ to: CGFloat, _ done: @escaping () -> Void = {}) {
    NSAnimationContext.runAnimationGroup({ c in
      c.duration = Self.fade
      w.animator().alphaValue = to
    }, completionHandler: done)
  }
}

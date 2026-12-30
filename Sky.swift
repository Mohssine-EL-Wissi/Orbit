import AppKit

// The night over the whole strip: a small moon, stars, and now and then a shooting star. It stays where it
// is, whatever happens in front of it.
struct Sky: Equatable {
  // The free part of the strip and the island, on the screen in points.
  var strip: ClosedRange<CGFloat>
  var solid: ClosedRange<CGFloat>

  struct Star: Equatable {
    // The middle, from the left end of the screen and from the top of the strip.
    var x: CGFloat
    var y: CGFloat
    // Its width in half points, and how bright it is.
    var size: Int
    var light: Double
    var blue: Bool
    // Seconds it takes to go dim and bright again. nil for the ones that shine steadily.
    var beat: Double?
  }
  static let moon = 11
  func shows(_ x: CGFloat, _ half: CGFloat) -> Bool {
    x - half >= strip.lowerBound && x + half <= strip.upperBound && (x + half < solid.lowerBound - 2 || x - half > solid.upperBound + 2)
  }
  // A screen of one width always has the same sky.
  static func stars(_ width: CGFloat, top: CGFloat, size: CGFloat) -> [Star] {
    var seed: UInt64 = 20_261_229
    func next() -> CGFloat {
      seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
      return CGFloat(seed >> 40) / CGFloat(1 << 24)
    }
    var out = [Star](), x: CGFloat = 5, calm: CGFloat = 0
    while true {
      // Close together here, far apart there.
      let r = next()
      x += 5 + 34 * r * r + (next() < 0.12 ? 26 : 0)
      guard x < width - 6 else { return out }
      let y = 3 + (max(12, top - 11) - 3) * next(), kind = next(), light = 0.45 + 0.55 * Double(next()), blue = next() < 0.4
      if abs(x - moonAt(width)) < CGFloat(moon) * size / 2 + 6 { continue }
      let big = kind > 0.9
      var s = Star(x: x, y: y, size: big ? 6 : kind > 0.55 ? 2 : kind > 0.4 ? 3 : 1, light: big ? 1 : light, blue: blue)
      // A few twinkle, never two side by side.
      if s.size >= 2, x - calm > 130 {
        calm = x
        s.beat = 7 + 8 * Double(next())
      }
      out.append(s)
    }
  }
  // Out on the right, where Home leaves it free as well.
  static func moonAt(_ width: CGFloat) -> CGFloat { (width * 0.86).rounded() }
  // One star as rows of half points.
  static func dots(_ s: Star) -> [Character?] {
    let c: Character = s.blue ? "b" : "w"
    guard s.size == 6 else { return Array(repeating: c, count: s.size * s.size) }
    return [
      nil, nil, "b", "b", nil, nil, nil, nil, "b", "b", nil, nil, "b", "b", "w", "w", "b", "b", "b", "b", "w", "w", "b", "b", nil, nil, "b", "b", nil, nil, nil,
      nil, "b", "b", nil, nil,
    ]
  }
  // All steady stars that show, as one picture of half points.
  func image(_ width: CGFloat, left: CGFloat, top: CGFloat, size: CGFloat, still: Bool) -> CGImage {
    let w = Int(width * 2), h = Int(top * 2)
    var data = [UInt8](repeating: 0, count: w * h * 4)
    for s in Self.stars(width, top: top, size: size) where (still || s.beat == nil) && shows(s.x + left, CGFloat(s.size) / 4) {
      let x0 = Int(s.x * 2) - s.size / 2, y0 = Int(s.y * 2) - s.size / 2
      for (i, c) in Self.dots(s).enumerated() {
        let x = x0 + i % s.size, y = y0 + i / s.size
        guard let c, let v = Self.colors[c], (0..<w).contains(x), (0..<h).contains(y) else { continue }
        for (k, shift) in [16, 8, 0].enumerated() { data[(y * w + x) * 4 + k] = UInt8(Double(v >> UInt32(shift) & 255) * s.light) }
        data[(y * w + x) * 4 + 3] = UInt8(255 * s.light)
      }
    }
    return CGImage(
      width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
      bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: CGDataProvider(data: Data(data) as CFData)!, decode: nil,
      shouldInterpolate: false, intent: .defaultIntent)!
  }

  // How far the moon is on its way, from 0 (new) through 0.5 (full) to 1. Counted from a known new
  // moon with the average month, which is right to within about half a day.
  static func phase(_ date: Date) -> Double {
    let new = 947_182_440.0, month = 29.530588853 * 86400
    let p = ((date.timeIntervalSince1970 - new) / month).truncatingRemainder(dividingBy: 1)
    return p < 0 ? p + 1 : p
  }
  // As it looks north of the equator: it grows from the right.
  static func moon(_ phase: Double) -> [Character?] {
    let r = Double(moon) / 2
    var d = [Character?](repeating: nil, count: moon * moon)
    for y in 0..<moon { for x in 0..<moon {
      let dx = (Double(x) + 0.5 - r) / r, dy = (Double(y) + 0.5 - r) / r
      guard dx * dx + dy * dy <= 1.02 else { continue }
      let shade = cos(2 * .pi * phase) * (1 - min(1, dy * dy)).squareRoot()
      let lit = phase < 0.5 ? dx > shade : dx < -shade
      let crater = [31, 32, 42, 73, 84, 50, 61].contains(y * moon + x)
      d[y * moon + x] = lit ? (crater ? "c" : "m") : "n"
    } }
    return d
  }
  static let colors: [Character: UInt32] = ["m": 0xFBF3D4, "c": 0xDCD0A8, "n": 0x2B3042, "w": 0xFFFFFF, "b": 0xBFD0FF, "y": 0xFFE9B0]
  // The head is at the lower left.
  static let tail = 20
  static var comet: [Character?] {
    var d = [Character?](repeating: nil, count: tail * 7)
    for i in 0..<tail where i < 8 || i < 14 && i % 2 == 0 || i % 4 == 0 { d[(6 - i * 6 / (tail - 1)) * tail + i] = i < 3 ? "w" : i < 9 ? "y" : "b" }
    return d
  }
}

// The layers for it, behind everyone else. The steady stars are one picture that costs nothing once it is
// there. The system keeps the slow twinkling of a few going by itself.
final class SkyKeeper {
  let layer = CALayer()
  private(set) var shown: Sky?
  private struct Made: Equatable { var phase: Int, size: CGFloat, still: Bool, screen: NSRect, top: CGFloat, height: CGFloat }
  private var made: Made?
  private var at: Sky?
  private let field = CALayer(), moon = CALayer()
  private(set) var twinkling = [(star: Sky.Star, layer: CALayer)]()
  init() { layer.opacity = 0 }
  // `still` leaves out the twinkling.
  func show(_ sky: Sky?, size: CGFloat, screen: NSRect, top: CGFloat, height: CGFloat, still: Bool, now: Date = Date()) {
    let p = Sky.phase(now)
    if let sky {
      let want = Made(phase: Int(p * 60), size: size, still: still, screen: screen, top: top, height: height)
      if made != want { build(want, p) }
      if made != want || at != sky {
        // The island or the small clock takes some room: what is there hides, and the rest stays as it is.
        field.contents = sky.image(screen.width, left: screen.minX, top: top, size: size, still: still)
        moon.isHidden = !sky.shows(Sky.moonAt(screen.width) + screen.minX, CGFloat(Sky.moon) * size / 2)
        for t in twinkling { t.layer.isHidden = !sky.shows(t.star.x + screen.minX, CGFloat(t.star.size) / 4) }
      }
      made = want
      at = sky
    }
    let same = (sky == nil) == (shown == nil)
    shown = sky
    guard !same else { return }
    let to: Float = sky == nil ? 0 : 1
    let a = CABasicAnimation(keyPath: "opacity")
    a.fromValue = layer.presentation()?.opacity ?? layer.opacity
    a.toValue = to
    a.duration = sky == nil ? 0.2 : 0.8
    layer.opacity = to
    layer.add(a, forKey: "fade")
  }
  private func build(_ w: Made, _ phase: Double) {
    layer.sublayers?.forEach { $0.removeFromSuperlayer() }
    twinkling = []
    func put(_ l: CALayer, _ image: CGImage?, _ x: CGFloat, _ y: CGFloat, _ wide: CGFloat, _ high: CGFloat) {
      if let image { l.contents = image }
      l.magnificationFilter = .nearest
      l.frame = CGRect(x: x, y: w.height - y - high, width: wide, height: high)
      layer.addSublayer(l)
    }
    put(field, nil, 0, 0, w.screen.width, w.top)
    let wide = CGFloat(Sky.moon) * w.size
    put(moon, PixelArt.image(Sky.moon(phase), Sky.colors, width: Sky.moon, flipped: false), (Sky.moonAt(w.screen.width) - wide / 2).rounded(), 3, wide, wide)
    guard !w.still else { return }
    for s in Sky.stars(w.screen.width, top: w.top, size: w.size) {
      guard let beat = s.beat else { continue }
      let l = CALayer(), dot = CGFloat(s.size) / 2
      put(l, PixelArt.image(Sky.dots(s), Sky.colors, width: s.size, flipped: false), CGFloat(Int(s.x * 2) - s.size / 2) / 2, CGFloat(Int(s.y * 2) - s.size / 2) / 2, dot, dot)
      let bright = Float(max(0.8, s.light))
      l.opacity = bright
      let a = CAKeyframeAnimation(keyPath: "opacity")
      a.values = [bright, bright * 0.7, bright * 0.35, bright * 0.7]
      a.keyTimes = [0, 0.55, 0.62, 0.72, 1]
      a.calculationMode = .discrete
      a.duration = beat
      a.repeatCount = .infinity
      a.timeOffset = beat * Double(s.x.truncatingRemainder(dividingBy: 7)) / 7
      a.preferredFrameRateRange = CAFrameRateRange(minimum: 1, maximum: 10, preferred: 5)
      l.add(a, forKey: "twinkle")
      twinkling.append((s, l))
    }
  }
  func clear() {
    layer.removeAllAnimations()
    layer.opacity = 0
    layer.sublayers?.forEach { $0.removeFromSuperlayer() }
    twinkling = []
    made = nil
    at = nil
    shown = nil
  }
}

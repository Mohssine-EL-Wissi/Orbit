import SwiftUI

// Decorative motion only. Orbit never captures or measures audio.
enum BarRhythm {
  // 1 is the original pace. Lower is slower.
  static let speed = 0.72
  struct Track {
    let levels: [Double]
    let times: [Double]
    let duration: Double
  }
  static let still = [0.45, 0.8, 0.6, 0.35]
  // Alternate uneven dips and peaks. Each bar has its own length, so the four don't realign.
  static func track(_ bar: Int, using random: inout some RandomNumberGenerator) -> Track {
    let length =
      ([13.1, 16.7, 11.9, 14.3][bar % 4] + Double.random(in: 0...1.5, using: &random)) / speed
    let pace = [0.24, 0.29, 0.21, 0.18][bar % 4] / speed
    let strength = [1.0, 0.88, 0.94, 0.78][bar % 4]
    var levels = [0.0]
    var clock = [0.0]
    var up = true
    while clock.last! < length {
      clock.append(clock.last! + pace * Double.random(in: 0.7...1.5, using: &random))
      levels.append(
        up
          ? strength * Double.random(in: 0.42...1, using: &random)
          : Double.random(in: 0.06...0.34, using: &random))
      up.toggle()
    }
    // End where it began, so the repeat has no jump.
    clock.append(clock.last! + pace)
    levels.append(0)
    let end = clock.last!
    return Track(levels: levels, times: clock.map { $0 / end }, duration: end)
  }
}

// Core Animation plays the keyframes, so there is no timer or per-frame work in Orbit.
final class BarsView: NSView {
  enum Motion { case resting, still, moving }
  let large: Bool
  let bars = (0..<4).map { _ in CALayer() }
  private(set) var motion = Motion.resting
  private var tint: NSColor?
  static let key = "rhythm"
  static let path = "bounds.size.height"

  init(large: Bool) {
    self.large = large
    super.init(frame: .zero)
    wantsLayer = true
    for bar in bars {
      bar.cornerRadius = large ? 1.8 : 1
      bar.bounds = CGRect(x: 0, y: 0, width: large ? 5 : 2.25, height: height(0))
      layer?.addSublayer(bar)
    }
  }
  required init?(coder: NSCoder) { nil }
  // Clicks belong to the island underneath.
  override func hitTest(_ point: NSPoint) -> NSView? { nil }
  func height(_ level: Double) -> CGFloat { (large ? 5 : 2.5) + level * (large ? 29 : 14) }

  override func layout() {
    super.layout()
    let width: CGFloat = large ? 5 : 2.25
    let step = width + (large ? 5 : 2)
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    for (i, bar) in bars.enumerated() {
      bar.position = CGPoint(x: bounds.midX + (CGFloat(i) - 1.5) * step, y: bounds.midY)
    }
    CATransaction.commit()
  }
  // AppKit may drop layer animations when a view changes window.
  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    if window != nil, motion == .moving { start() }
  }
  func update(color: NSColor, motion next: Motion) {
    if tint != color {
      CATransaction.begin()
      CATransaction.setDisableActions(tint == nil)
      CATransaction.setAnimationDuration(0.38)
      for bar in bars { bar.backgroundColor = color.cgColor }
      CATransaction.commit()
      tint = color
    }
    guard next != motion else { return }
    motion = next
    if next == .moving { start() } else { settle() }
  }
  private func start() {
    var random = SystemRandomNumberGenerator()
    for (i, bar) in bars.enumerated() {
      let track = BarRhythm.track(i, using: &random)
      let move = CAKeyframeAnimation(keyPath: Self.path)
      move.values = track.levels.map { height($0) }
      move.keyTimes = track.times.map { NSNumber(value: $0) }
      move.timingFunctions = (1..<track.levels.count).map { _ in
        CAMediaTimingFunction(name: .easeInEaseOut)
      }
      move.duration = track.duration
      move.repeatCount = .infinity
      move.isRemovedOnCompletion = false
      setHeight(bar, 0)
      bar.add(move, forKey: Self.key)
    }
  }
  private func settle() {
    for (i, bar) in bars.enumerated() {
      let from = bar.presentation()?.bounds.height ?? bar.bounds.height
      bar.removeAnimation(forKey: Self.key)
      setHeight(bar, motion == .still ? BarRhythm.still[i] : 0)
      let ease = CABasicAnimation(keyPath: Self.path)
      ease.fromValue = from
      ease.duration = 0.35
      ease.timingFunction = CAMediaTimingFunction(name: .easeOut)
      bar.add(ease, forKey: "settle")
    }
  }
  private func setHeight(_ bar: CALayer, _ level: Double) {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    bar.bounds.size.height = height(level)
    CATransaction.commit()
  }
}

struct LiveBars: View {
  let color: Color
  var large = false
  var playing = true
  @Environment(\.accessibilityReduceMotion) var reduceMotion
  var body: some View {
    BarsLayer(
      color: color, large: large, motion: !playing ? .resting : reduceMotion ? .still : .moving
    )
    .frame(width: large ? 38 : 24, height: large ? 36 : 22)
    .accessibilityElement().accessibilityLabel(playing ? "Playing" : "Paused")
  }
}
private struct BarsLayer: NSViewRepresentable {
  let color: Color
  let large: Bool
  let motion: BarsView.Motion
  func makeNSView(context: Context) -> BarsView { BarsView(large: large) }
  func updateNSView(_ view: BarsView, context: Context) {
    view.update(color: NSColor(color), motion: motion)
  }
}

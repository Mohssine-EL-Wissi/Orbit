import SwiftUI

/// The shoulders sit outside the player body, flush with the top of the screen.
struct IslandOutline: Shape {
  static let bodyWidth: CGFloat = 482
  static let shoulder: CGFloat = 19
  static let compactShoulder: CGFloat = 6
  static let windowWidth = bodyWidth + 2 * shoulder

  var inset: CGFloat
  var radius: CGFloat
  // Drawn this wide in the middle of its frame. nil fills the frame.
  var width: CGFloat?

  func path(in frame: CGRect) -> Path {
    let wide = min(width ?? frame.width, frame.width)
    let rect = CGRect(x: frame.midX - wide / 2, y: frame.minY, width: wide, height: frame.height)
    let s = min(inset, rect.height / 2, rect.width / 4)
    let l = rect.minX + s
    let r = rect.maxX - s
    let top = rect.minY
    let base = rect.maxY
    let b = min(radius, (r - l) / 2, rect.height - s)
    // Cubic quarter arcs meet both the screen edge and the sides tangentially.
    let k: CGFloat = 0.55228475
    var p = Path()
    p.move(to: CGPoint(x: rect.minX, y: top))
    p.addLine(to: CGPoint(x: rect.maxX, y: top))
    p.addCurve(
      to: CGPoint(x: r, y: top + s),
      control1: CGPoint(x: rect.maxX - k * s, y: top),
      control2: CGPoint(x: r, y: top + s - k * s))
    p.addLine(to: CGPoint(x: r, y: base - b))
    p.addCurve(
      to: CGPoint(x: r - b, y: base),
      control1: CGPoint(x: r, y: base - b + k * b),
      control2: CGPoint(x: r - b + k * b, y: base))
    p.addLine(to: CGPoint(x: l + b, y: base))
    p.addCurve(
      to: CGPoint(x: l, y: base - b),
      control1: CGPoint(x: l + b - k * b, y: base),
      control2: CGPoint(x: l, y: base - b + k * b))
    p.addLine(to: CGPoint(x: l, y: top + s))
    p.addCurve(
      to: CGPoint(x: rect.minX, y: top),
      control1: CGPoint(x: l, y: top + s - k * s),
      control2: CGPoint(x: rect.minX + k * s, y: top))
    p.closeSubpath()
    return p
  }
}

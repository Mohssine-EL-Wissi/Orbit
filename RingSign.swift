import SwiftUI

// The add button of a song, the same for every player: a plus in a ring, a checkmark once it is saved, and
// a small badge when the player wants something first. White and grey only; the badges differ by their shape.
struct RingSign: View {
  enum Need: Equatable {
    case lock, reconnect
    var badge: String { self == .lock ? "lock.fill" : "arrow.clockwise" }
  }
  enum Work: Equatable { case none, turning, opened }
  let symbol: String
  var need: Need?
  var work = Work.none
  // Shown beside it while the pointer is on it.
  var hint = ""
  var color = Color.white
  var hovered = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  private var badge: String? { work == .opened ? "lock.open.fill" : need?.badge }
  var body: some View {
    let quiet = need != nil && work != .opened
    ZStack {
      Image(systemName: symbol).symbolRenderingMode(symbol == "plus.circle" ? .palette : .monochrome)
        .foregroundStyle(symbol == "plus.circle" ? .white : color, symbol == "plus.circle" ? .white.opacity(quiet ? 0.5 : 1) : color)
        .contentTransition(reduceMotion ? .opacity : .symbolEffect(.replace))
        .opacity(quiet && !hovered ? 0.8 : 1)
      if work == .turning { Arc(still: reduceMotion).frame(width: 20, height: 20).transition(.opacity) }
      if let badge {
        Image(systemName: badge).font(.system(size: 7.5, weight: .black)).foregroundStyle(.white)
          .contentTransition(reduceMotion ? .opacity : .symbolEffect(.replace))
          .frame(width: 11, height: 11).background(.black, in: Circle())
          .offset(x: 6.5, y: 5.5).transition(.opacity)
      }
    }.frame(width: 22, height: 22)
      .overlay(alignment: .trailing) {
        if hovered, !hint.isEmpty {
          Text(hint).font(UI.note).foregroundStyle(.white).fixedSize().offset(x: -28).transition(.opacity).accessibilityHidden(true)
        }
      }
      .animation(.easeOut(duration: 0.2), value: hovered).animation(.easeOut(duration: 0.25), value: symbol)
      .animation(.easeOut(duration: 0.25), value: work).animation(.easeOut(duration: 0.3), value: badge)
      .contentShape(Rectangle())
  }
  // Turns by itself, also while macOS asks and Orbit has to wait for the answer.
  struct Arc: NSViewRepresentable {
    let still: Bool
    func makeNSView(context: Context) -> NSView {
      let v = NSView(frame: NSRect(x: 0, y: 0, width: 20, height: 20)), l = CAShapeLayer()
      v.wantsLayer = true
      l.frame = v.bounds
      l.path = CGPath(ellipseIn: l.bounds.insetBy(dx: 1, dy: 1), transform: nil)
      (l.fillColor, l.strokeColor, l.lineWidth, l.lineCap) = (nil, .white, 1.3, .round)
      l.strokeEnd = 0.28
      if !still {
        let a = CABasicAnimation(keyPath: "transform.rotation.z")
        (a.fromValue, a.toValue, a.duration, a.repeatCount) = (0, -2 * Double.pi, 0.9, .infinity)
        l.add(a, forKey: "turn")
      }
      v.layer?.addSublayer(l)
      return v
    }
    func updateNSView(_ v: NSView, context: Context) {}
  }
}

import SwiftUI

// Two fingers sideways over the calendar: the week follows them, and the next one takes its place. Up and
// down still scrolls. Decided once for each gesture, so the two never mix.
final class WeekPager: ObservableObject {
  // How far the week has moved, in points. Below zero the next one comes in from the right.
  @Published var slide: CGFloat = 0
  // One week, with the gap to the next.
  var width: CGFloat = 1
  // Follows the fingers. Otherwise it only counts how far they went, as in the day and month view.
  var follows = true
  var turn: (Int) -> Void = { _ in }
  private(set) var moving = false
  private enum Way { case none, sideways, upright }
  private var way = Way.none
  private var sum = CGSize.zero
  private var speed: CGFloat = 0
  static let far: CGFloat = 70

  // True when the event is used up here.
  func take(_ phase: NSEvent.Phase, momentum: NSEvent.Phase, _ dx: CGFloat, _ dy: CGFloat) -> Bool {
    // What runs on after the fingers have left belongs to the gesture before it.
    if momentum != [] { return way == .sideways }
    if phase.contains(.began) || phase.contains(.mayBegin) {
      way = .none
      sum = .zero
      speed = 0
    }
    if phase.contains(.ended) || phase.contains(.cancelled) {
      guard way == .sideways else { return false }
      let go = !phase.contains(.cancelled) && (abs(sum.width) > min(Self.far, width / 3) || abs(speed) > 14 && speed * sum.width > 0)
      finish(go ? (sum.width < 0 ? 1 : -1) : 0)
      return true
    }
    // A mouse wheel has no phases, and only scrolls.
    guard phase != [] else { return false }
    sum.width += dx
    sum.height += dy
    speed = speed * 0.5 + dx * 0.5
    if way == .none, hypot(sum.width, sum.height) > 6 { way = abs(sum.width) > abs(sum.height) * 1.4 ? .sideways : .upright }
    guard way == .sideways else { return false }
    if follows, !moving, !host.calm { slide = max(-width, min(width, sum.width)) }
    return true
  }
  // One week on or back, from wherever it is.
  func finish(_ by: Int) {
    guard !moving else { return }
    guard follows, !host.calm else {
      slide = 0
      if by != 0 { turn(by) }
      return
    }
    guard by != 0 || slide != 0 else { return }
    moving = true
    withAnimation(.spring(response: 0.32, dampingFraction: 1)) { slide = CGFloat(-by) * width } completion: { [weak self] in
      guard let self else { return }
      // The same picture, now as the week in the middle.
      var still = Transaction()
      still.disablesAnimations = true
      withTransaction(still) {
        self.slide = 0
        if by != 0 { self.turn(by) }
      }
      self.moving = false
    }
  }
}
// Hears scrolling over its own place only, while it is on screen.
struct SwipeArea: NSViewRepresentable {
  let pager: WeekPager
  let on: Bool
  func makeNSView(context: Context) -> Area { Area(pager) }
  func updateNSView(_ v: Area, context: Context) { v.on = on }
  static func dismantleNSView(_ v: Area, coordinator: ()) { v.stop() }
  final class Area: NSView {
    let pager: WeekPager
    var on = true
    private var ears: Any?
    init(_ p: WeekPager) { pager = p; super.init(frame: .zero) }
    required init?(coder: NSCoder) { nil }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func viewDidMoveToWindow() {
      stop()
      guard window != nil else { return }
      ears = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] e in self?.hear(e) == true ? nil : e }
    }
    func stop() {
      if let ears { NSEvent.removeMonitor(ears) }
      ears = nil
    }
    func hear(_ e: NSEvent) -> Bool {
      guard on, let window, e.window === window, e.hasPreciseScrollingDeltas, bounds.contains(convert(e.locationInWindow, from: nil)) else { return false }
      return pager.take(e.phase, momentum: e.momentumPhase, e.scrollingDeltaX, e.scrollingDeltaY)
    }
  }
}
// The week in the middle, and its neighbours while it moves.
struct Pages<Page: View>: View {
  static var gap: CGFloat { 6 }
  @ObservedObject var pager: WeekPager
  @ViewBuilder let page: (Int) -> Page
  var body: some View {
    GeometryReader { g in
      let step = g.size.width + Self.gap
      HStack(spacing: Self.gap) {
        ForEach([-1, 0, 1], id: \.self) { n in
          Group { if n == 0 || pager.slide != 0 { page(n) } else { Color.clear } }.frame(width: g.size.width, height: g.size.height, alignment: .top)
        }
      }.offset(x: -step + pager.slide).onAppear { pager.width = step }.onChange(of: step) { pager.width = step }
    }.clipped()
  }
}

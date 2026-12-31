import SwiftUI

// Called once for every picture the display shows, exactly when it is about to be drawn.
final class Frames: NSObject {
  private let each: (Frames) -> Void
  private var link: CADisplayLink?
  init(_ each: @escaping (Frames) -> Void) { self.each = each }
  func start(_ window: NSWindow) {
    link = (window.contentView ?? NSView()).displayLink(target: self, selector: #selector(step))
    if window.contentView?.window == nil || !window.isVisible { link = window.screen?.displayLink(target: self, selector: #selector(step)) ?? NSScreen.screens.first?.displayLink(target: self, selector: #selector(step)) }
    link?.add(to: .main, forMode: .common)
  }
  @objc private func step() { each(self) }
  func invalidate() {
    link?.invalidate()
    link = nil
  }
}
// How far the island and the player have opened. Apart from the model, so that a step of the
// animation only touches the shape and not every view that shows something.
final class Pace: ObservableObject {
  @Published var reveal = 1.0
  @Published var presence = 0.0
}

// How far Home has opened. Only the window's frame watches this, so the tool inside isn't rebuilt
// on every step.
final class Morph: ObservableObject {
  struct Step: Equatable {
    var reveal = 1.0
    var inset: CGFloat = 0
    var radius: CGFloat = 24
    func toward(_ b: Step, _ t: Double) -> Step {
      Step(
        reveal: reveal + (b.reveal - reveal) * t, inset: inset + (b.inset - inset) * t,
        radius: radius + (b.radius - radius) * t)
    }
  }
  @Published var now = Step()
  // How far Home's top corners curve outward at full size, like the island's.
  private(set) var shoulder: CGFloat = 0
  @Published var fade = 1.0
  @Published private(set) var active = false
  @Published private(set) var closing = false
  // Turning around in the middle of closing.
  private(set) var returning = false
  // What Home grows out of or folds into, and how visible that was at the start.
  private(set) var overPlayer = false
  private(set) var under = 1.0
  var size = CGSize.zero
  static func smooth(_ x: Double) -> Double {
    let t = min(1, max(0, x))
    return t * t * (3 - 2 * t)
  }
  var home: Double { Self.smooth((now.reveal - 0.2) / 0.8) }
  var behind: Double { under * max(0, 1 - now.reveal / 0.4) }
  func begin(opening: Bool, from m: Model, inset: CGFloat) {
    returning = active && opening
    if !active {
      fade = 1
      shoulder = host.homeShoulder
      if opening {
        let shown = m.island || m.closingPlayer ? m.reveal : 0
        overPlayer = m.island || m.closingPlayer
        under = overPlayer ? Self.smooth((shown - 0.38) / 0.62) : 1
        now = Step(
          reveal: 0, inset: inset + (IslandOutline.shoulder - inset) * shown,
          radius: 9 + 14 * shown)
      } else {
        now = Step(reveal: 1, inset: shoulder, radius: CGFloat(m.num("Radius")))
        size = host.window.frame.size
      }
    }
    if !opening {
      overPlayer = false
      under = 1
    }
    active = true
    closing = !opening
  }
  func end() {
    active = false
    closing = false
    returning = false
    now = Step(reveal: 1, inset: host.homeShoulder, radius: CGFloat(host.m.num("Radius")))
    fade = 1
  }
}

extension Host {
  // Filling the whole screen leaves no room for the corners.
  var homeShoulder: CGFloat { m.full ? 0 : IslandOutline.shoulder }
  var playerHeight: CGFloat {
    top + (m.claude.current != nil ? RequestCard.height : m.picking ? PlaylistPicker.height : 200)
  }
  // Opens for a waiting Claude request and closes again once nothing is waiting.
  func showRequests(island only: Bool = false) {
    if m.claude.current != nil {
      if !only, !m.expanded, pip.ask() { return }
      // Home shows it on top of itself.
      if m.expanded && !m.island { return }
      if m.island {
        resizeIsland()
      } else {
        openedForRequest = true
        // Never takes the keyboard from the app in front.
        show(true, false, island: true)
      }
    } else if pip.asking {
      pip.answered()
    } else if openedForRequest {
      openedForRequest = false
      if m.island { show(false) }
    } else if m.island {
      graceUntil = Date().addingTimeInterval(1.5)
      resizeIsland()
    }
  }
  func pickPlaylist() {
    m.openPicker()
    guard m.picking else { return }
    resizeIsland()
    window.makeKey()
  }
  func closePicker() {
    guard m.picking else { return }
    m.closePicker()
    // The island shrinks under the pointer, so leave time to move back over it.
    graceUntil = Date().addingTimeInterval(1.5)
    resizeIsland()
  }
  func resizeIsland() {
    motion?.invalidate()
    motion = nil
    layout(animate: !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
  }
  static func spring(_ seconds: Double, opening: Bool, close: Double) -> Double {
    let u = seconds * 2 * Double.pi / (opening ? 0.46 : max(0.1, close))
    if !opening { return 1 - (1 + u) * exp(-u) }
    let d = 0.84
    let w = sqrt(1 - d * d)
    return 1 - exp(-d * u) * (cos(w * u) + (d / w) * sin(w * u))
  }
  func transition(to rect: NSRect, opening: Bool) {
    let from = window.frame
    let start = ProcessInfo.processInfo.systemUptime
    let duration = Double(m.num("Close delay")) / 1000
    let initial = m.reveal
    let timer = Frames { [weak self] timer in
      guard let self else {
        timer.invalidate()
        return
      }
      let seconds = ProcessInfo.processInfo.systemUptime - start
      let done = seconds >= (opening ? 0.55 : duration * 1.35)
      let t = done ? 1 : Host.spring(seconds, opening: opening, close: duration)
      let width = from.width + (rect.width - from.width) * t
      let height = from.height + (rect.height - from.height) * t
      let frame = NSRect(
        x: rect.midX - width / 2, y: rect.maxY - height, width: width, height: height)
      self.m.reveal = max(0, min(1, initial + ((opening ? 1.0 : 0.0) - initial) * t))
      self.window.setFrame(done ? rect : frame, display: true)
      if done {
        timer.invalidate()
        self.motion = nil
        DispatchQueue.main.async { host.clock.tick() }
        self.m.closingPlayer = false
        self.m.reveal = 1
        self.layout()
      }
    }
    motion = timer
    timer.start(window)
  }
  // Home grows out of the island and folds back into it. A new call takes over from wherever the
  // last one had got to.
  func morphHome(to rect: NSRect, opening: Bool) {
    let morph = m.morph
    let from = window.frame
    let first = morph.now
    let last =
      opening
      ? Morph.Step(reveal: 1, inset: morph.shoulder, radius: CGFloat(m.num("Radius")))
      : Morph.Step(reveal: 0, inset: compactInset, radius: 9)
    if opening { morph.size = rect.size }
    let fades = calm
    if fades && opening {
      morph.now = last
      if !morph.returning { morph.fade = 0 }
      window.setFrame(rect, display: true)
    }
    let fade = morph.fade
    let start = ProcessInfo.processInfo.systemUptime
    let timer = Frames { [weak self] timer in
      guard let self, self.motion === timer else { return timer.invalidate() }
      let seconds = ProcessInfo.processInfo.systemUptime - start
      let done = seconds >= (fades ? 0.15 : 0.34)
      if fades {
        morph.fade = done ? (opening ? 1 : 0) : fade + ((opening ? 1 : 0) - fade) * seconds / 0.15
      } else {
        let t = done ? 1 : Host.ease(seconds)
        let width = from.width + (rect.width - from.width) * t
        let height = from.height + (rect.height - from.height) * t
        morph.now = first.toward(last, t)
        morph.fade = fade + (1 - fade) * t
        self.window.setFrame(
          done
            ? rect
            : NSRect(
              x: rect.midX - width / 2, y: rect.maxY - height, width: width, height: height),
          display: true)
      }
      if done {
        timer.invalidate()
        self.motion = nil
        DispatchQueue.main.async { host.clock.tick() }
        morph.end()
        self.layout()
      }
    }
    motion = timer
    timer.start(window)
  }
  // Starts and stops gently, and is there after about 0.3 seconds.
  static func ease(_ seconds: Double) -> Double {
    let u = seconds * 2 * Double.pi / 0.28
    return 1 - (1 + u) * exp(-u)
  }
  func inside(_ point: NSPoint) -> Bool {
    let f = window.frame
    let edge = screen.frame.maxY
    let threshold = m.expanded ? min(f.minY, edge - top) : edge - top - 6
    return point.x >= f.minX && point.x <= f.maxX && point.y >= threshold && point.y <= edge + 1
  }
  // Someone holds the bar's edge, wherever the pointer has got to.
  var holding: Bool { m.dragging != nil }
  func follow(edge held: Bool) {
    away = 0
    lastInput = Date()
    if !held { m.endDrag() }
  }
  func hoverTick(_ mouse: NSPoint, dt: Int) {
    if lastPointer != mouse {
      lastPointer = mouse
      lastInput = Date()
    }
    if holding { return follow(edge: NSEvent.pressedMouseButtons & 1 != 0) }
    if inside(mouse) {
      graceUntil = .distantPast
      greeted()
      away = 0
      guard !waitingForExit, !m.dropping else { return }
      hover += dt
      if !m.expanded && m.flag("Hover") && hover >= m.num("Hover delay") { openIsland(false) }
    } else {
      waitingForExit = false
      hover = 0
      away += dt
      if m.expanded && m.claude.current == nil && !greeting {
        if m.island && m.picking {
          // Choosing a playlist: stay open unless it is abandoned.
          if !m.pickerBusy && away >= 15000 { show(false) }
        } else if m.island && away >= 90 && Date() >= graceUntil {
          show(false)
        } else if !m.island && (!window.isKeyWindow || Date().timeIntervalSince(lastInput) > 2.5)
          && away >= (window.isKeyWindow ? max(2500, m.num("Close delay")) : m.num("Close delay"))
        {
          show(false)
        }
      }
    }
  }
}

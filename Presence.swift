import SwiftUI

// How far the closed island has grown out of the notch for music: 0 is the bare notch, 1 is full.
// Each step continues from the current place and speed, so it can turn around at any moment.
struct Glide {
  var value = 0.0
  var speed = 0.0
  mutating func step(to target: Double, dt: Double, response: Double) -> Bool {
    let w = 2 * Double.pi / response
    let y = value - target
    let t = (speed + w * y) * dt
    let fade = exp(-w * dt)
    value = target + (y + t) * fade
    speed = (speed - w * t) * fade
    if abs(value - target) < 0.003 && abs(speed) < 0.05 {
      value = target
      speed = 0
      return true
    }
    return false
  }
}
extension Model {
  var compactMusic: Bool { presence > 0 }
  // The cover and bars follow the edges, and are only visible once there is room for them.
  var compactFade: Double {
    let t = min(1, max(0, (presence - 0.35) / 0.65))
    return t * t * (3 - 2 * t)
  }
}
extension Host {
  static let musicWidth: CGFloat = 72
  // A short pause or a track change is over before this runs out.
  static let hold = 1.0
  var calm: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion || forceCalm }
  var notchWidth: CGFloat {
    let gap = (screen.auxiliaryTopRightArea?.minX ?? 0) - (screen.auxiliaryTopLeftArea?.maxX ?? 0)
    return max(CGFloat(m.num("Notch width")), gap)
  }
  // Space beside the notch without music.
  var restWidth: CGFloat {
    m.islandTimer ? 164 : m.flag("Hide idle") ? 0 : m.flag("Battery") ? 100 : 56
  }
  // For the red dot of a class: as much on both sides, so the notch stays in the middle.
  static let dotWidth: CGFloat = 36
  private var dotRoom: CGFloat { m.recording == nil ? 0 : Self.dotWidth }
  // Reduce Motion fades the island at full size instead of growing it.
  private var grown: CGFloat { calm ? (m.presence > 0 ? 1 : 0) : m.presence }
  // At rest there are no shoulders, so the shape is exactly the notch.
  var compactInset: CGFloat {
    IslandOutline.compactShoulder * (m.islandTimer || m.recording != nil || !m.flag("Hide idle") ? 1 : grown)
  }
  var compactWidth: CGFloat {
    let music = m.islandTimer ? 0 : (Self.musicWidth - restWidth) * grown
    return notchWidth + restWidth + music + dotRoom + 2 * compactInset
  }
  // The window keeps its full size until the island has finished closing.
  var compactWindow: CGFloat {
    let music = m.presence > 0 || musicGoal > 0
    let side = m.islandTimer ? 164 : music ? max(Self.musicWidth, restWidth) : restWidth
    return notchWidth + 2 * IslandOutline.compactShoulder + side + dotRoom
  }
  // Called from the window's timer. Depends on playback only, never on windows or Spaces.
  func followMusic(_ now: TimeInterval = ProcessInfo.processInfo.systemUptime) {
    // While the player opens or closes, wait and then continue from its result.
    if motion != nil { return }
    if m.liveMusic {
      quietSince = nil
      glide(to: 1)
    } else if musicGoal > 0 {
      if quietSince == nil {
        quietSince = now
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.hold + 0.02) { [weak self] in self?.followMusic() }
      }
      if now - quietSince! >= Self.hold {
        quietSince = nil
        glide(to: 0)
      }
    }
  }
  private func glide(to goal: Double) {
    guard musicGoal != goal else { return }
    musicGoal = goal
    growing?.invalidate()
    growing = nil
    // Nothing to see: the player or Home is open, or the island is hidden.
    guard !m.expanded, window.isVisible else {
      settleMusic(goal)
      return
    }
    layout()
    var last = ProcessInfo.processInfo.systemUptime
    let response = calm ? 0.2 : goal > 0 ? 0.55 : 0.5
    let timer = Frames { [weak self] timer in
      guard let self, self.growing === timer else { return timer.invalidate() }
      let now = ProcessInfo.processInfo.systemUptime
      var next = self.pace
      let done = next.step(to: goal, dt: min(0.05, now - last), response: response)
      last = now
      if done {
        timer.invalidate()
        self.growing = nil
        self.settleMusic(goal)
      } else {
        self.pace = next
        self.m.presence = min(1, max(0, next.value))
      }
    }
    growing = timer
    timer.start(window)
  }
  func settleMusic(_ goal: Double) {
    musicGoal = goal
    pace = Glide(value: goal)
    m.presence = goal
    if goal == 0 { m.shownArt = nil }
    layout()
  }
  // The player is about to open or the app to settle: stop here and keep the current shape.
  func freezeMusic() {
    guard growing != nil else { return }
    growing?.invalidate()
    growing = nil
    pace.speed = 0
    // Leaves the goal undecided, so followMusic carries on afterwards.
    musicGoal = pace.value > 0 && !m.liveMusic ? 1 : -1
  }
}

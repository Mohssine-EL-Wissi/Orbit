import SwiftUI

// Two presses with one finger in the top left corner of the built-in trackpad.

// Decides from raw touches and clicks alone, so it can be tested without a trackpad. Nothing is kept
// but the touch that is going on, the time of the last press and the reason one didn't count.
struct CornerTaps {
  struct Touch {
    var id: Int
    // 0 to 1, from the left and from the bottom.
    var x, y: Double
    // The longer side of the finger's mark, in millimetres.
    var size: Double
  }
  // Why the last touch in the corner didn't count.
  enum Reason: String, CaseIterable {
    case slow = "it was held without a click"
    case moved = "the finger slid"
    case fingers = "another finger was on the trackpad"
    case palm = "it looked like a palm"
    case late = "the second press came too late"
  }
  static let side = 0.2
  // A light tap is short. A real click may rest as long as it likes.
  static let short = 0.4
  static let pair = 0.65
  static let still = 0.08
  static let palm = 24.0
  static let rest = 1.0
  private struct Contact {
    var id: Int
    var x, y, at: Double
    // Whether it began in the corner, alone, and where it is now.
    var corner: Bool
    var inside: Bool
    var clicked = false
    var wrong: Reason?
  }
  private var now: Contact?
  private var alone = false
  private var first: Double?
  private var quiet = -10.0
  // Presses that counted, single ones included.
  private(set) var presses = 0
  // Touches that began in the corner.
  private(set) var corners = 0
  private(set) var refused: Reason?

  static func inside(_ x: Double, _ y: Double, _ more: Double = 0) -> Bool { x <= side + more && y >= 1 - side - more }
  // True once for each pair.
  mutating func frame(_ time: Double, _ touches: [Touch]) -> Bool {
    alone = touches.count == 1
    guard let t = touches.first(where: { $0.id == now?.id }) ?? touches.first else {
      defer { now = nil }
      // A click already counted while the finger was down.
      guard let c = now, c.corner, !c.clicked else { return false }
      if let wrong = c.wrong ?? (time - c.at > Self.short ? .slow : nil) { return refuse(wrong) }
      return press(c.at)
    }
    if now?.id != t.id {
      let corner = Self.inside(t.x, t.y)
      now = Contact(id: t.id, x: t.x, y: t.y, at: time, corner: corner, inside: corner, wrong: nil)
      if corner { corners += 1 } else { first = nil }
    }
    now!.inside = Self.inside(t.x, t.y, 0.04)
    if now!.wrong == nil {
      if touches.count > 1 { now!.wrong = .fingers } else if t.size >= Self.palm { now!.wrong = .palm }
      else if abs(t.x - now!.x) > Self.still || abs(t.y - now!.y) > Self.still { now!.wrong = .moved }
    }
    return false
  }
  // The trackpad was pressed down. A finger that rests in the corner can do this again and again.
  mutating func click(_ time: Double) -> Bool {
    guard let c = now, c.corner else { return false }
    let again = c.clicked
    now!.clicked = true
    guard alone else { return refuse(.fingers) }
    guard c.inside else { return refuse(.moved) }
    // The first click of a touch counts from when the finger came down, unless it rested there before.
    return press(again || time - c.at > Self.short ? time : c.at)
  }
  private mutating func refuse(_ r: Reason) -> Bool {
    refused = r
    first = nil
    return false
  }
  private mutating func press(_ time: Double) -> Bool {
    guard time >= quiet else { return false }
    presses += 1
    if let f = first, time - f <= Self.pair {
      first = nil
      quiet = time + Self.rest
      refused = nil
      return true
    }
    refused = first == nil ? nil : .late
    first = time
    return false
  }
}

// Reads the built-in trackpad through macOS's own MultitouchSupport. That isn't a public part of
// macOS, so it is looked up while running. If anything about it is missing, the gesture is just off.
final class CornerKeeper: ObservableObject {
  enum State: Equatable { case off, on, missing }
  @Published private(set) var state = State.off
  // What has been noticed since Orbit started, for Settings. Counts and the last reason, no places.
  struct Seen: Equatable {
    var touch = false
    var corners = 0
    var presses = 0
    var pairs = 0
    var refused: CornerTaps.Reason?
  }
  @Published private(set) var seen = Seen()
  var pressed: () -> Void = {}
  private var taps = CornerTaps()
  private var told = Seen()
  // Frames that made no sense, one after the other. A single one means nothing.
  private var odd = 0
  static let most = 60
  // When the trackpad last said anything.
  private var heardAt = 0.0
  private var asked = 0.0
  private var clicks = [Any]()
  private var device: UnsafeMutableRawPointer?
  private let lock = NSLock()
  static let path = "/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport"
  // One touch as the framework writes it. Its size is checked against the numbers that come in.
  static let stride = 96
  typealias Callback = @convention(c) (UnsafeMutableRawPointer?, UnsafeRawPointer?, Int32, Double, Int32) -> Int32
  private typealias List = @convention(c) () -> Unmanaged<CFArray>?
  private typealias Ask = @convention(c) (UnsafeMutableRawPointer) -> Bool
  private typealias Register = @convention(c) (UnsafeMutableRawPointer, Callback) -> Void
  private typealias Start = @convention(c) (UnsafeMutableRawPointer, Int32) -> Int32
  private typealias Stop = @convention(c) (UnsafeMutableRawPointer) -> Int32
  private var devices: CFArray?

  static func find<T>(_ library: UnsafeMutableRawPointer?, _ name: String, _ type: T.Type) -> T? {
    guard let library, let p = dlsym(library, name) else { return nil }
    return unsafeBitCast(p, to: type)
  }
  func follow(_ on: Bool, path: String = CornerKeeper.path) {
    guard on else {
      stop()
      state = .off
      return
    }
    guard device == nil else { return }
    let lib = dlopen(path, RTLD_LAZY)
    guard let list = Self.find(lib, "MTDeviceCreateList", List.self), let builtIn = Self.find(lib, "MTDeviceIsBuiltIn", Ask.self),
      let register = Self.find(lib, "MTRegisterContactFrameCallback", Register.self), let start = Self.find(lib, "MTDeviceStart", Start.self),
      Self.find(lib, "MTDeviceStop", Stop.self) != nil, Self.find(lib, "MTUnregisterContactFrameCallback", Register.self) != nil,
      let all = list()?.takeRetainedValue()
    else {
      state = .missing
      return
    }
    for i in 0..<CFArrayGetCount(all) {
      guard let raw = CFArrayGetValueAtIndex(all, i) else { continue }
      let d = UnsafeMutableRawPointer(mutating: raw)
      guard builtIn(d) else { continue }
      register(d, Self.heard)
      guard start(d, 0) == 0 else { break }
      devices = all
      device = d
      state = .on
      odd = 0
      listen()
      return
    }
    state = .missing
  }
  func stop() {
    guard let d = device else { return }
    let lib = dlopen(Self.path, RTLD_LAZY)
    Self.find(lib, "MTUnregisterContactFrameCallback", Register.self)?(d, Self.heard)
    _ = Self.find(lib, "MTDeviceStop", Stop.self)?(d)
    device = nil
    devices = nil
    clicks.forEach(NSEvent.removeMonitor)
    clicks = []
  }
  // Clicks in any app, only to notice them. They still go where they were meant to.
  private func listen() {
    if let m = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown, handler: { [weak self] _ in self?.clicked() }) { clicks.append(m) }
    if let m = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown, handler: { [weak self] e in
      self?.clicked()
      return e
    }) { clicks.append(m) }
  }
  func clicked(_ now: Double = ProcessInfo.processInfo.systemUptime) {
    lock.lock()
    let pair = taps.click(now)
    let quiet = now - max(heardAt, asked)
    lock.unlock()
    tell(pair)
    // Clicking without a word from the trackpad for minutes: it may have stopped, or it is a mouse.
    if quiet > 180, device != nil {
      asked = now
      again()
    }
  }
  // After sleep the trackpad has to be asked again.
  func again() {
    guard device != nil else { return }
    stop()
    follow(true)
  }
  private static let heard: Callback = { _, data, n, _, _ in
    host.corner.hear(CornerKeeper.read(data, Int(n)), ProcessInfo.processInfo.systemUptime)
    return 0
  }
  // Only touches that are really down. nil if the numbers make no sense, as after a change in macOS.
  static func read(_ data: UnsafeRawPointer?, _ n: Int) -> [CornerTaps.Touch]? {
    guard n > 0 else { return [] }
    guard let data, n <= 20 else { return nil }
    var out = [CornerTaps.Touch]()
    for i in 0..<n {
      let p = data + i * stride
      let id = p.load(fromByteOffset: 16, as: Int32.self), state = p.load(fromByteOffset: 20, as: Int32.self)
      let x = p.load(fromByteOffset: 32, as: Float.self), y = p.load(fromByteOffset: 36, as: Float.self)
      let size = p.load(fromByteOffset: 60, as: Float.self)
      guard (0...7).contains(state), x.isFinite, y.isFinite, size.isFinite, (-0.2...1.2).contains(x), (-0.2...1.2).contains(y) else { return nil }
      if (3...5).contains(state) { out.append(.init(id: Int(id), x: Double(x), y: Double(y), size: Double(size))) }
    }
    return out
  }
  // Comes on the trackpad's own thread, only while it is touched.
  func hear(_ touches: [CornerTaps.Touch]?, _ time: Double) {
    lock.lock()
    heardAt = time
    guard let touches else {
      odd += 1
      let gone = odd == Self.most
      lock.unlock()
      if gone {
        DispatchQueue.main.async {
          guard self.device != nil else { return }
          self.stop()
          self.state = .missing
        }
      }
      return
    }
    odd = 0
    let pair = taps.frame(time, touches)
    let news = pair || !told.touch && !touches.isEmpty || taps.corners != told.corners || taps.presses != told.presses || taps.refused != told.refused
    lock.unlock()
    if news { tell(pair) }
  }
  private func tell(_ pair: Bool) {
    lock.lock()
    var new = told
    new.touch = new.touch || heardAt > 0
    new.corners = taps.corners
    new.presses = taps.presses
    new.refused = taps.refused
    if pair { new.pairs += 1 }
    let same = new == told
    told = new
    lock.unlock()
    if same { return }
    let show = {
      self.seen = new
      if pair { self.pressed() }
    }
    if Thread.isMainThread { show() } else { DispatchQueue.main.async(execute: show) }
  }
}
// The switch in Settings and the gesture do the same.
enum CharacterSwitch {
  static func toggle(_ m: Model) {
    defaults.set(!m.flag("Pip"), forKey: "Pip")
    m.keyRevision += 1
  }
}

struct CornerSettings: View {
  @EnvironmentObject var m: Model
  @ObservedObject var corner = host.corner
  private func line(_ ok: Bool, _ text: String) -> some View {
    HStack(spacing: 7) {
      Image(systemName: ok ? "checkmark.circle.fill" : "circle").font(.system(size: 11))
        .foregroundStyle(ok ? UI.saved : UI.dim).frame(width: 14)
      Text(text).font(UI.note).foregroundStyle(ok ? .white : UI.dim)
    }.accessibilityElement(children: .combine).accessibilityValue(ok ? "Yes" : "Not yet")
  }
  static func hint(_ s: CornerKeeper.Seen) -> String {
    if let r = s.refused { return "The last press didn't count because \(r.rawValue)." }
    if s.pairs > 0 { return "It works, here and in any other app." }
    return "Try it here: press twice with one finger in the very corner. Resting the finger and clicking twice works too."
  }
  var body: some View {
    Toggle("Double press in the trackpad's top left corner", isOn: setting("Corner taps"))
      .onChange(of: m.flag("Corner taps")) { corner.follow(m.flag("Corner taps")) }
    if m.flag("Corner taps") {
      if corner.state == .missing {
        Text("This version of macOS doesn't let Orbit see the trackpad's corner. Use the switch above or the keyboard shortcut instead.")
          .font(UI.note).foregroundStyle(UI.dim).fixedSize(horizontal: false, vertical: true)
      } else {
        VStack(alignment: .leading, spacing: 5) {
          line(corner.state == .on, "Trackpad found")
          line(corner.seen.touch, "Touch seen")
          line(corner.seen.corners > 0, "Corner touch seen")
          line(corner.seen.pairs > 0, corner.seen.pairs > 1 ? "Double press seen, \(corner.seen.pairs) times" : "Double press seen")
          Text(Self.hint(corner.seen)).font(UI.note).foregroundStyle(corner.seen.refused == nil ? UI.dim : UI.warning)
            .fixedSize(horizontal: false, vertical: true)
        }
      }
    }
    let mods = m.str("Shortcut modifiers")
    Toggle("Keyboard shortcut " + mods + "0", isOn: Binding(
      get: { !m.flag("OffCharacter") },
      set: {
        defaults.set(!$0, forKey: "OffCharacter")
        host.register()
        m.keyRevision += 1
      }))
  }
}

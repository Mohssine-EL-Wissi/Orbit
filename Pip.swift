import ApplicationServices
import IOKit.pwr_mgt
import SwiftUI

// What the public window list says about the menu bar. It needs no permission.
enum PipBar: Equatable {
  // A Space is sliding past, so nothing is where it seems.
  case moving
  case hidden
  case showing([ClosedRange<CGFloat>])

  // `screen` counts from the top left, as the window list does.
  static func read(_ list: [[String: Any]], screen: CGRect, strip: CGFloat, own: Int32) -> PipBar {
    var icons = [ClosedRange<CGFloat>]()
    for w in list {
      guard let b = w[kCGWindowBounds as String] as? NSDictionary, let r = CGRect(dictionaryRepresentation: b),
        let layer = w[kCGWindowLayer as String] as? Int,
        (w[kCGWindowOwnerPID as String] as? Int32) != own,
        r.height > 0, r.height <= strip + 16, r.maxY > screen.minY + 4, r.minY < screen.minY + 6
      else { continue }
      if layer == Int(CGWindowLevelForKey(.mainMenuWindow)), r.width == screen.width,
        r.minX != screen.minX, r.maxX > screen.minX, r.minX < screen.maxX
      {
        return .moving
      }
      guard layer == Int(CGWindowLevelForKey(.statusWindow)), r.width < screen.width / 2,
        (w[kCGWindowAlpha as String] as? Double ?? 1) > 0.05, r.midX > screen.minX, r.midX < screen.maxX
      else { continue }
      // An icon's window has some room around the icon itself.
      let side = min(8, r.width * 0.22)
      icons.append(r.minX + side...r.maxX - side)
    }
    return icons.isEmpty ? .hidden : .showing(icons.sorted { $0.lowerBound < $1.lowerBound })
  }
}

// Where the front app's menu names are. Needs Accessibility access, and never asks for it by itself.
final class PipMenus {
  static var allowed: Bool { AXIsProcessTrusted() }
  private let queue = DispatchQueue(label: "local.mohssine.Orbit.menus", qos: .utility)
  private var busy = false
  private var pid: pid_t = 0
  private var asked = 0.0
  private(set) var names: [ClosedRange<CGFloat>]?

  // Only when someone presses the button for it.
  static func request() {
    let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
    _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
  }
  func refresh(_ now: Double) {
    guard Self.allowed, let app = NSWorkspace.shared.menuBarOwningApplication else {
      names = nil
      return
    }
    if app.processIdentifier != pid {
      pid = app.processIdentifier
      names = nil
      asked = 0
    }
    guard !busy, now - asked > 1.5 else { return }
    asked = now
    busy = true
    let pid = pid
    queue.async { [weak self] in
      let found = Self.read(pid)
      DispatchQueue.main.async {
        guard let self else { return }
        self.busy = false
        if self.pid == pid { self.names = found }
      }
    }
  }
  private static func read(_ pid: pid_t) -> [ClosedRange<CGFloat>]? {
    let app = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(app, 0.25)
    func value(_ e: AXUIElement, _ key: String) -> CFTypeRef? {
      var v: CFTypeRef?
      return AXUIElementCopyAttributeValue(e, key as CFString, &v) == .success ? v : nil
    }
    guard let bar = value(app, kAXMenuBarAttribute), CFGetTypeID(bar) == AXUIElementGetTypeID(),
      let items = value(bar as! AXUIElement, kAXChildrenAttribute) as? [AXUIElement], !items.isEmpty
    else { return nil }
    var out = [ClosedRange<CGFloat>]()
    for (i, item) in items.enumerated() {
      guard let p = value(item, kAXPositionAttribute), let s = value(item, kAXSizeAttribute),
        CFGetTypeID(p) == AXValueGetTypeID(), CFGetTypeID(s) == AXValueGetTypeID()
      else { return nil }
      var at = CGPoint.zero
      var size = CGSize.zero
      AXValueGetValue(p as! AXValue, .cgPoint, &at)
      AXValueGetValue(s as! AXValue, .cgSize, &size)
      if size.width > 0 { out.append(name(at.x, size.width, i == 0 ? nil : value(item, kAXTitleAttribute) as? String, bold: i == 1)) }
    }
    return out
  }
  // The name itself, in the middle of its item.
  static func name(_ x: CGFloat, _ width: CGFloat, _ title: String?, bold: Bool) -> ClosedRange<CGFloat> {
    var text = width - 16
    if let title, !title.isEmpty {
      let size = NSFont.menuBarFont(ofSize: 0).pointSize
      let font = bold ? NSFont.systemFont(ofSize: size, weight: .bold) : NSFont.menuBarFont(ofSize: 0)
      text = (title as NSString).size(withAttributes: [.font: font]).width + 4
    }
    let side = max(0, (width - max(8, text)) / 2)
    return x + side...x + width - side
  }
}

// Looks at what is on the screen, lets the story go on from there, and hands the next seconds of it to
// the system to play. In between Orbit does nothing for him.
final class PipKeeper {
  final class Window: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
    static let usual: NSWindow.CollectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    private var mending = false
    private(set) var mended = 0
    // macOS can lose track of a window that came back while a full-screen Space went away: it is then
    // missing in every full-screen app, though it counts as visible. Joining anew takes two steps.
    func keep() {
      guard isVisible, !mending, !isOnActiveSpace else { return }
      mending = true
      mended += 1
      collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
        self?.collectionBehavior = Self.usual
        self?.mending = false
      }
    }
    static func make(clicks: Bool = false) -> Window {
      let w = Window(
        contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
      w.level = PipKeeper.level
      w.collectionBehavior = usual
      w.animationBehavior = .none
      w.isOpaque = false
      w.backgroundColor = .clear
      w.hasShadow = false
      w.hidesOnDeactivate = false
      w.ignoresMouseEvents = !clicks
      w.isExcludedFromWindowsMenu = true
      return w
    }
  }
  // Above the menu bar and below the island. Only while he jumps aside is he in front of it.
  static let level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.statusWindow)) + 1)
  static let front = NSWindow.Level(rawValue: level.rawValue + 2)
  static let step = 0.04
  let bubble = BubbleKeeper()
  // A question of an AI, while he asks it. See Ask.swift.
  let card = AskKeeper()
  var asking = false, asked = 0.0
  private(set) lazy var hands = CarryKeeper(self)
  let strip = StripKeeper()
  var window: Window? { strip.window }

  // The story, and what is already known of its future. film[0] was at `base`.
  private var show: Show?
  private var film = [(show: Show, moment: Moment)]()
  private var base = 0.0
  // When it has to be looked at again.
  private var until = 0.0
  private(set) var input = Show.Input()
  // What can be seen right now.
  private(set) var moment = Moment()
  private(set) var visible = false
  // How often a new piece was worked out. For tests.
  private(set) var pieces = 0
  var brain: PipBrain {
    get { show?.he ?? PipBrain() }
    set { edit { $0.he = newValue } }
  }
  var she: NyxBrain {
    get { show?.she ?? NyxBrain() }
    set { edit { $0.she = newValue } }
  }
  // The others, as they are now.
  var mates: [PipBrain] { show?.mates ?? [] }
  func name(_ h: Held) -> Who { if case .mate(let w) = h { return w } else { return input.who } }
  // Whoever is in the hand. Someone who left meanwhile is nobody.
  subscript(_ h: Held) -> PipBrain {
    get { if case .mate(let w) = h { return show?[w] ?? PipBrain() } else { return brain } }
    set { if case .mate(let w) = h { edit { $0[w] = newValue } } else { brain = newValue } }
  }
  var trip: PipTrip? { show?.trip }
  var away: Bool? { show?.away }
  // The night for a little more than a minute. Afterwards everything is as the clock says.
  static let preview = 100.0
  private(set) var previewing = 0.0
  func previewNight(_ on: Bool, now: Double = ProcessInfo.processInfo.systemUptime) {
    previewing = on ? now + Self.preview : 0
    checked = -10
    poke()
    guard on else { return }
    DispatchQueue.main.asyncAfter(deadline: .now() + Self.preview + 0.1) { [weak self] in
      self?.checked = -10
      self?.poke()
    }
  }
  // MARK: For the hand
  var stage: NSScreen? { display }
  var world: PipWorld { input.world }
  var size: CGFloat { input.size }
  var carried: CGFloat? {
    get { input.carried }
    set { input.carried = newValue }
  }
  // What shows at this moment, and what they are doing.
  func present(_ now: Double) -> (Moment, PipBrain.Act, NyxBrain.Act)? {
    guard !film.isEmpty else { return nil }
    let f = film[min(film.count - 1, max(0, Int((now - base) / Self.step + 0.001)))]
    return (f.moment, f.show.he.act, f.show.she.act)
  }
  // Goes on from exactly here.
  func reach(_ now: Double) { advance(now) }
  // Works out the next piece right away.
  func look(at now: Double) {
    until = 0
    poke(0.001)
  }
  func spot(he x: CGFloat) -> CGFloat? { spot(.he, x) }
  func spot(_ h: Held, _ x: CGFloat) -> CGFloat? {
    guard let show else { return nil }
    // Where he came from doesn't matter while he is in the air.
    var b = self[h]
    b.seat = nil
    return Self.nearest(x, b.places(show.world(b, input)))
  }
  func spot(she x: CGFloat) -> CGFloat? {
    guard let him = brain.x, brain.alpha > 0 else { return nil }
    let half = NyxBrain.wide * input.size / 2
    return Self.nearest(
      x, (show?.hers(input) ?? input.world).gaps(2 * half).filter { $0.lowerBound <= him && him <= $0.upperBound }.map { $0.lowerBound + half...max($0.lowerBound + half, $0.upperBound - half) })
  }
  private static func nearest(_ x: CGFloat, _ all: [PipWorld.Span]) -> CGFloat? {
    all.map { min($0.upperBound, max($0.lowerBound, x)) }.min { abs($0 - x) < abs($1 - x) }
  }
  private func edit(_ change: (inout Show) -> Void) {
    guard var s = show else { return }
    change(&s)
    show = s
    film = []
  }

  private var revision = -1
  // Replaced in tests.
  var playing = PipKeeper.video
  // How long a message has been waiting for him to be ready.
  private var waited = 0.0
  private let menus = PipMenus()
  let reader = BarReader()
  private var bar = PipBar.moving
  private var since: Double?
  private var last = -10.0
  private var checked = -10.0
  private var absent = true
  private var display: NSScreen?
  private(set) var top: CGFloat = 0
  private var peeks = false
  private var typing = false
  var locked = false
  private var asleep = false
  // Nobody can see the screen.
  var dark: Bool { locked || asleep }
  // A video fills the screen. He comes back where he was, with whatever the hour brings.
  private var hidden: Bool { host.cinema.closed }
  func curtain() {
    if hidden { host.m.messages.hold() }
    checked = -10
    host.clock.tick()
    poke(0.001)
  }
  // Fewer moves and looks.
  var saving = false
  private var wake = 0.0
  private var close = false
  private var watching = [Any]()
  private var timer: Timer?
  // Tests replace what the screen shows.
  var list: () -> [[String: Any]] {
    get { reader.list }
    set { reader.list = newValue }
  }
  // Whether someone is in this part of the strip at this moment.
  func covers(_ span: ClosedRange<CGFloat>, _ now: Double) -> Bool {
    guard visible, !film.isEmpty else { return false }
    let m = film[min(film.count - 1, max(0, Int((now - base) / Self.step)))].moment
    return m.shots.contains { s in s.map { $0.alpha > 0 && $0.x > span.lowerBound - 14 && $0.x < span.upperBound + 14 } ?? false }
  }

  // The built-in display, if it has a notch.
  static var screen: NSScreen? {
    NSScreen.screens.first {
      guard let id = $0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
      else { return false }
      return CGDisplayIsBuiltin(id) != 0 && $0.safeAreaInsets.top > 0
    }
  }
  static func scale(_ name: String) -> CGFloat { name == "Big" ? 1.5 : 1 }
  static func energy(_ name: String) -> Double { name == "Calm" ? 0.6 : name == "Lively" ? 1.6 : 1 }

  // From here on it wakes itself. Tests call tick on their own instead.
  func watch() {
    let far = DistributedNotificationCenter.default()
    for (name, on) in [("com.apple.screenIsLocked", true), ("com.apple.screenIsUnlocked", false)] {
      watching.append(
        far.addObserver(forName: .init(name), object: nil, queue: .main) { [weak self] _ in
          self?.locked = on
          self?.poke()
          if !on { host.pulse() }
        })
    }
    let near = NSWorkspace.shared.notificationCenter
    for (name, on) in [(NSWorkspace.screensDidSleepNotification, true), (NSWorkspace.screensDidWakeNotification, false)] {
      watching.append(
        near.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
          self?.asleep = on
          self?.poke()
          if !on { host.pulse() }
        })
    }
    for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didActivateApplicationNotification, NSWorkspace.didWakeNotification] {
      watching.append(
        near.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
          self?.wake = ProcessInfo.processInfo.systemUptime + 1
          self?.poke()
        })
    }
    for name in [NSApplication.didChangeScreenParametersNotification, .NSSystemClockDidChange, .NSSystemTimeZoneDidChange] {
      watching.append(
        NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
          self?.checked = -10
          self?.film = []
          self?.poke()
        })
    }
    // Music, settings, the island and messages.
    watching.append(host.m.objectWillChange.sink { [weak self] in self?.poke() })
    watching.append(host.m.messages.objectWillChange.sink { [weak self] in self?.poke() })
    poke()
  }
  // Something changed. Several changes together are looked at once.
  func poke(_ after: Double = 0.03) {
    guard !watching.isEmpty else { return }
    let at = Date(timeIntervalSinceNow: after)
    if let t = timer, t.isValid, t.fireDate <= at { return }
    timer?.invalidate()
    let t = Timer(fire: at, interval: 0, repeats: false) { [weak self] _ in self?.tick() }
    t.tolerance = after > 0.5 ? 0.1 : 0
    timer = t
    RunLoop.main.add(t, forMode: .common)
  }
  func tick(_ now: Double = ProcessInfo.processInfo.systemUptime, pointer: NSPoint = NSEvent.mouseLocation) {
    guard now - last > 0.02 || now < last else { return poke() }
    let dt = max(0, min(0.5, now - last))
    last = now
    let messages = host.m.messages
    if !locked, !asleep, !asking, messages.current == nil { messages.next(urgent: hidden) }
    follow(now, pointer)
    if hands.busy, !input.on || absent || dark || hidden { hands.cancel() }
    if close || hands.over { hands.touch(now, pointer) }
    speak(dt, pointer)
    window?.keep()
    bubble.window?.keep()
    timer?.invalidate()
    if let next = rest(now) { poke(next) }
  }
  // Seconds until there is something to decide or to look up. nil when only an event can change anything.
  private func rest(_ now: Double) -> Double? {
    if locked || asleep { return nil }
    if asking { return card.visible ? 0.2 : 0.05 }
    if host.m.messages.current != nil { return bubble.window?.isVisible == true ? 0.2 : 0.1 }
    if hidden { return nil }
    if let show, show.still(input) { return input.sky ? Night.wait(host.m) + 0.5 : nil }
    if absent { return 10 }
    let look = now < wake || bar == .moving ? 0.1 : close ? (host.still ? 0.6 : 0.1) : bar == .hidden ? (saving ? 10 : 5) : saving ? 4 : 2
    return max(0.01, min(look, film.isEmpty ? look : until - now))
  }
  private var out: Bool { !visible || show?.away != false || trip != nil }
  // Messages wait while the screen is locked. Without a character they appear under the island.
  private func speak(_ dt: Double, _ pointer: NSPoint) {
    let messages = host.m.messages
    if question(dt) { return bubble.hide() }
    guard !locked, !asleep else { return bubble.hide() }
    guard let now = messages.current else {
      waited = 0
      return bubble.hide()
    }
    waited += dt
    let hidden = host.m.flag("Hide details")
    // Behind a door he is only out of sight for a moment.
    // In the hand he can't talk. He tells it as soon as he stands again.
    if hands.held == .he, waited < 14 { return bubble.hide() }
    let there = !out && brain.x != nil && ![.gone, .fadeOut].contains(brain.act)
    if there && brain.speaking, let x = brain.x, let screen = display {
      bubble.show(now, hidden: hidden, x: x, top: screen.frame.maxY - top - 2, tail: true, in: screen.frame)
    } else if out || waited > 14 || (waited > 1.5 && !there) {
      guard host.window != nil else { return }
      let screen = host.screen.frame
      let open = host.m.expanded || host.motion != nil
      let edge = open ? host.window.frame.minY : screen.maxY - host.top
      bubble.show(
        now, hidden: hidden, x: screen.midX, top: edge - screen.minY > 200 ? edge - 6 : screen.maxY - host.top - 50,
        tail: false, in: screen)
    } else {
      return
    }
    // It stays while the pointer is on it.
    if bubble.window?.frame.contains(pointer) != true { messages.seen(dt) }
  }
  private func follow(_ now: Double, _ pointer: NSPoint) {
    let m = host.m
    if now - checked > 0.5 || now < checked || revision != m.keyRevision {
      checked = now
      revision = m.keyRevision
      input.on = m.flag("Pip")
      if show == nil { show = Show(away: !input.on) }
      input.sky = m.flag("Night sky")
      // "Preview night" in Settings, at any hour.
      let demo = now < previewing
      if input.demo != demo { input.demo = demo }
      input.world.night = demo ? .evening : Night.now(m)
      let cast = Who.cast(m)
      // Somebody else is out now. Whoever is in the hand lands first.
      if hands.busy, cast.count + input.mates.count > 1, cast != [input.who] + input.mates { hands.cancel() }
      input.who = cast[0]
      input.mates = Array(cast.dropFirst())
      input.company = m.flag("Nyx")
      input.size = Self.scale(m.str("Pip size"))
      input.saving = saving
      input.energy = Self.energy(m.str("Pip energy"))
      // Away and no sky: nothing is drawn or looked up.
      if !show!.still(input) {
        display = Self.screen
        input.world.calm = host.calm
        peeks = m.flag("Peek")
        absent = display == nil
        // A video plays: he stays, and only keeps his head out of the picture.
        if peeks && playing() { peeks = false }
        typing = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown) < 4
        top = display?.safeAreaInsets.top ?? 0
      }
    }
    advance(now)
    if show!.still(input) { return stop() }
    guard !absent, !locked, !asleep, !hidden, let screen = display else {
      // Nobody could see Grub, so the switch counts at once.
      if show!.trip != nil || show!.away == input.on { show!.settle(present: input.on) }
      return stop()
    }
    let old = input
    look(now, pointer, screen)
    input.errand = m.messages.current != nil || asking
    guard film.isEmpty || now >= until || input != old || begun != input else { return }
    roll(now, screen)
  }
  // The input the film was made with.
  private var begun = Show.Input()
  private func stop() {
    film = []
    moment = Moment()
    visible = false
    hidden && !dark ? strip.leave() : strip.hide()
  }
  // Where the story has got to.
  private func advance(_ now: Double) {
    guard !film.isEmpty else { return }
    let i = min(film.count - 1, max(0, Int((now - base) / Self.step + 0.001)))
    film.removeFirst(i)
    base += Double(i) * Self.step
    show = film[0].show
    moment = film[0].moment
    // The Mac slept, or it took too long: go on from here.
    if now - base > 2 * Self.step { base = now }
  }
  // Works out what comes next, as far ahead as nothing is likely to disturb it.
  private func roll(_ now: Double, _ screen: NSScreen) {
    if film.isEmpty {
      base = now
      var s = show!
      let m = s.step(Self.step, input)
      film = [(s, m)]
      show = s
      moment = m
    } else if begun != input {
      film.removeLast(film.count - 1)
    }
    begun = input
    pieces += 1
    let ahead = close ? 1.5 : show!.alone(input) || show!.all.allSatisfy({ $0.act == .bag }) ? 30 : saving ? 20 : 10.0
    let end = Int((now - base + ahead) / Self.step) + 1
    var s = film.last!.show
    while film.count <= end, !s.still(input) {
      let m = s.step(Self.step, input)
      film.append((s, m))
    }
    // The next moment that needs more than pictures: another window level, a bubble, or a new ending.
    let first = film[0].moment
    let turn = film.firstIndex { $0.moment.front != first.front || $0.moment.speaking != first.speaking || $0.moment.sky != first.sky } ?? film.count
    until = min(base + Double(turn) * Self.step, base + Double(film.count - 1) * Self.step - (s.still(input) ? 0 : ahead * 0.1))
    visible = true
    strip.play(film.map(\.moment), step: Self.step, ago: now - base, size: input.size, screen: screen, top: top, saving: input.saving)
  }
  // What the strip looks like.
  private func look(_ now: Double, _ pointer: NSPoint, _ screen: NSScreen) {
    let m = host.m
    let f = screen.frame
    let strip = top
    let near = pointer.x >= f.minX && pointer.x <= f.maxX && pointer.y > f.maxY - strip - 30 && pointer.y <= f.maxY + 1
    close = near
    let showing = bar != .hidden
    bar = reader.read(now, age: near || now < wake || bar == .moving ? 0.09 : showing ? 1.8 : 4.5, screen: screen, strip: strip)
    let open = m.expanded || host.motion != nil
    var w = input.world
    // The small clock belongs to nobody but itself.
    let edge = host.clock.span.map { max(f.minX, $0.upperBound) } ?? f.minX
    w.strip = edge + 6...f.maxX - 6
    w.solid = solid(screen)
    w.closed = !open && host.growing == nil
    w.request = open && m.claude.current != nil
    w.music = m.liveMusic
    w.peeks = peeks && !typing && m.messages.current == nil && !asking && !open
    // A Space slides past, so nothing is where it seems. What was known still counts.
    if bar != .moving {
      w.pointer = near && pointer.y >= f.maxY - 3
      // He notices the pointer's place roughly, not every pixel of it.
      w.near = near && pointer.y > f.maxY - strip - 24 ? (pointer.x / 16).rounded() * 16 : nil
      if case .showing(let icons) = bar {
        if since == nil || near { since = now }
        w.steady = now - since! > 3
        menus.refresh(now)
        // Without the names, everything left of the island could be a menu.
        w.items = icons + (menus.names ?? [f.minX...max(f.minX, w.solid.lowerBound)])
      } else {
        since = nil
        w.items = nil
        w.steady = false
      }
    }
    input.world = w
  }
  private func solid(_ screen: NSScreen) -> ClosedRange<CGFloat> {
    var a = screen.auxiliaryTopLeftArea?.maxX ?? screen.frame.midX - 100
    var b = screen.auxiliaryTopRightArea?.minX ?? screen.frame.midX + 100
    // The open island and Home at their full size, from the moment they start to open.
    if host.window?.isVisible == true, host.screen == screen, host.m.expanded || host.motion != nil {
      let goal =
        !host.m.expanded ? 0 : host.m.island ? IslandOutline.windowWidth
        : host.m.full ? screen.frame.width : CGFloat(host.m.num("Width")) + 2 * host.homeShoulder
      let half = max(goal, host.m.expanded ? 0 : host.window.frame.width) / 2
      a = min(a, screen.frame.midX - half)
      b = max(b, screen.frame.midX + half)
    } else if host.window?.isVisible == true, host.screen == screen, !host.m.idleHidden || host.m.presence > 0 {
      a = min(a, screen.frame.midX - host.compactWidth / 2)
      b = max(b, screen.frame.midX + host.compactWidth / 2)
    }
    return a - 1...b + 1
  }
  static func picture(_ who: Who, _ pose: PipPose, _ left: Bool) -> CGImage {
    PixelArt.image(who.dots(pose), who.colors, width: PipArt.width, flipped: left)
  }
  // A player or browser in front that keeps the display awake is playing a video.
  static let players: Set<String> = [
    "com.apple.TV", "com.apple.QuickTimePlayerX", "org.videolan.vlc", "com.colliderli.iina",
    "com.apple.Safari", "com.google.Chrome", "com.brave.Browser", "com.microsoft.edgemac",
    "org.mozilla.firefox", "company.thebrowser.Browser", "com.operasoftware.Opera",
  ]
  static func video() -> Bool {
    guard let id = NSWorkspace.shared.frontmostApplication?.bundleIdentifier, players.contains(id) else { return false }
    var all: Unmanaged<CFDictionary>?
    guard IOPMCopyAssertionsStatus(&all) == kIOReturnSuccess,
      let on = all?.takeRetainedValue() as? [String: Int]
    else { return false }
    return (on["PreventUserIdleDisplaySleep"] ?? 0) + (on["NoDisplaySleepAssertion"] ?? 0) > 0
  }
}
struct PipSettings: View {
  @State private var allowed = PipMenus.allowed
  @EnvironmentObject var m: Model
  var body: some View {
    Toggle("Character", isOn: setting("Pip"))
    Toggle("Night sky", isOn: setting("Night sky"))
    Text("Each works without the other. The sky has the moon, stars and shooting stars from the evening until the morning. He has his campfire with or without it.")
      .font(UI.note).foregroundStyle(UI.dim).fixedSize(horizontal: false, vertical: true)
    CinemaSettings()
    CornerSettings()
    CastSettings()
    Toggle("With the panther", isOn: setting("Nyx"))
    if m.flag("Nyx") { NameField(title: "Panther's name", key: Who.panther, usual: "Nyx") }
    choice("Pip size", ["Small", "Big"], label: "Size")
    choice("Pip energy", ["Calm", "Normal", "Lively"], label: "Energy")
    NightTimes()
    NightPreview()
    Toggle("Pick up with the pointer", isOn: setting("Pick up"))
    Text("Press and drag to pick him up. Hold him too long and he gets cross. Clicks beside him go through as always.")
      .font(UI.note).foregroundStyle(UI.dim).fixedSize(horizontal: false, vertical: true)
    Toggle("Sometimes peek below the strip", isOn: setting("Peek"))
    Toggle("Hide details in messages", isOn: setting("Hide details"))
    if allowed {
      Text("The character can see where menu names are, so he can also stay between them.")
        .font(UI.note).foregroundStyle(UI.dim).fixedSize(horizontal: false, vertical: true)
    } else {
      Text(
        "While the menu bar shows, the character stays between the icons on the right. With Accessibility access he can also stay between the menu names on the left. Orbit uses it only to read where those names are."
      ).font(UI.note).foregroundStyle(UI.dim).fixedSize(horizontal: false, vertical: true)
      Button("Allow menu names") { PipMenus.request() }
        .onReceive(Timer.publish(every: 2, on: .main, in: .common).autoconnect()) { _ in
          allowed = PipMenus.allowed
        }
    }
  }
}
// Shows the campfire at any hour, with the guitar and the cooking.
struct NightPreview: View {
  @EnvironmentObject var m: Model
  @State private var on = false
  var body: some View {
    HStack {
      Button(on ? "Stop preview" : "Preview night") { set(!on) }.disabled(!m.flag("Pip") && !m.flag("Night sky"))
      Text(on ? "Look at the top of the built-in screen, beside Orbit." : m.flag("Pip") ? "A minute and a half at the campfire, at any hour." : "The sky for a minute and a half, at any hour.")
        .font(UI.note).foregroundStyle(UI.dim).fixedSize(horizontal: false, vertical: true)
    }
    .onAppear { on = ProcessInfo.processInfo.systemUptime < host.pip.previewing }
    .task(id: on) {
      let left = host.pip.previewing - ProcessInfo.processInfo.systemUptime
      guard on, left > 0 else { return on = false }
      try? await Task.sleep(for: .seconds(left))
      if !Task.isCancelled { on = false }
    }
  }
  private func set(_ v: Bool) {
    host.pip.previewNight(v)
    on = v
  }
}

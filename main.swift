import Carbon
import Combine
import IOKit.ps
import EventKit
import SwiftUI

class Panel: NSPanel {
  // The island belongs in the menu-bar strip, above the visible work area.
  override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
    frameRect
  }
  override var canBecomeKey: Bool { true }
  override func cancelOperation(_ sender: Any?) { host.escape() }
}
let host = Host()
class Host: NSObject, NSApplicationDelegate {
  let m = Model()
  let pip = PipKeeper()
  let corner = CornerKeeper()
  let clock = TimerKeeper()
  let cinema = CinemaKeeper()
  // Runs only while the pointer is at the island or something is open.
  private(set) var attending: Timer?
  private var beat: Timer?
  private var watching = [AnyCancellable]()
  private var idleSince: TimeInterval?
  private var sampled = -100.0
  var window: Panel!, status: NSStatusItem!, hover = 0, away = 0, cycle = 0, lock = false
  var coverTask: URLSessionDataTask?
  var coverURL: URL?
  var graceUntil = Date.distantPast
  private(set) var greeting = false
  func greeted() { greeting = false }
  var motion: Frames?
  // The closed island's growth. See Presence.swift.
  var growing: Frames?
  var pace = Glide()
  var musicGoal = 0.0
  var quietSince: TimeInterval?
  var forceCalm = false
  var artURL: URL?
  var waitingForExit = false
  var openedForRequest = false
  var lastPointer = NSEvent.mouseLocation
  var lastInput = Date()
  var keys = [EventHotKeyRef]()
  func applicationDidFinishLaunching(_ notification: Notification) {
    window = Panel(
      contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
      defer: false)
    window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.statusWindow)) + 2)
    window.collectionBehavior = [
      .canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle,
    ]
    window.animationBehavior = .none
    window.isOpaque = false
    window.backgroundColor = .clear
    window.hidesOnDeactivate = false
    let view = NSHostingView(rootView: Root().environmentObject(m))
    view.sizingOptions = []
    window.contentView = view
    window.registerForDraggedTypes(Panel.taken)
    status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    status.isVisible = m.flag("Menu bar")
    status.button?.image = NSImage(
      systemSymbolName: "circle.hexagongrid.fill", accessibilityDescription: "Orbit")
    status.button?.target = self
    status.button?.action = #selector(toggle)
    let edit = NSMenu(title: "Edit")
    for (name, action, key) in [
      ("Cut", "cut:", "x"), ("Copy", "copy:", "c"), ("Paste", "paste:", "v"),
      ("Select All", "selectAll:", "a"), ("Undo", "undo:", "z"),
    ] { edit.addItem(withTitle: name, action: Selector(action), keyEquivalent: key) }
    let menu = NSMenu()
    let entry = NSMenuItem()
    menu.addItem(entry)
    entry.submenu = edit
    NSApp.mainMenu = menu
    var ev = EventTypeSpec(
      eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    InstallEventHandler(
      GetApplicationEventTarget(),
      { _, event, _ in
        var id = EventHotKeyID()
        GetEventParameter(
          event, UInt32(kEventParamDirectObject), UInt32(typeEventHotKeyID), nil,
          MemoryLayout<EventHotKeyID>.size, nil, &id)
        host.shortcut(Int(id.id))
        return noErr
      }, 1, &ev, nil, nil)
    register()
    NotificationCenter.default.addObserver(
      forName: .EKEventStoreChanged, object: m.store, queue: .main
    ) { _ in self.m.refresh() }
    NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
      self.lastInput = Date()
      if event.keyCode == 53 && self.window.isKeyWindow && NSApp.modalWindow == nil {
        self.escape()
        return nil
      }
      return event
    }
    // Clicks in other apps and on the desktop. Orbit's own menus and popovers never arrive here.
    NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown])
    { _ in self.clickedAway() }
    if m.tab == "Settings" { m.choose("Home") }
    show(false)
    waitingForExit = false
    DistributedNotificationCenter.default().addObserver(
      self, selector: #selector(spotifyChanged(_:)),
      name: Notification.Name("com.spotify.client.PlaybackStateChanged"), object: nil)
    m.tick()
    m.refresh()
    sample()
    MainActor.assumeIsolated { m.google.changed = { [weak self] in self?.m.refresh() } }
    m.claude.changed = { [weak self] in self?.showRequests() }
    m.claude.ledger.open()
    m.claude.listen()
    m.claude.checklist.open()
    m.classes.open()
    m.openTray()
    Who.moveIn()
    Night.moveIn()
    watch()
    pip.watch()
    cinema.changed = { [weak self] in self?.pip.curtain() }
    cinema.watch()
    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in self?.greet() }
    corner.pressed = { [weak self] in self.map { CharacterSwitch.toggle($0.m) } }
    corner.follow(m.flag("Corner taps"))
  }
  func applicationWillTerminate(_ notification: Notification) {
    corner.stop()
    m.classes.stop()
    m.claude.stop()
  }
  // One step back: the request, then the playlist list, then the window.
  func escape() {
    if m.claude.current != nil && m.expanded {
      m.claude.dismiss()
    } else if m.island && m.picking {
      closePicker()
    } else {
      show(false)
    }
  }
  func clickedAway() {
    guard m.expanded, !m.island, m.claude.current == nil, NSApp.modalWindow == nil,
      window.attachedSheet == nil
    else { return }
    show(false)
  }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    openIsland()
    return true
  }
  // Each keeps the number it has always had. 5, 6 and 7 are free.
  let targets: [(name: String, label: String, code: UInt32)] = [
    ("Toggle", "Space", 49), ("Today", "1", 18), ("Tray", "2", 19), ("Clipboard", "3", 20),
    ("Apps", "4", 21), ("Full Apps", "8", 28), ("Calendar", "9", 25), ("Character", "0", 29),
  ]
  func register() {
    for k in keys { UnregisterEventHotKey(k) }
    keys = []
    for i in targets.indices where !m.flag("Off" + targets[i].name) {
      var key: EventHotKeyRef?
      let mods = cmdKey | (m.str("Shortcut modifiers") == "⌥⌘" ? optionKey : controlKey)
      if RegisterEventHotKey(
        targets[i].code, UInt32(mods), EventHotKeyID(signature: 0x4f52_4254, id: UInt32(i)),
        GetApplicationEventTarget(), 0, &key) == noErr, let key
      {
        keys.append(key)
      } else {
        m.notify("Shortcut unavailable for " + targets[i].name)
      }
    }
  }
  func shortcut(_ i: Int) {
    if i == 0 {
      toggle()
      return
    }
    guard targets.indices.contains(i) else { return }
    if targets[i].name == "Character" { return CharacterSwitch.toggle(m) }
    let full = targets[i].name == "Full Apps"
    let name = full ? "Apps" : targets[i].name
    if m.expanded && !m.island && m.tab == name && m.full == full {
      show(false)
      return
    }
    m.choose(name)
    m.full = full
    show(true, true)
  }
  func openHome() {
    m.choose("Home")
    show(true, true)
  }
  func openSettings(_ section: String) {
    m.section = section
    m.choose("Settings")
    show(true, true)
  }
  func openIsland(_ focus: Bool = true) {
    m.full = false
    show(true, focus, island: true)
    if m.flag("Music enabled") { readMusic() }
    m.syncSpotify()
  }
  @objc func toggle() { if m.expanded { show(false) } else { openIsland() } }
  var screen: NSScreen {
    NSScreen.screens.first { $0.localizedName == m.str("Display") } ?? NSScreen.screens[0]
  }
  var top: CGFloat { max(screen.safeAreaInsets.top, CGFloat(m.num("Notch height"))) }
  // Opens Home by itself with the question which AI you use, a single time. It doesn't take the
  // keyboard, and stays until the pointer has been there.
  func greet() {
    guard Welcome.due(m), !defaults.bool(forKey: "AI shown"), !m.expanded, !pip.dark else { return }
    defaults.set(true, forKey: "AI shown")
    m.choose("Home")
    show(true)
    greeting = true
  }
  func show(_ open: Bool, _ focus: Bool = false, island: Bool = false) {
    let wasIsland = m.island
    let wasHome = m.expanded && !m.island
    let toHome = open && !island
    // Already on its way back into the notch.
    if !open && !m.expanded && motion != nil { return }
    m.closePicker()
    greeting = false
    graceUntil =
      island && focus && !inside(NSEvent.mouseLocation)
      ? Date().addingTimeInterval(2.5) : .distantPast
    let interrupted = motion != nil
    let still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    // Home also animates with Reduce Motion, but only as a fade.
    let home = (toHome && (!wasHome || interrupted) || wasHome && !open)
      && window.isVisible && status != nil
    let animated =
      home
      || (island && !m.expanded || wasIsland && !open) && window.isVisible && status != nil
        && !still
    freezeMusic()
    if animated && open && !m.expanded && !interrupted {
      // Start from the shape on screen, which can be narrower than its window.
      let f = screen.frame
      let w = compactWidth
      window.setFrame(
        NSRect(x: f.midX - w / 2, y: f.maxY - top, width: w, height: top), display: false)
    }
    motion?.invalidate()
    motion = nil
    if home {
      m.morph.begin(opening: open, from: m, inset: compactInset)
      m.reveal = 1
    } else if m.morph.active {
      // The player opens over a closing Home, from its current size.
      m.morph.end()
      m.reveal = animated && open ? 0 : 1
    } else if !animated || !interrupted {
      m.reveal = animated && open ? 0 : 1
    }
    m.closingPlayer = animated && !open && !home
    m.island = open && island
    if open && !island && !m.expanded && !m.flag("Remember tab") && !focus { m.choose("Home") }
    m.expanded = open
    lastInput = Date()
    waitingForExit = !open && (focus || inside(NSEvent.mouseLocation))
    hover = 0
    away = 0
    if !open {
      m.full = false
      window.resignKey()
    } else {
      if m.flag("Haptics") {
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
      }
      if !island { m.refresh() }
    }
    layout(animate: animated, home: home)
    if open && focus { window.makeKeyAndOrderFront(nil) }
  }
  func layout(animate: Bool = false, home: Bool = false) {
    if motion != nil { return }
    let s = screen
    let f = s.frame
    let hidden =
      (m.flag("Hide without notch") && s.safeAreaInsets.top == 0)
      || (m.flag("Hide mirrored") && CGDisplayIsInMirrorSet(CGMainDisplayID()) != 0)
      || (m.flag("Hide fullscreen") && s.visibleFrame.maxY == f.maxY)
    // While a class is recorded, its red dot has to be seen.
    if hidden && !m.expanded && m.recording == nil {
      window.orderOut(nil)
      return
    }
    let w =
      m.expanded
      ? (m.island ? IslandOutline.windowWidth : m.full ? f.width : CGFloat(m.num("Width")) + 2 * homeShoulder)
      : animate ? compactWidth : compactWindow
    let h =
      m.expanded ? (m.island ? playerHeight : m.full ? f.height : CGFloat(m.num("Height"))) : top
    let rect = NSRect(
      x: f.midX - min(w, f.width) / 2, y: f.maxY - min(h, f.height), width: min(w, f.width),
      height: min(h, f.height)
    ).integral
    if home {
      morphHome(to: rect, opening: m.expanded)
    } else if animate {
      transition(to: rect, opening: m.island)
    } else if window.frame != rect {
      window.setFrame(rect, display: true)
    }
    if !window.isVisible { window.orderFrontRegardless() }
    window.hasShadow = false
    window.ignoresMouseEvents = false
    window.alphaValue = 1
  }
  // Everything that tells Orbit about a change by itself, so it doesn't have to keep asking.
  private func watch() {
    listen()
    NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged]) { [weak self] e in
      self?.pointerMoved()
      return e
    }
    m.$playing.removeDuplicates().receive(on: DispatchQueue.main).sink { [weak self] _ in self?.followMusic() }.store(in: &watching)
    m.$keyRevision.dropFirst().receive(on: DispatchQueue.main).sink { [weak self] _ in
      self?.followMusic()
      self?.power()
      self?.clock.tick()
    }.store(in: &watching)
    m.$expanded.removeDuplicates().receive(on: DispatchQueue.main).sink { [weak self] on in
      self?.attend()
      self?.clock.tick()
      if on { self?.pulse() } else { DispatchQueue.main.asyncAfter(deadline: .now() + 10) { if self?.m.expanded == false { self?.lighten() } } }
    }.store(in: &watching)
    m.$running.removeDuplicates().receive(on: DispatchQueue.main).sink { [weak self] _ in
      self?.layout()
      self?.pulse()
    }.store(in: &watching)
    DistributedNotificationCenter.default().addObserver(
      self, selector: #selector(musicChanged(_:)), name: Notification.Name("com.apple.Music.playerInfo"), object: nil)
    let center = NSWorkspace.shared.notificationCenter
    for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
      center.addObserver(forName: name, object: nil, queue: .main) { [weak self] n in
        let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
        if ["com.spotify.client", "com.apple.Music"].contains(app?.bundleIdentifier ?? "") { self?.sample() }
      }
    }
    center.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
      self?.layout()
      self?.clock.tick()
    }
    center.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
      self?.corner.again()
      self?.m.refresh()
      self?.pulse()
    }
    NotificationCenter.default.addObserver(
      forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
    ) { [weak self] _ in
      self?.layout()
      self?.clock.tick()
    }
    NotificationCenter.default.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { [weak self] _ in self?.power() }
    if let source = IOPSNotificationCreateRunLoopSource({ _ in
      host.sample(music: false)
      host.power()
    }, nil)?.takeRetainedValue() {
      CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
    }
    pressure.setEventHandler { [weak self] in self?.lighten() }
    pressure.resume()
    power()
  }
  // The Mac runs short of memory.
  private let pressure = DispatchSource.makeMemoryPressureSource(eventMask: [.warning, .critical], queue: .main)
  // Gives back what can be made again, and the room that closed pages left behind.
  func lighten() {
    FlipArt.forget()
    pip.strip.forget()
    malloc_zone_pressure_relief(nil, 0)
  }
  // Whether to do less, looked up again whenever the power or the setting changes.
  private(set) var saving = false
  func power() {
    saving = Saver.on(m)
    pip.saving = saving
    pulse()
  }
  @objc func musicChanged(_ note: Notification) {
    DispatchQueue.main.async { if self.m.str("Player") == "Music", self.m.flag("Music enabled") { self.readMusic() } }
  }
  private var close: Bool {
    let p = NSEvent.mouseLocation
    return p.y > screen.frame.maxY - top - 34
  }
  // The pointer only matters near the top. Far away from there Orbit doesn't listen for as long as the
  // pointer needs to get there, instead of waking up for every movement.
  private var ears: Any?
  private(set) var heard = 0
  private func listen() {
    guard ears == nil else { return }
    ears = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged]) { [weak self] _ in self?.pointerMoved() }
  }
  private func deaf() {
    if let ears { NSEvent.removeMonitor(ears) }
    ears = nil
  }
  static func nap(_ below: CGFloat, saving: Bool) -> Double { min(saving ? 0.4 : 0.25, max(0.03, Double(below) / 3500)) }
  func pointerMoved() {
    heard += 1
    guard attending == nil else { return }
    if close { return attend() }
    guard ears != nil else { return }
    deaf()
    let below = screen.frame.maxY - top - 34 - NSEvent.mouseLocation.y
    let t = Timer(timeInterval: Self.nap(below, saving: saving), repeats: false) { [weak self] _ in
      guard let self, self.attending == nil else { return }
      if self.close { self.attend() } else { self.listen() }
    }
    t.tolerance = 0.02
    RunLoop.main.add(t, forMode: .common)
  }
  // Follows the pointer closely for as long as it matters.
  func attend() {
    idleSince = nil
    guard attending == nil else { return }
    deaf()
    follow(every: 0.025)
  }
  private func follow(every step: Double) {
    attending?.invalidate()
    let t = Timer(timeInterval: step, repeats: true) { [weak self] _ in
      guard let self else { return }
      // Behind a lock or a dark display there is no pointer to follow. pulse() goes on afterwards.
      if self.pip.dark { return self.rest() }
      self.poll(Int((step * 1000).rounded()))
      let now = ProcessInfo.processInfo.systemUptime, p = NSEvent.mouseLocation
      if p != self.rested.at { self.rested = (p, now) }
      // Home needs no close look, unless something in it is being dragged. Nor does the island while the pointer rests.
      let calm = self.m.expanded && (!self.m.island || self.still) && self.motion == nil && !self.holding || self.pip.hands.over && self.still
      if self.m.expanded || self.motion != nil || self.pip.hands.over || self.pip.hands.busy || self.close && now - self.rested.since < 2 {
        self.idleSince = nil
        let wanted = calm ? 0.1 : 0.025
        if wanted != step { self.follow(every: wanted) }
      } else if let since = self.idleSince, now - since > 0.5 {
        self.rest()
      } else if self.idleSince == nil {
        self.idleSince = now
      }
    }
    t.tolerance = step > 0.05 ? 0.02 : 0
    attending = t
    RunLoop.main.add(t, forMode: .common)
  }
  private func rest() {
    attending?.invalidate()
    attending = nil
    listen()
  }
  private var rested = (at: NSPoint.zero, since: 0.0)
  var still: Bool { ProcessInfo.processInfo.systemUptime - rested.since > 2 }
  // The clock, timers, what is due and the clipboard, which macOS doesn't announce.
  func pulse() {
    beat?.invalidate()
    if m.expanded, !pip.dark { attend() }
    m.tick()
    m.checkDue()
    m.keepCalendars()
    if m.expanded, !m.tray.isEmpty { m.checkTray() }
    layout()
    clock.tick()
    if status != nil, status.isVisible != m.flag("Menu bar") { status.isVisible = m.flag("Menu bar") }
    let now = ProcessInfo.processInfo.systemUptime
    // Spotify and Music say when something changes. Safari doesn't, and an open island shows more.
    let often = m.expanded || m.str("Player") == "Safari" && m.flag("Live music")
    if now - sampled >= (often ? 3 : 60) {
      sampled = now
      sample()
    }
    if now - refreshed >= 60 {
      refreshed = now
      m.refresh()
    }
    let next = Saver.pause(m, saving: saving, dark: pip.dark)
    let t = Timer(timeInterval: next.wait, repeats: false) { [weak self] _ in self?.pulse() }
    t.tolerance = next.slack
    beat = t
    RunLoop.main.add(t, forMode: .common)
  }
  private var refreshed = 0.0
  func poll(_ dt: Int = 25) {
    cycle += dt / 25
    followMusic()
    if dt > 25 || cycle % 2 == 0 { pip.tick() }
    if close || pip.hands.over { pip.hands.touch(ProcessInfo.processInfo.systemUptime, NSEvent.mouseLocation) }
    if dt > 25 || cycle % 4 == 0 { clock.tick() }
    // The hand has someone in it. Orbit doesn't open for that.
    if pip.hands.busy { return }
    guard window.isVisible, !lock, NSApp.modalWindow == nil, window.attachedSheet == nil else {
      return
    }
    // A click elsewhere dismisses the playlist picker.
    if m.island && m.picking && !m.pickerBusy && m.claude.current == nil && NSEvent.pressedMouseButtons != 0
      && !inside(NSEvent.mouseLocation)
    {
      show(false)
      return
    }
    hoverTick(NSEvent.mouseLocation, dt: dt)
  }
}
if CommandLine.arguments.contains("--test") {
  let item = Item(kind: "Today", title: "C++ & café", date: Date(timeIntervalSince1970: 0))
  let u = draft(item, minutes: 30).absoluteString
  precondition(
    u.contains("C%2B%2B%20%26%20caf%C3%A9") && u.contains("19700101T000000Z/19700101T003000Z"))
  let testDate = Calendar.current.date(bySettingHour: 16, minute: 5, second: 0, of: Date())!
  precondition(clockText(testDate, false) == "16:05" && clockText(testDate, true) == "4:05 PM")
  precondition(formatTime(3661) == "01:01:01")
  let data = try JSONEncoder().encode(item)
  let result = try JSONDecoder().decode(Item.self, from: data)
  precondition(result == item)
  let suite = "OrbitTest-" + UUID().uuidString
  let scratch = UserDefaults(suiteName: suite)!
  scratch.set(data, forKey: "task")
  let stored = try JSONDecoder().decode(Item.self, from: scratch.data(forKey: "task")!)
  precondition(stored.title == item.title)
  scratch.removePersistentDomain(forName: suite)
  precondition(tabs.count == icons.count)
  print("Calendar draft, clock formats, timer, navigation and task storage passed")
} else {
  let app = NSApplication.shared
  app.delegate = host
  app.setActivationPolicy(host.m.flag("Dock") ? .regular : .accessory)
  app.run()
}

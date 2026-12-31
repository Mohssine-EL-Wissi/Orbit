// The split-flap clock, the small one in the strip, and the bar that can be dragged.
let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
let suite = "local.OrbitFlipTest"
defaults.removePersistentDomain(forName: suite)
setbuf(stdout, nil)
let m = host.m
func run(_ s: Double) { RunLoop.main.run(until: Date().addingTimeInterval(s)) }
precondition(flipText(0) == "00:00" && flipText(3599) == "59:59" && flipText(3600) == "01:00:00" && flipText(9, hours: true) == "00:00:09" && flipText(36_001) == "10:00:01" && flipText(400_000) == "111:06:40" && flipText(-4) == "00:00")
let win = NSWindow(contentRect: NSRect(x: -3000, y: -3000, width: 400, height: 100), styleMask: [.borderless], backing: .buffered, defer: false)
let v = FlipView(frame: NSRect(x: 0, y: 0, width: 400, height: 80)); win.contentView!.addSubview(v); win.orderFrontRegardless()
v.show("09:58", .large, .white); precondition(v.folds == 0 && v.layer!.sublayers!.count == 4)
v.show("09:58", .large, .white); precondition(v.folds == 0)
v.show("09:57", .large, .white); precondition(v.folds == 1); v.show("10:00", .large, .white); precondition(v.folds == 3)
v.show("01:00:00", .large, .white); precondition(v.folds == 3 && v.layer!.sublayers!.count == 6 && v.intrinsicContentSize == NSSize(width: 344, height: 104) && FlipSize.medium.size("01:00:00").width < 250)
host.forceCalm = true; v.show("01:00:01", .large, .white); precondition(v.folds == 3); host.forceCalm = false
win.orderOut(nil)
do { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!
  func t(_ h: Int, _ m: Int, _ s: Int, _ twelve: Bool) -> String { flipText(Date(timeIntervalSince1970: Double(h * 3600 + m * 60 + s)), twelve: twelve, c) }
  precondition(t(0, 5, 9, false) == "00:05:09" && t(0, 5, 9, true) == "12:05:09" && t(12, 0, 0, true) == "12:00:00" && t(23, 59, 1, true) == "11:59:01" && t(23, 59, 1, false) == "23:59:01")
  // Two digits always fit on a tile, also three.
  for s in [FlipSize.large, .medium, .small] { for x in ["00", "88", "111"] { let i = NSBitmapImageRep(cgImage: FlipArt.card(x, s, 2, .orange)); let w = i.pixelsWide
    for y in 0..<w { for e in [1, w - 2] { if let c = i.colorAt(x: e, y: y), c.alphaComponent > 0.5 { precondition(c.redComponent < 0.5, "\(x) touches the edge") } } } } } }
print("Only the cards that change fold, once, and none with Reduce Motion")

// MARK: A second is one look
m.mode = "Countdown"; m.resetTimer(); precondition(!m.paused); m.toggleTimer()
precondition(m.nextSecond() > 0 && m.nextSecond() <= 1)
let at = m.deadline.addingTimeInterval(-299.25); precondition(abs(m.nextSecond(at) - 0.25) < 0.001)
m.toggleTimer(); m.seconds = 300; precondition(m.paused); m.resetTimer(); precondition(!m.paused)
m.mode = "Stopwatch"; m.resetTimer(); precondition(!m.paused); m.toggleTimer(); let sw = m.deadline.addingTimeInterval(7.25); precondition(abs(m.nextSecond(sw) - 0.75) < 0.001); m.toggleTimer(); m.resetTimer()
m.mode = "Countdown"; m.resetTimer()

// MARK: The small clock
if let screen = PipKeeper.screen {
  host.window = Panel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
  let view = NSHostingView(rootView: Root().environmentObject(m)); view.sizingOptions = []; host.window.contentView = view
  host.status = NSStatusBar.system.statusItem(withLength: 0); host.status.isVisible = false; host.layout()
  func icon(_ x: Int) -> [String: Any] { [kCGWindowBounds as String: ["X": x, "Y": 0, "Width": 40, "Height": 33] as NSDictionary, kCGWindowLayer as String: 25, kCGWindowOwnerPID as String: Int32(9), kCGWindowAlpha as String: 1.0] }
  var windows = [[String: Any]](), looks = 0
  host.pip.list = { looks += 1; return windows }; host.pip.playing = { false }
  let k = host.clock, away = NSPoint(x: screen.frame.midX, y: screen.frame.minY + 200)
  var now = 100.0
  func tick(_ p: NSPoint? = nil) { now += 1; k.tick(now, pointer: p ?? away) }
  tick(); precondition(!k.shown && k.span == nil && k.window == nil)
  m.toggleTimer(); tick(); precondition(k.shown && k.window!.ignoresMouseEvents && k.window!.frame.minX == screen.frame.minX + 12 && k.window!.frame.height == 26 && k.window!.frame.maxY <= screen.frame.maxY && k.window!.frame.minY >= screen.frame.maxY - 32)
  precondition(!m.islandTimer && host.compactWidth == host.notchWidth)
  windows = [icon(1300)]; tick(); precondition(!k.shown)
  let gone = Date().addingTimeInterval(4); while k.window!.isVisible { precondition(Date() < gone); run(0.02) }
  precondition(!k.shown)
  windows = []; tick(); precondition(k.shown && k.window!.isVisible)
  // The pointer goes up for the menu bar, or the island or Home opens.
  tick(NSPoint(x: 700, y: screen.frame.maxY)); precondition(!k.shown); tick(); precondition(k.shown)
  m.expanded = true; tick(); precondition(!k.shown); m.expanded = false; tick(); precondition(k.shown)
  // Paused it stays, dimmed. Reset it goes.
  m.toggleTimer(); m.seconds = 200; tick(); precondition(k.shown && k.view.alphaValue == 0.4); m.toggleTimer(); tick(); precondition(k.view.alphaValue == 1)
  let folds = k.view.folds; looks = 0; m.seconds = 199; tick(); m.seconds = 198; tick(); precondition(k.view.folds - folds <= 2 && looks <= 2)
  defaults.set(false, forKey: "Strip timer"); tick(); precondition(!k.shown && m.islandTimer && host.compactWidth > host.notchWidth + 100); defaults.removeObject(forKey: "Strip timer")
  // Hidden it takes no room, looks at nothing and draws nothing, and the timer goes on.
  do { let b: Binding<Bool> = setting("Strip timer"); b.wrappedValue = false; tick(); let f = k.view.folds; looks = 0
    for n in 0..<50 { m.seconds = 190 - n; tick() }
    precondition(k.span == nil && !k.shown && k.view.folds == f && looks == 0 && m.running && UserDefaults(suiteName: suite)!.object(forKey: "Strip timer") as? Bool == false)
    m.seconds = 198; b.wrappedValue = true; tick(); precondition(k.shown && k.span != nil); defaults.removeObject(forKey: "Strip timer") }
  tick()
  // He and his panther never walk into it.
  for (n, who) in Who.allCases.enumerated() {
    defaults.set(who.rawValue, forKey: "Character"); m.keyRevision += 1
    let keeper = PipKeeper(); keeper.list = { [] }; keeper.playing = { false }
    var t = 1000.0 * Double(n + 1), inside = 0.0
    for i in 0..<4000 { t += 0.05; keeper.tick(t, pointer: away)
      for s in keeper.moment.shots.compactMap({ $0 }) where s.alpha > 0 && s.x - 5 < k.span!.upperBound { inside += 0.05; precondition(i < 60, "\(who) \(s.x)") } }
    precondition(inside < 3); keeper.strip.hide()
  }
  // It appears where he stands: he leaves first.
  let keeper = host.pip
  m.resetTimer(); tick(); precondition(k.span == nil)
  var t = 9000.0; for _ in 0..<40 { t += 0.05; keeper.tick(t, pointer: away) }
  keeper.brain = { var b = keeper.brain; b.put(40, left: true, calm: true); return b }()
  m.toggleTimer(); k.tick(t, pointer: away); precondition(k.span != nil)
  var clear = 0.0; while keeper.moment.shots.contains(where: { $0 != nil && $0!.alpha > 0 && $0!.x < k.span!.upperBound }) || clear == 0 { t += 0.05; clear += 0.05; keeper.tick(t, pointer: away); precondition(clear < 4) }
  print("He made room in \(String(format: "%.1f", clear)) s")
  m.resetTimer(); k.tick(t + 1, pointer: away); keeper.strip.hide(); host.window.orderOut(nil); defaults.removeObject(forKey: "Character")
  print("The small clock shows only beside a hidden menu bar, dims when paused, and nobody walks into it")
}

// MARK: Which clocks show
precondition(m.flag("Strip timer") && m.flag("Window clock") && m.flag("Clock page"))
do { func shot(_ tab: String) -> Data { m.tab = tab; m.expanded = true; let h = NSHostingView(rootView: Root().environmentObject(m).frame(width: 738, height: 450)); h.frame = NSRect(x: 0, y: 0, width: 738, height: 450); h.layoutSubtreeIfNeeded(); run(0.1)
    let b = h.bitmapImageRepForCachingDisplay(in: h.bounds)!; h.cacheDisplay(in: h.bounds, to: b); return b.representation(using: .png, properties: [:])! }
  defaults.set(true, forKey: AITool.asked); defaults.set(true, forKey: "Show clock"); m.mode = "Focus"; m.resetTimer()
  let on = shot("Timers"); defaults.set(false, forKey: "Clock page"); let page = shot("Timers"); defaults.set(false, forKey: "Window clock"); let none = shot("Timers"); precondition(on != page && page != none)
  defaults.set(false, forKey: "Show clock"); defaults.set(true, forKey: "Clock page"); defaults.set(true, forKey: "Window clock"); m.expanded = false
  // The eye is at the top right, without words, and its two states look different.
  func corner(_ d: Data, _ x: ClosedRange<Double>, _ y: ClosedRange<Double>) -> Int { let b = NSBitmapImageRep(data: d)!, k = Double(b.pixelsWide) / 738; var n = 0
    for i in Int(x.lowerBound * k)..<Int(x.upperBound * k) { for j in Int(y.lowerBound * k)..<Int(y.upperBound * k) where b.colorAt(x: i, y: j)!.brightnessComponent * b.colorAt(x: i, y: j)!.alphaComponent > 0.3 { n += 1 } }; return n }
  let top = Double(host.top) + 2, eye = shot("Timers"), other = shot("Notes"); defaults.set(false, forKey: "Strip timer"); let shut = shot("Timers"); defaults.removeObject(forKey: "Strip timer")
  precondition(corner(eye, 676...704, top...top + 34) > 20 && eye != shut && corner(eye, 676...704, top...top + 34) != corner(shut, 676...704, top...top + 34) && other != eye)
  m.expanded = false
  for k in ["Show clock", "Clock page", "Window clock"] { defaults.removeObject(forKey: k) }
  print("Each clock has its own switch, and a hidden one does nothing") }

// MARK: The bar
precondition(Model.bar(148, window: 700) == 148 && Model.bar(20, window: 700) == UI.icons && Model.bar(79, window: 700) == UI.icons && Model.bar(85, window: 700) == UI.named && Model.bar(900, window: 1200) == 260)
for w in stride(from: 640.0, through: 1200, by: 10) { let most = Model.bar(900, window: w); precondition(most >= UI.named && w - 28 - 25 - most >= 440 - 1 || w < 640, "\(w)") }
precondition(m.barWidth == 148 && !m.narrow)
m.dragging = 60; precondition(m.narrow && m.num(Model.bar) == 148); m.endDrag(); precondition(m.num(Model.bar) == 42 && m.dragging == nil && Model().barWidth == 42)
m.setBar(170); precondition(Model().barWidth == 170); m.setBar(UI.sidebar)
// Nothing closes Home while the edge is held, wherever the pointer is.
m.expanded = true; m.island = false; m.dragging = 200
host.window = host.window ?? Panel(contentRect: .zero, styleMask: [.borderless], backing: .buffered, defer: false)
precondition(host.holding)
for _ in 0..<50 { host.away = 99_999; host.follow(edge: true) }
precondition(m.expanded && host.away == 0 && m.dragging == 200); host.follow(edge: false); precondition(m.dragging == nil && m.barWidth == 200 && !host.holding)
m.expanded = false
// Icons only: every tool keeps its name for a tooltip and for VoiceOver.
for (name, w) in [("narrow", UI.icons), ("default", UI.sidebar), ("wide", 220)] {
  m.setBar(w)
  for t in tabs where t != "Mirror" { m.tab = t; m.expanded = true
    let h = NSHostingView(rootView: Root().environmentObject(m).frame(width: 738, height: 450)); h.frame = NSRect(x: 0, y: 0, width: 738, height: 450); h.layoutSubtreeIfNeeded()
    precondition(h.fittingSize.width <= 738.5, "\(name) \(t) \(h.fittingSize)") }
}
m.expanded = false
defaults.removePersistentDomain(forName: suite)
print("The bar can be dragged, snaps to icons, is remembered, and every page fits beside it")

// MARK: The add button and its badges
do {
  typealias B = PlaylistButton
  let marks: [SpotifyAccount.Mark] = [.add, .locked, .reconnect, .waiting]
  precondition(marks.map(B.symbol) == ["plus.circle", "plus.circle", "plus.circle", "ellipsis.circle"] && marks.map(B.need) == [nil, .lock, .reconnect, nil] && RingSign.Need.lock.badge != RingSign.Need.reconnect.badge)
  precondition(marks.map(B.hint) == ["", "Unlock Spotify", "Reconnect Spotify", ""] && B.label("x", .locked) == "Spotify is locked. Click to unlock" && B.label("x", .reconnect) == "Reconnect Spotify")
  let states: [(String, RingSign)] = [("plus", RingSign(symbol: "plus.circle")), ("lock", RingSign(symbol: "plus.circle", need: .lock)), ("hover", RingSign(symbol: "plus.circle", need: .lock, hint: "Unlock Spotify", hovered: true)),
    ("turning", RingSign(symbol: "plus.circle", need: .lock, work: .turning)), ("opened", RingSign(symbol: "plus.circle", work: .opened)), ("reconnect", RingSign(symbol: "plus.circle", need: .reconnect)), ("saved", RingSign(symbol: "checkmark.circle.fill", color: UI.saved))]
  func draw<V: View>(_ v: V, _ size: CGSize, _ scale: CGFloat) -> NSBitmapImageRep { let h = NSHostingView(rootView: v.frame(width: size.width, height: size.height).background(.black)); h.frame = NSRect(origin: .zero, size: size)
    let w = NSWindow(contentRect: h.frame, styleMask: [.borderless], backing: .buffered, defer: false); w.contentView = h; w.setFrameOrigin(NSPoint(x: -4000, y: -4000)); w.orderFrontRegardless(); run(0.35)
    let i = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!; i.size = size; h.cacheDisplay(in: h.bounds, to: i); w.orderOut(nil); return i }
  // Nothing orange in any of them.
  for (n, s) in states where n != "saved" { let i = draw(s, CGSize(width: 30, height: 30), 4); var bright = 0
    for x in 0..<120 { for y in 0..<120 { let c = i.colorAt(x: x, y: y)!; precondition(abs(c.redComponent - c.blueComponent) < 0.12, "\(n) has a color"); if c.redComponent > 0.6 { bright += 1 } } }; precondition(bright > 60, n) }
  do { let i = draw(states.last!.1, CGSize(width: 30, height: 30), 4); var tick = 0; for x in 50..<70 { for y in 50..<70 { if i.colorAt(x: x, y: y)!.greenComponent < 0.4 { tick += 1 } } }; precondition(tick > 30, "the checkmark has a tick") }
  if let d = ProcessInfo.processInfo.environment["FLIP_SHOTS"] {
    let row = HStack(spacing: 24) { ForEach(states.indices, id: \.self) { n in states[n].1.padding(.leading, states[n].0 == "hover" ? 80 : 0) } }.font(UI.body)
    for (n, s) in [("real", 2.0), ("big", 8.0)] { try! draw(row, CGSize(width: 420, height: 40), s).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: d + "/ring-" + n + ".png")) }
    defaults.set("Spotify", forKey: "Player"); m.mode = "Focus"; m.resetTimer(); m.toggleTimer(); m.island = true; m.expanded = true; m.reveal = 1; m.track = "A made-up song"
    try! draw(Root().environmentObject(m), CGSize(width: IslandOutline.windowWidth, height: 232), 2).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: d + "/ring-player.png"))
  }
  print("The add button keeps its ring, and its badges are white, grey and different")
}

// MARK: The red dot of a class, and the timer in the middle of the open island
do {
  // What really plays on this Mac stays out of it.
  defaults.set(false, forKey: "Music enabled"); m.playing = false; host.settleMusic(0)
  defaults.set("Spotify", forKey: "Player"); defaults.set(true, forKey: AITool.asked); defaults.set("Pip", forKey: "Character"); m.morph.end(); m.closingPlayer = false; m.art = nil; m.track = "A made-up song"
  if host.window == nil { host.window = Panel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false) }
  func snap(_ size: CGSize) -> NSBitmapImageRep { let h = NSHostingView(rootView: Root().environmentObject(m).frame(width: size.width, height: size.height)); h.frame = NSRect(origin: .zero, size: size)
    let w = NSWindow(contentRect: h.frame, styleMask: [.borderless], backing: .buffered, defer: false); w.backgroundColor = .init(white: 0.7, alpha: 1); w.contentView = h; w.setFrameOrigin(NSPoint(x: -4000, y: -4000)); w.orderFrontRegardless(); run(0.4)
    let i = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2), pixelsHigh: Int(size.height * 2), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!; i.size = size; h.cacheDisplay(in: h.bounds, to: i); w.orderOut(nil); return i }
  // Where red is, in points from the left, in the strip beside the camera.
  func red(_ i: NSBitmapImageRep, _ high: Int = 76) -> (ClosedRange<Double>, Int)? { var a = Double.infinity, b = -Double.infinity, n = 0
    for x in 0..<i.pixelsWide { for y in 0..<min(high, i.pixelsHigh) { if let c = i.colorAt(x: x, y: y), c.alphaComponent > 0.8, c.redComponent > 0.8, c.greenComponent < 0.4, c.blueComponent < 0.4 { a = min(a, Double(x) / 2); b = max(b, Double(x) / 2); n += 1 } } }
    return n == 0 ? nil : (a...b, n) }
  let d = ProcessInfo.processInfo.environment["FLIP_SHOTS"]
  func keep(_ i: NSBitmapImageRep, _ n: String) { if let d { try! i.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: d + "/dot-" + n + ".png")) } }
  let notch = host.notchWidth, camera = 2 * IslandOutline.compactShoulder
  for music in [false, true] { for timer in [0, 1499, 9000] { for sign in [nil, ClassSign(paused: false), ClassSign(paused: true)] as [ClassSign?] {
    m.resetTimer(); m.running = false; m.mode = "Focus"; if timer > 0 { m.toggleTimer(); m.seconds = timer }
    m.presence = music ? 1 : 0; m.recording = sign; let name = "\(music ? "music" : "quiet")-\(timer)-\(sign == nil ? "none" : sign!.paused ? "paused" : "on")"
    // Closed: as high as the camera, and as wide as ever but for the dot.
    m.expanded = false; m.island = false; m.reveal = 0
    precondition(m.idleHidden == (!music && sign == nil) && host.compactWidth == notch + (music ? Host.musicWidth : 0) + (sign == nil ? 0 : Host.dotWidth) + (music || sign != nil ? camera : 0), name)
    let shut = snap(CGSize(width: host.compactWindow, height: host.top)), dot = red(shut); keep(shut, "shut-" + name)
    precondition((dot != nil) == (sign != nil), name)
    if let (at, n) = dot { let edge = (host.compactWindow - host.compactWidth) / 2 + host.compactInset; precondition(at.lowerBound >= edge + 6 && at.upperBound - at.lowerBound < 9 && at.upperBound < (host.compactWindow - notch) / 2, "\(name) \(at)"); precondition(sign!.paused ? n < 170 : n > 170, "\(name) \(n)") }
    // Open, with the timer in the middle.
    m.expanded = true; m.reveal = 1
    for page in ["Player", "Notes", "Timers"] { m.island = page == "Player"; m.tab = page == "Player" ? "Home" : page
      for bar in page == "Notes" ? [CGFloat(200), UI.icons] : [m.barWidth] { m.setBar(bar)
        let i = snap(m.island ? CGSize(width: IslandOutline.windowWidth, height: host.playerHeight) : CGSize(width: 738, height: 450)); keep(i, "\(page)-\(Int(bar))-" + name)
        let r = red(i); precondition((r != nil) == (sign != nil), page + name); if let r { precondition(r.0.upperBound < i.size.width / 2 - notch / 2, "\(page) \(name) \(r.0)") } } } } } }
  // No title under the timer: it is gone only where they would touch.
  m.recording = nil; m.presence = 0; m.expanded = true; m.island = false; m.resetTimer(); m.running = false; m.setBar(200); precondition(tabs.allSatisfy { m.tab = $0; return m.titleFits })
  m.toggleTimer(); m.seconds = 9000; m.tab = "Clipboard"; precondition(!m.titleFits); keep(snap(CGSize(width: 738, height: 450)), "title"); m.tab = "Home"; precondition(m.titleFits)
  m.setBar(UI.icons); for t in tabs { m.tab = t; precondition(m.titleFits, t) }; m.setBar(200); m.tab = "Notes"
  m.recording = nil; m.resetTimer(); m.running = false; m.presence = 0; m.expanded = false; m.island = false
  print("A class is a red dot at the left, a ring when paused, inside the island in every state")
}
defaults.removePersistentDomain(forName: suite)

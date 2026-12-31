// Colors, and how the closed island follows the music. No player is contacted.
let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
let suite = "local.OrbitLookTest"
defaults.removePersistentDomain(forName: suite)
let m = host.m

// MARK: Colors
typealias RGB = SIMD3<Double>
func over(_ c: Color, _ back: RGB) -> RGB {
  let n = NSColor(c).usingColorSpace(.sRGB)!
  let a = Double(n.alphaComponent)
  return RGB(Double(n.redComponent), Double(n.greenComponent), Double(n.blueComponent)) * a
    + back * (1 - a)
}
func light(_ c: RGB) -> Double {
  func f(_ x: Double) -> Double { x <= 0.04045 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4) }
  return 0.2126 * f(c.x) + 0.7152 * f(c.y) + 0.0722 * f(c.z)
}
func contrast(_ text: Color, on back: RGB) -> Double {
  let a = light(over(text, back))
  let b = light(back)
  return (max(a, b) + 0.05) / (min(a, b) + 0.05)
}
let page = over(UI.page, .zero)
let card = over(UI.card, page)
var worst = 99.0
func check(_ name: String, _ text: Color, _ back: RGB, _ least: Double = 4.5) {
  let c = contrast(text, on: back)
  worst = min(worst, c)
  precondition(c >= least, "\(name): \(c)")
}
for (name, back) in [("page", page), ("card", card), ("island", RGB.zero)] {
  check("white on " + name, accent, back)
  check("dim on " + name, UI.dim, back)
  check("dim on field on " + name, UI.dim, over(UI.field, back))
  check("saved on " + name, UI.saved, back)
  check("warning on " + name, UI.warning, back)
  check("danger on " + name, UI.danger, over(UI.fill, back))
  for hover in [false, true] {
    for pressed in [false, true] {
      for kind in [
        Press.Kind.primary, .secondary, .icon, .danger, .link, .card, .label, .row(selected: true),
        .row(selected: false),
      ] {
        check(
          "\(kind) \(hover) \(pressed) on \(name)", Press.text(kind, hover: hover),
          over(Press.background(kind, hover: hover, pressed: pressed), back))
      }
    }
  }
}
// A switch's knob against its track, and dark text on white.
check("switch on", UI.ink, over(.white, page), 3)
check("switch off", .white, over(UI.hover, card), 3)
check("ink on white", UI.ink, over(.white, page), 7)
print(String(format: "Contrast passed. Lowest is %.1f to 1", worst))

// Only the old default moves to white. Colors chosen on purpose stay.
defaults.set("Mint", forKey: "Clock color")
defaults.set("Mint", forKey: "Date color")
defaults.set("Pink", forKey: "Focus color")
let moved = Model()
precondition(moved.str("Clock color") == "White" && moved.str("Date color") == "Mint")
precondition(moved.str("Focus color") == "Pink" && moved.str("Stopwatch color") == "White")
defaults.removePersistentDomain(forName: suite)

// No blue-green is left on any screen. Apps shows other apps' icons, so it is left out.
func pixels(_ w: Int, _ h: Int) -> NSBitmapImageRep {
  let v = NSHostingView(
    rootView: Root().environmentObject(m).frame(width: CGFloat(w), height: CGFloat(h)))
  v.frame = NSRect(x: 0, y: 0, width: w, height: h)
  v.layoutSubtreeIfNeeded()
  let b = v.bitmapImageRepForCachingDisplay(in: v.bounds)!
  v.cacheDisplay(in: v.bounds, to: b)
  return b
}
m.items = [
  Item(kind: "Today", title: "Task", date: Date().addingTimeInterval(9000)),
  Item(kind: "Counter", title: "Count", amount: 2),
]
m.expanded = true
ClaudeSetup.standard = URL(fileURLWithPath: "/tmp/orbit-no-such-folder")
ClaudeSetup.codexFolder = ClaudeSetup.standard
for t in tabs where !["Apps", "Shortcuts"].contains(t) {
  m.tab = t
  let b = pixels(738, 450)
  var white = 0
  for y in stride(from: 0, to: b.pixelsHigh, by: 2) {
    for x in stride(from: 0, to: b.pixelsWide, by: 2) {
      guard let c = b.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB), c.alphaComponent > 0.5
      else { continue }
      if c.brightnessComponent > 0.75 { white += 1 }
      precondition(
        !(c.saturationComponent > 0.2 && c.brightnessComponent > 0.2
          && (0.38...0.54).contains(c.hueComponent)), "blue-green on \(t) at \(x), \(y)")
    }
  }
  precondition(white > 200, t)
}
m.items = []
m.tab = "Home"
m.expanded = false
precondition(MonthGrid.days(of: Date(timeIntervalSince1970: 1_798_400_000)).count == 42)
print("No blue-green left on the screens")

// MARK: Island
defaults.set(false, forKey: "Hover")
host.window = Panel(
  contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
  defer: false)
let view = NSHostingView(rootView: Root().environmentObject(m))
view.sizingOptions = []
host.window.contentView = view
host.status = NSStatusBar.system.statusItem(withLength: 0)
host.status.isVisible = false
let art = NSImage(size: NSSize(width: 32, height: 32))
art.lockFocus()
NSColor.orange.setFill()
NSRect(x: 0, y: 0, width: 32, height: 32).fill()
art.unlockFocus()
do {
  // A big cover is kept at the size it is shown, whatever its shape. Anything else is no cover.
  func file(_ w: Int, _ h: Int) -> Data { NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!.representation(using: .png, properties: [:])! }
  precondition(cover(file(640, 640))!.size == NSSize(width: 330, height: 330) && cover(file(640, 320))!.size == NSSize(width: 330, height: 165) && cover(file(64, 64))!.size.width == 64 && cover(Data([1, 2])) == nil)
}
do {
  // An open island follows the pointer, but not behind a locked screen.
  func pass(_ s: Double) { RunLoop.main.run(until: Date(timeIntervalSinceNow: s)) }
  let was = m.expanded; m.expanded = true; host.waitingForExit = false; host.away = -100000
  host.attend(); pass(0.2); precondition(host.attending != nil)
  host.pip.locked = true; pass(0.3); precondition(host.attending == nil); host.pulse(); precondition(host.attending == nil)
  host.pip.locked = false; host.pulse(); precondition(host.attending != nil); pass(0.1)
  host.away = 0; m.expanded = was; pass(1.2)
  print("Nothing follows the pointer while the screen is locked")
}
m.art = art
m.track = "One"
m.playing = false
host.layout()
let notch = host.notchWidth
let idle = host.window.frame
precondition(idle.width == (notch + 12).rounded(.up) || abs(idle.width - notch - 12) <= 1)
struct Sample { let time, presence, width: Double; let frame: NSRect }
// Follows the island like the app's own timer does.
@discardableResult func run(_ seconds: Double, until stop: () -> Bool = { false }) -> [Sample] {
  var out = [Sample]()
  let start = ProcessInfo.processInfo.systemUptime
  while true {
    let t = ProcessInfo.processInfo.systemUptime - start
    if t >= seconds || stop() { return out }
    host.followMusic()
    RunLoop.main.run(until: Date().addingTimeInterval(0.008))
    out.append(
      Sample(
        time: t, presence: m.presence, width: Double(host.compactWidth), frame: host.window.frame))
  }
}
func smooth(_ s: [Sample], _ what: String) {
  for (a, b) in zip(s, s.dropFirst()) {
    precondition(abs(a.width - b.width) < 24, "\(what) jumped \(a.width) to \(b.width)")
  }
}
// Play: grows out of the bare notch.
precondition(host.compactWidth == notch && host.compactInset == 0 && m.idleHidden)
m.playing = true
let opening = run(1)
let wide = host.window.frame
precondition(Set(opening.map { Int($0.width) }).count > 8 && m.presence == 1)
precondition(zip(opening, opening.dropFirst()).allSatisfy { $0.presence <= $1.presence })
precondition(opening.allSatisfy { $0.frame == wide } && wide.midX == idle.midX)
precondition(abs(wide.width - (notch + 84)) <= 1 && host.compactWidth == notch + 84)
smooth(opening, "opening")
// Pause: the bars settle and the island holds, then shrinks to exactly the notch.
m.playing = false
let closing = run(2.4)
precondition(closing.filter { $0.time < 0.95 }.allSatisfy { $0.presence == 1 })
precondition(Set(closing.map { Int($0.width) }).count > 8)
precondition(zip(closing, closing.dropFirst()).allSatisfy { $0.presence >= $1.presence })
// The window only shrinks once the island has finished closing.
precondition(closing.allSatisfy { $0.presence == 0 || $0.frame == wide })
precondition(m.presence == 0 && host.window.frame == idle && m.idleHidden && m.shownArt == nil)
precondition(host.compactWidth == notch && host.compactInset == 0)
smooth(closing, "closing")
print("Grows out of the notch on play, holds, then shrinks back into it on pause")
// Pause and play again, or a track change: nothing moves.
m.art = art
m.playing = true
run(1)
for (gap, title) in [(0.5, "One"), (0.8, "Two"), (0.2, "Three")] {
  m.playing = false
  var s = run(gap)
  m.track = title
  m.playing = true
  s += run(0.3)
  precondition(s.allSatisfy { $0.presence == 1 && $0.frame == wide })
}
// Resume in the middle of closing: turns around where it is.
m.playing = false
run(3, until: { m.presence < 0.5 })
let low = m.presence
precondition(low > 0.1)
m.playing = true
let turned = run(1)
precondition(turned.map(\.presence).min()! > low - 0.25 && m.presence == 1)
precondition(turned.allSatisfy { $0.frame == wide })
smooth(turned, "turning around")
print("Quick toggles and track changes stay still, and resuming mid-close turns around")
// The player quits: the last cover stays until the island has closed.
m.playing = false
m.track = "Open Spotify"
m.art = nil
run(0.5)
precondition(m.shownArt != nil && m.presence == 1)
run(2)
precondition(m.presence == 0 && m.shownArt == nil && host.window.frame == idle)
// Pausing while the player is open leaves it open, and it then closes to the notch.
m.playing = true
run(1)
host.show(true, false, island: true)
run(0.8)
let player = host.window.frame
precondition(m.island && player.height == host.playerHeight)
for on in [false, true, false] {
  m.playing = on
  let s = run(1.3)
  precondition(m.island && m.expanded && s.allSatisfy { $0.frame == player })
}
host.show(false)
let shut = run(0.8)
precondition(!m.expanded && host.window.frame == idle && m.presence == 0)
precondition(shut.allSatisfy { $0.frame.width >= CGFloat(notch) - 1 })
// Opening the player while the island is closing starts from the shape on screen.
m.playing = true
run(1)
m.playing = false
run(3, until: { m.presence < 0.5 })
let part = host.compactWidth
host.show(true, false, island: true)
precondition(abs(host.window.frame.width - part) < 2)
run(0.8)
precondition(host.window.frame == player)
host.show(false)
run(2.5)
precondition(host.window.frame == idle && m.presence == 0)
print("Player quitting, and playback changes with the player open, passed")
// Switching windows or Spaces moves nothing.
m.playing = true
run(1)
for _ in 0..<4 {
  for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didActivateApplicationNotification] {
    NSWorkspace.shared.notificationCenter.post(name: name, object: NSWorkspace.shared)
  }
  precondition(run(0.2).allSatisfy { $0.presence == 1 && $0.frame == wide })
}
precondition(host.growing == nil && host.motion == nil)
// Reduce Motion: a fade at full size.
m.playing = false
run(2.5)
host.forceCalm = true
m.playing = true
let calm = run(0.6)
precondition(calm.contains { $0.presence > 0.05 && $0.presence < 0.95 })
precondition(calm.allSatisfy { $0.presence == 0 || $0.width == Double(notch + 84) })
precondition(calm.first { $0.presence == 1 }!.time < 0.4)
host.forceCalm = false
// A running timer keeps its own width, when it is shown in the island.
m.running = true
host.layout()
if PipKeeper.screen != nil { precondition(host.compactWidth == notch + 84, "\(host.compactWidth)") }
defaults.set(false, forKey: "Strip timer")
host.layout()
precondition(host.compactWidth == notch + 176)
m.running = false
host.window.orderOut(nil)
defaults.removePersistentDomain(forName: suite)
print("Space changes, Reduce Motion and timer checks passed")

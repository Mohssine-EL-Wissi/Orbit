let app = NSApplication.shared
let m = host.m
m.expanded = true
let item = Item(kind: "Today", title: "Test")
m.save(item)
precondition(Model().items.contains(item))
var done = item
done.done = true
m.save(done)
precondition(Model().items.first?.done == true)
m.remove(done)
precondition(Model().items.isEmpty)
for t in tabs {
  m.tab = t
  let root = NSHostingView(rootView: Root().environmentObject(m).frame(width: 700, height: 450))
  root.layoutSubtreeIfNeeded()
  print(t, root.fittingSize)
}
defaults.removePersistentDomain(forName: "local.OrbitSmokeTest")
m.expanded = false
m.playing = false
precondition(m.idleHidden)
m.playing = true
m.presence = 1
precondition(m.liveMusic && !m.idleHidden)
let img = NSImage(size: NSSize(width: 32, height: 32))
img.lockFocus()
NSColor.orange.setFill()
NSRect(x: 0, y: 0, width: 32, height: 32).fill()
img.unlockFocus()
m.art = img
for playing in [true, false] {
  m.playing = playing
  m.presence = playing ? 1 : 0
  let view = NSHostingView(rootView: Root().environmentObject(m).frame(width: 264, height: 33))
  view.frame = NSRect(x: 0, y: 0, width: 264, height: 33)
  view.layoutSubtreeIfNeeded()
  let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
  view.cacheDisplay(in: view.bounds, to: bitmap)
  func visible(_ x: Int, _ y: Int) -> Bool {
    (bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.5
  }
  let mid = bitmap.pixelsHigh / 2
  precondition(visible(bitmap.pixelsWide / 2, mid) == playing)
  if playing {
    let cover = bitmap.colorAt(x: bitmap.pixelsWide * 26 / 264, y: mid)!.usingColorSpace(
      .deviceRGB)!
    precondition(cover.redComponent > 0.8 && cover.blueComponent < 0.25)
    let orangeBars = (bitmap.pixelsWide * 226 / 264..<bitmap.pixelsWide).filter { x in
      (bitmap.colorAt(x: x, y: mid)?.usingColorSpace(.deviceRGB)?.redComponent ?? 0) > 0.65
    }
    precondition(orangeBars.count >= 4)
  }
  try! bitmap.representation(using: .png, properties: [:])!.write(
    to: URL(fileURLWithPath: "/tmp/Orbit-compact-\(playing).png"))
}
precondition(m.idleHidden)
m.running = true
// With the small clock in the strip the closed island stays as it was.
precondition(m.idleHidden == (PipKeeper.screen != nil))
defaults.set(false, forKey: "Strip timer")
precondition(!m.idleHidden)
defaults.removeObject(forKey: "Strip timer")
print("Music, pause, idle, timer and bar animation checks passed")
m.running = false
m.expanded = true
m.island = true
m.track = "Japanese Denim"
m.artist = "Daniel Caesar"
m.playing = true
m.updateProgress(["", "", "", "", "Sample Album", "591000", "559.0"], player: "Spotify")
precondition(m.duration == 591 && m.elapsed(at: m.sampleTime.addingTimeInterval(1)) == 560)
let island = NSHostingView(
  rootView: Root().environmentObject(m).frame(width: 520, height: host.playerHeight))
island.frame = NSRect(x: 0, y: 0, width: 520, height: host.playerHeight)
island.layoutSubtreeIfNeeded()
let shot = island.bitmapImageRepForCachingDisplay(in: island.bounds)!
island.cacheDisplay(in: island.bounds, to: shot)
func edgePixel(_ x: Int, _ y: Int) -> NSColor {
  let scale = shot.pixelsWide / 520
  return shot.colorAt(x: x * scale, y: y * scale)!.usingColorSpace(.deviceRGB)!
}
for x in [8, 511] {
  precondition(edgePixel(x, 0).alphaComponent > 0.95)
  precondition(edgePixel(x, 16).alphaComponent < 0.01)
}
for x in [19, 500] {
  let side = edgePixel(x, 70)
  precondition(
    side.alphaComponent > 0.99
      && side.redComponent + side.greenComponent + side.blueComponent < 0.01)
  precondition(edgePixel(x, 229).alphaComponent < 0.01)
}
print("Black sides, curved shoulders and transparent outer corners passed")
try! shot.representation(using: .png, properties: [:])!.write(
  to: URL(fileURLWithPath: "/tmp/orbit-player.png"))
m.playing = false
precondition(m.elapsed(at: m.sampleTime.addingTimeInterval(4)) == 559)
print("Now Playing preview, progress and pause checks passed")
host.window = Panel(
  contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
  defer: false)
defaults.set(false, forKey: "Music enabled")
host.openIsland(false)
precondition(m.island && m.expanded && host.window.frame.width == 520)
host.openHome()
precondition(
  m.tab == "Home" && !m.island && m.expanded
    && host.window.frame.width == CGFloat(m.num("Width")) + 2 * IslandOutline.shoulder)
host.show(false)
precondition(!m.expanded && !m.island)
host.window.orderOut(nil)
defaults.removePersistentDomain(forName: "local.OrbitSmokeTest")
print("Island → Home → collapse passed")
// Exercise the exact upper screen boundary, including a stationary cursor.
defaults.set(false, forKey: "Music enabled")
host.waitingForExit = false
let camera = NSPoint(x: host.screen.frame.midX, y: host.screen.frame.maxY)
print(
  "GEOMETRY", host.window.frame, camera, host.inside(camera), host.top, m.flag("Hover"),
  m.num("Hover delay"))
for _ in 0..<11 { host.hoverTick(camera, dt: 25) }
precondition(!m.expanded)
host.hoverTick(camera, dt: 25)
print("OPEN", m.expanded, m.island, host.window.frame, host.playerHeight, host.hover)
precondition(m.expanded && m.island && host.window.frame.height == host.playerHeight)
host.lastInput = Date.distantPast
for _ in 0..<400 { host.hoverTick(camera, dt: 25) }
precondition(m.island)
for _ in 0..<4 { host.hoverTick(.zero, dt: 25) }
precondition(!m.expanded)
precondition(Host.spring(0.35, opening: true, close: 0.35) > 1)
precondition(Host.spring(0.35, opening: false, close: 0.35) < 1)
host.window.orderOut(nil)
defaults.removePersistentDomain(forName: "local.OrbitSmokeTest")
print("Camera boundary, hover delay, sustained hover and departure passed")
// The bars are decoration: varied tracks, no jump at the repeat, still when paused.
var generator = SystemRandomNumberGenerator()
let tracks = (0..<4).map { BarRhythm.track($0, using: &generator) }
for track in tracks {
  precondition(track.levels.count == track.times.count && track.levels.count > 30)
  precondition(track.levels.first == track.levels.last && track.times.last == 1)
  precondition(track.levels.allSatisfy { (0...1).contains($0) })
  precondition(zip(track.times, track.times.dropFirst()).allSatisfy { $0 < $1 })
  precondition(Set(track.levels).count > 30)
}
precondition(Set(tracks.map(\.duration)).count == 4)
let barsPanel = NSPanel(
  contentRect: NSRect(x: 0, y: 0, width: 38, height: 36), styleMask: [.borderless],
  backing: .buffered, defer: false)
let bars = BarsView(large: true)
barsPanel.contentView = bars
barsPanel.orderFrontRegardless()
func barHeights() -> [CGFloat] { bars.bars.map { $0.presentation()?.bounds.height ?? -1 } }
bars.update(color: .orange, motion: .moving)
precondition(bars.bars.allSatisfy { $0.animation(forKey: BarsView.key) != nil })
var seen = [[CGFloat]]()
for _ in 0..<10 {
  RunLoop.main.run(until: Date().addingTimeInterval(0.1))
  seen.append(barHeights())
}
for i in 0..<4 { precondition(Set(seen.map { $0[i] }).count > 5, "bar \(i) did not move") }
precondition(seen.contains { Set($0).count == 4 })
bars.update(color: .orange, motion: .resting)
RunLoop.main.run(until: Date().addingTimeInterval(1))
// The repeating motion must be gone. The finished one-shot settle may linger until the next event.
precondition(bars.bars.allSatisfy { $0.animation(forKey: BarsView.key) == nil })
precondition(barHeights().allSatisfy { $0 == bars.height(0) })
bars.update(color: .orange, motion: .still)
precondition(bars.bars.allSatisfy { $0.animation(forKey: BarsView.key) == nil })
precondition(bars.hitTest(NSPoint(x: 19, y: 18)) == nil)
barsPanel.orderOut(nil)
precondition(Bundle.main.object(forInfoDictionaryKey: "NSAudioCaptureUsageDescription") == nil)
print("Bars move independently, rest when paused and hold still for Reduce Motion")
// A setting saved by an older build is ignored and does not stop the model loading.
defaults.set(true, forKey: "Audio reactive")
defaults.set(true, forKey: "Animate on window switch")
defaults.set(900, forKey: "Width")
precondition(Model().num("Width") == 900)
defaults.removePersistentDomain(forName: "local.OrbitSmokeTest")
defaults.set(false, forKey: "Music enabled")
print("Settings saved by an older build still load")
precondition(host.window.frame.maxY == host.screen.frame.maxY)
let destination = NSRect(
  x: camera.x - 260, y: camera.y - host.playerHeight, width: 520, height: host.playerHeight)
m.expanded = true
m.island = true
m.reveal = 0
host.transition(to: destination, opening: true)
RunLoop.main.run(until: Date().addingTimeInterval(0.21))
precondition(host.window.frame.height > host.top && host.window.frame.maxY == camera.y)
RunLoop.main.run(until: Date().addingTimeInterval(0.5))
precondition(host.window.frame == destination && host.motion == nil)
host.window.orderOut(nil)
print("Spring stays centered at the camera and settles at the target size")
precondition(!m.flag("Menu bar"))
// The closed island must not move when windows or Spaces change.
// Hover is off so this never follows the real pointer.
defaults.removeObject(forKey: "Music enabled")
defaults.set(false, forKey: "Hover")
host.status = NSStatusBar.system.statusItem(withLength: 0)
host.status.isVisible = false
m.playing = true
m.island = false
m.expanded = false
m.running = false
host.settleMusic(1)
let compactFrame = host.window.frame
precondition(compactFrame.height == host.top && m.liveMusic)
func compactWidth() -> Int {
  let view = NSHostingView(rootView: Root().environmentObject(m).frame(width: 264, height: 32))
  view.frame = NSRect(x: 0, y: 0, width: 264, height: 32)
  view.layoutSubtreeIfNeeded()
  let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
  view.cacheDisplay(in: view.bounds, to: bitmap)
  let row = (0..<bitmap.pixelsWide).filter {
    (bitmap.colorAt(x: $0, y: bitmap.pixelsHigh / 2)?.alphaComponent ?? 0) > 0.5
  }
  return row.count * 264 / bitmap.pixelsWide
}
// 60 polls = 1.5 seconds. Stay below 120, where poll() would query the music player.
host.cycle = 0
for n in 0..<60 {
  if n % 15 == 0 {
    NSWorkspace.shared.notificationCenter.post(
      name: NSWorkspace.activeSpaceDidChangeNotification, object: NSWorkspace.shared)
  }
  host.poll()
  RunLoop.main.run(until: Date().addingTimeInterval(0.025))
  precondition(host.window.frame == compactFrame && !m.expanded && !m.island)
  if n % 5 == 0 { precondition(compactWidth() == 252) }
}
host.window.orderOut(nil)
defaults.removePersistentDomain(forName: "local.OrbitSmokeTest")
print("Closed island stayed still at", compactFrame.width, "x", compactFrame.height, "points")

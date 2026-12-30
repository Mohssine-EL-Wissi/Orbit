import IOKit.pwr_mgt
import SwiftUI

// Whether a video, slideshow or game fills the built-in screen. An app that is only in macOS's full-screen
// mode doesn't count. It goes by the shapes in the public window list, which needs no permission: no
// titles, no pictures and no idea which site is open.
enum Cinema {
  enum Look: Equatable {
    // Something fills the screen. The number is its window.
    case filled(Int)
    case plain
    // A Space slides past, so what was known still counts.
    case moving
  }
  struct Seen: Equatable {
    var look = Look.plain
    // An app in front that could fill the screen without macOS telling anyone.
    var maybe = false
  }
  struct App: Equatable {
    var id: String
    var active: Bool
  }
  // Only the ones it was measured with.
  static let chromium: Set<String> = ["com.brave.Browser", "com.google.Chrome"]
  static let safari = "com.apple.Safari"
  // Their window has nothing but the film in it. What isn't playing could be a library.
  static let players: Set<String> = ["com.apple.QuickTimePlayerX", "com.apple.TV", "org.videolan.vlc", "com.colliderli.iina"]
  // Parts of macOS that cover the screen for a moment.
  static let system: Set<String> = ["com.apple.finder", "com.apple.dock", "com.apple.loginwindow", "com.apple.screencaptureui", "com.apple.notificationcenterui", "com.apple.Spotlight"]

  // `screen` counts from the top left, as the window list does. `known` is the window that filled it before.
  static func read(
    _ list: [[String: Any]], screen: CGRect, strip: CGFloat, own: Int32, always: Set<String>, known: Int?, app: (Int32) -> App?, awake: () -> Bool
  ) -> Seen {
    struct Win { var n: Int; var pid: Int32; var layer: Int; var r: CGRect; var alpha: Double }
    var all = [Win]()
    var icons = false
    for w in list {
      guard let b = w[kCGWindowBounds as String] as? NSDictionary, let r = CGRect(dictionaryRepresentation: b),
        let layer = w[kCGWindowLayer as String] as? Int, let pid = w[kCGWindowOwnerPID as String] as? Int32, pid != own, layer >= 0
      else { continue }
      if layer == Int(CGWindowLevelForKey(.mainMenuWindow)), r.width == screen.width, r.minX != screen.minX, r.maxX > screen.minX, r.minX < screen.maxX, r.minY < screen.minY + 6, r.maxY > screen.minY {
        return Seen(look: .moving, maybe: true)
      }
      if layer == Int(CGWindowLevelForKey(.statusWindow)), r.width < screen.width / 2, r.minY < screen.minY + 6, r.midX > screen.minX, r.midX < screen.maxX,
        (w[kCGWindowAlpha as String] as? Double ?? 1) > 0.05 { icons = true }
      // The browser's bars can be see-through and still be there.
      guard abs(r.minX - screen.minX) < 2, abs(r.width - screen.width) < 2 else { continue }
      all.append(Win(n: w[kCGWindowNumber as String] as? Int ?? 0, pid: pid, layer: layer, r: r, alpha: w[kCGWindowAlpha as String] as? Double ?? 1))
    }
    func bottom(_ w: Win) -> Bool { w.r.maxY >= screen.maxY - 2 && w.r.maxY <= screen.maxY + 2 }
    // From below the camera down to the end, or all of it.
    func area(_ w: Win) -> Bool { bottom(w) && w.r.minY >= screen.minY - 1 && w.r.minY <= screen.minY + strip + 4 }
    // A game or a slideshow over everything, the camera's strip included.
    if strip > 4, let w = all.first(where: { w in
      w.alpha > 0.9 && bottom(w) && abs(w.r.minY - screen.minY) < 2 && app(w.pid).map { $0.active && !system.contains($0.id) } ?? false
    }) {
      return Seen(look: .filled(w.n), maybe: true)
    }
    guard let front = all.first(where: { $0.layer == 0 && bottom($0) && $0.r.minY <= screen.minY + 250 }), let a = app(front.pid) else { return Seen() }
    let mine = all.filter { $0.layer == 0 && $0.pid == front.pid }
    let space = mine.contains { abs($0.r.minY - screen.minY - strip) < 4 }
    if always.contains(a.id) { return Seen(look: space && (!icons || front.n == known) ? .filled(front.n) : .plain, maybe: true) }
    if chromium.contains(a.id) { return Seen(look: area(front) && bare(mine.map(\.r), screen: screen, strip: strip) ? .filled(front.n) : .plain, maybe: true) }
    if a.id == safari {
      // A film gets a window with an empty, invisible title. Safari's own always has its toolbar there.
      let bars = mine.filter { $0.r.height < 260 }
      return Seen(look: area(front) && space && bars.count == 1 && bars[0].alpha == 0 && bars[0].r.height <= 34 ? .filled(front.n) : .plain, maybe: true)
    }
    if players.contains(a.id) {
      guard area(front), !icons || front.n == known else { return Seen(look: .plain, maybe: true) }
      return Seen(look: front.n == known || awake() ? .filled(front.n) : .plain, maybe: true)
    }
    return Seen()
  }
  // Brave and Chrome keep the tab strip and the toolbar in two windows of their own while they are in
  // full screen, and a third behind them. For a video the two wait above the screen. With the toolbar
  // hidden by choice they do so as well, and then only the third tells: around a video it has no tabs,
  // so it is lower than the other two together and the menu bar. Anything else is not taken for a video.
  static func bare(_ all: [CGRect], screen: CGRect, strip: CGFloat) -> Bool {
    let bars = all.filter { $0.height >= 20 && $0.height < 90 }
    let parked = bars.filter { $0.maxY <= screen.minY }
    let behind = all.filter { abs($0.minY - screen.minY - strip) < 4 && $0.height >= 90 && $0.height < 260 }
    guard bars.count == 2, parked.count == 2, behind.count == 1 else { return false }
    let rest = behind[0].height - parked[0].height - parked[1].height - (behind[0].minY - screen.minY)
    return rest >= -12 && rest <= -2
  }
}

// Lets a change count only after a moment.
struct Curtain {
  static let closing = 0.5
  static let opening = 0.9
  private(set) var closed = false
  private(set) var window: Int?
  private var since: Double?
  // The next look has to come soon.
  var unsure: Bool { since != nil }
  mutating func see(_ look: Cinema.Look, _ now: Double) {
    if look == .moving {
      if !closed { since = nil }
      return
    }
    var filled = false
    if case .filled(let n) = look {
      filled = true
      if closed || since == nil { window = n }
    }
    if filled == closed { return since = nil }
    if since == nil || now < since! { since = now }
    guard now - since! >= (filled ? Self.closing : Self.opening) - 0.001 else { return }
    closed = filled
    since = nil
  }
  mutating func open() { self = Curtain() }
}

// Looks when something happens: another Space or app, a click, the screen waking up. A key can start a
// video without a word from macOS, so while a browser or player fills the screen it also looks by itself.
final class CinemaKeeper {
  static let key = "Hide in video"
  static let apps = "Hide in apps"
  private(set) var curtain = Curtain()
  var closed: Bool { curtain.closed }
  private(set) var looks = 0
  private var timer: Timer?
  private var busy = 0.0
  private var watching = [Any]()
  // Replaced in tests.
  var list: () -> [[String: Any]] = { CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? [] }
  var awake = CinemaKeeper.playing
  var app: (Int32) -> Cinema.App? = { pid in
    NSRunningApplication(processIdentifier: pid).flatMap { a in a.bundleIdentifier.map { Cinema.App(id: $0, active: a.isActive) } }
  }
  var changed: () -> Void = {}

  static func playing() -> Bool {
    var all: Unmanaged<CFDictionary>?
    guard IOPMCopyAssertionsStatus(&all) == kIOReturnSuccess, let on = all?.takeRetainedValue() as? [String: Int] else { return false }
    return (on["PreventUserIdleDisplaySleep"] ?? 0) + (on["NoDisplaySleepAssertion"] ?? 0) > 0
  }
  func watch() {
    let near = NSWorkspace.shared.notificationCenter
    for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didActivateApplicationNotification, NSWorkspace.didTerminateApplicationNotification, NSWorkspace.screensDidWakeNotification] {
      watching.append(near.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in self?.stir() })
    }
    watching.append(NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in self?.stir() })
    watching.append(DistributedNotificationCenter.default().addObserver(forName: .init("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in self?.stir() })
    // The button for full screen. The click goes where it was meant to.
    if let m = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseUp, handler: { [weak self] _ in if self?.near == true { self?.stir() } }) { watching.append(m) }
    watching.append(host.m.$keyRevision.dropFirst().receive(on: DispatchQueue.main).sink { [weak self] _ in self?.stir() })
    stir()
  }
  // A browser or player was in front at the last look.
  private var near = false
  // Something happened. macOS takes a moment to finish it.
  func stir(_ now: Double = ProcessInfo.processInfo.systemUptime) {
    busy = now + 1.6
    guard !watching.isEmpty else { return }
    if let t = timer, t.isValid, t.fireDate.timeIntervalSinceNow < 0.12 { return }
    wait(0.12)
  }
  private func wait(_ s: Double) {
    timer?.invalidate()
    let t = Timer(timeInterval: s, repeats: false) { [weak self] _ in
      guard let self else { return }
      if let next = self.look() { self.wait(next) }
    }
    t.tolerance = s > 0.5 ? s * 0.2 : 0.03
    timer = t
    RunLoop.main.add(t, forMode: .common)
  }
  // Returns when to look again. nil when only an event can change anything.
  @discardableResult func look(_ now: Double = ProcessInfo.processInfo.systemUptime) -> Double? {
    let m = host.m, was = closed
    defer { if closed != was { changed() } }
    guard m.flag(Self.key), let screen = PipKeeper.screen else {
      near = false
      curtain.open()
      return nil
    }
    // Nobody sees it. It goes on when the screen is back.
    if host.pip.dark { return nil }
    looks += 1
    let main = NSScreen.screens[0].frame, f = screen.frame
    let seen = Cinema.read(
      list(), screen: CGRect(x: f.minX, y: main.maxY - f.maxY, width: f.width, height: f.height), strip: screen.safeAreaInsets.top, own: getpid(),
      always: Set(defaults.stringArray(forKey: Self.apps) ?? []), known: closed ? curtain.window : nil, app: app, awake: awake)
    near = seen.maybe
    curtain.see(seen.look, now)
    if curtain.unsure || seen.look == .moving { return 0.2 }
    if now < busy { return 0.3 }
    if closed { return 0.6 }
    return seen.maybe ? (awake() ? 1 : 4) : nil
  }
}

struct CinemaSettings: View {
  @EnvironmentObject var m: Model
  private var apps: [String] { defaults.stringArray(forKey: CinemaKeeper.apps) ?? [] }
  private func save(_ a: [String]) {
    defaults.set(a, forKey: CinemaKeeper.apps)
    m.keyRevision += 1
  }
  static func name(_ id: String) -> String {
    guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return id }
    return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
  }
  // Apps that are open now and not in the list yet.
  private var open: [(id: String, name: String)] {
    NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }
      .compactMap { a in a.bundleIdentifier.map { ($0, a.localizedName ?? $0) } }
      .filter { !apps.contains($0.0) && $0.0 != Bundle.main.bundleIdentifier && !Cinema.system.contains($0.0) }.sorted { $0.1.localizedStandardCompare($1.1) == .orderedAscending }
  }
  var body: some View {
    Toggle("Hide during full-screen video", isOn: setting(CinemaKeeper.key))
    Text("When a video, slideshow or game fills the whole screen, the character, the sky and the small timer fade out, and come back afterwards. An app that is only in full screen keeps them. Works by itself in Brave, Chrome and Safari, and in QuickTime, TV, VLC and IINA once a film plays. Ended timers and permission requests still show.")
      .font(UI.note).foregroundStyle(UI.dim).fixedSize(horizontal: false, vertical: true)
    if m.flag(CinemaKeeper.key) {
      HStack {
        Text("Always hide in these apps when full screen")
        Spacer(minLength: UI.gap)
        Menu("Add app") { ForEach(open, id: \.id) { a in Button(a.name) { save(apps + [a.id]) } } }.fixedSize()
      }
      if apps.isEmpty {
        Text("None. For apps where Orbit can't tell a video from an ordinary window, such as another browser.")
          .font(UI.note).foregroundStyle(UI.dim).fixedSize(horizontal: false, vertical: true)
      }
      ForEach(apps, id: \.self) { id in
        HStack {
          Text(Self.name(id))
          Spacer()
          Button { save(apps.filter { $0 != id }) } label: {
            Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).frame(width: 20, height: 20)
          }.buttonStyle(Press(.icon)).help("Remove").accessibilityLabel("Remove \(Self.name(id))")
        }
      }
    }
  }
}

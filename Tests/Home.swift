// Home's opening and closing, what was removed, and which calendars may be shown.
let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
let suite = "local.OrbitHomeTest"
defaults.removePersistentDomain(forName: suite)
defaults.set(false, forKey: "Hover")
defaults.set(false, forKey: "Music enabled")
let m = host.m

// MARK: Removed tools
for t in ["Web", "Assistant", "Translate"] {
  precondition(!tabs.contains(t) && !toolGroups.contains { $0.tools.contains(t) } && !Overview.quick.contains(t))
  precondition(!host.targets.contains { $0.name == t })
  m.choose(t)
  precondition(m.tab == "Home")
}
precondition(host.targets.map(\.label) == ["Space", "1", "2", "3", "4", "8", "9", "0"])
precondition(host.targets.map(\.code) == [49, 18, 19, 20, 21, 28, 25, 29])
// Saved bookmarks and settings of the removed tools are kept, and a saved place falls back to Home.
let bookmark = Item(kind: "Web", title: "Saved", body: "https://example.com")
defaults.set(try! JSONEncoder().encode([bookmark]), forKey: "items")
defaults.set("Web", forKey: "last")
defaults.set("de", forKey: "Target")
let old = Model()
precondition(old.items == [bookmark] && old.tab == "Home" && old.str("Target") == "de")
print("Removed tools are gone, and what they saved is kept")

// MARK: Calendars
func account(_ title: String, _ calendars: [String] = [], synced: Bool = true) -> CalendarAccount {
  CalendarAccount(id: title, title: title, synced: synced, calendars: calendars)
}
let google = account("Google", ["Personal"])
let byAddress = account("Private", ["someone@gmail.com", "Family"])
let icloud = account("iCloud", ["Home", "copy of someone@gmail.com"])
let work = account("Work", ["Team"])
let local = account("On My Mac", ["Google"], synced: false)
let exchange = account("Google Exchange", ["Calendar"], synced: false)
precondition(google.isGoogle && byAddress.isGoogle && account("me@gmail.com").isGoogle)
for a in [icloud, work, local, exchange] { precondition(!a.isGoogle, a.title) }
precondition(work.maybeGoogle && !icloud.maybeGoogle && !local.maybeGoogle)
let everyone = [icloud, local, exchange, work, google, byAddress]
precondition(CalendarAccount.shown(everyone, picked: []) == ["Google", "Private"])
precondition(CalendarAccount.shown(everyone, picked: ["Work"]) == ["Work"])
// Picked, but removed from the Mac since.
precondition(CalendarAccount.shown(everyone, picked: ["Old"]) == ["Google", "Private"])
// Without a Google account nothing is shown. Never iCloud instead.
precondition(CalendarAccount.shown([icloud, local, exchange, work], picked: []).isEmpty)
precondition(CalendarAccount.shown([icloud, local], picked: ["On My Mac"]).isEmpty)
print("Calendars from other accounts stay hidden")

let cal = Calendar.current
let store = m.store
func native(_ title: String, _ from: Date, _ hours: Double, allDay: Bool = false) -> EKEvent {
  let e = EKEvent(eventStore: store)
  e.title = title
  e.startDate = from
  e.endDate = from.addingTimeInterval(hours * 3600)
  e.isAllDay = allDay
  return e
}
func ev(_ title: String, _ from: Date, _ hours: Double) -> DayEvent { DayEvent(native(title, from, hours)) }
let day = cal.date(from: DateComponents(year: 2027, month: 1, day: 13))!
let days = MonthGrid.days(of: day)
let trip = ev("Trip", cal.date(byAdding: .hour, value: 20, to: day)!, 40)
let lunch = ev("Lunch", cal.date(byAdding: .hour, value: 12, to: day)!, 1)
let late = ev("Until midnight", cal.date(byAdding: .hour, value: 22, to: day)!, 2)
let table = Model.byDay([trip, lunch, late], days)
precondition(table.values.flatMap { $0 }.filter { $0.title == "Trip" }.count == 3)
precondition(table.values.flatMap { $0 }.filter { $0.title == "Until midnight" }.count == 1)
precondition(table[day]!.count == 3 && table.count == 42)
let places = columns([(9, 10), (9.5, 11), (10, 10.5), (12, 13), (8, 8.5)])
precondition(places.map(\.column) == [0, 1, 0, 0, 0] && places.map(\.of) == [2, 2, 2, 1, 1])
precondition(columns([]).isEmpty)
var d = EventDraft(at: day, minutes: 45, calendar: "none")
precondition(d.end.timeIntervalSince(d.start) == 2700 && d.problem == "Add a title.")
d.title = "  Plan  "
precondition(d.problem == nil)
d.end = d.start
precondition(d.problem != nil)
d.allDay = true
precondition(d.problem == nil)
// Without a writable Google calendar nothing can be saved.
precondition(m.save(d) == "Choose one of your Google calendars.")
let target = EKCalendar(for: .event, eventStore: store)
d.place = "Library"
let meal = native("Lunch", day, 1), lunchTitle = lunch.title
d.apply(to: meal, in: target)
precondition(meal.title == "Plan" && meal.isAllDay && meal.location == "Library" && meal.notes == nil)
precondition(meal.calendar == target)
let before = meal.title
m.schedule(Item(kind: "Today", title: "T"), target)
precondition(m.messages.queue.isEmpty && before == "Plan" && lunchTitle == "Lunch")
print("Month, day and event editing passed")

// MARK: Home opens out of the island
host.window = Panel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
let view = NSHostingView(rootView: Root().environmentObject(m))
view.sizingOptions = []
host.window.contentView = view
host.status = NSStatusBar.system.statusItem(withLength: 0)
host.status.isVisible = false
m.items = []
host.layout()
let idle = host.window.frame
let edge = host.screen.frame.maxY
struct Sample { let time, reveal, fade: Double; let frame: NSRect }
@discardableResult func follow(_ seconds: Double, until stop: () -> Bool = { false }) -> [Sample] {
  var out = [Sample]()
  let start = ProcessInfo.processInfo.systemUptime
  while true {
    let t = ProcessInfo.processInfo.systemUptime - start
    out.append(Sample(time: t, reveal: m.morph.now.reveal, fade: m.morph.fade, frame: host.window.frame))
    if t >= seconds || stop() { return out }
    RunLoop.main.run(until: Date().addingTimeInterval(0.005))
  }
}
func grows(_ s: [Sample], _ up: Bool) {
  for (a, b) in zip(s, s.dropFirst()) {
    precondition(up ? a.frame.height <= b.frame.height + 0.5 : a.frame.height + 0.5 >= b.frame.height)
    precondition(b.frame.maxY == edge && abs(b.frame.midX - idle.midX) <= 1)
  }
}
let home = NSSize(width: CGFloat(m.num("Width")) + 38, height: CGFloat(m.num("Height")))
func settled() -> Bool { host.motion == nil && !m.morph.active }
// From the player, as the house button does.
host.openIsland(false)
follow(1, until: settled)
let player = host.window.frame
host.openHome()
precondition(m.morph.active && m.morph.overPlayer && host.window.frame == player)
let opening = follow(1, until: settled)
precondition(opening.last!.frame.size == home && m.expanded && !m.island && m.tab == "Home")
precondition((0.25...0.5).contains(opening.last!.time), "\(opening.last!.time)")
precondition(Set(opening.map { Int($0.frame.height) }).count > 8)
grows(opening, true)
precondition(!host.window.hasShadow)
// And back into the notch.
host.show(false)
precondition(m.morph.closing && !host.window.hasShadow)
let closing = follow(1, until: settled)
precondition(host.window.frame == idle && !m.expanded)
precondition((0.25...0.5).contains(closing.last!.time) && Set(closing.map { Int($0.frame.height) }).count > 8)
grows(closing, false)
// Straight from the notch, turned around twice in the middle without a jump.
host.openHome()
precondition(!m.morph.overPlayer)
follow(1, until: { host.window.frame.height > 200 })
let half = host.window.frame
host.show(false)
precondition(host.window.frame == half)
host.show(false)
precondition(m.morph.closing && host.window.frame == half)
follow(1, until: { host.window.frame.height < 160 })
let low = host.window.frame
let reveal = m.morph.now.reveal
host.openHome()
precondition(host.window.frame == low && m.morph.now.reveal == reveal && !m.morph.closing)
grows(follow(1, until: settled), true)
precondition(host.window.frame.size == home)
// Choosing a tool while Home is open moves nothing.
host.openSettings("Music & mirror")
precondition(host.motion == nil && host.window.frame.size == home)
// The player opens over a closing Home.
host.show(false)
follow(1, until: { host.window.frame.height < 300 })
host.openIsland(false)
precondition(!m.morph.active && m.reveal < 0.2)
follow(1, until: { host.motion == nil })
precondition(host.window.frame == player && m.reveal == 1)
host.show(false)
follow(1, until: { host.motion == nil })
precondition(host.window.frame == idle)
print("Home opens out of the island, folds back, and turns around midway")
// While it is small, Home shows its own top middle part, so nothing slides.
func picture(_ w: Int, _ h: Int) -> NSBitmapImageRep {
  let v = NSHostingView(rootView: Root().environmentObject(m).frame(width: CGFloat(w), height: CGFloat(h)))
  v.frame = NSRect(x: 0, y: 0, width: w, height: h)
  v.layoutSubtreeIfNeeded()
  let b = v.bitmapImageRepForCachingDisplay(in: v.bounds)!
  v.cacheDisplay(in: v.bounds, to: b)
  return b
}
m.tab = "Home"
m.expanded = true
let whole = picture(738, 450)
// Black like the island, with its outline: corners curve out into the top edge, and the sides are clear.
func dot(_ b: NSBitmapImageRep, _ x: Double, _ y: Double) -> NSColor {
  let s = Double(b.pixelsWide) / 738
  return b.colorAt(x: Int(x * s), y: Int(y * s))!.usingColorSpace(.deviceRGB)!
}
let black = IslandOutline(inset: 19, radius: 24).path(in: CGRect(x: 0, y: 0, width: 738, height: 450))
for y in stride(from: 0.75, to: 449, by: 4) {
  for x in [1.0, 4, 8, 12, 16, 22, 26, 714, 718, 722, 727, 731, 736] {
    let near = [(-1.5, 0.0), (1.5, 0), (0, -1.5), (0, 1.5)].map { black.contains(CGPoint(x: x + $0.0, y: max(0.1, y + $0.1))) }
    guard Set(near).count == 1 else { continue }
    let c = dot(whole, x, y)
    precondition(near[0] ? c.alphaComponent > 0.99 && c.brightnessComponent < 0.02 : c.alphaComponent < 0.02, "outline at \(x), \(y)")
  }
}
precondition(dot(whole, 8, 0.5).alphaComponent > 0.5 && dot(whole, 5, 60).alphaComponent < 0.02)
precondition(m.str("Radius") == "24" && host.homeShoulder == IslandOutline.shoulder)
m.full = true
precondition(host.homeShoulder == 0)
m.full = false
print("Home is black and has the island's outline")
m.morph.begin(opening: true, from: m, inset: 0)
m.morph.now = .init(reveal: 1, inset: 0, radius: 0)
m.morph.size = CGSize(width: 738, height: 450)
let part = picture(500, 260)
m.morph.end()
m.expanded = false
let scale = whole.pixelsWide / 738
var lit = 0
for y in stride(from: 4, to: 240, by: 3) {
  for x in stride(from: 4, to: 496, by: 3) {
    let a = part.colorAt(x: x * scale, y: y * scale)!.usingColorSpace(.deviceRGB)!.brightnessComponent
    let b = whole.colorAt(x: (x + 119) * scale, y: y * scale)!.usingColorSpace(.deviceRGB)!.brightnessComponent
    precondition(abs(a - b) < 0.1, "moved at \(x), \(y)")
    if a > 0.5 { lit += 1 }
  }
}
precondition(lit > 50)
print("Nothing inside Home slides while it opens")
// Ways to close it without the chevron.
for close in [{ host.escape() }, { host.clickedAway() }, { host.toggle() }] {
  host.openHome()
  follow(1, until: settled)
  close()
  precondition(!m.expanded)
  follow(1, until: settled)
  precondition(host.window.frame == idle)
}
// Reduce Motion: a short fade at full size.
host.forceCalm = true
host.openHome()
precondition(host.window.frame.size == home && m.morph.fade == 0)
let fadeIn = follow(1, until: settled)
precondition(fadeIn.allSatisfy { $0.frame.size == home } && fadeIn.last!.time < 0.3)
precondition(fadeIn.contains { $0.fade > 0.1 && $0.fade < 0.9 })
host.show(false)
let fadeOut = follow(1, until: settled)
precondition(fadeOut.dropLast().allSatisfy { $0.frame.size == home } && host.window.frame == idle)
precondition(fadeOut.contains { $0.fade > 0.1 && $0.fade < 0.9 } && m.morph.fade == 1)
host.forceCalm = false
// The question which AI you use opens Home once, waits for the pointer, and is asked in Home until answered.
defaults.removeObject(forKey: AITool.asked)
host.greet()
precondition(m.expanded && !m.island && host.greeting && !host.window.isKeyWindow)
follow(1, until: settled)
for _ in 0..<400 { host.hoverTick(NSPoint(x: 5, y: 5), dt: 25) }
precondition(m.expanded && host.greeting)
host.hoverTick(NSPoint(x: host.window.frame.midX, y: host.window.frame.midY), dt: 25)
precondition(!host.greeting && m.expanded)
for _ in 0..<200 { host.hoverTick(NSPoint(x: 5, y: 5), dt: 25) }
precondition(!m.expanded)
follow(1, until: settled)
host.greet()
precondition(!m.expanded && Welcome.due(m))
print("Asks once by itself which AI you use, and waits")
host.window.orderOut(nil)
defaults.removePersistentDomain(forName: suite)
print("Escape, a click elsewhere and the shortcut close it, and Reduce Motion fades")

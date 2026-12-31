// Reminders, moving between weeks with two fingers, any length for the timers, and the look of the clock.
let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
let suite = "local.OrbitPlanTest"
defaults.removePersistentDomain(forName: suite)
for k in ["Hover", "Music enabled"] { defaults.set(false, forKey: k) }
defaults.set(true, forKey: AITool.asked)
let m = host.m, cal = Calendar.current
func rest(_ s: Double) { RunLoop.main.run(until: Date().addingTimeInterval(s)) }
func day(_ y: Int, _ mo: Int, _ d: Int, _ h: Int = 9, _ mi: Int = 0) -> Date { cal.date(from: DateComponents(year: y, month: mo, day: d, hour: h, minute: mi))! }
let shots = ProcessInfo.processInfo.environment["PLAN_SHOTS"]
func picture(_ name: String, _ tab: String, _ wait: Double = 0.3) -> CGSize {
  m.tab = tab; m.expanded = true
  let h = NSHostingView(rootView: Root().environmentObject(m).frame(width: 738, height: 450)); h.frame = NSRect(x: 0, y: 0, width: 738, height: 450)
  let w = NSWindow(contentRect: h.frame, styleMask: [.borderless], backing: .buffered, defer: false); w.contentView = h; w.setFrameOrigin(NSPoint(x: -4000, y: -4000)); w.orderFrontRegardless(); rest(wait)
  if let shots { let b = h.bitmapImageRepForCachingDisplay(in: h.bounds)!; h.cacheDisplay(in: h.bounds, to: b); try! b.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: shots + "/plan-" + name + ".png")) }
  let s = h.fittingSize; w.orderOut(nil); m.expanded = false; return s
}

// MARK: How they repeat
func one(_ d: Date, _ g: String = "", _ t: String = "Water") -> Item { Item(kind: Remind.kind, title: t, group: g, date: d, amount: cal.component(.day, from: d)) }
precondition(Remind.next(one(day(2026, 1, 5)), after: day(2026, 2, 1)) == nil)
precondition(Remind.next(one(day(2026, 1, 5), "Every day"), after: day(2026, 1, 5)) == day(2026, 1, 6))
precondition(Remind.next(one(day(2020, 1, 5), "Every day"), after: day(2026, 1, 5, 12)) == day(2026, 1, 6))
precondition(Remind.next(one(day(2026, 1, 9), "Weekdays"), after: day(2026, 1, 9)) == day(2026, 1, 12))
precondition(Remind.next(one(day(2026, 1, 5), "Every week"), after: day(2026, 1, 20)) == day(2026, 1, 26))
// The 31st: the last day of a short month, and the 31st again afterwards.
var month = one(day(2026, 1, 31), "Every month"); month.date = Remind.next(month, after: month.date)!; precondition(month.date == day(2026, 2, 28))
month.date = Remind.next(month, after: month.date)!; precondition(month.date == day(2026, 3, 31))
var leap = one(day(2028, 2, 29), "Every year"); leap.date = Remind.next(leap, after: leap.date)!; precondition(leap.date == day(2029, 2, 28))
leap.date = Remind.next(leap, after: day(2032, 1, 1))!; precondition(leap.date == day(2032, 2, 29))
precondition(Remind.times(one(day(2026, 1, 5), "Every day"), from: day(2026, 1, 1), to: day(2026, 1, 8, 0)).count == 3)
precondition(Remind.times(one(day(2026, 1, 5), "Every week"), from: day(2026, 3, 1), to: day(2026, 3, 15)).count == 2)

// MARK: Added, moved, ticked off, deleted, kept
let soon = cal.date(bySettingHour: 10, minute: 30, second: 0, of: Date())!
m.items = [Item(kind: "Today", title: "A task", date: soon)]
var r = one(soon.addingTimeInterval(40), "Every week", "  Call the library  "); m.remind(r); r = m.reminding[0]
precondition(m.reminding.count == 1 && r.title == "Call the library" && r.date == soon && r.amount == cal.component(.day, from: soon) && Model().reminding == [r])
m.tick(r, soon); precondition(!m.reminding[0].done && m.reminding[0].date == cal.date(byAdding: .day, value: 7, to: soon))
r = m.reminding[0]; r.group = ""; m.remind(r); m.tick(m.reminding[0]); precondition(m.reminding[0].done); m.tick(m.reminding[0]); precondition(!m.reminding[0].done)
m.forget(m.reminding[0]); precondition(m.reminding.isEmpty && m.items.count == 1)
precondition(!m.flag(Remind.copyKey)); m.items = []
// Weekdays set on a Saturday begins on Monday.
m.remind(one(day(2030, 1, 5), "Weekdays")); precondition(m.reminding[0].date == day(2030, 1, 7)); m.items = []
print("Reminders repeat, move on when ticked off, and are kept")

// MARK: He tells them once, also after days closed
let said = m.messages
func drain() -> [String] { var o = [String](); while true { said.next(); guard let c = said.current else { return o }; precondition(c.kind != .reminder || c.seconds == 20 && c.page == "Calendar" && c.short == "You have a reminder"); o.append(c.text); said.close() } }
let t0 = day(2026, 5, 4, 8); m.checkDue(t0); _ = drain()
m.items = [one(day(2026, 5, 4, 9), "Every day", "Vitamins"), one(day(2026, 5, 4, 9, 30), "", "Bank")]
for n in 0..<240 { m.checkDue(t0.addingTimeInterval(Double(n) * 30)) }
precondition(drain() == ["Reminder: Vitamins", "Reminder: Bank"])
// Three days closed: the newest time of a repeating one, and the single one that fell into it.
m.items.append(one(day(2026, 5, 5, 14), "", "Post"))
let again = Model(); again.items = m.items; again.checkDue(day(2026, 5, 7, 12))
let late = again.messages.queue.map(\.text); precondition(late.count == 2 && late[0].hasPrefix("Reminder from ") && late[0].hasSuffix(": Post") && late[1].hasSuffix(": Vitamins"), "\(late)")
again.checkDue(day(2026, 5, 7, 12, 1)); precondition(again.messages.queue.count == 2)
m.items = []; print("A reminder is told once at its time, and later if Orbit was closed, even for days")

// MARK: When they end
do {
  func till(_ i: Item, _ d: Date, _ c: Calendar = cal) -> Item { var i = i; i.ends = Remind.lastDay(d, c); return i }
  // The last day counts, whatever the hour, over the ends of months and years, for every kind.
  let daily = till(one(day(2026, 12, 30, 23), "Every day"), day(2027, 1, 2, 1))
  precondition(Remind.times(daily, from: day(2026, 12, 1), to: day(2027, 3, 1)) == [day(2026, 12, 30, 23), day(2026, 12, 31, 23), day(2027, 1, 1, 23), day(2027, 1, 2, 23)])
  precondition(Remind.next(daily, after: day(2027, 1, 2, 22)) == day(2027, 1, 2, 23) && Remind.next(daily, after: day(2027, 1, 2, 23)) == nil && Remind.next(daily, after: day(2030, 1, 1)) == nil)
  for (kind, start, end, n) in [("Weekdays", day(2026, 1, 9), day(2026, 1, 13), 3), ("Every week", day(2026, 1, 5), day(2026, 1, 19), 3), ("Every month", day(2026, 1, 31), day(2026, 3, 30), 2), ("Every month", day(2026, 1, 31), day(2026, 3, 31), 3), ("Every year", day(2028, 2, 29), day(2030, 2, 28), 3)] {
    let t = Remind.times(till(one(start, kind), end), from: start, to: day(2040, 1, 1)); precondition(t.count == n, "\(kind) \(t.count)") }
  // Without repeating an end means nothing, and without an end it goes on.
  precondition(Remind.limit(till(one(day(2026, 1, 5)), day(2026, 1, 6))) == nil && Remind.next(one(day(2026, 1, 5), "Every day"), after: day(2050, 1, 1)) != nil)
  // The same day in other time zones, and over the change of the clocks.
  for zone in ["Africa/Casablanca", "America/New_York", "Asia/Tokyo", "Pacific/Auckland"] { var z = Calendar(identifier: .gregorian); z.timeZone = TimeZone(identifier: zone)!
    func at(_ mo: Int, _ d: Int, _ h: Int) -> Date { z.date(from: DateComponents(year: 2026, month: mo, day: d, hour: h))! }
    var i = one(at(3, 1, 8), "Every day"); i.ends = Remind.lastDay(at(4, 10, 0), z); var last = i.date, n = 1; while let d = Remind.next(i, after: last, z) { last = d; n += 1 }; precondition(last == at(4, 10, 8) && n == 41, "\(zone) \(n)") }
  var paris = Calendar(identifier: .gregorian), york = paris; paris.timeZone = TimeZone(identifier: "Europe/Paris")!; york.timeZone = TimeZone(identifier: "America/New_York")!
  let made = Remind.lastDay(paris.date(from: DateComponents(year: 2026, month: 6, day: 10))!, paris); precondition(york.component(.day, from: made) == 10)
  // Saved ones from before have no end, and stay as they are.
  let old = try! JSONSerialization.jsonObject(with: JSONEncoder().encode(one(day(2026, 1, 5), "Every day"))) as! [String: Any]; precondition(old["ends"] == nil)
  let back = try! JSONDecoder().decode(Item.self, from: JSONSerialization.data(withJSONObject: old)); precondition(back.ends == nil && back.group == "Every day")
  precondition(try! JSONDecoder().decode(Item.self, from: JSONEncoder().encode(daily)) == daily)
  let now = day(2026, 12, 30); precondition(Remind.words(back, now) == "Every day" && Remind.words(daily, now).hasPrefix("Every day until ") && Remind.words(daily, now).contains("2027") && !Remind.words(till(back, day(2026, 12, 31)), now).contains("2026"))
  // The copy for Apple has the same end.
  for kind in Remind.repeats { let r = Remind.rule(till(one(day(2026, 1, 5), kind), day(2026, 2, 1))); precondition((r == nil) == (kind == "Never")); if let r { precondition(cal.isDate(r.recurrenceEnd!.endDate!, inSameDayAs: day(2026, 2, 1))) } }
  precondition(Remind.rule(back)!.recurrenceEnd == nil)
  // Added, given another end, ticked off on the last day, and longer again.
  let today = cal.date(bySettingHour: 10, minute: 0, second: 0, of: Date())!; func plus(_ n: Int) -> Date { cal.date(byAdding: .day, value: n, to: today)! }
  m.items = []; m.remind(till(one(today, "Every day"), plus(1))); m.tick(m.reminding[0], today); precondition(!m.reminding[0].done && m.reminding[0].date == plus(1)); m.tick(m.reminding[0], plus(1)); precondition(m.reminding[0].done && m.reminding[0].date == plus(1))
  var e = m.reminding[0]; e.done = false; e.group = ""; m.remind(e); precondition(m.reminding[0].ends == nil)
  // Told on the last day, also when Orbit was closed, then finished, and not told again.
  let b = Model(); func empty() { while true { b.messages.next(); if b.messages.current == nil { return }; b.messages.close() } }
  b.items = [till(one(day(2026, 6, 1, 9), "Every day", "Vitamins"), day(2026, 6, 3)), one(day(2026, 6, 1, 9), "Every day", "Water")]
  b.checkDue(day(2026, 6, 1, 8)); empty(); b.checkDue(day(2026, 6, 3, 9, 1)); precondition(b.messages.queue.count == 2 && b.reminding.allSatisfy { !$0.done }); empty()
  b.checkDue(day(2026, 6, 4, 0, 1)); precondition(b.messages.queue.isEmpty && b.reminding.filter(\.done).map(\.title) == ["Vitamins"] && b.reminding.first { $0.done }!.date == day(2026, 6, 3, 9))
  b.items = [till(one(day(2026, 6, 4, 9), "Every day", "Closed"), day(2026, 6, 6))]; b.checkDue(day(2026, 6, 20, 9)); precondition(b.messages.queue.count == 1 && b.messages.queue[0].text.contains("Closed") && b.reminding[0].done)
  b.tick(b.reminding[0]); b.checkDue(day(2026, 6, 20, 9, 5)); precondition(!b.reminding[0].done && b.messages.queue.count == 1)
  // How it looks, also when the days are the wrong way round.
  for (n, i) in [("ends", till(one(plus(1), "Every day", "Take vitamins"), plus(16))), ("wrong", till(one(plus(9), "Every day", "Take vitamins"), plus(2))), ("never", one(plus(1), "Every day", "Take vitamins"))] {
    let h = NSHostingView(rootView: ReminderEditor(item: i) {}.environmentObject(m).font(UI.body).buttonStyle(Press(.secondary)).textFieldStyle(FieldStyle()).preferredColorScheme(.dark)); let s = h.fittingSize; precondition(s.width <= 341 && s.height < 330); h.frame = NSRect(origin: .zero, size: s)
    let w = NSWindow(contentRect: h.frame, styleMask: [.borderless], backing: .buffered, defer: false); w.appearance = NSAppearance(named: .darkAqua); w.contentView = h; w.setFrameOrigin(NSPoint(x: -4000, y: -4000)); w.orderFrontRegardless(); rest(0.3)
    if let shots { let p = h.bitmapImageRepForCachingDisplay(in: h.bounds)!; h.cacheDisplay(in: h.bounds, to: p); try! p.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: shots + "/end-" + n + ".png")) }; w.orderOut(nil) }
  m.items = [till(one(plus(1), "Every day", "Take vitamins"), plus(16)), one(plus(1), "Every day", "Drink water")]; _ = picture("today-ends", "Today"); m.items = []
  print("A repeating reminder goes on, or ends with its last day, and is finished then")
}

// MARK: On their day in the calendar, beside the events of three weeks
let work = DayCalendar(id: "w", title: "Work", color: NSColor.systemBlue.cgColor, writable: true)
m.calendars = [work]; m.day = Date(); m.calendarMode = "Week"
let week = Model.week(of: m.day)
m.items = [one(cal.date(byAdding: .hour, value: 11, to: week[1])!, "Every week", "Hand in homework"), one(cal.date(byAdding: .hour, value: 14, to: week[3])!, "", "Ring the dentist")]
let shown = m.reminderEvents(from: week[0], to: cal.date(byAdding: .day, value: 14, to: week[0])!)
precondition(shown.count == 3 && shown.allSatisfy { $0.reminder != nil && !$0.calendar.allowsContentModifications })
m.tab = "Calendar"; m.fromGoogle = true; m.readGoogle(); precondition(m.monthEvents.count == 21, "\(m.monthEvents.count)"); m.fromGoogle = false; m.calendars = [work]
precondition(m.monthEvents[week[1]]!.map(\.title) == ["Hand in homework"] && m.monthEvents[cal.date(byAdding: .day, value: 7, to: week[1])!]!.count == 1)
m.monthEvents[week[2]] = [DayEvent(title: "Lecture", start: cal.date(byAdding: .hour, value: 10, to: week[2])!, end: cal.date(byAdding: .hour, value: 12, to: week[2])!, calendar: work)]
for mode in ["Week", "Month", "Day"] { m.calendarMode = mode; precondition(picture("calendar-" + mode, "Calendar").width <= 738.5) }
m.calendarMode = "Week"; precondition(picture("today", "Today").width <= 738.5)

// MARK: Two fingers
let p = WeekPager(); var turns = [Int](); p.turn = { turns.append($0) }; p.width = 500
func swipe(_ dx: CGFloat, _ dy: CGFloat, _ n: Int = 10, end: NSEvent.Phase = .ended) -> [Bool] {
  var used = [p.take(.began, momentum: [], 0, 0)]
  for _ in 0..<n { used.append(p.take(.changed, momentum: [], dx, dy)) }
  used.append(p.take(end, momentum: [], 0, 0)); used.append(p.take([], momentum: .changed, dx, dy)); return used }
precondition(swipe(0.5, -12).allSatisfy { !$0 } && turns.isEmpty && p.slide == 0, "up and down only scrolls")
_ = p.take(.began, momentum: [], 0, 0); for _ in 0..<5 { _ = p.take(.changed, momentum: [], -10, 1) }; precondition(p.slide == -50 && turns.isEmpty, "the week follows")
// Turning back up in the middle doesn't start to scroll.
precondition(p.take(.changed, momentum: [], 0, 30)); _ = p.take(.cancelled, momentum: [], 0, 0); rest(0.8); precondition(turns.isEmpty && p.slide == 0 && !p.moving)
precondition(swipe(-12, 1).last!); rest(0.9); precondition(turns == [1] && p.slide == 0 && !p.moving, "\(turns) \(p.slide)")
_ = swipe(12, 1); rest(0.9); precondition(turns == [1, -1])
_ = swipe(-2, 0.2); rest(0.6); precondition(turns.count == 2 && p.slide == 0, "a short one springs back")
precondition(!p.take([], momentum: [], -40, 0), "a mouse wheel only scrolls")
p.follows = false; _ = swipe(-12, 0); precondition(turns.count == 3 && p.slide == 0); p.follows = true
host.forceCalm = true; _ = swipe(12, 0); precondition(turns.last == -1 && p.slide == 0); host.forceCalm = false
// A real event over the real page, and one beside it.
m.expanded = true; m.tab = "Calendar"
let h = NSHostingView(rootView: Root().environmentObject(m).frame(width: 738, height: 450)); h.frame = NSRect(x: 0, y: 0, width: 738, height: 450)
let win = NSWindow(contentRect: h.frame, styleMask: [.borderless], backing: .buffered, defer: false); win.contentView = h; win.setFrameOrigin(NSPoint(x: -4000, y: -4000)); win.orderFrontRegardless(); rest(0.3)
func all(_ v: NSView) -> [NSView] { [v] + v.subviews.flatMap(all) }
let area = all(h).compactMap { $0 as? SwipeArea.Area }[0], box = area.convert(area.bounds, to: nil)
precondition(box.width > 400 && box.height > 250 && area.hitTest(.zero) == nil, "\(box)")
let from = Model.week(of: m.day)[0]
func turnPage(_ dx: CGFloat) { for (ph, x) in [(NSEvent.Phase.began, 0.0)] + Array(repeating: (.changed, dx), count: 10) + [(.ended, 0)] { _ = area.pager.take(ph, momentum: [], x, 0) } }
turnPage(-12); rest(0.12); precondition(area.pager.slide < -100)
if let shots { let b = h.bitmapImageRepForCachingDisplay(in: h.bounds)!; h.cacheDisplay(in: h.bounds, to: b); try! b.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: shots + "/plan-moving.png")) }
rest(0.9); precondition(cal.dateComponents([.day], from: from, to: Model.week(of: m.day)[0]).day == 7)
turnPage(12); rest(0.9); precondition(Model.week(of: m.day)[0] == from)
// Several during one move turn one week, not all of them.
for _ in 0..<5 { turnPage(-20) }; precondition(area.pager.moving); rest(0.9); precondition(cal.dateComponents([.day], from: from, to: Model.week(of: m.day)[0]).day == 7); win.orderOut(nil); m.expanded = false
print("Two fingers move one week at a time and never mix with scrolling")

// MARK: Any length
precondition(LengthPicker.read("2", "15") == 135 && LengthPicker.read("", "90") == 90 && LengthPicker.read("", "") == 1 && LengthPicker.read("500", "0") == LengthPicker.most && LengthPicker.read("1h", " 5 ") == 65)
precondition([1, 5, 7, 25, 5999].map { LengthPicker.step($0, true) } == [2, 10, 10, 30, 5999] && [1, 5, 7, 10, 180].map { LengthPicker.step($0, false) } == [1, 4, 5, 5, 175])
precondition(LengthPicker.words(45) == "45 min" && LengthPicker.words(120) == "2 h" && LengthPicker.words(90) == "1 h 30")
m.mode = "Focus"; (setting("Focus") as Binding<Int>).wrappedValue = 150; precondition(m.seconds == 9000 && Model().seconds == 9000 && flipText(m.seconds) == "02:30:00")
m.toggleTimer(); (setting("Focus") as Binding<Int>).wrappedValue = 60; precondition(m.running && m.seconds == 9000, "a running one is left alone"); m.toggleTimer(); m.resetTimer(); precondition(m.seconds == 3600)
(setting("Focus") as Binding<Int>).wrappedValue = LengthPicker.most; precondition(flipText(m.seconds) == "99:59:00"); (setting("Focus") as Binding<Int>).wrappedValue = 150
precondition(picture("focus", "Timers").width <= 738.5); defaults.set(true, forKey: "Show clock"); _ = picture("clock", "Timers"); defaults.removeObject(forKey: "Show clock")
m.setBar(220); precondition(picture("focus-narrow", "Timers").width <= 738.5); m.setBar(UI.sidebar)
print("Timers take any length up to 99 hours")

// MARK: The clock against what was measured in the picture
for s in [FlipSize.large, .medium, .small] {
  let v = FlipView(frame: NSRect(origin: .zero, size: s.size("10:53:47"))); v.show("10:53:47", s, .white)
  let scale: CGFloat = 4, i = NSBitmapImageRep(cgImage: FlipArt.card("00", s, scale, .white)), n = i.pixelsWide
  func lit(_ x: Int, _ y: Int) -> Bool { i.colorAt(x: x, y: y)!.redComponent > 0.6 }
  let rows = (0..<n).filter { y in (0..<n).contains { lit($0, y) } }, cols = (0..<n).filter { x in (0..<n).contains { lit(x, $0) } }
  let tall = Double(rows.last! - rows.first! + 1) / Double(n), wide = Double(cols.last! - cols.first! + 1) / Double(n)
  print("  tile \(Int(s.tile)): digits \(String(format: "%.2f high, %.2f wide", tall, wide)), gap \(String(format: "%.2f", s.gap / s.tile))")
  precondition(abs(tall - 0.72) < 0.03 && abs(wide - 0.68) < 0.05 && abs(s.gap / s.tile - 0.15) < 0.02 && abs(s.corner / s.tile - 0.11) < 0.001)
  let grey = i.colorAt(x: n / 2, y: n / 20)!.redComponent; precondition(abs(grey - 0.141) < 0.01 && i.colorAt(x: n / 2, y: n - n / 20)!.redComponent == grey, "one flat grey")
}
print("The clock has the measured proportions at every size")
defaults.removePersistentDomain(forName: suite)

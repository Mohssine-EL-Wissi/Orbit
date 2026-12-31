import EventKit
import SwiftUI

// Google Calendar, straight from Google once that is connected, and otherwise through the Google
// account in macOS Internet Accounts. Never both, so nothing is shown twice.
// Calendars from any other account are never shown here, not even when there is no Google account.
struct CalendarAccount: Equatable, Identifiable {
  let id: String
  let title: String
  let synced: Bool
  let calendars: [String]
  // macOS doesn't say who runs an account. Google ones carry the name Google or an address.
  var isGoogle: Bool {
    guard synced, title.lowercased() != "icloud" else { return false }
    let name = title.lowercased()
    return ["google", "gmail"].contains { name.contains($0) }
      || calendars.contains {
        let s = $0.lowercased()
        return s.hasSuffix("@gmail.com") || s.hasSuffix("@googlemail.com")
          || s.hasSuffix("calendar.google.com")
      }
  }
  // Could be a Google account under another name, such as one from work or school.
  var maybeGoogle: Bool { synced && !isGoogle && title.lowercased() != "icloud" }
  // The accounts picked by hand if they still exist, otherwise the ones that are clearly Google.
  static func shown(_ all: [CalendarAccount], picked: [String]) -> [String] {
    let kept = all.filter { picked.contains($0.id) && $0.synced }
    return (kept.isEmpty ? all.filter(\.isGoogle) : kept).map(\.id)
  }
}
let pickedAccounts = "Google accounts"

extension Model {
  // The direct connection lives on the main thread, like everything that shows it.
  var direct: Bool { MainActor.assumeIsolated { google.leads } }
  func readGoogle() {
    let mac = calendarStatus == .fullAccess
    let all = mac ? store.calendars(for: .event) : []
    let found = mac
      ? store.sources.map { s in
        CalendarAccount(
          id: s.sourceIdentifier, title: s.title, synced: s.sourceType == .calDAV,
          calendars: all.filter { $0.source?.sourceIdentifier == s.sourceIdentifier }.map(\.title))
      } : []
    if accounts != found { accounts = found }
    fromGoogle = direct
    if direct {
      native = []
      let list = MainActor.assumeIsolated { google.calendars }
      if calendars != list { calendars = list }
    } else {
      let ids = CalendarAccount.shown(accounts, picked: defaults.stringArray(forKey: pickedAccounts) ?? [])
      native = all.filter { c in c.source.map { ids.contains($0.sourceIdentifier) } ?? false }
      let list = native.map(DayCalendar.init).sorted(by: DayCalendar.order)
      if calendars != list { calendars = list }
      if mac { calendarRead = Date() }
    }
    let c = Calendar.current
    let start = c.startOfDay(for: tab == "Calendar" ? day : Date())
    let next = c.date(byAdding: .day, value: 1, to: start)!
    let today = (read(from: start, to: next) + reminderEvents(from: start, to: next)).sorted(by: DayEvent.order)
    let list = tab == "Calendar" ? today : today.filter { !flag("Hide ended") || $0.endDate > Date() || $0.reminder != nil }
    if events != list { events = list }
    upcoming = read(from: Date().addingTimeInterval(-86400), to: Date().addingTimeInterval(2 * 86400))
      .filter { !$0.isAllDay && !$0.canceled }.map { ($0.title ?? "Event", $0.startDate) }
    guard tab == "Calendar", calendarMode != "Day" else { return }
    // The weeks beside this one as well, so they are there while it moves.
    let days = monthView ? MonthGrid.days(of: day) : [-7, 0, 7].flatMap { Self.week(of: c.date(byAdding: .day, value: $0, to: day)!) }
    let end = c.date(byAdding: .day, value: 1, to: days.last!)!
    let table = Self.byDay((read(from: days[0], to: end) + reminderEvents(from: days[0], to: end)).sorted(by: DayEvent.order), days)
    if monthEvents != table { monthEvents = table }
  }
  private func read(from: Date, to: Date) -> [DayEvent] {
    // Without this check an empty list would mean every calendar on the Mac.
    let visible = Set(calendars.map(\.id).filter { !flag("hide" + $0) })
    guard !visible.isEmpty else { return [] }
    if direct { return MainActor.assumeIsolated { google.events(from: from, to: to, in: visible) } }
    let mine = native.filter { visible.contains($0.calendarIdentifier) }
    guard !mine.isEmpty else { return [] }
    return store.events(matching: store.predicateForEvents(withStart: from, end: to, calendars: mine))
      .map(DayEvent.init).sorted(by: DayEvent.order)
  }
  // Whether a page that shows events is open right now.
  var showsCalendar: Bool { expanded && !island && ["Home", "Calendar", "Today"].contains(tab) }
  // Asks for news as often as it makes sense. Called with every beat of Orbit's clock.
  func keepCalendars(_ now: Date = Date()) {
    MainActor.assumeIsolated { google.beat(visible: showsCalendar) }
    // macOS only takes this as a hint. It fetches from Google when it likes.
    if !direct, showsCalendar, calendarStatus == .fullAccess, now.timeIntervalSince(nudged) >= 60 { nudge(now) }
  }
  func nudge(_ now: Date = Date()) {
    guard calendarStatus == .fullAccess else { return }
    nudged = now
    store.refreshSourcesIfNecessary()
  }
  // The Refresh button.
  func reload() {
    nudge()
    refresh()
    MainActor.assumeIsolated { _ = Task { await google.sync(force: true) } }
  }
  static func week(of day: Date) -> [Date] {
    let c = Calendar.current
    let first = c.dateInterval(of: .weekOfYear, for: day)?.start ?? c.startOfDay(for: day)
    return (0..<7).map { c.date(byAdding: .day, value: $0, to: first)! }
  }
  // Which Google account the page shows. Its main calendar is named after the address.
  var googleName: String {
    if direct { return calendars.first?.account ?? "" }
    let shown = CalendarAccount.shown(accounts, picked: defaults.stringArray(forKey: pickedAccounts) ?? [])
    return accounts.filter { shown.contains($0.id) }.map { a in
      a.calendars.first { $0.contains("@") && !$0.lowercased().hasSuffix("calendar.google.com") } ?? a.title
    }.joined(separator: ", ")
  }
  // An event that lasts several days is listed on each of them.
  static func byDay(_ events: [DayEvent], _ days: [Date]) -> [Date: [DayEvent]] {
    let c = Calendar.current
    var out = [Date: [DayEvent]]()
    for d in days {
      let next = c.date(byAdding: .day, value: 1, to: d)!
      out[d] = events.filter {
        $0.startDate < next && ($0.endDate > d || $0.startDate >= d)
      }
    }
    return out
  }
  var writable: [DayCalendar] { calendars.filter(\.allowsContentModifications) }
  func pick(_ account: CalendarAccount, _ on: Bool) {
    var ids = CalendarAccount.shown(
      accounts, picked: defaults.stringArray(forKey: pickedAccounts) ?? [])
    ids.removeAll { $0 == account.id }
    if on { ids.append(account.id) }
    defaults.set(ids, forKey: pickedAccounts)
    refresh()
  }
}

struct EventDraft: Identifiable {
  let id = UUID()
  var event: DayEvent?
  var title = ""
  var calendar = ""
  var allDay = false
  var start = Date()
  var end = Date()
  var place = ""
  var notes = ""
  init(at start: Date, minutes: Int, calendar: String) {
    self.start = start
    end = start.addingTimeInterval(Double(minutes * 60))
    self.calendar = calendar
  }
  init(_ e: DayEvent) {
    event = e
    title = e.title ?? ""
    calendar = e.calendar.calendarIdentifier
    allDay = e.isAllDay
    start = e.startDate
    end = e.endDate
    place = e.location ?? ""
    notes = e.notes ?? ""
  }
  var problem: String? {
    if title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "Add a title." }
    let c = Calendar.current
    if allDay ? c.startOfDay(for: end) < c.startOfDay(for: start) : end <= start {
      return "The end must be after the start."
    }
    return nil
  }
  func apply(to e: EKEvent, in cal: EKCalendar) {
    e.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
    if e.calendar?.calendarIdentifier != cal.calendarIdentifier { e.calendar = cal }
    e.isAllDay = allDay
    e.startDate = start
    e.endDate = end
    e.location = place.isEmpty ? nil : place
    e.notes = notes.isEmpty ? nil : notes
  }
}
extension Model {
  // Returns what went wrong, or nil once it is saved.
  @MainActor func send(_ d: EventDraft) async -> String? {
    guard direct else { return save(d) }
    if let p = d.problem { return p }
    guard let cal = writable.first(where: { $0.id == d.calendar }) else { return "Choose one of your Google calendars." }
    let trouble = await google.save(d)
    guard trouble == nil else { return trouble }
    defaults.set(cal.id, forKey: "New event calendar")
    refresh()
    notify((d.event == nil ? "Added to " : "Saved in ") + cal.title)
    return nil
  }
  func save(_ d: EventDraft) -> String? {
    if let p = d.problem { return p }
    guard let cal = native.first(where: { $0.calendarIdentifier == d.calendar && $0.allowsContentModifications }) else {
      return "Choose one of your Google calendars."
    }
    let e = d.event?.native ?? EKEvent(eventStore: store)
    if d.event != nil && !e.refresh() {
      refresh()
      return "This event was removed in the meantime."
    }
    d.apply(to: e, in: cal)
    do {
      try store.save(e, span: .thisEvent, commit: true)
      defaults.set(cal.calendarIdentifier, forKey: "New event calendar")
      refresh()
      notify((d.event == nil ? "Added to " : "Saved in ") + cal.title)
      return nil
    } catch {
      e.reset()
      return error.localizedDescription
    }
  }
  var newEventCalendar: String {
    let ids = writable.map(\.calendarIdentifier)
    let last = str("New event calendar")
    if ids.contains(last) { return last }
    return writable.first(where: \.main)?.calendarIdentifier ?? ids.first ?? ""
  }
}

// Events that overlap share the width. Returns each one's column and how many there are.
func columns(_ spans: [(start: Double, end: Double)]) -> [(column: Int, of: Int)] {
  var out = Array(repeating: (column: 0, of: 1), count: spans.count)
  var group = [Int]()
  var ends = [Double]()
  var last = -Double.infinity
  func close() {
    for i in group { out[i].of = ends.count }
    group = []
    ends = []
  }
  for i in spans.indices.sorted(by: { (spans[$0].start, $0) < (spans[$1].start, $1) }) {
    if spans[i].start >= last { close() }
    let free = ends.firstIndex { $0 <= spans[i].start } ?? ends.count
    if free == ends.count { ends.append(0) }
    ends[free] = spans[i].end
    out[i].column = free
    group.append(i)
    last = max(last, spans[i].end)
  }
  close()
  return out
}

struct CalendarView: View {
  @EnvironmentObject var m: Model
  @State private var draft: EventDraft?
  @State private var reminder: Item?
  @StateObject private var pager = WeekPager()
  var body: some View {
    if !m.calendars.isEmpty {
      calendar.background { SwipeArea(pager: pager, on: draft == nil && reminder == nil) }.sheetless($draft).disabled(reminder != nil)
        .overlay {
          if let r = reminder {
            ZStack {
              Color.black.opacity(0.7)
              ReminderEditor(item: r) { reminder = nil }.id(r.id)
            }
          }
        }.onAppear {
          m.nudge()
          pager.turn = { jump($0) }
          pager.follows = m.calendarMode == "Week"
        }.onChange(of: m.calendarMode) { pager.follows = m.calendarMode == "Week" }
    } else if m.calendarStatus == .fullAccess {
      GoogleSteps()
    } else {
      EmptyNote(
        symbol: "calendar.badge.plus",
        text: m.calendarStatus == .notDetermined
          ? "Orbit shows the Google calendars that are synced to this Mac. macOS will ask you to allow it."
          : "Calendar access is off for Orbit. Turn it on in System Settings → Privacy & Security → Calendars."
      ) {
        if m.calendarStatus == .notDetermined {
          Button("Connect Google Calendar") { m.access(.event) }.buttonStyle(Press(.primary))
        } else {
          Button("Open Privacy settings") {
            openURL("x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars")
          }.buttonStyle(Press(.primary))
        }
      }.tile()
    }
  }
  var calendar: some View {
    VStack(spacing: 10) {
      HStack(spacing: 6) {
        Segments(
          options: ["Day", "Week", "Month"],
          selection: Binding(
            get: { m.calendarMode },
            set: {
              m.calendarMode = $0
              m.refresh()
            })
        ).frame(width: 168)
        icon("chevron.left", "Previous " + m.calendarMode.lowercased()) { pager.finish(-1) }
        icon("chevron.right", "Next " + m.calendarMode.lowercased()) { pager.finish(1) }
        Text(
          m.day,
          format: m.calendarMode != "Day"
            ? .dateTime.month(m.barWidth > 170 ? .abbreviated : .wide).year() : .dateTime.weekday(.abbreviated).day().month(.wide)
        ).font(UI.heading).lineLimit(1).minimumScaleFactor(0.8)
        Spacer(minLength: 0)
        Button("Today") { go(Date()) }.fixedSize()
        Button("New") { new(at: nextHour) }.buttonStyle(Press(.primary)).fixedSize().help("New event").accessibilityLabel("New event")
          .disabled(m.writable.isEmpty)
        Menu {
          Button("Refresh") { m.reload() }
          Button("Accounts…") { host.openSettings("Calendars & reminders") }
        } label: {
          Image(systemName: "ellipsis").frame(width: 22, height: 22)
        }.menuStyle(.button).buttonStyle(Press(.icon)).menuIndicator(.hidden).fixedSize()
          .help("More").accessibilityLabel("More")
      }
      sources
      if m.monthView {
        MonthView(open: { d in
          m.monthView = false
          go(d)
        })
      } else if m.calendarMode == "Week" {
        WeekView(pager: pager, edit: edit, new: new) { d in
          m.calendarMode = "Day"
          go(d)
        }
      } else {
        HStack(alignment: .top, spacing: UI.pad) {
          VStack(alignment: .leading, spacing: UI.pad) {
            MonthGrid(day: Binding(get: { m.day }, set: go))
            Spacer(minLength: 0)
          }.frame(width: 180)
          DayView(edit: edit, new: new)
        }
      }
    }
  }
  // Whose calendars these are and how fresh, then each in its own colour. A click hides or shows one.
  var sources: some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack(spacing: 6) {
        Text(verbatim: "Google: " + m.googleName).font(UI.note).foregroundStyle(UI.dim).lineLimit(1)
          .truncationMode(.middle).help("Google account " + m.googleName).accessibilityLabel("Google account " + m.googleName)
        Freshness(google: m.google).layoutPriority(1)
        icon("arrow.clockwise", "Refresh") { m.reload() }
        Spacer(minLength: 0)
        Button("Add reminder") { reminder = Item(kind: Remind.kind, date: nextHour) }.fixedSize()
        Button("Open in Google Calendar") { openURL("https://calendar.google.com") }.buttonStyle(Press(.link)).font(UI.note).fixedSize()
      }.frame(height: 20)
      Flow(spacing: 5) {
        ForEach(m.calendars) { c in
          let key = "hide" + c.calendarIdentifier, on = !m.flag(key)
          Button { (setting(key) as Binding<Bool>).wrappedValue = on } label: {
            HStack(spacing: 5) {
              Circle().fill(on ? Color(cgColor: c.cgColor) : .clear)
                .overlay { Circle().strokeBorder(Color(cgColor: c.cgColor), lineWidth: 1.5) }.frame(width: 9, height: 9)
              // macOS names the main one after the address, which already stands above it.
              Text(c.main && c.title.contains("@") ? "Main" : c.title).font(.system(size: 11)).lineLimit(1).truncationMode(.middle)
                .frame(maxWidth: 150).fixedSize()
            }.padding(.horizontal, 7).frame(height: 20).background(UI.card, in: Capsule()).opacity(on ? 1 : 0.55)
              .contentShape(Capsule())
          }.buttonStyle(.plain).help((on ? "Hide " : "Show ") + c.title)
            .accessibilityLabel(c.title).accessibilityValue(on ? "Shown" : "Hidden")
        }
      }
    }
  }
  var nextHour: Date {
    let c = Calendar.current
    let hour = c.isDateInToday(m.day) ? min(23, c.component(.hour, from: Date()) + 1) : 9
    return c.date(bySettingHour: hour, minute: 0, second: 0, of: m.day) ?? m.day
  }
  func go(_ d: Date) {
    m.day = d
    m.refresh()
  }
  func jump(_ by: Int) {
    go(Calendar.current.date(byAdding: m.monthView ? .month : m.calendarMode == "Week" ? .weekOfYear : .day, value: by, to: m.day) ?? m.day)
  }
  func new(at d: Date) {
    draft = EventDraft(at: d, minutes: m.num("Minutes"), calendar: m.newEventCalendar)
  }
  func edit(_ e: DayEvent) {
    if let id = e.reminder { reminder = m.items.first { $0.id == id } } else { draft = EventDraft(e) }
  }
}
extension View {
  // The editor covers the calendar inside Orbit's own window.
  func sheetless(_ draft: Binding<EventDraft?>) -> some View {
    ZStack {
      self.opacity(draft.wrappedValue == nil ? 1 : 0.15).disabled(draft.wrappedValue != nil)
      if let d = draft.wrappedValue {
        EventEditor(draft: d) { draft.wrappedValue = nil }.id(d.id)
      }
    }
  }
}
struct DayView: View {
  @EnvironmentObject var m: Model
  let edit: (DayEvent) -> Void
  let new: (Date) -> Void
  static let hour: CGFloat = 40
  private let left: CGFloat = 46
  // Hours since the day began, cut off at both ends of it.
  private func span(_ e: DayEvent) -> (start: Double, end: Double) {
    let c = Calendar.current
    let day = c.startOfDay(for: m.day)
    let next = c.date(byAdding: .day, value: 1, to: day)!
    func at(_ d: Date) -> Double {
      if d <= day { return 0 }
      if d >= next { return 24 }
      return Double(c.component(.hour, from: d)) + Double(c.component(.minute, from: d)) / 60
    }
    let a = at(e.startDate)
    return (min(a, 23.5), max(at(e.endDate), min(a, 23.5) + 0.5))
  }
  var body: some View {
    let whole = m.events.filter(\.isAllDay)
    let timed = m.events.filter { !$0.isAllDay }
    let spans = timed.map(span)
    let places = columns(spans)
    VStack(spacing: 6) {
      ForEach(whole.indices, id: \.self) { i in
        chip(whole[i]).frame(height: 22)
      }
      ScrollViewReader { scroll in
        ScrollView {
          VStack(spacing: 0) {
            ForEach(0..<24, id: \.self) { Color.clear.frame(height: Self.hour).id($0) }
          }.overlay { GeometryReader { g in
            let wide = g.size.width - left - 4
            ZStack(alignment: .topLeading) {
              ForEach(0..<24, id: \.self) { h in
                HStack(spacing: 6) {
                  Text(h == 0 ? "" : label(h)).font(.system(size: 10)).monospacedDigit()
                    .foregroundStyle(UI.dim).frame(width: left - 6, alignment: .trailing)
                  Rectangle().fill(UI.line).frame(height: 1)
                }.frame(height: 12).offset(y: CGFloat(h) * Self.hour - 6)
              }
              Color.clear.contentShape(Rectangle()).onTapGesture { p in
                guard !m.writable.isEmpty else { return }
                let half = min(47, max(0, Int(p.y / (Self.hour / 2))))
                new(
                  Calendar.current.date(
                    bySettingHour: half / 2, minute: half % 2 * 30, second: 0, of: m.day) ?? m.day)
              }.accessibilityHidden(true)
              ForEach(timed.indices, id: \.self) { i in
                let w = wide / CGFloat(places[i].of)
                chip(timed[i]).frame(
                  width: max(10, w - 2),
                  height: CGFloat(spans[i].end - spans[i].start) * Self.hour - 2
                ).offset(
                  x: left + w * CGFloat(places[i].column), y: CGFloat(spans[i].start) * Self.hour + 1)
              }
              if Calendar.current.isDateInToday(m.day) {
                HStack(spacing: 0) {
                  Circle().frame(width: 7, height: 7)
                  Rectangle().frame(height: 1.5)
                }.foregroundStyle(UI.danger).frame(width: wide + 4, height: 7)
                  .offset(x: left - 4, y: now * Self.hour - 3.5).allowsHitTesting(false)
              }
            }
          } }
        }.onAppear {
          // The list has no height yet at this point.
          let hour = first(spans)
          DispatchQueue.main.async { scroll.scrollTo(hour, anchor: .top) }
        }
          .onChange(of: m.day) { scroll.scrollTo(first(spans), anchor: .top) }
      }.background(UI.card, in: RoundedRectangle(cornerRadius: UI.radius))
        .clipShape(RoundedRectangle(cornerRadius: UI.radius))
    }
  }
  private var now: CGFloat {
    let c = Calendar.current
    return CGFloat(c.component(.hour, from: m.now)) + CGFloat(c.component(.minute, from: m.now)) / 60
  }
  private func first(_ spans: [(start: Double, end: Double)]) -> Int {
    if Calendar.current.isDateInToday(m.day) { return min(16, max(0, Int(now) - 1)) }
    return min(16, max(0, Int(spans.map(\.start).min() ?? 8)))
  }
  private func label(_ h: Int) -> String {
    m.flag("12-hour") ? "\(h % 12 == 0 ? 12 : h % 12) \(h < 12 ? "AM" : "PM")" : "\(h):00"
  }
  private func chip(_ e: DayEvent) -> some View {
    EventChip(event: e, ended: e.endDate < m.now, detail: true, open: edit)
  }
}
struct EventChip: View {
  @EnvironmentObject var m: Model
  let event: DayEvent
  let ended: Bool
  let detail: Bool
  var lines = 1
  let open: (DayEvent) -> Void
  var body: some View {
    let color = Color(cgColor: event.calendar.cgColor)
    let time = event.isAllDay ? "All day" : clockText(event.startDate, m.flag("12-hour"))
    Button {
      open(event)
    } label: {
      HStack(alignment: .top, spacing: lines > 1 ? 3 : 5) {
        if event.reminder != nil {
          Image(systemName: event.canceled ? "checkmark.circle.fill" : "bell.fill").font(.system(size: detail ? 10 : 8)).foregroundStyle(color).frame(height: 12)
        } else {
          RoundedRectangle(cornerRadius: 1.5).fill(color).frame(width: 3)
        }
        VStack(alignment: .leading, spacing: 1) {
          Text(event.title ?? "Event").font(.system(size: detail ? 11 : lines > 1 ? 9.5 : 10, weight: .medium))
            .strikethrough(event.reminder != nil && event.canceled).lineLimit(lines)
          if detail && !event.isAllDay {
            Text(time).font(.system(size: 10)).monospacedDigit().foregroundStyle(UI.dim)
          }
        }
        Spacer(minLength: 0)
      }.padding(.vertical, detail ? 3 : 1).padding(.horizontal, 3)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(color.opacity(0.18)).background(UI.page)
        .clipShape(RoundedRectangle(cornerRadius: 5)).contentShape(Rectangle())
    }.buttonStyle(.plain).opacity(ended ? 0.55 : 1)
      .help("\(event.title ?? "Event"), \(time)")
      .accessibilityLabel("\(event.title ?? "Event"), \(time)")
  }
}
// Seven days side by side, each event in its calendar's colour.
struct WeekView: View {
  @EnvironmentObject var m: Model
  let pager: WeekPager
  let edit: (DayEvent) -> Void
  let new: (Date) -> Void
  let open: (Date) -> Void
  static let hour: CGFloat = 34
  private let left: CGFloat = 42
  static func span(_ e: DayEvent, _ day: Date) -> (start: Double, end: Double) {
    let c = Calendar.current
    let next = c.date(byAdding: .day, value: 1, to: day)!
    func at(_ d: Date) -> Double {
      d <= day ? 0 : d >= next ? 24 : Double(c.component(.hour, from: d)) + Double(c.component(.minute, from: d)) / 60
    }
    let a = min(at(e.startDate), 23.5)
    return (a, max(at(e.endDate), a + 0.5))
  }
  var body: some View {
    let c = Calendar.current
    // The week in the middle decides how many rows whole days get.
    let rows = min(2, days(0).map { (m.monthEvents[$0] ?? []).filter(\.isAllDay).count }.max() ?? 0)
    VStack(spacing: 4) {
      HStack(spacing: 0) {
        Color.clear.frame(width: left, height: 1)
        Pages(pager: pager) { page in heads(days(page), rows, c) }
      }.frame(height: 18 + CGFloat(rows) * 18)
      ScrollViewReader { scroll in
        ScrollView {
          HStack(spacing: 0) {
            VStack(spacing: 0) {
              ForEach(0..<24, id: \.self) { h in
                Text(h == 0 ? "" : m.flag("12-hour") ? "\(h % 12 == 0 ? 12 : h % 12) \(h < 12 ? "AM" : "PM")" : "\(h):00")
                  .font(.system(size: 9.5)).monospacedDigit().foregroundStyle(UI.dim)
                  .frame(width: left - 6, height: 12, alignment: .trailing).offset(y: -6).frame(height: Self.hour, alignment: .top).id(h)
              }
            }.frame(width: left, alignment: .leading)
            Pages(pager: pager) { page in
              let days = days(page)
              HStack(spacing: 2) { ForEach(0..<7, id: \.self) { n in column(days[n], (m.monthEvents[days[n]] ?? []).filter { !$0.isAllDay }) } }
            }.frame(height: 24 * Self.hour)
          }
        }.onAppear { DispatchQueue.main.async { scroll.scrollTo(first, anchor: UnitPoint(x: 0, y: 0.035)) } }
      }.background(UI.card, in: RoundedRectangle(cornerRadius: UI.radius)).clipShape(RoundedRectangle(cornerRadius: UI.radius))
    }
  }
  private func days(_ page: Int) -> [Date] {
    Model.week(of: Calendar.current.date(byAdding: .day, value: 7 * page, to: m.day) ?? m.day)
  }
  private func heads(_ days: [Date], _ rows: Int, _ c: Calendar) -> some View {
    let whole = days.map { (m.monthEvents[$0] ?? []).filter(\.isAllDay) }
    return HStack(spacing: 2) {
        ForEach(0..<7, id: \.self) { n in
          let today = c.isDateInToday(days[n])
          VStack(spacing: 2) {
            Button { open(days[n]) } label: {
              HStack(spacing: 4) {
                Text(days[n], format: .dateTime.weekday(.abbreviated)).foregroundStyle(UI.dim)
                Text("\(c.component(.day, from: days[n]))").fontWeight(.semibold).foregroundStyle(today ? UI.ink : .white)
                  .padding(.horizontal, 5).background(today ? .white : .clear, in: Capsule())
              }.font(.system(size: 11)).frame(maxWidth: .infinity).frame(height: 18).contentShape(Rectangle())
            }.buttonStyle(.plain).help("Open this day")
            ForEach(0..<rows, id: \.self) { r in
              if r < whole[n].count {
                if r == rows - 1 && whole[n].count > rows {
                  Button("\(whole[n].count - r) more") { open(days[n]) }.buttonStyle(.plain).font(.system(size: 9)).foregroundStyle(UI.dim)
                    .frame(height: 16)
                } else {
                  EventChip(event: whole[n][r], ended: whole[n][r].endDate < m.now, detail: false, open: edit).frame(height: 16)
                }
              } else {
                Color.clear.frame(height: 16)
              }
            }
          }
        }
      }
  }
  private var first: Int { min(15, max(0, Calendar.current.component(.hour, from: m.now) - 2)) }
  private func column(_ day: Date, _ list: [DayEvent]) -> some View {
    let spans = list.map { Self.span($0, day) }
    let places = columns(spans)
    let c = Calendar.current
    return GeometryReader { g in
      ZStack(alignment: .topLeading) {
        ForEach(1..<24, id: \.self) { h in Rectangle().fill(UI.line).frame(height: 1).offset(y: CGFloat(h) * Self.hour) }
        Color.clear.contentShape(Rectangle()).onTapGesture { p in
          guard !m.writable.isEmpty else { return }
          let half = min(47, max(0, Int(p.y / (Self.hour / 2))))
          new(c.date(bySettingHour: half / 2, minute: half % 2 * 30, second: 0, of: day) ?? day)
        }.accessibilityHidden(true)
        ForEach(list.indices, id: \.self) { i in
          let w = g.size.width / CGFloat(places[i].of)
          EventChip(
            event: list[i], ended: list[i].endDate < m.now, detail: false,
            lines: max(1, Int(CGFloat(spans[i].end - spans[i].start) * Self.hour / 13)), open: edit
          )
            .frame(width: max(8, w - 1), height: CGFloat(spans[i].end - spans[i].start) * Self.hour - 1)
            .offset(x: w * CGFloat(places[i].column), y: CGFloat(spans[i].start) * Self.hour + 1)
        }
        if c.isDateInToday(day) {
          Rectangle().fill(UI.danger).frame(height: 1.5)
            .offset(y: (CGFloat(c.component(.hour, from: m.now)) + CGFloat(c.component(.minute, from: m.now)) / 60) * Self.hour).allowsHitTesting(false)
        }
      }
    }.frame(maxWidth: .infinity).frame(height: 24 * Self.hour)
  }
}
struct MonthView: View {
  @EnvironmentObject var m: Model
  let open: (Date) -> Void
  var body: some View {
    let c = Calendar.current
    let days = MonthGrid.days(of: m.day)
    let names = c.shortStandaloneWeekdaySymbols
    VStack(spacing: 4) {
      HStack(spacing: 2) {
        ForEach(0..<7, id: \.self) { n in
          Text(names[(n + c.firstWeekday - 1) % 7]).font(UI.note).foregroundStyle(UI.dim)
            .frame(maxWidth: .infinity)
        }
      }
      GeometryReader { g in
        // Only the weeks that touch this month.
        let rows = (0..<6).filter { row in
          (0..<7).contains { c.isDate(days[row * 7 + $0], equalTo: m.day, toGranularity: .month) }
        }
        let tall = (g.size.height - CGFloat(rows.count - 1) * 2) / CGFloat(rows.count)
        // Whatever fits under the day's number.
        let room = max(1, Int((tall - 19) / 12.5))
        VStack(spacing: 2) {
          ForEach(rows, id: \.self) { row in
            HStack(spacing: 2) {
              ForEach(0..<7, id: \.self) { n in
                cell(days[row * 7 + n], room).frame(height: tall)
              }
            }
          }
        }
      }
    }
  }
  private func cell(_ d: Date, _ room: Int) -> some View {
    let c = Calendar.current
    let list = m.monthEvents[d] ?? []
    let today = c.isDateInToday(d)
    let inside = c.isDate(d, equalTo: m.day, toGranularity: .month)
    let shown = list.count > room ? max(0, room - 1) : list.count
    return Button {
      open(d)
    } label: {
      VStack(alignment: .leading, spacing: 0.5) {
        Text("\(c.component(.day, from: d))").font(.system(size: 11, weight: today ? .bold : .regular))
          .monospacedDigit().foregroundStyle(today ? UI.ink : inside ? .white : UI.dim)
          .padding(.horizontal, 4).frame(minWidth: 18, minHeight: 16)
          .background(today ? .white : .clear, in: Capsule())
        ForEach(0..<shown, id: \.self) { i in
          let e = list[i]
          HStack(spacing: 3) {
            Circle().fill(Color(cgColor: e.calendar.cgColor)).frame(
              width: 5, height: 5)
            Text(e.title ?? "Event").font(.system(size: 9)).lineLimit(1)
          }.frame(height: 12).opacity(e.endDate < m.now ? 0.6 : 1)
        }
        if list.count > shown {
          Text(shown == 0 ? "\(list.count) events" : "\(list.count - shown) more")
            .font(.system(size: 9)).foregroundStyle(UI.dim).lineLimit(1)
            .frame(height: 12)
        }
        Spacer(minLength: 0)
      }.padding(2).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }.buttonStyle(Press(.card)).clipped()
      .accessibilityLabel(
        "\(d.formatted(date: .complete, time: .omitted)), \(list.count) events")
  }
}
struct EventEditor: View {
  @EnvironmentObject var m: Model
  @State var draft: EventDraft
  @State private var trouble = ""
  @State private var sending = false
  let close: () -> Void
  // Someone else's event, or one in a calendar that is only shared for reading.
  var locked: Bool { draft.event.map { !$0.calendar.allowsContentModifications } ?? false }
  var body: some View {
    VStack(alignment: .leading, spacing: UI.gap) {
      Text(locked ? "Event" : draft.event == nil ? "New event" : "Edit event").font(UI.heading)
      VStack(alignment: .leading, spacing: UI.gap) {
        TextField("Title", text: $draft.title, prompt: hint("Title"))
        entry("Calendar") {
          let mine = locked ? m.calendars : m.writable
          Dropdown(
            "Calendar", mine.map { ($0.calendarIdentifier, $0.title) }, $draft.calendar)
        }
        Toggle("All day", isOn: $draft.allDay)
        entry("Starts") {
          DatePicker(
            "Starts",
            selection: Binding(
              get: { draft.start },
              set: {
                // Keep the length when the start moves.
                draft.end = draft.end.addingTimeInterval($0.timeIntervalSince(draft.start))
                draft.start = $0
              }), displayedComponents: draft.allDay ? .date : [.date, .hourAndMinute]
          ).labelsHidden()
        }
        entry("Ends") {
          DatePicker(
            "Ends", selection: $draft.end,
            displayedComponents: draft.allDay ? .date : [.date, .hourAndMinute]
          ).labelsHidden()
        }
        TextField("Place", text: $draft.place, prompt: hint("Place"))
        TextField("Notes", text: $draft.notes, prompt: hint("Notes"))
      }.disabled(locked)
      if draft.event?.hasRecurrenceRules == true {
        Text("This event repeats. Only this one changes.").font(UI.note).foregroundStyle(UI.dim)
      }
      if draft.event?.hasAttendees == true && !locked {
        Text(m.direct ? "Google doesn't mail the guests about changes made here." : "Google may tell the guests about changes.").font(UI.note).foregroundStyle(UI.dim)
      }
      if !trouble.isEmpty { Text(trouble).font(UI.note).foregroundStyle(UI.danger) }
      HStack {
        Button(locked ? "Close" : "Cancel", action: close)
        Spacer()
        if !locked {
          Button(draft.event == nil ? "Add" : "Save") {
            sending = true
            Task { @MainActor in
              trouble = await m.send(draft) ?? ""
              sending = false
              if trouble.isEmpty { close() }
            }
          }.buttonStyle(Press(.primary)).disabled(draft.problem != nil || sending)
        }
      }
    }.padding(UI.pad).frame(width: 340)
      .background(Color(white: 0.12), in: RoundedRectangle(cornerRadius: UI.radius))
  }
}
// Shown when access is allowed but this Mac has no Google account with calendars.
struct GoogleSteps: View {
  @EnvironmentObject var m: Model
  var body: some View {
    let others = m.accounts.filter(\.maybeGoogle)
    ScrollView {
      VStack(alignment: .leading, spacing: UI.pad) {
        Text("No Google account found on this Mac").font(UI.heading)
        ForEach(
          Array(
            [
              "Open Internet Accounts with the button below.",
              "Choose Add Account, then Google, and sign in there. If Google is already listed, select it.",
              "Turn on Calendars for that account.",
              "Come back and choose Check again. The first sync can take a minute.",
            ].enumerated()), id: \.offset
        ) { n, text in
          HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(n + 1)").font(.system(size: 11, weight: .semibold)).foregroundStyle(UI.ink)
              .frame(width: 18, height: 18).background(.white, in: Circle())
            Text(text).fixedSize(horizontal: false, vertical: true)
          }
        }
        HStack {
          Button("Open Internet Accounts") {
            openURL("x-apple.systempreferences:com.apple.Internet-Accounts-Settings.extension")
          }.buttonStyle(Press(.primary))
          Button("Check again") {
            m.reload()
          }
        }
        Text("Orbit never sees your Google password, and only shows Google calendars here.")
          .font(UI.note).foregroundStyle(UI.dim)
        if !others.isEmpty {
          Divider().overlay(UI.line)
          Text("Is one of these your Google account?").font(UI.heading)
          ForEach(others) { a in
            HStack {
              VStack(alignment: .leading, spacing: 1) {
                Text(a.title)
                Text(a.calendars.joined(separator: ", ")).font(UI.note).foregroundStyle(UI.dim)
                  .lineLimit(1)
              }
              Spacer()
              Button("Use this one") { m.pick(a, true) }
            }
          }
        }
      }.frame(maxWidth: .infinity, alignment: .leading).tile()
    }
  }
}
// In Settings: which accounts count as Google.
struct GoogleAccountChoice: View {
  @EnvironmentObject var m: Model
  var body: some View {
    let on = CalendarAccount.shown(
      m.accounts, picked: defaults.stringArray(forKey: pickedAccounts) ?? [])
    let list = m.accounts.filter { $0.isGoogle || $0.maybeGoogle }
    if !list.isEmpty {
      Text("Google accounts").font(UI.note).foregroundStyle(UI.dim)
      ForEach(list) { a in
        Toggle(a.title, isOn: Binding(get: { on.contains(a.id) }, set: { m.pick(a, $0) }))
          .disabled(on == [a.id])
      }
      Text("Calendars and lists").font(UI.note).foregroundStyle(UI.dim)
    }
  }
}

// When the calendars were last right, and what stands in the way.
struct Freshness: View {
  @EnvironmentObject var m: Model
  @ObservedObject var google: GoogleCalendar
  static func since(_ d: Date, _ now: Date) -> String {
    let s = max(0, Int(now.timeIntervalSince(d)))
    return s < 5 ? "just now" : s < 60 ? "\(s / 5 * 5) s ago" : s < 3600 ? "\(s / 60) min ago" : s < 86400 ? "\(s / 3600) h ago" : "over a day ago"
  }
  var body: some View {
    TimelineView(.periodic(from: .now, by: 5)) { t in
      let direct = m.direct
      if direct, !google.problem.isEmpty {
        Label(google.problem + (google.updated.map { " Updated " + Self.since($0, t.date) + "." } ?? ""), systemImage: "exclamationmark.triangle")
          .foregroundStyle(UI.warning).help(google.problem)
      } else if let d = direct ? google.updated : m.calendarRead {
        Text((direct ? "Updated " : "Checked ") + Self.since(d, t.date))
          .foregroundStyle(UI.dim).help(direct ? "Orbit asks Google about every 25 seconds while this is open." : "Orbit looks every minute, but macOS fetches from Google on its own schedule, often only every 15 minutes. Connect Google directly in Settings to see changes within half a minute.")
      }
    }.font(UI.note).lineLimit(1).monospacedDigit()
  }
}
// Puts things side by side and starts a new line when there is no more room.
struct Flow: Layout {
  var spacing: CGFloat = 6
  private func places(_ width: CGFloat, _ sizes: [CGSize]) -> (points: [CGPoint], size: CGSize) {
    var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, wide: CGFloat = 0, out = [CGPoint]()
    for s in sizes {
      if x > 0, x + s.width > width {
        x = 0
        y += row + spacing
        row = 0
      }
      out.append(CGPoint(x: x, y: y))
      x += s.width + spacing
      wide = max(wide, x - spacing)
      row = max(row, s.height)
    }
    return (out, CGSize(width: wide, height: y + row))
  }
  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    places(proposal.width ?? .infinity, subviews.map { $0.sizeThatFits(.unspecified) }).size
  }
  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    let p = places(bounds.width, subviews.map { $0.sizeThatFits(.unspecified) }).points
    for (s, at) in zip(subviews, p) { s.place(at: CGPoint(x: bounds.minX + at.x, y: bounds.minY + at.y), proposal: .unspecified) }
  }
}

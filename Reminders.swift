import EventKit
import SwiftUI

// Reminders of Orbit's own. Kept with the tasks: the date is the next time, the group how it repeats, the
// amount the day of the month it began on, and the body its copy in Apple's Reminders, if there is one.
enum Remind {
  static let kind = "Reminder"
  static let copyKey = "Copy to Apple Reminders"
  static let repeats = ["Never", "Every day", "Weekdays", "Every week", "Every month", "Every year"]
  // When the last day is over. It counts itself. nil without an end.
  static func limit(_ i: Item, _ c: Calendar = .current) -> Date? {
    guard repeats.dropFirst().contains(i.group), let e = i.ends else { return nil }
    return c.date(byAdding: .day, value: 1, to: c.startOfDay(for: e))
  }
  // Kept at noon, so it stays the same day in the next time zones too.
  static func lastDay(_ d: Date, _ c: Calendar = .current) -> Date { c.date(bySettingHour: 12, minute: 0, second: 0, of: d) ?? d }
  static func words(_ i: Item, _ now: Date = Date(), _ c: Calendar = .current) -> String {
    guard !i.group.isEmpty, let e = i.ends else { return i.group }
    let day = Date.FormatStyle.dateTime.day().month(.abbreviated)
    return i.group + " until " + e.formatted(c.isDate(e, equalTo: now, toGranularity: .year) ? day : day.year())
  }
  static func rule(_ i: Item) -> EKRecurrenceRule? {
    let end = limit(i).map { EKRecurrenceEnd(end: $0.addingTimeInterval(-1)) }
    switch i.group {
    case "Every day": return EKRecurrenceRule(recurrenceWith: .daily, interval: 1, end: end)
    case "Weekdays":
      return EKRecurrenceRule(
        recurrenceWith: .weekly, interval: 1, daysOfTheWeek: [.monday, .tuesday, .wednesday, .thursday, .friday].map { EKRecurrenceDayOfWeek($0) },
        daysOfTheMonth: nil, monthsOfTheYear: nil, weeksOfTheYear: nil, daysOfTheYear: nil, setPositions: nil, end: end)
    case "Every week": return EKRecurrenceRule(recurrenceWith: .weekly, interval: 1, end: end)
    case "Every month": return EKRecurrenceRule(recurrenceWith: .monthly, interval: 1, end: end)
    case "Every year": return EKRecurrenceRule(recurrenceWith: .yearly, interval: 1, end: end)
    default: return nil
    }
  }
  // The first time after `now`, always counted from the one it stands at. nil when it doesn't repeat.
  static func next(_ i: Item, after now: Date, _ c: Calendar = .current) -> Date? {
    guard repeats.dropFirst().contains(i.group) else { return nil }
    let unit: Calendar.Component = ["Every week": .weekOfYear, "Every month": .month, "Every year": .year][i.group] ?? .day
    let limit = limit(i, c)
    // Close to it at once, instead of day by day after a long time.
    var n = max(1, (c.dateComponents([unit], from: i.date, to: now).value(for: unit) ?? 0))
    while true {
      guard var d = c.date(byAdding: unit, value: n, to: i.date) else { return nil }
      // The 31st stays the 31st wherever a month has one.
      if [.month, .year].contains(unit), i.amount > 0, let days = c.range(of: .day, in: .month, for: d)?.count,
        let first = c.date(byAdding: .day, value: min(i.amount, days) - c.component(.day, from: d), to: d) { d = first }
      if let limit, d >= limit { return nil }
      if d > now, i.group != "Weekdays" || !c.isDateInWeekend(d) { return d }
      n += 1
    }
  }
  // Every time it comes in this span.
  static func times(_ i: Item, from: Date, to: Date) -> [Date] {
    var out = [Date](), at: Date? = i.date
    if i.date < from { at = i.done ? nil : next(i, after: from.addingTimeInterval(-1)) }
    while let d = at, d < to, out.count < 60 {
      out.append(d)
      at = i.done ? nil : next(i, after: d)
    }
    return out
  }
  static let calendar = DayCalendar(id: "orbit reminders", title: "Reminders", color: CGColor(srgbRed: 1, green: 0.62, blue: 0.04, alpha: 1), writable: false)
}
extension Model {
  var reminding: [Item] { items.filter { $0.kind == Remind.kind }.sorted { ($0.done ? 1 : 0, $0.date) < ($1.done ? 1 : 0, $1.date) } }
  func reminderEvents(from: Date, to: Date) -> [DayEvent] {
    items.filter { $0.kind == Remind.kind }.flatMap { i in
      Remind.times(i, from: from, to: to).map { d in
        var e = DayEvent(id: i.id.uuidString, title: i.title, start: d, end: d.addingTimeInterval(1800), calendar: Remind.calendar)
        e.reminder = i.id
        e.canceled = i.done
        return e
      }
    }
  }
  func remind(_ i: Item) {
    var i = i
    i.kind = Remind.kind
    // The clock shows minutes, so it rings when the minute begins.
    i.date = Calendar.current.dateInterval(of: .minute, for: i.date)?.start ?? i.date
    // Set on a weekend, a weekday reminder begins on the next weekday, if one is left before its end.
    if i.group == "Weekdays", Calendar.current.isDateInWeekend(i.date) { i.date = Remind.next(i, after: i.date) ?? i.date }
    i.title = i.title.trimmingCharacters(in: .whitespacesAndNewlines)
    let old = items.first { $0.id == i.id }
    if old?.date != i.date || old?.group != i.group { i.amount = Calendar.current.component(.day, from: i.date) }
    i.ends = i.group.isEmpty ? nil : i.ends.map { Remind.lastDay($0) }
    i.body = copyOut(i)
    save(i)
    // Set to a moment that has just passed, it still counts.
    refresh()
  }
  // Ticked off, a repeating one waits for its next time.
  func tick(_ i: Item, _ now: Date = Date()) {
    var i = i
    if !i.done, let next = Remind.next(i, after: max(now, i.date)) { i.date = next } else { i.done.toggle() }
    i.body = copyOut(i)
    save(i)
    refresh()
  }
  // Those whose last day has gone by since the last look are finished, with their last time.
  func finishEnded(since last: Date, _ now: Date) {
    for i in items where i.kind == Remind.kind && !i.done {
      guard let limit = Remind.limit(i), limit > last, limit <= now else { continue }
      var i = i
      while let d = Remind.next(i, after: i.date) { i.date = d }
      i.done = true
      i.body = copyOut(i)
      save(i)
    }
  }
  func forget(_ i: Item) {
    if let r = copied(i) { try? store.remove(r, commit: true) }
    remove(i)
    refresh()
  }

  // MARK: The copy in Apple's Reminders. Only while the switch is on and macOS allows it.
  private var copies: Bool { flag(Remind.copyKey) && EKEventStore.authorizationStatus(for: .reminder) == .fullAccess }
  private func copied(_ i: Item) -> EKReminder? {
    copies && !i.body.isEmpty ? store.calendarItem(withIdentifier: i.body) as? EKReminder : nil
  }
  private func copyOut(_ i: Item) -> String {
    guard copies else { return i.body }
    let r = copied(i) ?? EKReminder(eventStore: store)
    guard let list = r.calendar ?? store.defaultCalendarForNewReminders() else { return i.body }
    r.calendar = list
    r.title = i.title
    r.dueDateComponents = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: i.date)
    // Ticked off for good, it has nothing left to repeat.
    r.recurrenceRules = i.done ? nil : Remind.rule(i).map { [$0] }
    r.isCompleted = i.done
    do { try store.save(r, commit: true) } catch {
      notify("Apple Reminders didn't take it: " + error.localizedDescription)
      return i.body
    }
    return r.calendarItemIdentifier
  }
  // macOS asks at this moment, and only then.
  func copyReminders(_ on: Bool) {
    func set(_ v: Bool) {
      defaults.set(v, forKey: Remind.copyKey)
      keyRevision += 1
    }
    guard on else { return set(false) }
    Task { @MainActor in
      guard (try? await store.requestFullAccessToReminders()) == true else {
        set(false)
        return notify("Allow Reminders for Orbit in System Settings → Privacy & Security.")
      }
      set(true)
      for i in reminding where !i.done { remind(i) }
    }
  }
}

struct ReminderEditor: View {
  @EnvironmentObject var m: Model
  @State var item: Item
  let close: () -> Void
  private var new: Bool { !m.items.contains { $0.id == item.id } }
  var body: some View {
    VStack(alignment: .leading, spacing: UI.gap) {
      Text(new ? "New reminder" : "Edit reminder").font(UI.heading)
      TextField("Remind me to…", text: $item.title, prompt: hint("Remind me to…")).onSubmit(save)
      entry("When") { DatePicker("When", selection: $item.date, displayedComponents: [.date, .hourAndMinute]).labelsHidden() }
      entry("Repeat") { Dropdown("Repeat", Remind.repeats, Binding(get: { item.group.isEmpty ? "Never" : item.group }, set: { item.group = $0 == "Never" ? "" : $0 })) }
      if !item.group.isEmpty {
        entry("Ends") {
          Dropdown("Ends", ["Never", "On a date"], Binding(get: { item.ends == nil ? "Never" : "On a date" }, set: { v in
            // A week to begin with, and never in the past.
            item.ends = v == "Never" ? nil : item.ends ?? Calendar.current.date(byAdding: .day, value: 7, to: max(item.date, Date())).map { Remind.lastDay($0) }
          }))
        }
        if let ends = item.ends {
          entry("Last day") { DatePicker("Last day", selection: Binding(get: { ends }, set: { item.ends = Remind.lastDay($0) }), displayedComponents: .date).labelsHidden() }
          if backwards {
            Text("The last day is before the \(new ? "first" : "next") one. Choose a later last day.").font(UI.note).foregroundStyle(UI.danger).fixedSize(horizontal: false, vertical: true)
          } else if !comes { Text("Nothing is left before the last day, so nobody will tell you.").font(UI.note).foregroundStyle(UI.warning).fixedSize(horizontal: false, vertical: true) }
        }
      }
      if new, item.date < Date(), item.ends == nil || item.group.isEmpty { Text("This time has passed, so nobody will tell you.").font(UI.note).foregroundStyle(UI.warning) }
      HStack {
        Button("Cancel", action: close)
        if !new {
          Button("Delete") { m.forget(item); close() }.buttonStyle(Press(.danger))
          Button(item.done ? "Not done" : "Done") { m.tick(item); close() }
        }
        Spacer()
        Button(new ? "Add" : "Save", action: save).buttonStyle(Press(.primary)).disabled(blank || backwards)
      }
    }.padding(UI.pad).frame(width: 340).background(Color(white: 0.12), in: RoundedRectangle(cornerRadius: UI.radius))
  }
  private var backwards: Bool { Remind.limit(item).map { $0 <= item.date } ?? false }
  private var comes: Bool { item.date > Date() || Remind.next(item, after: Date()) != nil }
  private var blank: Bool { item.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
  private func save() {
    guard !blank, !backwards else { return }
    // Finished, and now it goes on longer.
    if item.done, let next = Remind.next(item, after: Date()) { (item.date, item.done) = (max(item.date, next), false) }
    // Moved to a later time, it waits again.
    if item.done, item.date > Date() { item.done = false }
    m.remind(item)
    close()
  }
}
struct ReminderRow: View {
  @EnvironmentObject var m: Model
  let item: Item
  @State private var edit = false
  var body: some View {
    HStack {
      icon(item.done ? "checkmark.circle.fill" : "circle", item.done ? "Not done" : "Done") { m.tick(item) }
      VStack(alignment: .leading, spacing: 2) {
        Text(item.title).strikethrough(item.done).foregroundStyle(item.done ? UI.dim : .white).lineLimit(2)
        Text(item.date.formatted(date: .abbreviated, time: .omitted) + ", " + clockText(item.date, m.flag("12-hour")) + (item.group.isEmpty ? "" : " · " + Remind.words(item, m.now)))
          .font(UI.note).foregroundStyle(item.date < m.now && !item.done ? UI.warning : UI.dim)
      }
      Spacer()
      icon("pencil", "Edit") { edit = true }.popover(isPresented: $edit) { ReminderEditor(item: item) { edit = false }.font(UI.body).buttonStyle(Press(.secondary)).textFieldStyle(FieldStyle()) }
      icon("trash", "Delete", danger: true) { m.forget(item) }
    }.tile()
  }
}
struct ReminderSwitch: View {
  @EnvironmentObject var m: Model
  var body: some View {
    Toggle("Also save my reminders in Apple Reminders", isOn: Binding(get: { m.flag(Remind.copyKey) }, set: { m.copyReminders($0) }))
    Text("macOS asks you once when you turn this on. Orbit then writes its reminders there too. Changes you make in Apple's app don't come back.")
      .font(UI.note).foregroundStyle(UI.dim).fixedSize(horizontal: false, vertical: true)
  }
}

import EventKit
import SwiftUI

// One calendar and one event, whether they came through macOS or straight from Google. The names
// match EventKit's, so every page reads both the same way.
struct DayCalendar: Equatable, Identifiable {
  var calendarIdentifier: String
  var title: String
  var cgColor: CGColor
  var allowsContentModifications: Bool
  // The account's own calendar, named after the address.
  var main = false
  var account = ""
  var id: String { calendarIdentifier }

  init(id: String, title: String, color: CGColor, writable: Bool, main: Bool = false, account: String = "") {
    calendarIdentifier = id
    self.title = title
    cgColor = color
    allowsContentModifications = writable
    self.main = main
    self.account = account
  }
  init(_ c: EKCalendar) {
    let name = c.title.lowercased()
    self.init(
      id: c.calendarIdentifier, title: c.title, color: c.cgColor ?? NSColor.gray.cgColor,
      writable: c.allowsContentModifications,
      main: name.contains("@") && !name.hasSuffix("calendar.google.com"), account: c.source?.title ?? "")
  }
  // The main one first, then what can be written to, then by name.
  static func order(_ a: DayCalendar, _ b: DayCalendar) -> Bool {
    if a.main != b.main { return a.main }
    if a.allowsContentModifications != b.allowsContentModifications { return a.allowsContentModifications }
    return a.title.localizedStandardCompare(b.title) == .orderedAscending
  }
}

struct DayEvent: Equatable, Identifiable {
  var calendarItemIdentifier: String
  var title: String?
  var startDate: Date
  var endDate: Date
  var isAllDay = false
  var calendar: DayCalendar
  var location: String?
  var notes: String?
  var hasRecurrenceRules = false
  var hasAttendees = false
  var canceled = false
  // One of Orbit's own reminders.
  var reminder: UUID?
  // Where to save changes: the event in macOS, or Google's version of it.
  var native: EKEvent?
  var google: GoogleEvent?
  // Each time of a repeating event has the same identifier.
  var id: String { calendarItemIdentifier + "/\(startDate.timeIntervalSince1970)" }

  init(id: String = UUID().uuidString, title: String?, start: Date, end: Date, allDay: Bool = false, calendar: DayCalendar) {
    calendarItemIdentifier = id
    self.title = title
    startDate = start
    endDate = end
    isAllDay = allDay
    self.calendar = calendar
  }
  init(_ e: EKEvent) {
    self.init(
      id: e.calendarItemIdentifier, title: e.title, start: e.startDate, end: e.endDate, allDay: e.isAllDay,
      calendar: e.calendar.map(DayCalendar.init)
        ?? DayCalendar(id: "", title: "", color: NSColor.gray.cgColor, writable: false))
    location = e.location
    notes = e.notes
    hasRecurrenceRules = e.hasRecurrenceRules
    hasAttendees = e.hasAttendees
    canceled = e.status == .canceled
    native = e
  }
  static func order(_ a: DayEvent, _ b: DayEvent) -> Bool {
    (a.isAllDay ? 0 : 1, a.startDate, a.title ?? "") < (b.isAllDay ? 0 : 1, b.startDate, b.title ?? "")
  }
}

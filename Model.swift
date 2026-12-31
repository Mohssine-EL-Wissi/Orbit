import EventKit
import ServiceManagement
import SwiftUI

let defaults = UserDefaults.standard
let tabs = [
  "Home", "Claude", "Today", "Calendar", "Tray", "Files", "Clipboard", "Notes", "Snippets", "Music",
  "Mirror", "Apps", "Shortcuts", "Timers", "Trackers", "System", "Settings",
]
let icons = [
  "house", "sparkle", "checklist", "calendar", "tray", "folder", "clipboard", "note.text",
  "text.quote", "music.note", "camera", "square.grid.2x2", "square.stack.3d.up", "timer",
  "chart.bar", "gauge.medium", "gearshape",
]
func openURL(_ s: String) { if let url = URL(string: s) { NSWorkspace.shared.open(url) } }
func copy(_ s: String) {
  let p = NSPasteboard.general
  p.clearContents()
  p.setString(s, forType: .string)
}
func formatTime(_ seconds: Int) -> String {
  String(format: "%02d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
}
struct Item: Identifiable, Codable, Equatable {
  var id = UUID(), kind = "", title = "", body = "", group = "", done = false, date = Date(),
    amount = 0
  // The last day of a repeating reminder. Items saved before there was one have none.
  var ends: Date?
}
func draft(_ item: Item, minutes: Int) -> URL {
  var u = URLComponents(string: "https://calendar.google.com/calendar/render")!
  let f = DateFormatter()
  f.locale = Locale(identifier: "en_US_POSIX")
  f.timeZone = TimeZone(secondsFromGMT: 0)
  f.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
  u.queryItems = [
    URLQueryItem(name: "action", value: "TEMPLATE"), URLQueryItem(name: "text", value: item.title),
    URLQueryItem(
      name: "dates",
      value: f.string(from: item.date) + "/"
        + f.string(from: item.date.addingTimeInterval(Double(minutes * 60)))),
  ]
  return URL(string: u.url!.absoluteString.replacingOccurrences(of: "+", with: "%2B"))!
}
class Model: ObservableObject {
  @Published var items: [Item] = [] {
    didSet {
      if let data = try? JSONEncoder().encode(items) { defaults.set(data, forKey: "items") }
    }
  }
  @Published var tab = "Home"
  // The bar's width while its edge is being dragged.
  @Published var dragging: CGFloat?
  // Set while the calendars on screen came straight from Google.
  var fromGoogle = false
  // The settings section to open on the next visit.
  @Published var section: String?
  @Published var trackURI = ""
  let spotify = MainActor.assumeIsolated { SpotifyAccount() }
  @Published var island = false
  @Published var closingPlayer = false
  let pace = Pace()
  var reveal: Double {
    get { pace.reveal }
    set { if pace.reveal != newValue { pace.reveal = newValue } }
  }
  var presence: Double {
    get { pace.presence }
    set {
      // Whether there is an island at all matters to everyone.
      if (pace.presence > 0) != (newValue > 0) { objectWillChange.send() }
      if pace.presence != newValue { pace.presence = newValue }
    }
  }
  @Published var album = ""
  @Published var duration: Double = 0
  @Published var position: Double = 0
  var sampleTime = Date()
  @Published var expanded = false
  @Published var full = false
  @Published var now = Date()
  @Published var clipboard = [String]()
  @Published var tray = [URL]()
  // Why a file in the tray can't be used, and the files themselves. See Tray.swift.
  @Published var lost = [URL: String]()
  var marks = [URL: NSURL]()
  // Something that can be kept is held over the island.
  @Published var dropping = false
  @Published var day = Date()
  // What the calendar screen shows: one day, or the whole month around it.
  @Published var calendarMode = "Week" { didSet { defaults.set(calendarMode, forKey: "Calendar view") } }
  var monthView: Bool {
    get { calendarMode == "Month" }
    set { calendarMode = newValue ? "Month" : "Day" }
  }
  @Published var monthEvents = [Date: [DayEvent]]()
  // Every synced account, so a Google one can be picked if it isn't recognised.
  @Published var accounts = [CalendarAccount]()
  let claude = ClaudeStore()
  let morph = Morph()
  let messages = Messages()
  // Events from yesterday to tomorrow, and how far they and the tasks have been told.
  var upcoming = [(title: String, start: Date)]()
  var dueSince: Date?
  @Published var events = [DayEvent]()
  @Published var reminders = [EKReminder]()
  @Published var calendars = [DayCalendar]()
  // The same calendars as macOS knows them. Empty while Google is read directly.
  var native = [EKCalendar]()
  let google = MainActor.assumeIsolated { GoogleCalendar() }
  var calendarRead: Date?
  var nudged = Date.distantPast
  @Published var lists = [EKCalendar]()
  @Published var calendarStatus = EKEventStore.authorizationStatus(for: .event)
  @Published var mode = "Focus"
  @Published var phase = 0
  @Published var running = false
  @Published var seconds = 1500
  @Published var track = ""
  @Published var artist = ""
  @Published var barColor: Color = .orange
  @Published var art: NSImage? {
    didSet {
      barColor = art.map(coverColor) ?? .orange
      if let art { shownArt = (art, barColor) }
    }
  }
  // The last cover, so the closed island keeps it while it closes.
  var shownArt: (image: NSImage, color: Color)?
  @Published var playing = false
  // A class is being recorded.
  @Published var recording: ClassSign?
  let classes = ClassBook()
  let appleMusic = AppleMusic()
  @Published var battery = ""
  @Published var traffic = ""
  @Published var keyRevision = 0
  var timerTint: Color {
    chosenColor(
      mode == "Stopwatch"
        ? "Stopwatch color" : mode == "Countdown" ? "Countdown color" : "Focus color")
  }
  var deadline = Date(), lastClip = NSPasteboard.general.changeCount
  let store = EKEventStore()
  func flag(_ key: String) -> Bool { defaults.bool(forKey: key) }
  func num(_ key: String) -> Int { defaults.integer(forKey: key) }
  func str(_ key: String) -> String { defaults.string(forKey: key) ?? "" }
  func notify(_ s: String) {
    messages.note(s)
  }
  init() {
    defaults.register(defaults: [
      "Date color": "White", "Timer style": "Digits", "Camera radius": 18,
      "Width": 700, "Height": 450, "Notch width": 180,
      "Notch height": 32, "Radius": 24, "Hover delay": 300, "Close delay": 350, "Hover": true,
      "Menu bar": false, "Logo": false, "Remember tab": true,
      "Focus": 25, "Short break": 5,
      "Long break": 15, "Countdown": 10, "Segments": 4, "History": 50, "Page size": 10,
      "Daily goal": 2000, "Drink": 250, "Unit": "ml", "Preview": true, "Player": "Spotify",
      "Music enabled": true, "Hide idle": true,
      "Hide ended": true, "Timer sound": true, "Timer alert": true,
      "Session sound": true, "Session alert": true, "Minutes": 30, "Mirror video": true,
      "Live music": true, "Wave": true, "Art": true, "Water day": "",
      "Clock color": "White",
      "Stopwatch color": "White", "Countdown color": "Orange", "Focus color": "White",
      "Pip": true, "Character": "Corin", "Cast": "", "Nyx": true, "Peek": true, "Night sky": true, "Hide in video": true, "Corner taps": true, "OffCharacter": true, "Strip timer": true, "Window clock": true, "Clock page": true, "Pick up": true, "Save battery": "Automatic", "AI": "Claude", "Sidebar width": 148, "Keep finished": true, "Camp from": 1200, "Sleep from": 1380, "Wake at": 420, "Pip size": "Small", "Pip energy": "Normal",
      "Right edge": "Default", "Display": "Main", "Shortcut modifiers": "⌥⌘",
    ])
    if str("Player") == "Safari" { defaults.set("Browser", forKey: "Player") }
    // Mint was the default for these. Other saved colors were chosen on purpose and stay.
    for key in ["Clock color", "Stopwatch color", "Focus color"]
    where defaults.string(forKey: key) == "Mint" { defaults.removeObject(forKey: key) }
    if let data = defaults.data(forKey: "items"),
      let a = try? JSONDecoder().decode([Item].self, from: data)
    {
      items = a
    }
    if ["Day", "Week", "Month"].contains(str("Calendar view")) { calendarMode = str("Calendar view") }
    if flag("Remember tab"), tabs.contains(str("last")) { tab = str("last") }
    resetTimer()
  }
  func save(_ i: Item) {
    if let n = items.firstIndex(where: { $0.id == i.id }) {
      items[n] = i
    } else {
      items.insert(i, at: 0)
    }
  }
  func remove(_ i: Item) { items.removeAll { $0.id == i.id } }
  func choose(_ s: String) {
    guard tabs.contains(s) else { return choose("Home") }
    full = false
    tab = s
    defaults.set(s, forKey: "last")
    if ["Calendar", "Today", "Home"].contains(s) {
      refresh()
      nudge()
      if expanded { keepCalendars() }
    }
  }
  func access(_ type: EKEntityType) {
    Task { @MainActor in
      do {
        let ok: Bool
        if type == .event {
          ok = try await store.requestFullAccessToEvents()
        } else {
          ok = try await store.requestFullAccessToReminders()
        }
        refresh()
        if !ok { notify("Enable Orbit in System Settings → Privacy & Security.") }
      } catch { notify(error.localizedDescription) }
    }
  }
  func refresh() {
    calendarStatus = EKEventStore.authorizationStatus(for: .event)
    if calendarStatus == .fullAccess || direct || fromGoogle { readGoogle() }
    if EKEventStore.authorizationStatus(for: .reminder) == .fullAccess {
      lists = store.calendars(for: .reminder)
      let visible = lists.filter { !flag("hide" + $0.calendarIdentifier) }
      if visible.isEmpty {
        reminders = []
        return
      }
      store.fetchReminders(
        matching: store.predicateForIncompleteReminders(
          withDueDateStarting: nil, ending: nil, calendars: visible)
      ) { a in
        DispatchQueue.main.async {
          self.reminders = (a ?? []).sorted {
            ($0.dueDateComponents?.date ?? .distantFuture)
              < ($1.dueDateComponents?.date ?? .distantFuture)
          }
        }
      }
    }
  }
  func schedule(_ item: Item, on calendar: DayCalendar) {
    guard direct else {
      if let c = native.first(where: { $0.calendarIdentifier == calendar.id }) { schedule(item, c) }
      return
    }
    var d = EventDraft(at: item.date, minutes: num("Minutes"), calendar: calendar.id)
    d.title = item.title
    Task { @MainActor in if let trouble = await send(d) { notify(trouble) } }
  }
  func schedule(_ item: Item, _ calendar: EKCalendar) {
    guard native.contains(where: { $0.calendarIdentifier == calendar.calendarIdentifier }) else {
      return
    }
    let e = EKEvent(eventStore: store)
    e.calendar = calendar
    e.title = item.title
    e.startDate = item.date
    e.endDate = item.date.addingTimeInterval(Double(num("Minutes") * 60))
    do {
      try store.save(e, span: .thisEvent)
      refresh()
      notify("Scheduled on " + calendar.title)
    } catch { notify(error.localizedDescription) }
  }
  func resetTimer() {
    running = false
    seconds = mode == "Stopwatch" ? 0 : num(mode) * 60
  }
  func toggleTimer() {
    if !running {
      deadline = Date().addingTimeInterval(Double(mode == "Stopwatch" ? -seconds : seconds))
    }
    running.toggle()
  }
  func tick() {
    let date = Date()
    // Only the minute is ever shown.
    if !Calendar.current.isDate(date, equalTo: now, toGranularity: .minute) { now = date }
    if running {
      let left =
        mode == "Stopwatch"
        ? max(0, Int(date.timeIntervalSince(deadline)))
        : max(0, Int(ceil(deadline.timeIntervalSince(date))))
      if left != seconds { seconds = left }
      if mode != "Stopwatch" && seconds == 0 {
        let old = mode
        let group = mode == "Countdown" ? "Timer" : "Session"
        running = false
        if group == "Session" {
          if mode == "Focus" {
            phase += 1
            mode = phase % max(1, num("Segments")) == 0 ? "Long break" : "Short break"
          } else {
            mode = "Focus"
          }
          resetTimer()
          if flag("Auto start") { toggleTimer() }
        } else {
          resetTimer()
        }
        if flag(group + " sound") { NSSound.beep() }
        if flag(group + " alert") {
          let text = old == "Countdown" ? "Your timer is done" : old + " finished. Next: " + mode.lowercased()
          messages.post(Message(kind: .timer, text: text, short: text, page: "Timers"))
        }
      }
    }
    let p = NSPasteboard.general
    if p.changeCount != lastClip {
      lastClip = p.changeCount
      if flag("Record clipboard"),
        !(p.types ?? []).contains(where: {
          $0.rawValue.contains("Concealed") || $0.rawValue.contains("Transient")
        }), let s = p.string(forType: .string), !s.isEmpty, s.utf8.count < 500000
      {
        clipboard.removeAll { $0 == s }
        clipboard.insert(s, at: 0)
        clipboard = Array(clipboard.prefix(num("History")))
      }
    }
    let today = now.formatted(date: .numeric, time: .omitted)
    if str("Water day") != today {
      defaults.set(today, forKey: "Water day")
      defaults.set(0, forKey: "Water")
    }
  }
}

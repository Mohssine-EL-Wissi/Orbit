import SwiftUI

// What Google calls an event, so that a change goes to exactly the version that was shown.
struct GoogleEvent: Equatable {
  var id: String
  var calendar: String
  var etag: String
  var zone: String?
}

// Reads the calendars straight from Google and keeps up with changes. Events stay in memory only.
@MainActor final class GoogleCalendar: ObservableObject {
  enum Status: Equatable { case off, waiting, finishing, on, locked }
  static let linkedKey = "Google connected"
  static let endedKey = "Google sign-in ended"
  static let savedKeys = [linkedKey, endedKey]
  // Seconds between looks while a calendar is on screen, and otherwise.
  static let often = 25.0
  static let seldom = 180.0
  // Calendars that only others change.
  static let shared = 120.0
  static let listEvery = 300.0

  @Published private(set) var status: Status
  @Published var problem = ""
  @Published private(set) var busy = false
  // When Google last answered for everything.
  @Published private(set) var updated: Date?
  private(set) var calendars = [DayCalendar]()
  private(set) var ended: Bool
  let client: GoogleClient
  var changed: () -> Void = {}
  var browser: (URL) -> Void = { NSWorkspace.shared.open($0) }
  var now: () -> Date = { Date() }

  private struct Shelf {
    var token: String?
    var events = [String: DayEvent]()
    var read = Date.distantPast
    var from = Date.distantPast
    var to = Date.distantPast
  }
  private var shelves = [String: Shelf]()
  private var listed = Date.distantPast
  // The dates every calendar is read for. Grows when someone looks further.
  private(set) var from = Date.distantPast
  private(set) var to = Date.distantPast
  private var tried = Date.distantPast
  private var spread = 1.0
  private var epoch = 0
  private var again = false
  private var listener: LoopbackListener?
  private var expiry: Task<Void, Never>?
  private var resume = Status.off

  init(client: GoogleClient? = nil) {
    self.client = client ?? GoogleClient(store: KeychainGoogle(), transport: SpotifyClient.live)
    status = defaults.bool(forKey: Self.linkedKey) ? .on : .off
    ended = defaults.bool(forKey: Self.endedKey)
  }
  // Used instead of macOS from the moment there is something to show.
  var leads: Bool { status != .off && !calendars.isEmpty }

  // MARK: Connecting
  private func link(_ on: Bool, ended: Bool = false) {
    defaults.set(on, forKey: Self.linkedKey)
    defaults.set(ended, forKey: Self.endedKey)
    self.ended = ended
    status = on ? .on : .off
    epoch += 1
    busy = false
    calendars = []
    shelves = [:]
    listed = .distantPast
    tried = .distantPast
    updated = nil
    changed()
  }
  func connect(clientID: String, secret: String) {
    guard status != .waiting, status != .finishing else { return }
    let id = clientID.trimmingCharacters(in: .whitespacesAndNewlines), key = secret.trimmingCharacters(in: .whitespacesAndNewlines)
    problem = ""
    guard GoogleAPI.validClientID(id) else {
      problem = "Paste the client ID from Google. It ends in .apps.googleusercontent.com."
      return
    }
    guard !key.isEmpty else {
      problem = "Paste the client secret too. Google shows it beside the client ID."
      return
    }
    guard let login = SpotifyLogin() else { return }
    resume = status
    status = .waiting
    let l = LoopbackListener(state: login.state, port: GoogleAPI.port, path: "/", name: "Google") { [weak self] answer in
      self?.returned(answer, login: login, clientID: id, secret: key)
    }
    listener = l
    l.start { [weak self] in self?.browser(GoogleAPI.authorize(login, clientID: id)) }
    expiry = Task { [weak self] in
      try? await Task.sleep(for: .seconds(300))
      guard !Task.isCancelled, let self, self.status == .waiting else { return }
      self.cancel()
      self.problem = "Sign-in timed out. Try again."
    }
  }
  func cancel() {
    expiry?.cancel()
    listener?.stop()
    listener = nil
    if status == .waiting { status = resume }
  }
  private func returned(_ answer: SpotifyCallback?, login: SpotifyLogin, clientID: String, secret: String) {
    expiry?.cancel()
    listener = nil
    guard status == .waiting else { return }
    guard case .code(let code)? = answer else {
      status = resume
      problem = answer == nil ? "Port \(GoogleAPI.port) is in use by another app. Quit it and try again."
        : answer == .denied ? "Google access was declined." : "Google couldn't sign you in."
      return
    }
    status = .finishing
    Task {
      do {
        try await client.signIn(code: code, login: login, clientID: clientID, secret: secret)
        link(true)
        await sync(force: true)
      } catch GoogleError.keychain {
        link(true)
        problem = GoogleError.keychain.message
        await sync(force: true)
      } catch {
        status = resume
        problem = (error as? GoogleError ?? .server).message
      }
    }
  }
  func disconnect() {
    let gone = client.disconnect()
    link(false)
    problem = gone ? "" : "macOS kept the saved sign-in. Remove it in Keychain Access."
  }
  func unlock() {
    do {
      try client.unlock(interactive: true)
      status = .on
      problem = ""
      Task { await sync(force: true) }
    } catch { settle(error) }
  }
  private func settle(_ error: Error) {
    let e = error as? GoogleError ?? .server
    problem = e.message
    guard status != .waiting, status != .finishing else { return }
    if e == .notConnected || e == .client {
      link(false, ended: true)
      problem = e.message
    } else if e == .locked {
      status = .locked
    }
  }

  // MARK: Keeping up
  // Called often. Asks Google only when it is time to.
  func beat(visible: Bool) {
    guard status == .on, !busy, now() >= client.until else { return }
    guard now().timeIntervalSince(tried) >= (visible ? Self.often : Self.seldom) * spread else { return }
    Task { await sync() }
  }
  // Makes sure these days are read. True when they already are.
  @discardableResult func cover(_ a: Date, _ b: Date) -> Bool {
    if a >= from && b <= to { return true }
    let day = 86400.0
    if from == .distantPast {
      from = now().addingTimeInterval(-92 * day)
      to = now().addingTimeInterval(370 * day)
    }
    if a < from { from = a.addingTimeInterval(-60 * day) }
    if b > to { to = b.addingTimeInterval(60 * day) }
    guard status == .on else { return false }
    if busy { again = true } else { Task { await sync(force: true) } }
    return false
  }
  func sync(force: Bool = false) async {
    guard status == .on else { return }
    guard !busy else {
      again = again || force
      return
    }
    let mine = epoch
    busy = true
    tried = now()
    // Google asks clients not to come at an exact beat.
    spread = 0.9 + 0.2 * client.jitter()
    if from == .distantPast { _ = coverOnly() }
    defer {
      if epoch == mine {
        busy = false
        if again {
          again = false
          Task { await self.sync(force: true) }
        }
      }
    }
    do {
      var news = false
      if force || now().timeIntervalSince(listed) >= Self.listEvery {
        let list = try await readList()
        guard epoch == mine else { return }
        listed = now()
        if list != calendars {
          calendars = list
          let ids = Set(list.map(\.id))
          shelves = shelves.filter { ids.contains($0.key) }
          for c in list { for k in shelves[c.id]?.events.keys.map({ $0 }) ?? [] { shelves[c.id]!.events[k]!.calendar = c } }
          news = true
        }
      }
      for c in calendars {
        let shelf = shelves[c.id] ?? Shelf()
        guard force || c.allowsContentModifications || now().timeIntervalSince(shelf.read) >= Self.shared else { continue }
        do {
          let new = try await read(c, shelf)
          guard epoch == mine else { return }
          if new.events != shelf.events { news = true }
          shelves[c.id] = new
        } catch GoogleError.forbidden, GoogleError.gone {
          // Only this calendar can't be read, for example one that shares nothing but free and busy.
          guard epoch == mine else { return }
          var kept = shelf
          kept.read = now()
          shelves[c.id] = kept
        }
      }
      updated = now()
      if !problem.isEmpty { problem = "" }
      if news { changed() }
    } catch {
      guard epoch == mine else { return }
      settle(error)
      changed()
    }
  }
  private func coverOnly() -> Bool {
    from = now().addingTimeInterval(-92 * 86400)
    to = now().addingTimeInterval(370 * 86400)
    return true
  }
  private func readList() async throws -> [DayCalendar] {
    var out = [DayCalendar](), page: String?
    repeat {
      let o = try await client.send(GoogleAPI.calendars(page: page))
      guard let rows = o["items"] as? [[String: Any]] else { throw GoogleError.server }
      out += rows.compactMap(Self.calendar)
      page = o["nextPageToken"] as? String
    } while page != nil && out.count < 500
    let address = out.first(where: \.main)?.id ?? "Google"
    return out.map { c in
      var c = c
      c.account = address
      return c
    }.sorted(by: DayCalendar.order)
  }
  nonisolated static func calendar(_ o: [String: Any]) -> DayCalendar? {
    guard let id = o["id"] as? String, !id.isEmpty, o["deleted"] as? Bool != true, o["hidden"] as? Bool != true else { return nil }
    let main = o["primary"] as? Bool ?? false
    let name = o["summaryOverride"] as? String ?? o["summary"] as? String ?? id
    return DayCalendar(
      id: id, title: name, color: color(o["backgroundColor"] as? String),
      writable: ["owner", "writer", "writerWithoutPrivateAccess"].contains(o["accessRole"] as? String ?? ""), main: main, account: "Google")
  }
  nonisolated static func color(_ s: String?) -> CGColor {
    guard let s, s.count == 7, s.hasPrefix("#"), let v = Int(s.dropFirst(), radix: 16) else { return NSColor.gray.cgColor }
    return CGColor(srgbRed: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1)
  }
  private func read(_ c: DayCalendar, _ old: Shelf) async throws -> Shelf {
    // Looking further than before needs a new full read.
    let wide = old.from <= from && old.to >= to
    do { return try await pages(c, wide ? old : Shelf(), sync: wide ? old.token : nil) } catch GoogleError.expired {
      return try await pages(c, Shelf(), sync: nil)
    }
  }
  private func pages(_ c: DayCalendar, _ start: Shelf, sync: String?) async throws -> Shelf {
    var shelf = start, page: String?
    if sync == nil {
      shelf = Shelf()
      shelf.from = from
      shelf.to = to
    }
    for _ in 0..<40 {
      let o = try await client.send(GoogleAPI.events(c.id, sync: sync, page: page, from: shelf.from, to: shelf.to))
      guard let rows = o["items"] as? [[String: Any]] else { throw GoogleError.server }
      for row in rows {
        guard let id = row["id"] as? String else { continue }
        shelf.events[id] = Self.event(row, c)
      }
      page = o["nextPageToken"] as? String
      if page == nil {
        shelf.token = o["nextSyncToken"] as? String
        shelf.read = now()
        return shelf
      }
    }
    throw GoogleError.server
  }
  // nil when it was cancelled or can't be placed.
  nonisolated static func event(_ o: [String: Any], _ c: DayCalendar) -> DayEvent? {
    guard let id = o["id"] as? String, o["status"] as? String != "cancelled",
      let a = GoogleAPI.time(o["start"]), let b = GoogleAPI.time(o["end"])
    else { return nil }
    // Google's last day is the one after. Orbit's is the last second of the event.
    var e = DayEvent(
      id: id, title: o["summary"] as? String ?? "(No title)", start: a.date,
      end: a.whole ? max(a.date, b.date.addingTimeInterval(-1)) : b.date, allDay: a.whole, calendar: c)
    e.location = o["location"] as? String
    e.notes = o["description"] as? String
    e.hasRecurrenceRules = o["recurringEventId"] is String
    e.hasAttendees = !((o["attendees"] as? [Any]) ?? []).isEmpty
    e.google = GoogleEvent(id: id, calendar: c.id, etag: o["etag"] as? String ?? "", zone: (o["start"] as? [String: Any])?["timeZone"] as? String)
    return e
  }
  func events(from a: Date, to b: Date, in ids: Set<String>) -> [DayEvent] {
    cover(a, b)
    return shelves.filter { ids.contains($0.key) }.flatMap { $0.value.events.values }
      .filter { $0.startDate < b && ($0.endDate > a || $0.startDate >= a) }.sorted(by: DayEvent.order)
  }

  // MARK: Changing
  nonisolated static func body(_ d: EventDraft) -> [String: Any] {
    let zone = d.event?.google?.zone
    var end = GoogleAPI.when(d.end, whole: d.allDay, zone: zone)
    if d.allDay {
      let c = Calendar.current
      end["date"] = GoogleAPI.dayName(c.date(byAdding: .day, value: 1, to: c.startOfDay(for: d.end))!)
    }
    // "(No title)" is what Orbit shows for an untitled event. It must not become the event's name.
    let title = d.title.trimmingCharacters(in: .whitespacesAndNewlines)
    return [
      "summary": title == "(No title)" ? "" : title, "location": d.place, "description": d.notes,
      "start": GoogleAPI.when(d.start, whole: d.allDay, zone: zone), "end": end,
    ]
  }
  // Returns what went wrong, or nil once Google has it. Guests are never mailed from here.
  func save(_ d: EventDraft) async -> String? {
    let quiet = [("sendUpdates", "none")]
    do {
      var saved: [String: Any]
      if var old = d.event?.google {
        if old.calendar != d.calendar {
          let moved = try await client.send(
            GoogleAPI.request("/calendars/\(GoogleAPI.escape(old.calendar))/events/\(GoogleAPI.escape(old.id))/move", [("destination", d.calendar)] + quiet, method: "POST"), repeatable: false)
          shelves[old.calendar]?.events[old.id] = nil
          old = GoogleEvent(id: moved["id"] as? String ?? old.id, calendar: d.calendar, etag: moved["etag"] as? String ?? "", zone: old.zone)
        }
        saved = try await client.send(
          GoogleAPI.request("/calendars/\(GoogleAPI.escape(old.calendar))/events/\(GoogleAPI.escape(old.id))", quiet, method: "PATCH", body: Self.body(d), etag: old.etag.isEmpty ? nil : old.etag))
      } else {
        var new = Self.body(d)
        // Clearing the other kind only makes sense for an event that exists.
        for k in ["start", "end"] { new[k] = (new[k] as! [String: Any]).filter { !($0.value is NSNull) } }
        saved = try await client.send(GoogleAPI.request("/calendars/\(GoogleAPI.escape(d.calendar))/events", quiet, method: "POST", body: new), repeatable: false)
      }
      // Shown at once, and confirmed by the next look.
      if let c = calendars.first(where: { $0.id == d.calendar }), let e = Self.event(saved, c) { shelves[c.id, default: Shelf()].events[e.calendarItemIdentifier] = e }
      changed()
      Task { await sync() }
      return nil
    } catch {
      let e = error as? GoogleError ?? .server
      if [.notConnected, .client, .locked].contains(e) { settle(e) }
      Task { await sync() }
      return e.message
    }
  }
}

// In Settings: the direct connection, with the steps only its owner can take.
struct GoogleSettings: View {
  @EnvironmentObject var m: Model
  @ObservedObject var google: GoogleCalendar
  @State private var id = ""
  @State private var secret = ""
  @State private var steps = false
  static let guide: [(text: String, button: String, link: String)] = [
    ("Sign in at Google with the account whose calendar you want, and create a project for yourself. The name doesn't matter.", "New project", "https://console.cloud.google.com/projectcreate"),
    ("Turn on the Google Calendar API in that project.", "Calendar API", "https://console.cloud.google.com/apis/library/calendar-json.googleapis.com"),
    ("Set up sign-in as Personal, so only your own account can use it. It needs no review and doesn't expire after seven days. This choice can't be changed later.", "Personal sign-in", "https://console.cloud.google.com/auth/overview/personal"),
    ("Create a client of the type Desktop app, if the last step didn't already. A Desktop app needs no redirect address. If Google asks for one, use \(GoogleAPI.redirect)", "Clients", "https://console.cloud.google.com/auth/clients"),
    ("Paste the client ID and the client secret below, choose Connect, and sign in in your browser. Leave both boxes ticked.", "", ""),
  ]
  var body: some View {
    let on = google.status == .on || google.status == .locked
    // Once it is in the Keychain, it is nowhere else.
    Color.clear.frame(height: 0).onChange(of: on) { if on { (id, secret) = ("", "") } }
    Text(
      on ? "Orbit reads your calendars straight from Google, about every 25 seconds while they are on screen."
        : "Optional. Through macOS a new event can take a quarter of an hour to arrive. Connected directly, it takes about half a minute."
    ).font(UI.note).foregroundStyle(UI.dim).fixedSize(horizontal: false, vertical: true)
    switch google.status {
    case .on, .locked:
      HStack {
        VStack(alignment: .leading, spacing: 2) {
          Text(google.status == .locked ? "Locked" : "Connected")
          if google.status == .on { Freshness(google: google) }
        }
        Spacer()
        if google.status == .locked { Button("Unlock") { google.unlock() }.buttonStyle(Press(.primary)) }
        Button("Disconnect") { google.disconnect() }
      }
    case .waiting:
      HStack {
        ProgressView().controlSize(.small)
        Text("Finish in your browser")
        Spacer()
        Button("Cancel") { google.cancel() }
      }
    case .finishing:
      HStack {
        ProgressView().controlSize(.small)
        Text("Finishing the sign-in")
      }
    case .off:
      Button(steps ? "Hide the steps" : "Show the steps, about 5 minutes") { steps.toggle() }
      if steps {
        ForEach(Self.guide.indices, id: \.self) { n in
          let g = Self.guide[n]
          HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(n + 1)").font(.system(size: 11, weight: .semibold)).foregroundStyle(UI.ink)
              .frame(width: 18, height: 18).background(.white, in: Circle())
            Text(g.text).font(.system(size: 12)).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if !g.link.isEmpty { Button(g.button) { openURL(g.link) } }
          }
        }
      }
      entry("Client ID") { TextField("Client ID", text: $id, prompt: hint("….apps.googleusercontent.com")) }
      entry("Client secret") {
        SecureField("Client secret", text: $secret, prompt: hint("Shown beside the ID")).textFieldStyle(FieldStyle())
      }
      Button(google.ended ? "Connect again" : "Connect") {
        google.connect(clientID: id, secret: secret)
      }.buttonStyle(Press(.primary)).disabled(id.isEmpty || secret.isEmpty)
      Text("Orbit asks only to see your list of calendars and to view and edit events. The client and the sign-in stay in your Keychain, and events are never saved to disk.")
        .font(UI.note).foregroundStyle(UI.dim).fixedSize(horizontal: false, vertical: true)
    }
    if !google.problem.isEmpty, google.status != .on {
      Text(google.problem).font(UI.note).foregroundStyle(UI.danger).fixedSize(horizontal: false, vertical: true)
    }
  }
}

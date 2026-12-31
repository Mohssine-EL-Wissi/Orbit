import EventKit
// The direct Google connection, against a stand-in. Nothing here reaches Google or the Keychain.
let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
let suite = "local.OrbitGoogleTest"
defaults.removePersistentDomain(forName: suite)
setbuf(stdout, nil)
let m = host.m
final class Memory: GoogleStore { var keys: GoogleKeys?; var locked = false; var saves = 0
  func load(interactive: Bool) throws -> GoogleKeys? { if locked && !interactive { throw GoogleError.locked }; return keys }
  func save(_ k: GoogleKeys) -> Bool { keys = k; saves += 1; return true }
  func clear() -> Bool { keys = nil; return true } }
struct Call { var method, path: String; var query: [String: String]; var body: [String: Any]; var headers: [String: String] }
typealias Answer = (Int, [String: Any], [String: String])
@MainActor final class Cloud {
  var calls = [Call](), offline = false
  var reply: (Call) -> Answer = { _ in (404, [:], [:]) }
  func transport(_ r: URLRequest) async throws -> (Data, HTTPURLResponse) {
    let u = URLComponents(url: r.url!, resolvingAgainstBaseURL: false)!
    var body = r.httpBody.map(SpotifyAPI.object) ?? [:]
    if body.isEmpty, let b = r.httpBody, let form = URLComponents(string: "?" + String(decoding: b, as: UTF8.self))?.queryItems { for i in form { body[i.name] = i.value } }
    precondition(u.scheme == "https" && ["oauth2.googleapis.com", "www.googleapis.com"].contains(u.host!))
    let c = Call(method: r.httpMethod!, path: u.percentEncodedPath, query: Dictionary(uniqueKeysWithValues: (u.queryItems ?? []).map { ($0.name, $0.value!) }), body: body, headers: r.allHTTPHeaderFields ?? [:])
    calls.append(c)
    if offline { throw URLError(.notConnectedToInternet) }
    let (code, o, h) = reply(c)
    return (try! JSONSerialization.data(withJSONObject: o), HTTPURLResponse(url: r.url!, statusCode: code, httpVersion: nil, headerFields: h)!)
  }
}
func spin(_ most: Double = 3, line: UInt = #line, _ done: () -> Bool) { let end = Date().addingTimeInterval(most); while !done() { precondition(Date() < end, "timed out", line: line); RunLoop.main.run(until: Date().addingTimeInterval(0.005)) } }
func wait<T>(_ f: @escaping @MainActor () async -> T) -> T { var out: T?; Task { @MainActor in out = await f() }; spin { out != nil }; return out! }
func timed(_ id: String, _ title: String, _ day: String, _ from: String, _ to: String, _ more: [String: Any] = [:]) -> [String: Any] {
  ["id": id, "etag": "\"\(id)1\"", "status": "confirmed", "summary": title, "start": ["dateTime": "\(day)T\(from):00+01:00", "timeZone": "Europe/Paris"], "end": ["dateTime": "\(day)T\(to):00+01:00"]].merging(more) { $1 } }

MainActor.assumeIsolated {
// MARK: Signing in
let login = SpotifyLogin(verifier: "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk", state: "st")
let id = "123-abc_d.apps.googleusercontent.com"
let u = URLComponents(url: GoogleAPI.authorize(login, clientID: id), resolvingAgainstBaseURL: false)!
let q = Dictionary(uniqueKeysWithValues: u.queryItems!.map { ($0.name, $0.value!) })
precondition(u.host == "accounts.google.com" && u.path == "/o/oauth2/v2/auth" && q["redirect_uri"] == "http://127.0.0.1:43822" && q["state"] == "st" && q["code_challenge_method"] == "S256" && q["code_challenge"] == "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
precondition(q["scope"] == "https://www.googleapis.com/auth/calendar.calendarlist.readonly https://www.googleapis.com/auth/calendar.events" && q["access_type"] == "offline")
precondition(GoogleAPI.validClientID(id) && !GoogleAPI.validClientID("abc") && !GoogleAPI.validClientID(id + "/x"))
func back(_ line: String, host: String = "127.0.0.1:43822") -> SpotifyCallback { SpotifyAPI.callback("GET \(line) HTTP/1.1\r\nHost: \(host)", state: "st", port: GoogleAPI.port, path: "/") }
precondition(back("/?state=st&code=4%2Fabc&scope=x") == .code("4/abc") && back("/?state=no&code=1") == .ignored && back("/?state=st&error=access_denied") == .denied && back("/favicon.ico") == .ignored && back("/?state=st&code=1", host: "evil.example") == .ignored && back("/?state=st&code=1&code=2") == .failed)
let cloud = Cloud(), memory = Memory()
var clock = ISO8601DateFormatter().date(from: "2026-12-29T10:56:00Z")!
let client = GoogleClient(store: memory, transport: cloud.transport); client.now = { clock }; client.jitter = { 0.5 }
let g = GoogleCalendar(client: client); g.now = { clock }
var changes = 0; g.changed = { changes += 1 }
precondition(g.status == .off && !g.leads)
g.connect(clientID: "wrong", secret: "x"); precondition(g.status == .off && !g.problem.isEmpty)
g.connect(clientID: id, secret: " "); precondition(g.status == .off && g.problem.contains("secret"))

// A stand-in calendar service with two calendars that notices what is asked.
var list: [[String: Any]] = [
  ["id": "family@group.calendar.google.com", "summary": "Family", "accessRole": "reader", "backgroundColor": "#33aa55"],
  ["id": "me@example.com", "summary": "Someone", "accessRole": "owner", "primary": true, "backgroundColor": "#4285f4"],
  ["id": "hid", "summary": "Hidden", "accessRole": "owner", "hidden": true]]
var full: [String: [[String: Any]]] = ["me@example.com": [timed("a", "Design review", "2026-12-29", "14:00", "15:00"), ["id": "d", "status": "confirmed", "summary": "Trip", "start": ["date": "2026-12-30"], "end": ["date": "2027-01-02"]]], "family@group.calendar.google.com": [timed("f", "Dinner", "2026-12-29", "20:00", "21:00")]]
var news = [String: [[String: Any]]](), gone = Set<String>(), revision = 1, scope = GoogleAPI.scopes.joined(separator: " "), fail: Answer?
cloud.reply = { c in
  if c.path == "/token" {
    if c.body["grant_type"] as? String == "authorization_code" { precondition(c.body["code_verifier"] as? String == "v" && c.body["client_secret"] as? String == "shh" && c.body["code"] as? String == "4/abc")
      return (200, ["access_token": "A1", "refresh_token": "R1", "expires_in": 3600, "scope": scope], [:]) }
    return fail ?? (200, ["access_token": "A\(clock.timeIntervalSince1970)", "expires_in": 3600], [:])
  }
  if c.path == "/revoke" { return (200, [:], [:]) }
  precondition(c.headers["Authorization"]!.hasPrefix("Bearer A"))
  if let fail { return fail }
  if c.path.hasSuffix("/calendarList") { return (200, ["items": list], [:]) }
  let cal = c.path.components(separatedBy: "/")[4].removingPercentEncoding!
  if c.method == "GET" {
    precondition(c.query["singleEvents"] == "true" && c.query["orderBy"] == nil)
    if let t = c.query["syncToken"] {
      precondition(c.query["timeMin"] == nil && c.query["timeMax"] == nil && t.hasPrefix(cal))
      if gone.remove(cal) != nil { return (410, ["error": ["errors": [["reason": "fullSyncRequired"]]]], [:]) }
      revision += 1
      let n = news.removeValue(forKey: cal) ?? []
      return (200, ["items": n, "nextSyncToken": cal + "\(revision)"], [:])
    }
    precondition(c.query["timeMin"] != nil && c.query["timeMax"] != nil)
    let all = full[cal]!
    // Two pages.
    if c.query["pageToken"] == nil, all.count > 1 { return (200, ["items": [all[0]], "nextPageToken": "p2"], [:]) }
    return (200, ["items": all.count > 1 ? Array(all[1...]) : all, "nextSyncToken": cal + "\(revision)"], [:])
  }
  return (200, timed("new", c.body["summary"] as? String ?? "?", "2026-12-29", "16:00", "17:00"), [:])
}
var failed = false
Task { @MainActor in do { try await client.signIn(code: "4/abc", login: SpotifyLogin(verifier: "v", state: "s"), clientID: id, secret: "shh") } catch { failed = true } }
spin { memory.saves == 1 || failed }
precondition(!failed && memory.keys!.refresh == "R1" && memory.keys!.secret == "shh")
// Unticked boxes on Google's page are noticed.
scope = GoogleAPI.scopes[1]; var refused: GoogleError?
Task { @MainActor in do { try await client.signIn(code: "4/abc", login: SpotifyLogin(verifier: "v", state: "s"), clientID: id, secret: "shh") } catch { refused = error as? GoogleError } }
spin { refused != nil }; precondition(refused == .scope && memory.keys!.refresh == "R1"); scope = GoogleAPI.scopes.joined(separator: " ")
defaults.synchronize(); precondition(!"\(defaults.persistentDomain(forName: suite) ?? [:])".contains("shh"))
print("Signs in with PKCE and state, and keeps the client and the sign-in only in the Keychain")

// MARK: Keeping up
defaults.set(true, forKey: GoogleCalendar.linkedKey)
let s = GoogleCalendar(client: client); s.now = { clock }; s.changed = { changes += 1 }
precondition(s.status == .on && !s.leads)
cloud.calls = []; wait { await s.sync() }
precondition(s.leads && s.calendars.map(\.title) == ["Someone", "Family"] && s.calendars[0].main && s.calendars[0].allowsContentModifications && !s.calendars[1].allowsContentModifications && s.calendars.allSatisfy { $0.account == "me@example.com" })
precondition(cloud.calls.count == 4 && s.updated == clock && s.problem.isEmpty, "\(cloud.calls.count)")
let paris = Calendar.current.startOfDay(for: clock), everyone: Set = ["me@example.com", "family@group.calendar.google.com"]
@MainActor func titles(_ days: Double = 1, _ ids: Set<String>? = nil) -> [String] { s.events(from: paris, to: paris.addingTimeInterval(days * 86400), in: ids ?? everyone).map { $0.title! } }
precondition(titles() == ["Design review", "Dinner"] && titles(1, ["me@example.com"]) == ["Design review"] && titles(1, []).isEmpty)
let trip = s.events(from: paris, to: paris.addingTimeInterval(9 * 86400), in: everyone).first { $0.title == "Trip" }!
precondition(trip.isAllDay && Calendar.current.component(.day, from: trip.startDate) == 30 && Calendar.current.component(.day, from: trip.endDate) == 1)
// Something new arrives with the next look, which comes within half a minute.
news["me@example.com"] = [timed("t", "Test", "2026-12-29", "11:00", "12:30")]
cloud.calls = []; let made = clock
while !titles().contains("Test") { clock += 1; s.beat(visible: true); RunLoop.main.run(until: Date().addingTimeInterval(0.004)); precondition(clock.timeIntervalSince(made) < 40) }
precondition(clock.timeIntervalSince(made) <= 29 && cloud.calls.count == 1, "\(cloud.calls.count)")
print("A new event was there \(Int(clock.timeIntervalSince(made))) s after it was made")
// Out of sight it asks less often, and a shared calendar less often than one's own.
cloud.calls = []; for _ in 0..<600 { clock += 1; s.beat(visible: false); RunLoop.main.run(until: Date().addingTimeInterval(0.001)) }
precondition((4...12).contains(cloud.calls.count), "\(cloud.calls.count)")
spin { !s.busy }
// Renamed, moved and deleted.
news["me@example.com"] = [timed("t", "Test 2", "2026-12-29", "13:00", "13:30"), ["id": "a", "status": "cancelled"]]
wait { await s.sync() }; precondition(titles() == ["Test 2", "Dinner"])
// Google forgot the token: read everything again, without what is gone.
gone = ["me@example.com"]; full["me@example.com"] = [timed("z", "Only this", "2026-12-29", "09:00", "10:00")]
wait { await s.sync() }; precondition(titles() == ["Only this", "Dinner"] && s.problem.isEmpty)
// Looking far ahead reads more, once.
cloud.calls = []; let far = clock.addingTimeInterval(500 * 86400)
precondition(!s.cover(far, far.addingTimeInterval(86400))); spin { !s.busy && cloud.calls.count >= 3 }
precondition(s.cover(far, far.addingTimeInterval(86400)) && cloud.calls.contains { ($0.query["timeMax"] ?? "") > "2028-05" })
print("Changes, deletions, a lost token and far away months")

// MARK: Trouble
// The access token ran out: refreshed once, in time.
clock += 7200; cloud.calls = []; wait { await s.sync() }
precondition(cloud.calls.filter { $0.path == "/token" }.count == 1 && s.problem.isEmpty)
cloud.offline = true; let before = s.updated; wait { await s.sync() }
precondition(s.problem.contains("Can't reach") && s.updated == before && s.status == .on && titles() == ["Only this", "Dinner"]); cloud.offline = false
var pauses = [Double]()
for _ in 0..<8 { fail = (429, [:], [:]); wait { await s.sync(force: true) }; pauses.append(client.until.timeIntervalSince(clock)); let n = cloud.calls.count; s.beat(visible: true); precondition(cloud.calls.count == n); clock = client.until.addingTimeInterval(1) }
precondition(pauses == [2.5, 4.5, 8.5, 16.5, 32.5, 64, 64, 64], "\(pauses)")
fail = (403, ["error": ["errors": [["reason": "userRateLimitExceeded"]]]], ["Retry-After": "120"]); wait { await s.sync(force: true) }
precondition(client.until.timeIntervalSince(clock) == 120 && s.status == .on); clock += 121
fail = (403, ["error": ["status": "SERVICE_DISABLED", "errors": [["reason": "accessNotConfigured"]]]], [:]); wait { await s.sync(force: true) }
precondition(s.problem.contains("isn't turned on") && s.status == .on)
fail = nil; wait { await s.sync(force: true) }; precondition(s.problem.isEmpty && s.updated == clock)
print("Offline, limits and errors keep what is known and wait longer each time")

// MARK: Changing
let monday = ISO8601DateFormatter().date(from: "2026-12-29T15:00:00Z")!
var d = EventDraft(at: monday, minutes: 60, calendar: "me@example.com"); d.title = " Call "
cloud.calls = []; precondition(wait { await s.save(d) } == nil)
let post = cloud.calls[0]
precondition(post.method == "POST" && post.path == "/calendar/v3/calendars/me%40example.com/events" && post.query["sendUpdates"] == "none" && post.body["summary"] as? String == "Call" && (post.body["start"] as! [String: Any])["date"] == nil && titles().contains("Call"))
spin { !s.busy }
let only = s.events(from: paris, to: paris.addingTimeInterval(86400), in: everyone).first { $0.title == "Only this" }!
var edit = EventDraft(only); edit.allDay = true; edit.end = edit.start.addingTimeInterval(86400)
let body = GoogleCalendar.body(edit), starts = body["start"] as! [String: Any], ends = body["end"] as! [String: Any]
precondition(starts["date"] as? String == "2026-12-29" && ends["date"] as? String == "2026-12-31" && starts["dateTime"] is NSNull)
var untitled = edit; untitled.title = "(No title)"; precondition(GoogleCalendar.body(untitled)["summary"] as? String == "")
cloud.calls = []; precondition(wait { await s.save(edit) } == nil)
precondition(cloud.calls[0].method == "PATCH" && cloud.calls[0].headers["If-Match"] == "\"z1\"" && cloud.calls[0].path.hasSuffix("/events/z")); spin { !s.busy }
fail = (412, [:], [:]); precondition(wait { await s.save(edit) }!.contains("changed somewhere else")); fail = nil; spin { !s.busy }
// An unclear answer to a new event is never sent a second time.
fail = (500, [:], [:]); cloud.calls = []; precondition(wait { await s.save(d) }!.contains("didn't confirm") && cloud.calls.filter { $0.method == "POST" }.count == 1); fail = nil; clock += 100; spin { !s.busy }
print("Adds and changes exactly one event, never twice, and mails nobody")

// MARK: Orbit's pages
let direct = m.google
precondition(!m.direct && m.calendars.isEmpty)
precondition([DayCalendar(id: "1", title: "6eme", color: .black, writable: true), .init(id: "2", title: "Holidays", color: .black, writable: false), .init(id: "3", title: "x@gmail.com", color: .black, writable: true, main: true)].sorted(by: DayCalendar.order).map(\.id) == ["3", "1", "2"])
precondition(Freshness.since(clock, clock) == "just now" && Freshness.since(clock, clock.addingTimeInterval(47)) == "45 s ago" && Freshness.since(clock, clock.addingTimeInterval(130)) == "2 min ago")
_ = direct
// Ended by Google: said so, forgotten, and macOS takes over again.
clock += 7200; fail = (400, ["error": "invalid_grant"], [:]); changes = 0; wait { await s.sync() }
precondition(s.status == .off && s.ended && !s.leads && s.calendars.isEmpty && s.problem.contains("Connect again") && changes > 0 && !defaults.bool(forKey: GoogleCalendar.linkedKey))
fail = nil
// Locked after an update: nothing is forgotten.
memory.locked = true; defaults.set(true, forKey: GoogleCalendar.linkedKey)
let l = GoogleCalendar(client: GoogleClient(store: memory, transport: cloud.transport)); wait { await l.sync() }
precondition(l.status == .locked && memory.keys != nil); l.unlock(); spin { l.leads }; precondition(l.status == .on)
cloud.calls = []; l.disconnect(); spin { cloud.calls.contains { $0.path == "/revoke" } }
precondition(memory.keys == nil && l.status == .off && !l.ended && !l.leads)
print("An ended or locked sign-in is said plainly, and Disconnect takes it back at Google too")
}
// Only the two fixed addresses, and nothing written or logged.
for f in ["GoogleAPI", "GoogleCalendar"] { let code = try! String(contentsOfFile: FileManager.default.currentDirectoryPath + "/" + f + ".swift", encoding: .utf8)
  for w in ["print(", "NSLog", "write(to", "FileManager"] { precondition(!code.contains(w), w) } }
defaults.removePersistentDomain(forName: suite)

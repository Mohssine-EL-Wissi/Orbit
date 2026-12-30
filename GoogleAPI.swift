import CryptoKit
import Foundation
import Security

// Google Calendar API: sign-in values, requests, parsing and errors. No UI and no global state.
// https://developers.google.com/identity/protocols/oauth2/native-app
// https://developers.google.com/workspace/calendar/api/guides/sync
enum GoogleAPI {
  static let port: UInt16 = 43822
  static let redirect = "http://127.0.0.1:43822"
  // The least that lists the calendars and reads and edits their events.
  static let scopes = [
    "https://www.googleapis.com/auth/calendar.calendarlist.readonly",
    "https://www.googleapis.com/auth/calendar.events",
  ]
  static let base = "https://www.googleapis.com/calendar/v3"

  static func validClientID(_ s: String) -> Bool {
    s.range(of: "^[0-9]+-[A-Za-z0-9_]+\\.apps\\.googleusercontent\\.com$", options: .regularExpression) != nil
  }
  static func authorize(_ login: SpotifyLogin, clientID: String) -> URL {
    URL(
      string: "https://accounts.google.com/o/oauth2/v2/auth?"
        + SpotifyAPI.form([
          ("client_id", clientID), ("redirect_uri", redirect), ("response_type", "code"),
          ("scope", scopes.joined(separator: " ")), ("code_challenge", login.challenge),
          ("code_challenge_method", "S256"), ("state", login.state),
          // Without these Google leaves out the refresh token when it is connected a second time.
          ("access_type", "offline"), ("prompt", "consent"),
        ]))!
  }
  static func token(_ fields: [(String, String)]) -> URLRequest {
    var r = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!)
    r.httpMethod = "POST"
    r.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
    r.httpBody = Data(SpotifyAPI.form(fields).utf8)
    return r
  }
  static func revoke(_ token: String) -> URLRequest {
    var r = Self.token([("token", token)])
    r.url = URL(string: "https://oauth2.googleapis.com/revoke")!
    return r
  }
  static func escape(_ s: String) -> String {
    s.addingPercentEncoding(withAllowedCharacters: CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")) ?? ""
  }
  static func request(_ path: String, _ query: [(String, String)] = [], method: String = "GET", body: [String: Any]? = nil, etag: String? = nil) -> URLRequest {
    var r = URLRequest(url: URL(string: base + path + (query.isEmpty ? "" : "?" + SpotifyAPI.form(query)))!)
    r.httpMethod = method
    if let body {
      r.setValue("application/json", forHTTPHeaderField: "Content-Type")
      r.httpBody = try? JSONSerialization.data(withJSONObject: body)
    }
    if let etag { r.setValue(etag, forHTTPHeaderField: "If-Match") }
    return r
  }
  static func calendars(page: String?) -> URLRequest {
    request("/users/me/calendarList", [("maxResults", "250")] + (page.map { [("pageToken", $0)] } ?? []))
  }
  // A full read names the time it covers. With a sync token Google remembers that, and refuses it again.
  static func events(_ calendar: String, sync: String?, page: String?, from: Date, to: Date) -> URLRequest {
    var q = [("singleEvents", "true"), ("maxResults", "2500")]
    if let sync { q.append(("syncToken", sync)) } else { q += [("timeMin", stamp(from)), ("timeMax", stamp(to))] }
    if let page { q.append(("pageToken", page)) }
    return request("/calendars/\(escape(calendar))/events", q)
  }

  // MARK: Times
  private static func formatter(_ format: String, _ zone: TimeZone) -> DateFormatter {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.calendar = Calendar(identifier: .gregorian)
    f.timeZone = zone
    f.dateFormat = format
    return f
  }
  static func stamp(_ d: Date, _ zone: TimeZone = TimeZone(identifier: "UTC")!) -> String {
    formatter("yyyy-MM-dd'T'HH:mm:ssXXXXX", zone).string(from: d)
  }
  static func dayName(_ d: Date, _ zone: TimeZone = .current) -> String { formatter("yyyy-MM-dd", zone).string(from: d) }
  private static let plain = ISO8601DateFormatter()
  private static let fine: ISO8601DateFormatter = {
    let f = ISO8601DateFormatter()
    f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return f
  }()
  static func time(_ v: Any?, _ zone: TimeZone = .current) -> (date: Date, whole: Bool)? {
    guard let o = v as? [String: Any] else { return nil }
    if let s = o["dateTime"] as? String { return (plain.date(from: s) ?? fine.date(from: s)).map { ($0, false) } }
    if let s = o["date"] as? String {
      // Midnight doesn't exist on some days when the clocks change, so noon finds the day first.
      guard let noon = formatter("yyyy-MM-dd HH", zone).date(from: s + " 12") else { return nil }
      var c = Calendar(identifier: .gregorian)
      c.timeZone = zone
      return (c.startOfDay(for: noon), true)
    }
    return nil
  }
  // What to send for a start or an end. The other kind has to be cleared when an event changes kind.
  static func when(_ d: Date, whole: Bool, zone: String?) -> [String: Any] {
    if whole { return ["date": dayName(d), "dateTime": NSNull(), "timeZone": NSNull()] }
    return ["dateTime": stamp(d, .current), "timeZone": zone ?? TimeZone.current.identifier, "date": NSNull()]
  }
}

enum GoogleError: Error, Equatable {
  case notConnected, locked, client, notEnabled, scope, forbidden, gone, changed, expired, offline, unclear, server, refused, keychain
  case limited(Int)
  var message: String {
    switch self {
    case .notConnected: return "Google ended the sign-in. Connect again."
    case .locked: return "macOS needs your OK to read the Google sign-in after an Orbit update."
    case .client: return "Google rejected the client ID or secret. Check that both come from a Desktop app client."
    case .notEnabled: return "The Google Calendar API isn't turned on in your Google project yet. Turn it on, wait a minute and try again."
    case .scope: return "Both boxes on Google's page have to stay ticked: seeing your calendar list and your events."
    case .forbidden: return "Google doesn't let you change this calendar or event."
    case .gone: return "This event no longer exists."
    case .changed: return "This event was changed somewhere else in the meantime. Open it again."
    case .expired: return "Orbit has to read this calendar again."
    case .offline: return "Can't reach Google."
    case .unclear: return "Google didn't confirm. Check your calendar before trying again."
    case .server: return "Google had a problem. Orbit tries again by itself."
    case .refused: return "Google didn't accept this change."
    case .keychain: return "The sign-in couldn't be saved in your Keychain."
    case .limited(let s): return "Google asked Orbit to wait \(s < 90 ? "\(max(1, s)) seconds" : "\((s + 59) / 60) minutes")."
    }
  }
}

// The client you made at Google and the sign-in, kept together in one Keychain item.
struct GoogleKeys: Codable, Equatable {
  var clientID: String
  var secret: String
  var access: String
  var refresh: String
  var expires: Date
}
protocol GoogleStore {
  func load(interactive: Bool) throws -> GoogleKeys?
  func save(_ k: GoogleKeys) -> Bool
  @discardableResult func clear() -> Bool
}
struct KeychainGoogle: GoogleStore {
  let query: [String: Any] = [
    kSecClass as String: kSecClassGenericPassword,
    kSecAttrService as String: "local.mohssine.Orbit", kSecAttrAccount as String: "Google Calendar",
  ]
  // Only an explicit click may show macOS's Keychain dialog.
  private func quietly<T>(_ quiet: Bool, _ work: () -> T) -> T {
    guard quiet else { return work() }
    SecKeychainSetUserInteractionAllowed(false)
    defer { SecKeychainSetUserInteractionAllowed(true) }
    return work()
  }
  func load(interactive: Bool) throws -> GoogleKeys? {
    var result: CFTypeRef?
    var q = query
    q[kSecReturnData as String] = true
    let status = quietly(!interactive) { SecItemCopyMatching(q as CFDictionary, &result) }
    if status == errSecItemNotFound { return nil }
    guard status == errSecSuccess, let data = result as? Data else { throw GoogleError.locked }
    return try? JSONDecoder().decode(GoogleKeys.self, from: data)
  }
  func save(_ k: GoogleKeys) -> Bool {
    guard let data = try? JSONEncoder().encode(k) else { return false }
    let value = [kSecValueData as String: data]
    return quietly(true) {
      let status = SecItemUpdate(query as CFDictionary, value as CFDictionary)
      guard status == errSecItemNotFound else { return status == errSecSuccess }
      return SecItemAdd(query.merging(value) { a, _ in a } as CFDictionary, nil) == errSecSuccess
    }
  }
  func clear() -> Bool {
    let status = SecItemDelete(query as CFDictionary)
    return status == errSecSuccess || status == errSecItemNotFound
  }
}

// Signs in, keeps the access token fresh and sends requests one meaning at a time.
@MainActor final class GoogleClient {
  typealias Transport = SpotifyClient.Transport
  let store: GoogleStore
  let transport: Transport
  var now: () -> Date = { Date() }
  var jitter: () -> Double = { Double.random(in: 0...1) }
  private(set) var keys: GoogleKeys?
  private var refreshing: Task<GoogleKeys, Error>?
  private var session = 0
  // Google asked for a pause. It doubles each time until something works again.
  private(set) var until = Date.distantPast
  private var strikes = 0

  init(store: GoogleStore, transport: @escaping Transport) {
    self.store = store
    self.transport = transport
  }
  func unlock(interactive: Bool) throws {
    if keys == nil { keys = try store.load(interactive: interactive) }
    if keys == nil { throw GoogleError.notConnected }
  }
  private func forget() {
    session += 1
    keys = nil
    refreshing = nil
    until = .distantPast
    strikes = 0
  }
  // Tells Google too, so the old sign-in can't be used by anyone.
  func disconnect() -> Bool {
    let old = keys ?? (try? store.load(interactive: false))
    forget()
    if let old { Task { _ = try? await transport(GoogleAPI.revoke(old.refresh)) } }
    return store.clear()
  }
  func signIn(code: String, login: SpotifyLogin, clientID: String, secret: String) async throws {
    let (data, response) = try await ask(
      [
        ("client_id", clientID), ("client_secret", secret), ("code", code), ("code_verifier", login.verifier),
        ("grant_type", "authorization_code"), ("redirect_uri", GoogleAPI.redirect),
      ])
    let o = SpotifyAPI.object(data)
    guard response.statusCode == 200, let access = o["access_token"] as? String, let refresh = o["refresh_token"] as? String else {
      throw ["invalid_client", "unauthorized_client"].contains(o["error"] as? String ?? "") ? GoogleError.client : .server
    }
    // Google lets people untick single permissions.
    let given = Set((o["scope"] as? String ?? "").split(separator: " ").map(String.init))
    guard given.isSuperset(of: GoogleAPI.scopes) else { throw GoogleError.scope }
    forget()
    let fresh = GoogleKeys(
      clientID: clientID, secret: secret, access: access, refresh: refresh,
      expires: now().addingTimeInterval(o["expires_in"] as? Double ?? 3600))
    keys = fresh
    if !store.save(fresh) { throw GoogleError.keychain }
  }
  private func ask(_ fields: [(String, String)]) async throws -> (Data, HTTPURLResponse) {
    do { return try await transport(GoogleAPI.token(fields)) } catch { throw GoogleError.offline }
  }
  private func refresh(_ old: GoogleKeys) async throws -> GoogleKeys {
    if let keys, keys.access != old.access { return keys }
    if let refreshing { return try await refreshing.value }
    let mine = session
    let task = Task { @MainActor () throws -> GoogleKeys in
      defer { if self.session == mine { self.refreshing = nil } }
      let (data, response) = try await self.ask([
        ("client_id", old.clientID), ("client_secret", old.secret), ("grant_type", "refresh_token"), ("refresh_token", old.refresh),
      ])
      guard self.session == mine else { throw GoogleError.notConnected }
      let o = SpotifyAPI.object(data)
      guard response.statusCode == 200, let access = o["access_token"] as? String else {
        switch o["error"] as? String {
        case "invalid_grant": throw GoogleError.notConnected
        case "invalid_client", "unauthorized_client", "deleted_client": throw GoogleError.client
        default: throw self.wait(response)
        }
      }
      var fresh = old
      fresh.access = access
      fresh.refresh = o["refresh_token"] as? String ?? old.refresh
      fresh.expires = self.now().addingTimeInterval(o["expires_in"] as? Double ?? 3600)
      self.keys = fresh
      _ = self.store.save(fresh)
      return fresh
    }
    refreshing = task
    return try await task.value
  }
  // min(2^n seconds + a random part, 64), or longer if Google names a time.
  private func wait(_ response: HTTPURLResponse) -> GoogleError {
    strikes += 1
    let own = min(64, pow(2, Double(min(strikes, 6))) + jitter())
    let asked = Double(response.value(forHTTPHeaderField: "Retry-After") ?? "") ?? 0
    let seconds = max(own, min(3600, asked))
    until = now().addingTimeInterval(seconds)
    return response.statusCode >= 500 ? .server : .limited(Int(seconds.rounded(.up)))
  }
  // `repeatable` is false for a new event: after an unclear answer it must never be sent twice.
  func send(_ request: URLRequest, repeatable: Bool = true) async throws -> [String: Any] {
    let left = until.timeIntervalSince(now())
    if left > 0 { throw GoogleError.limited(Int(left.rounded(.up))) }
    try unlock(interactive: false)
    guard var current = keys else { throw GoogleError.notConnected }
    if current.expires.timeIntervalSince(now()) < 60 { current = try await refresh(current) }
    var refreshed = false
    while true {
      var r = request
      r.setValue("Bearer " + current.access, forHTTPHeaderField: "Authorization")
      let data: Data, response: HTTPURLResponse
      do { (data, response) = try await transport(r) } catch {
        let never: [URLError.Code] = [.notConnectedToInternet, .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed, .secureConnectionFailed, .dataNotAllowed]
        let sent = !never.contains((error as? URLError)?.code ?? .unknown)
        throw sent && !repeatable ? GoogleError.unclear : .offline
      }
      let o = SpotifyAPI.object(data)
      let problem = o["error"] as? [String: Any]
      let reasons = (problem?["errors"] as? [[String: Any]] ?? []).compactMap { $0["reason"] as? String }
      switch response.statusCode {
      case 200...299:
        strikes = 0
        return o
      case 401:
        guard !refreshed else { throw GoogleError.notConnected }
        refreshed = true
        current = try await refresh(current)
      case 403:
        if reasons.contains(where: { ["rateLimitExceeded", "userRateLimitExceeded", "quotaExceeded"].contains($0) }) { throw wait(response) }
        if reasons.contains("accessNotConfigured") || problem?["status"] as? String == "SERVICE_DISABLED" { throw GoogleError.notEnabled }
        throw GoogleError.forbidden
      case 404: throw GoogleError.gone
      case 409: throw GoogleError.changed
      case 410: throw reasons.contains("deleted") ? GoogleError.gone : .expired
      case 412: throw GoogleError.changed
      case 429: throw wait(response)
      case 500...:
        let e = wait(response)
        throw repeatable ? e : .unclear
      default: throw GoogleError.refused
      }
    }
  }
}

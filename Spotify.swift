import CryptoKit
import Foundation
import Security

// Spotify Web API: sign-in values, requests, parsing and errors. No UI and no global state.
struct SpotifyLogin {
  let verifier: String
  let state: String
  init?() {
    guard let v = SpotifyAPI.random(64), let s = SpotifyAPI.random(32) else { return nil }
    verifier = v
    state = s
  }
  init(verifier: String, state: String) {
    self.verifier = verifier
    self.state = state
  }
  var challenge: String { SpotifyAPI.base64URL(Data(SHA256.hash(data: Data(verifier.utf8)))) }
}
struct SpotifyTokens: Codable, Equatable {
  var access: String
  var refresh: String
  var expires: Date
  var clientID: String
  // What the owner allowed. Missing in sign-ins saved before Liked Songs were checked.
  var scope: String? = nil
  var readsLibrary: Bool {
    (scope ?? "").split(separator: " ").contains(Substring(SpotifyAPI.libraryScope))
  }
}
struct Playlist: Identifiable, Equatable {
  let id: String
  let name: String
  let owner: String
  let collaborative: Bool
  let cover: URL?
  var total: Int
  var snapshot: String
}
struct SpotifyTrack: Equatable {
  let uri: String
  let title: String
  let artist: String
  // Local files, ads and episodes have other URI forms and cannot be added.
  static func canAdd(_ uri: String) -> Bool {
    uri.range(of: "^spotify:track:[A-Za-z0-9]{22}$", options: .regularExpression) != nil
  }
}
enum SpotifyError: Error, Equatable {
  case notConnected, locked, clientID, forbidden, gone, offline, unclear, server, keychain
  case limited(Int), quota(Int)
  var message: String {
    func wait(_ s: Int) -> String {
      s < 90 ? "\(max(1, s)) seconds" : s < 5400 ? "\((s + 59) / 60) minutes" : "a few hours"
    }
    switch self {
    case .notConnected: return "Connect Spotify again in Settings."
    case .locked: return "macOS needs your OK to read the Spotify sign-in after an Orbit update."
    case .clientID: return "Spotify rejected the Client ID. Check it in Settings."
    case .forbidden: return "Spotify refused. Check that you can edit this playlist and that your account is allowed in your Spotify app."
    case .gone: return "This playlist no longer exists."
    case .offline: return "Can't reach Spotify, so nothing was changed."
    case .unclear: return "Spotify didn't confirm. Check the playlist before trying again."
    case .server: return "Spotify had a problem. Try again later."
    case .keychain: return "The sign-in couldn't be saved in your Keychain."
    case .limited(let s): return "Too many requests. Try again in \(wait(s))."
    case .quota(let s): return "Spotify's limit for your app is used up. Try again in \(wait(s))."
    }
  }
}
enum SpotifyCallback: Equatable { case code(String), denied, failed, ignored }

enum SpotifyAPI {
  static let port: UInt16 = 43821
  static let redirect = "http://127.0.0.1:43821/callback"
  static let scopes = [
    "playlist-read-private", "playlist-read-collaborative", "playlist-modify-private",
    "playlist-modify-public", libraryScope,
  ]
  // Read only. Orbit never changes Liked Songs.
  static let libraryScope = "user-library-read"
  static let base = "https://api.spotify.com/v1"
  static let page = 50

  static func random(_ count: Int) -> String? {
    var bytes = [UInt8](repeating: 0, count: count)
    guard SecRandomCopyBytes(kSecRandomDefault, count, &bytes) == errSecSuccess else { return nil }
    return base64URL(Data(bytes))
  }
  static func base64URL(_ data: Data) -> String {
    data.base64EncodedString().replacingOccurrences(of: "+", with: "-")
      .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
  }
  static func form(_ fields: [(String, String)]) -> String {
    var safe = CharacterSet(charactersIn: "-._~")
    safe.formUnion(CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"))
    return fields.map { $0 + "=" + ($1.addingPercentEncoding(withAllowedCharacters: safe) ?? "") }
      .joined(separator: "&")
  }
  static func validClientID(_ s: String) -> Bool {
    s.range(of: "^[A-Za-z0-9]{32}$", options: .regularExpression) != nil
  }
  static func authorize(_ login: SpotifyLogin, clientID: String) -> URL {
    URL(
      string: "https://accounts.spotify.com/authorize?"
        + form([
          ("client_id", clientID), ("response_type", "code"), ("redirect_uri", redirect),
          ("state", login.state), ("scope", scopes.joined(separator: " ")),
          ("code_challenge_method", "S256"), ("code_challenge", login.challenge),
        ]))!
  }
  // Anything that isn't Spotify's answer to this exact sign-in is ignored, and waiting continues.
  static func callback(_ head: String, state: String, port: UInt16 = SpotifyAPI.port, path: String = "/callback") -> SpotifyCallback {
    let lines = head.components(separatedBy: "\r\n")
    let first = (lines.first ?? "").split(separator: " ")
    guard first.count == 3, first[0] == "GET", first[1].hasPrefix(path + "?"),
      lines.dropFirst().contains(where: { $0.lowercased() == "host: 127.0.0.1:\(port)" }),
      let items = URLComponents(string: "http://127.0.0.1" + first[1])?.queryItems
    else { return .ignored }
    func value(_ name: String) -> String? {
      let found = items.filter { $0.name == name }
      return found.count == 1 ? found[0].value : nil
    }
    guard !state.isEmpty, value("state") == state else { return .ignored }
    if let error = value("error") { return error == "access_denied" ? .denied : .failed }
    if let code = value("code"), !code.isEmpty { return .code(code) }
    return .failed
  }
  static func token(_ fields: [(String, String)]) -> URLRequest {
    var r = URLRequest(url: URL(string: "https://accounts.spotify.com/api/token")!)
    r.httpMethod = "POST"
    r.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
    r.httpBody = Data(form(fields).utf8)
    return r
  }
  static func get(_ path: String, _ query: [(String, String)] = []) -> URLRequest {
    URLRequest(url: URL(string: base + path + (query.isEmpty ? "" : "?" + form(query)))!)
  }
  static func add(_ uri: String, to playlist: String) -> URLRequest {
    var r = get("/playlists/" + playlist + "/items")
    r.httpMethod = "POST"
    r.setValue("application/json", forHTTPHeaderField: "Content-Type")
    r.httpBody = try? JSONSerialization.data(withJSONObject: ["uris": [uri]])
    return r
  }
  static func items(_ playlist: String, offset: Int) -> URLRequest {
    // "track" is the older name of "item". Asking for both keeps the check working either way.
    get(
      "/playlists/" + playlist + "/items",
      [
        (
          "fields",
          "total,items(item(uri,linked_from(uri)),track(uri,linked_from(uri)))"
        ), ("limit", "100"),
        ("offset", String(offset)),
      ])
  }
  static func liked(_ uri: String) -> URLRequest { get("/me/library/contains", [("uris", uri)]) }
  static func object(_ data: Data) -> [String: Any] {
    (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
  }
  static func playlists(_ data: Data) -> (list: [Playlist], more: Bool)? {
    let o = object(data)
    guard let rows = o["items"] as? [Any] else { return nil }
    let list = rows.compactMap { row -> Playlist? in
      guard let p = row as? [String: Any], let id = p["id"] as? String,
        id.range(of: "^[A-Za-z0-9]+$", options: .regularExpression) != nil
      else { return nil }
      let covers = (p["images"] as? [[String: Any]] ?? []).compactMap { image -> (URL, Int)? in
        guard let s = image["url"] as? String, let u = URL(string: s), u.scheme == "https" else {
          return nil
        }
        return (u, image["width"] as? Int ?? 640)
      }
      let small = covers.filter { $0.1 >= 60 }.min { $0.1 < $1.1 } ?? covers.first
      let counts = (p["items"] ?? p["tracks"]) as? [String: Any]
      let name = (p["name"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
      return Playlist(
        id: id, name: name.isEmpty ? "Untitled playlist" : name,
        owner: (p["owner"] as? [String: Any])?["id"] as? String ?? "",
        collaborative: p["collaborative"] as? Bool ?? false, cover: small?.0,
        total: counts?["total"] as? Int ?? 0, snapshot: p["snapshot_id"] as? String ?? "")
    }
    return (list, o["next"] is String && !rows.isEmpty)
  }
  // One page of a playlist. nil means an unexpected answer, so the contents stay unknown.
  static func contents(_ data: Data) -> (rows: Int, total: Int, uris: [String])? {
    let o = object(data)
    guard let rows = o["items"] as? [Any], let total = o["total"] as? Int else { return nil }
    var found = [String]()
    var known = 0
    for row in rows {
      guard let r = row as? [String: Any], let value = r["item"] ?? r["track"] else { continue }
      // null is a song Spotify no longer has. It still counts as read.
      known += 1
      guard let t = (value as? [String: Any]) ?? (r["track"] as? [String: Any]) else { continue }
      if let uri = t["uri"] as? String { found.append(uri) }
      // Spotify may swap a song for the same recording from another release.
      if let first = (t["linked_from"] as? [String: Any])?["uri"] as? String { found.append(first) }
    }
    return known == rows.count ? (rows.count, total, found) : nil
  }
}

protocol TokenStore {
  func load(interactive: Bool) throws -> SpotifyTokens?
  func save(_ tokens: SpotifyTokens) -> Bool
  @discardableResult func clear() -> Bool
}
struct KeychainTokens: TokenStore {
  let query: [String: Any] = [
    kSecClass as String: kSecClassGenericPassword,
    kSecAttrService as String: "local.mohssine.Orbit", kSecAttrAccount as String: "Spotify",
  ]
  // Only an explicit click may show macOS's Keychain dialog.
  private func quietly<T>(_ quiet: Bool, _ work: () -> T) -> T {
    guard quiet else { return work() }
    SecKeychainSetUserInteractionAllowed(false)
    defer { SecKeychainSetUserInteractionAllowed(true) }
    return work()
  }
  func load(interactive: Bool) throws -> SpotifyTokens? {
    var result: CFTypeRef?
    var q = query
    q[kSecReturnData as String] = true
    let status = quietly(!interactive) { SecItemCopyMatching(q as CFDictionary, &result) }
    if status == errSecItemNotFound { return nil }
    guard status == errSecSuccess, let data = result as? Data else { throw SpotifyError.locked }
    return try? JSONDecoder().decode(SpotifyTokens.self, from: data)
  }
  func save(_ tokens: SpotifyTokens) -> Bool {
    guard let data = try? JSONEncoder().encode(tokens) else { return false }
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

@MainActor final class SpotifyClient {
  typealias Transport = (URLRequest) async throws -> (Data, HTTPURLResponse)
  static let live: Transport = { request in
    let c = URLSessionConfiguration.ephemeral
    c.timeoutIntervalForRequest = 15
    c.urlCache = nil
    let session = URLSession(configuration: c)
    defer { session.finishTasksAndInvalidate() }
    let (data, response) = try await session.data(for: request)
    guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
    return (data, http)
  }
  let store: TokenStore
  let transport: Transport
  var now: () -> Date = { Date() }
  var pause: (Int) async -> Void = { try? await Task.sleep(for: .seconds($0)) }
  private(set) var tokens: SpotifyTokens?
  private var refreshing: Task<SpotifyTokens, Error>?
  private var session = 0
  private var blocked: (until: Date, quota: Bool)?
  // A short rate-limit wait shared by all requests in flight.
  private var hold: Date?
  private var user = ""
  static let longestCheck = 500

  init(store: TokenStore, transport: @escaping Transport) {
    self.store = store
    self.transport = transport
  }
  func unlock(interactive: Bool) throws {
    if tokens == nil { tokens = try store.load(interactive: interactive) }
    if tokens == nil { throw SpotifyError.notConnected }
  }
  @discardableResult func disconnect() -> Bool {
    forget()
    return store.clear()
  }
  private func forget() {
    session += 1
    tokens = nil
    refreshing = nil
    user = ""
    hold = nil
  }
  func signIn(code: String, login: SpotifyLogin, clientID: String) async throws {
    let fresh = try await exchange(
      [
        ("grant_type", "authorization_code"), ("code", code), ("redirect_uri", SpotifyAPI.redirect),
        ("client_id", clientID), ("code_verifier", login.verifier),
      ], clientID: clientID, previous: "", scope: SpotifyAPI.scopes.joined(separator: " "))
    forget()
    tokens = fresh
    if !store.save(fresh) { throw SpotifyError.keychain }
  }
  private func exchange(_ fields: [(String, String)], clientID: String, previous: String, scope: String?)
    async throws -> SpotifyTokens
  {
    let data: Data
    let response: HTTPURLResponse
    do { (data, response) = try await transport(SpotifyAPI.token(fields)) } catch {
      throw SpotifyError.offline
    }
    let o = SpotifyAPI.object(data)
    if response.statusCode == 200, let access = o["access_token"] as? String {
      let refresh = o["refresh_token"] as? String ?? previous
      guard !refresh.isEmpty else { throw SpotifyError.server }
      return SpotifyTokens(
        access: access, refresh: refresh,
        expires: now().addingTimeInterval(o["expires_in"] as? Double ?? 3600), clientID: clientID,
        scope: o["scope"] as? String ?? scope)
    }
    switch o["error"] as? String {
    case "invalid_grant": throw SpotifyError.notConnected
    case "invalid_client": throw SpotifyError.clientID
    default: throw SpotifyError.server
    }
  }
  // One refresh at a time: Spotify may replace the refresh token, which makes the old one useless.
  private func refresh(_ old: SpotifyTokens) async throws -> SpotifyTokens {
    if let current = tokens, current.access != old.access { return current }
    if let refreshing { return try await refreshing.value }
    let mine = session
    let task = Task { @MainActor () throws -> SpotifyTokens in
      defer { if self.session == mine { self.refreshing = nil } }
      do {
        let fresh = try await self.exchange(
          [
            ("grant_type", "refresh_token"), ("refresh_token", old.refresh),
            ("client_id", old.clientID),
          ], clientID: old.clientID, previous: old.refresh, scope: old.scope)
        guard self.session == mine else { throw SpotifyError.notConnected }
        self.tokens = fresh
        _ = self.store.save(fresh)
        return fresh
      } catch SpotifyError.notConnected {
        if self.session == mine { self.disconnect() }
        throw SpotifyError.notConnected
      }
    }
    refreshing = task
    return try await task.value
  }
  // `repeatable` is false for adding: after an unclear answer it must never be sent twice.
  func send(_ request: URLRequest, repeatable: Bool = true) async throws -> Data {
    if let blocked {
      let left = Int(blocked.until.timeIntervalSince(now()).rounded(.up))
      if left > 0 { throw blocked.quota ? SpotifyError.quota(left) : .limited(left) }
      self.blocked = nil
    }
    try unlock(interactive: false)
    guard var current = tokens else { throw SpotifyError.notConnected }
    if current.expires.timeIntervalSince(now()) < 60 { current = try await refresh(current) }
    var refreshed = false
    var waits = 0
    while true {
      if let until = hold {
        let left = Int(until.timeIntervalSince(now()).rounded(.up))
        if left > 0 { await pause(left) }
        if hold == until { hold = nil }
      }
      var r = request
      r.setValue("Bearer " + current.access, forHTTPHeaderField: "Authorization")
      let data: Data
      let response: HTTPURLResponse
      do { (data, response) = try await transport(r) } catch {
        let never: [URLError.Code] = [
          .notConnectedToInternet, .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed,
          .secureConnectionFailed, .dataNotAllowed,
        ]
        let sent = !never.contains((error as? URLError)?.code ?? .unknown)
        throw sent && !repeatable ? SpotifyError.unclear : .offline
      }
      switch response.statusCode {
      case 200...299: return data
      case 401:
        // A 401 was rejected before it did anything, so one repeat is safe.
        guard !refreshed else { throw SpotifyError.notConnected }
        refreshed = true
        current = try await refresh(current)
      case 403: throw SpotifyError.forbidden
      case 404: throw SpotifyError.gone
      case 429:
        let after = min(
          86400, max(1, Int(response.value(forHTTPHeaderField: "Retry-After") ?? "") ?? 1))
        let quota =
          (SpotifyAPI.object(data)["error"] as? [String: Any])?["reason"] as? String
          == "QUOTA_EXCEEDED"
        if !quota, repeatable, waits < 2, after <= 5 {
          waits += 1
          hold = now().addingTimeInterval(Double(after))
          continue
        }
        blocked = (now().addingTimeInterval(Double(after)), quota)
        throw quota ? SpotifyError.quota(after) : .limited(after)
      case 500...: throw repeatable ? SpotifyError.server : .unclear
      default: throw SpotifyError.server
      }
    }
  }
  func editablePlaylists() async throws -> [Playlist] {
    if user.isEmpty {
      guard let id = SpotifyAPI.object(try await send(SpotifyAPI.get("/me")))["id"] as? String
      else { throw SpotifyError.server }
      user = id
    }
    var all = [Playlist]()
    for n in 0..<40 {
      let data = try await send(
        SpotifyAPI.get(
          "/me/playlists",
          [("limit", String(SpotifyAPI.page)), ("offset", String(n * SpotifyAPI.page))]))
      guard let answer = SpotifyAPI.playlists(data) else { throw SpotifyError.server }
      all += answer.list.filter { p in !all.contains { $0.id == p.id } }
      if !answer.more { break }
    }
    return all.filter { $0.owner == user || $0.collaborative }
  }
  // Whether a song is in Liked Songs, or nil after an unexpected answer.
  func liked(_ uri: String) async throws -> Bool? {
    let data = try await send(SpotifyAPI.liked(uri))
    let answer = (try? JSONSerialization.jsonObject(with: data)) as? [Bool]
    return answer?.count == 1 ? answer![0] : nil
  }
  // Every track id in a playlist, or nil when it can't be read completely.
  func tracks(in p: Playlist) async throws -> Set<String>? {
    var found = Set<String>()
    var rows = 0
    var total = p.total
    repeat {
      try Task.checkCancellation()
      let data: Data
      do { data = try await send(SpotifyAPI.items(p.id, offset: rows)) } catch SpotifyError.forbidden
      { return nil } catch SpotifyError.gone { return nil }
      guard let page = SpotifyAPI.contents(data) else { return nil }
      // Changed while it was being read.
      if rows > 0 && page.total != total { return nil }
      total = page.total
      rows += page.rows
      found.formUnion(page.uris.filter(SpotifyTrack.canAdd).map(SpotifyIndex.id))
      if page.rows == 0 { break }
    } while rows < total
    return rows == total ? found : nil
  }
  // Returns the playlist as it is after the addition.
  func add(_ uri: String, to p: Playlist) async throws -> Playlist {
    guard SpotifyTrack.canAdd(uri) else { throw SpotifyError.server }
    let data = try await send(SpotifyAPI.add(uri, to: p.id), repeatable: false)
    var after = p
    after.total += 1
    after.snapshot = SpotifyAPI.object(data)["snapshot_id"] as? String ?? ""
    return after
  }
}

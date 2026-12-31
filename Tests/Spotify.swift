// Spotify, bars and navigation. The network and Keychain are replaced, except for the local callback port.
let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
let suite = "local.OrbitSpotifyTest"
defaults.removePersistentDomain(forName: suite)
@MainActor final class World {
  var stored: SpotifyTokens?
  var saves = 0
  var clears = 0
  var locked = false
  var seen = [URLRequest]()
  var time = Date(timeIntervalSince1970: 1_000_000)
  var waited = [Int]()
  var answer: (URLRequest, Int) async throws -> (Int, [String: Any], [String: String]) = { _, _ in
    (500, [:], [:])
  }
  struct Store: TokenStore {
    let w: World
    func load(interactive: Bool) throws -> SpotifyTokens? {
      try MainActor.assumeIsolated {
        if w.locked && !interactive { throw SpotifyError.locked }
        return w.stored
      }
    }
    func save(_ t: SpotifyTokens) -> Bool {
      MainActor.assumeIsolated {
        w.stored = t
        w.saves += 1
        return true
      }
    }
    func clear() -> Bool {
      MainActor.assumeIsolated {
        w.stored = nil
        w.clears += 1
        return true
      }
    }
  }
  func client(expired: Bool = false) -> SpotifyClient {
    stored = SpotifyTokens(
      access: "old", refresh: "r1", expires: time.addingTimeInterval(expired ? -5 : 3000),
      clientID: "cid", scope: SpotifyAPI.scopes.joined(separator: " "))
    seen = []
    waited = []
    let c = SpotifyClient(
      store: Store(w: self),
      transport: { r in
        self.seen.append(r)
        let (status, body, headers) = try await self.answer(r, self.seen.count)
        return (
          try JSONSerialization.data(withJSONObject: body["list"] ?? body),
          HTTPURLResponse(
            url: r.url!, statusCode: status, httpVersion: nil, headerFields: headers)!
        )
      })
    c.now = { self.time }
    c.pause = { self.waited.append($0) }
    return c
  }
  func paths() -> [String] { seen.map { $0.url!.path } }
}
@MainActor func fails<T>(_ e: SpotifyError, _ work: () async throws -> T) async {
  do {
    _ = try await work()
    preconditionFailure("expected \(e)")
  } catch { precondition(error as? SpotifyError == e, "expected \(e), got \(error)") }
}
func text(_ r: URLRequest) -> String { String(decoding: r.httpBody ?? Data(), as: UTF8.self) }
// Never the real support folder.
let testFile = SpotifyIndexFile(
  folder: FileManager.default.temporaryDirectory.appendingPathComponent("OrbitIndex-\(UUID())"))
let song = "spotify:track:4iV5W9uYEdYUVa79Axb7Rh"
let other = "spotify:track:1301WleyT98MSxVHPZCA6M"
func list(_ id: String, total: Int = 2, snapshot: String = "s1") -> Playlist {
  Playlist(
    id: id, name: id, owner: "me", collaborative: false, cover: nil, total: total,
    snapshot: snapshot)
}

@MainActor func signInValues() {
  // The example from RFC 7636, appendix B.
  let rfc = SpotifyLogin(verifier: "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk", state: "s")
  precondition(rfc.challenge == "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
  let a = SpotifyLogin()!
  let b = SpotifyLogin()!
  precondition(a.verifier != b.verifier && a.state != b.state && a.state.count >= 43)
  precondition(
    a.verifier.range(of: "^[A-Za-z0-9._~-]{43,128}$", options: .regularExpression) != nil)
  let url = SpotifyAPI.authorize(a, clientID: "cid")
  let q = Dictionary(
    uniqueKeysWithValues: URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!.map {
      ($0.name, $0.value!)
    })
  precondition(url.absoluteString.hasPrefix("https://accounts.spotify.com/authorize?"))
  precondition(
    q["redirect_uri"] == "http://127.0.0.1:43821/callback" && q["response_type"] == "code"
      && q["code_challenge_method"] == "S256" && q["code_challenge"] == a.challenge
      && q["state"] == a.state)
  precondition(
    Set(q["scope"]!.split(separator: " ")) == [
      "playlist-read-private", "playlist-read-collaborative", "playlist-modify-private",
      "playlist-modify-public", "user-library-read",
    ])
  precondition(!url.absoluteString.contains(a.verifier) && q["client_secret"] == nil)
  precondition(
    SpotifyAPI.validClientID(String(repeating: "a1", count: 16)) && !SpotifyAPI.validClientID("a"))
  func head(_ path: String, _ method: String = "GET", _ h: String = "127.0.0.1:43821") -> String {
    "\(method) \(path) HTTP/1.1\r\nHost: \(h)\r\nAccept: */*"
  }
  func back(_ s: String) -> SpotifyCallback { SpotifyAPI.callback(s, state: "good") }
  precondition(back(head("/callback?code=abc&state=good")) == .code("abc"))
  precondition(back(head("/callback?code=abc&state=bad")) == .ignored)
  precondition(back(head("/callback?code=abc")) == .ignored)
  precondition(back(head("/callback?code=abc&state=good&state=bad")) == .ignored)
  precondition(back(head("/other?code=abc&state=good")) == .ignored)
  precondition(back(head("/callback?code=abc&state=good", "POST")) == .ignored)
  precondition(back(head("/callback?code=abc&state=good", "GET", "evil.example")) == .ignored)
  precondition(back(head("/callback?error=access_denied&state=good")) == .denied)
  precondition(back(head("/callback?error=server_error&state=good")) == .failed)
  precondition(SpotifyAPI.callback(head("/callback?code=a&state="), state: "") == .ignored)
  print("PKCE, state, scopes and callback checks passed")
}
@MainActor func callbackPort() async throws {
  var result: SpotifyCallback??
  let l = LoopbackListener(state: "good") { result = .some($0) }
  await withCheckedContinuation { c in l.start { c.resume() } }
  let ports: String = await withCheckedContinuation { c in
    command("/usr/sbin/lsof", ["-nP", "-iTCP:43821", "-sTCP:LISTEN"]) { c.resume(returning: $0) }
  }
  precondition(ports.contains("127.0.0.1:43821") && !ports.contains("*:43821"))
  func get(_ s: String) async throws -> Int {
    let u = URL(string: "http://127.0.0.1:43821" + s)!
    return (try await URLSession.shared.data(from: u).1 as! HTTPURLResponse).statusCode
  }
  let wrong = try await get("/callback?code=x&state=wrong")
  precondition(wrong == 404 && result == nil)
  let right = try await get("/callback?code=fine&state=good")
  precondition(right == 200 && result == .some(.code("fine")))
  try await Task.sleep(for: .milliseconds(200))
  do {
    _ = try await get("/callback?code=x&state=good")
    preconditionFailure("listener still open")
  } catch {}
  print("Callback port is local only, ignores a wrong state and closes after use")
}
@MainActor func requests() {
  let add = SpotifyAPI.add(song, to: "abc")
  precondition(
    add.httpMethod == "POST"
      && add.url!.absoluteString == "https://api.spotify.com/v1/playlists/abc/items")
  precondition(SpotifyAPI.object(add.httpBody!)["uris"] as? [String] == [song])
  let items = SpotifyAPI.items("abc", offset: 100).url!.absoluteString
  precondition(items.contains("/playlists/abc/items?") && items.contains("offset=100"))
  let json: [String: Any] = [
    "next": "https://api.spotify.com/v1/me/playlists?offset=50",
    "items": [
      [
        "id": "a1", "name": " Mine ", "owner": ["id": "me"], "items": ["total": 3],
        "snapshot_id": "z",
        "images": [
          ["url": "https://i.scdn.co/big", "width": 640], ["url": "https://i.scdn.co/s", "width": 60],
        ],
      ],
      [
        "id": "b2", "name": "", "owner": ["id": "x"], "collaborative": true,
        "tracks": ["total": 9], "images": NSNull(),
      ],
      NSNull(), ["name": "no id"], ["id": "../evil"],
    ],
  ]
  let (rows, more) = SpotifyAPI.playlists(try! JSONSerialization.data(withJSONObject: json))!
  precondition(more && rows.map(\.id) == ["a1", "b2"] && rows.map(\.total) == [3, 9])
  precondition(rows[0].name == "Mine" && rows[0].cover?.path == "/s" && rows[1].collaborative)
  precondition(rows[1].name == "Untitled playlist" && rows[1].cover == nil)
  precondition(SpotifyAPI.playlists(Data("<html>".utf8)) == nil)
  func read(_ o: [Any], _ total: Any = 1) -> (rows: Int, total: Int, uris: [String])? {
    SpotifyAPI.contents(
      try! JSONSerialization.data(withJSONObject: ["items": o, "total": total] as [String: Any]))
  }
  // Removed songs are null and still count as read. Relinked songs carry both ids.
  precondition(read([["item": ["uri": song]], ["item": NSNull()]])! == (2, 1, [song]))
  precondition(read([["track": ["uri": song]]])?.uris == [song] && read([])?.uris == [])
  precondition(
    read([["item": ["uri": song, "linked_from": ["uri": other]]]])?.uris == [song, other])
  precondition(read([[String: Any]()]) == nil && read([], "x") == nil)
  precondition(items.contains("linked_from"))
  for bad in [
    "", "spotify:local:a:b:c:10", "spotify:ad:4iV5W9uYEdYUVa79Axb7Rh",
    "spotify:episode:512ojhOuo1ktJprKbVcKyQ", song + "\n", song + "x", "spotify:track:../me",
  ] { precondition(!SpotifyTrack.canAdd(bad), bad) }
  precondition(SpotifyTrack.canAdd(song))
  print("Request building, parsing and track IDs passed")
}
@MainActor func tokens() async throws {
  let w = World()
  func isToken(_ r: URLRequest) -> Bool { r.url!.host == "accounts.spotify.com" }
  func fresh(_ n: String, _ refresh: String?) -> [String: Any] {
    var o: [String: Any] = ["access_token": n, "expires_in": 3600]
    if let refresh { o["refresh_token"] = refresh }
    return o
  }
  // Expired: refresh once for simultaneous requests, and keep the replaced token.
  w.answer = { r, _ in
    if isToken(r) {
      try await Task.sleep(for: .milliseconds(30))
      return (200, fresh("new", "r2"), [:])
    }
    return (200, [:], [:])
  }
  var c = w.client(expired: true)
  async let one = c.send(SpotifyAPI.get("/me"))
  async let two = c.send(SpotifyAPI.get("/me"))
  _ = try await (one, two)
  precondition(w.seen.filter(isToken).count == 1 && w.stored?.refresh == "r2")
  let sent = text(w.seen.first(where: isToken)!)
  precondition(
    sent == "grant_type=refresh_token&refresh_token=r1&client_id=cid" && !sent.contains("secret"))
  precondition(
    w.seen.last!.value(forHTTPHeaderField: "Authorization") == "Bearer new")
  // No new refresh token: keep the old one.
  w.answer = { r, _ in isToken(r) ? (200, fresh("new", nil), [:]) : (200, [:], [:]) }
  c = w.client(expired: true)
  _ = try await c.send(SpotifyAPI.get("/me"))
  precondition(w.stored?.refresh == "r1" && w.stored?.access == "new")
  // 401: refresh, repeat once, then stop.
  w.answer = { r, _ in
    isToken(r)
      ? (200, fresh("new", nil), [:])
      : (r.value(forHTTPHeaderField: "Authorization") == "Bearer new" ? 200 : 401, [:], [:])
  }
  c = w.client()
  _ = try await c.send(SpotifyAPI.get("/me"))
  precondition(w.seen.count == 3)
  w.answer = { r, n in isToken(r) ? (200, fresh("new\(n)", nil), [:]) : (401, [:], [:]) }
  c = w.client()
  await fails(.notConnected) { try await c.send(SpotifyAPI.get("/me")) }
  precondition(w.seen.count == 3)
  // Only an ended sign-in deletes the tokens.
  for (status, body, error, kept) in [
    (400, ["error": "invalid_grant"], SpotifyError.notConnected, false),
    (400, ["error": "invalid_client"], .clientID, true), (503, [String: String](), .server, true),
  ] {
    w.answer = { _, _ in (status, body, [:]) }
    c = w.client(expired: true)
    await fails(error) { try await c.send(SpotifyAPI.get("/me")) }
    precondition((w.stored != nil) == kept)
  }
  w.answer = { _, _ in throw URLError(.notConnectedToInternet) }
  c = w.client(expired: true)
  await fails(.offline) { try await c.send(SpotifyAPI.get("/me")) }
  precondition(w.stored != nil)
  // A saved sign-in macOS won't release silently.
  c = w.client()
  w.locked = true
  await fails(.locked) { try await c.send(SpotifyAPI.get("/me")) }
  precondition(w.seen.isEmpty)
  try c.unlock(interactive: true)
  w.locked = false
  // Code exchange.
  w.answer = { _, _ in (200, fresh("a", "b"), [:]) }
  let login = SpotifyLogin(verifier: "ver", state: "s")
  c = w.client()
  try await c.signIn(code: "co/de", login: login, clientID: "id2")
  precondition(
    text(w.seen[0])
      == "grant_type=authorization_code&code=co%2Fde&redirect_uri=http%3A%2F%2F127.0.0.1%3A43821%2Fcallback&client_id=id2&code_verifier=ver"
  )
  precondition(w.stored?.clientID == "id2")
  print("Token exchange, refresh, rotation and lock checks passed")
}
@MainActor func errors() async throws {
  let w = World()
  let p = list("p")
  // An unclear result is never sent again.
  for code in [URLError.Code.timedOut, .networkConnectionLost, .cancelled] {
    w.answer = { _, _ in throw URLError(code) }
    let c = w.client()
    await fails(.unclear) { try await c.add(song, to: p) }
    precondition(w.seen.count == 1)
  }
  for (status, error) in [
    (500, SpotifyError.unclear), (503, .unclear), (403, .forbidden), (404, .gone), (400, .server),
  ] {
    w.answer = { _, _ in (status, [:], [:]) }
    let c = w.client()
    await fails(error) { try await c.add(song, to: p) }
    precondition(w.seen.count == 1)
  }
  w.answer = { _, _ in throw URLError(.notConnectedToInternet) }
  var c = w.client()
  await fails(.offline) { try await c.add(song, to: p) }
  // Rate limits: reads wait briefly, additions don't repeat, and Orbit stays quiet meanwhile.
  w.answer = { _, n in n == 1 ? (429, [:], ["Retry-After": "2"]) : (200, [:], [:]) }
  c = w.client()
  _ = try await c.send(SpotifyAPI.get("/me"))
  precondition(w.waited == [2] && w.seen.count == 2)
  w.answer = { _, _ in (429, [:], ["Retry-After": "30"]) }
  c = w.client()
  await fails(.limited(30)) { try await c.add(song, to: p) }
  await fails(.limited(30)) { try await c.add(song, to: p) }
  precondition(w.seen.count == 1 && w.waited.isEmpty)
  w.time += 31
  await fails(.limited(30)) { try await c.send(SpotifyAPI.get("/me")) }
  precondition(w.seen.count == 2)
  w.answer = { _, _ in (429, ["error": ["reason": "QUOTA_EXCEEDED"]], ["Retry-After": "3"]) }
  c = w.client()
  await fails(.quota(3)) { try await c.send(SpotifyAPI.get("/me")) }
  precondition(w.seen.count == 1)
  for e in [
    SpotifyError.notConnected, .locked, .clientID, .forbidden, .gone, .offline, .unclear, .server,
    .keychain, .limited(5), .quota(9000),
  ] { precondition(!e.message.isEmpty) }
  print("Offline, unclear, refused and rate-limit checks passed")
}
@MainActor func picking() async throws {
  let w = World()
  var contents = [String: [String]]()
  var added = [(String, String)]()
  var duringCheck: () -> Void = {}
  contents = ["mine": [other], "shared": [song], "more": []]
  w.answer = { r, _ in
    let path = r.url!.path
    if path == "/v1/me" { return (200, ["id": "me"], [:]) }
    if path == "/v1/me/playlists" {
      let second = r.url!.query!.contains("offset=50")
      func row(_ id: String, _ owner: String, _ shared: Bool) -> [String: Any] {
        [
          "id": id, "name": id, "owner": ["id": owner], "collaborative": shared,
          "items": ["total": contents[id]?.count ?? 0], "snapshot_id": "v1",
        ]
      }
      return (
        200,
        second
          ? ["next": NSNull(), "items": [row("more", "me", false)]]
          : [
            "next": "x",
            "items": [
              row("mine", "me", false), row("followed", "x", false), row("shared", "x", true),
            ],
          ], [:]
      )
    }
    let id = path.split(separator: "/")[2]
    if r.httpMethod == "POST" {
      let uri = (SpotifyAPI.object(r.httpBody!)["uris"] as! [String])[0]
      added.append((String(id), uri))
      return (201, ["snapshot_id": "v2"], [:])
    }
    duringCheck()
    let rows = (contents[String(id)] ?? []).map { ["item": ["uri": $0]] }
    return (200, ["total": rows.count, "items": rows], [:])
  }
  defaults.set(true, forKey: SpotifyAccount.linkedKey)
  let a = SpotifyAccount(client: w.client(), file: testFile)
  await a.load()
  precondition(a.playlists.map(\.id) == ["mine", "shared", "more"])
  a.query = "SHA"
  precondition(a.shown.map(\.id) == ["shared"])
  a.query = ""
  a.open(SpotifyTrack(uri: "spotify:ad:1", title: "", artist: ""))
  precondition(a.track == nil)
  // The song is the one shown when the picker opened, whatever plays next.
  host.m.trackURI = song
  host.m.track = "First"
  a.open(SpotifyTrack(uri: host.m.trackURI, title: host.m.track, artist: ""))
  host.m.trackURI = other
  host.m.track = "Second"
  await a.choose(a.playlists[2])
  precondition(added.count == 1 && added[0] == ("more", song) && a.phase == .added("more"))
  precondition(a.playlists[2].total == 1 && a.shown.map(\.id) == ["more", "mine", "shared"])
  a.close()
  // Already there: ask first.
  let first = SpotifyTrack(uri: song, title: "First", artist: "")
  a.open(first)
  await a.choose(a.playlists[1])
  precondition(added.count == 1 && a.phase == .confirm(a.playlists[1]))
  await a.choose(a.playlists[0])
  precondition(added.count == 1)
  a.back()
  precondition(a.phase == .idle)
  await a.choose(a.playlists[1])
  await a.addAnyway()
  precondition(added.count == 2 && added[1].0 == "shared")
  a.close()
  // The song just added is known without asking again.
  a.open(first)
  let before = w.seen.count
  await a.choose(a.playlists[2])
  if case .confirm = a.phase {} else { preconditionFailure("\(a.phase)") }
  precondition(w.seen.count == before)
  a.close()
  // Closing during the check cancels it before anything is sent.
  a.open(first)
  duringCheck = { a.close() }
  await a.choose(a.playlists[0])
  precondition(added.count == 2 && a.phase == .idle && !a.busy)
  duringCheck = {}
  // An unreadable playlist is unknown, never "not there".
  let c = w.client()
  w.answer = { _, _ in (403, [:], [:]) }
  let hidden = try await c.tracks(in: list("mine"))
  precondition(hidden == nil)
  // An ended sign-in turns the connection off; disconnecting deletes it.
  w.answer = { _, _ in (400, ["error": "invalid_grant"], [:]) }
  let ended = SpotifyAccount(client: w.client(expired: true), file: testFile)
  await ended.load(force: true)
  precondition(ended.status == .off && !ended.problem.isEmpty && w.stored == nil)
  defaults.set(true, forKey: SpotifyAccount.linkedKey)
  let last = SpotifyAccount(client: w.client(), file: testFile)
  last.disconnect()
  precondition(last.status == .off && w.stored == nil)
  precondition(!defaults.bool(forKey: SpotifyAccount.linkedKey))
  let saved = defaults.persistentDomain(forName: suite) ?? [:]
  precondition(!saved.values.contains { "\($0)".contains("r1") || "\($0)".contains("Bearer") })
  print("Playlist choice, duplicates, song capture and cancelling passed")
}
@MainActor final class Library {
  var lists: [(id: String, snapshot: String, songs: [String])]
  var reads = [String]()
  var active = 0
  var busiest = 0
  var offline = false
  var broken = Set<String>()
  var slow = false
  var onRead: (String) -> Void = { _ in }
  init(_ lists: [(id: String, snapshot: String, songs: [String])]) { self.lists = lists }
  func answer(_ r: URLRequest) async throws -> (Int, [String: Any], [String: String]) {
    if offline { throw URLError(.notConnectedToInternet) }
    let path = r.url!.path
    if path == "/v1/me" { return (200, ["id": "me"], [:]) }
    if path == "/v1/me/playlists" {
      return (
        200,
        [
          "items": lists.map {
            [
              "id": $0.id, "name": $0.id, "owner": ["id": "me"], "snapshot_id": $0.snapshot,
              "items": ["total": $0.songs.count],
            ] as [String: Any]
          }
        ], [:]
      )
    }
    if path == "/v1/me/library/contains" { return (200, ["list": [false]], [:]) }
    let id = String(path.split(separator: "/")[2])
    let n = lists.firstIndex { $0.id == id }!
    if r.httpMethod == "POST" {
      lists[n].songs += SpotifyAPI.object(r.httpBody!)["uris"] as! [String]
      lists[n].snapshot += "+"
      return (201, ["snapshot_id": lists[n].snapshot], [:])
    }
    reads.append(id)
    active += 1
    busiest = max(busiest, active)
    defer { active -= 1 }
    try? await Task.sleep(for: .milliseconds(slow ? 60 : 3))
    onRead(id)
    let query = URLComponents(url: r.url!, resolvingAgainstBaseURL: false)!.queryItems!
    let from = Int(query.first { $0.name == "offset" }!.value!)!
    let songs = lists[n].songs
    if broken.contains(id) && from > 0 { return (200, ["items": ["?"], "total": songs.count], [:]) }
    return (
      200,
      [
        "total": songs.count,
        "items": songs.dropFirst(from).prefix(100).map { ["item": ["uri": $0]] },
      ], [:]
    )
  }
}
func made(_ n: Int) -> String { "spotify:track:" + String(format: "%022d", n) }
@MainActor func checkmark() async throws {
  let w = World()
  let lib = Library([
    ("a", "1", [song]), ("b", "1", (0..<250).map(made)), ("c", "1", []), ("d", "1", [song]),
    ("e", "1", (0..<120).map(made)),
  ])
  lib.broken = ["e"]
  w.answer = { r, _ in try await lib.answer(r) }
  func account() -> SpotifyAccount {
    defaults.set(true, forKey: SpotifyAccount.linkedKey)
    return SpotifyAccount(client: w.client(), file: testFile)
  }
  func ids(_ x: SpotifyAccount, _ uri: String) -> [String] { x.holding(uri).map(\.id) }
  testFile.delete()
  let a = account()
  // Unknown before anything is read, and while reading.
  precondition(ids(a, song) == [] && PlaylistButton.symbol(a.mark(song)) == "plus.circle")
  var midway = false
  lib.onRead = { _ in if a.index.playlists.isEmpty { midway = ids(a, song).isEmpty } }
  await a.sync()
  lib.onRead = { _ in }
  precondition(midway && lib.busiest <= 3 && lib.busiest > 1)
  // In playlists, in none, on a later page, and not addable.
  precondition(ids(a, song) == ["a", "d"] && ids(a, other) == [])
  precondition(ids(a, made(249)) == ["b"] && lib.reads.filter { $0 == "b" }.count == 3)
  precondition(ids(a, "spotify:ad:x") == [] && ids(a, "") == [])
  precondition(PlaylistButton.symbol(a.mark(song)) == "checkmark.circle.fill")
  precondition(PlaylistButton.label(song, a.mark(song)).contains("2 playlists"))
  precondition(PlaylistButton.label(made(249), a.mark(made(249))).contains("Already in b"))
  precondition(PlaylistButton.label(other, .add) == "Add to a Spotify playlist")
  // A playlist that can't be read completely stays unknown, even for songs seen on page one.
  precondition(a.index.playlists["e"] == nil && ids(a, made(5)) == ["b"])
  // Opening the island again does nothing for a few minutes. Then only changes are read.
  var before = w.seen.count
  await a.sync()
  precondition(w.seen.count == before)
  lib.broken = []
  lib.reads = []
  lib.lists[2] = ("c", "2", [other])
  lib.lists[0] = ("a", "2", [])
  await a.sync(force: true)
  precondition(Set(lib.reads) == ["a", "c", "e"] && ids(a, other) == ["c"] && ids(a, song) == ["d"])
  // Right after an add, without another read.
  lib.reads = []
  a.open(SpotifyTrack(uri: other, title: "t", artist: ""))
  await a.choose(a.playlists.first { $0.id == "a" }!)
  precondition(a.phase == .added("a") && ids(a, other) == ["a", "c"] && lib.reads.isEmpty)
  a.close()
  await a.sync(force: true)
  precondition(lib.reads.isEmpty && ids(a, other) == ["a", "c"])
  // The file holds ids only, is private, and is reused by the next launch.
  let text = try String(contentsOf: testFile.url, encoding: .utf8)
  precondition(!text.contains("spotify:") && !text.contains("name") && !text.contains("r1"))
  let mode = try FileManager.default.attributesOfItem(atPath: testFile.url.path)[.posixPermissions]
  precondition(mode as? Int == 0o600)
  let next = account()
  precondition(ids(next, song) == [])
  await next.sync()
  precondition(lib.reads.isEmpty && ids(next, song) == ["d"])
  // Offline: back to + until Spotify answers again.
  lib.offline = true
  await next.sync(force: true)
  precondition(ids(next, song) == [] && next.status == .on)
  lib.offline = false
  await next.sync(force: true)
  precondition(ids(next, song) == ["d"])
  // The answer always belongs to the song asked about, even if it changes during a lookup.
  lib.slow = true
  lib.lists[1].snapshot = "9"
  var playing = song
  let lookup = Task { await next.sync(force: true) }
  try await Task.sleep(for: .milliseconds(40))
  playing = made(249)
  precondition(ids(next, playing) == [])
  await lookup.value
  precondition(ids(next, playing) == ["b"] && ids(next, song) == ["d"])
  // Changed while being read: not trusted.
  lib.lists[1].snapshot = "10"
  lib.onRead = { id in if id == "b" { lib.lists[1].songs.append(other) } }
  await next.sync(force: true)
  lib.onRead = { _ in }
  precondition(next.index.playlists["b"]?.snapshot != "10" && ids(next, made(1)) == ["e"])
  // Disconnecting during a lookup clears everything and nothing comes back.
  let ending = Task { await next.sync(force: true) }
  try await Task.sleep(for: .milliseconds(40))
  next.disconnect()
  await ending.value
  precondition(next.index == SpotifyIndex() && ids(next, song) == [] && next.status == .off)
  precondition(!FileManager.default.fileExists(atPath: testFile.url.path))
  before = w.seen.count
  await next.sync(force: true)
  precondition(w.seen.count == before)
  // Rate limited part-way: what was read counts, the rest is unknown and requests stop.
  let many = Library((0..<12).map { ("p\($0)", "1", [song]) })
  w.answer = { r, _ in
    if r.url!.path.hasSuffix("/items"), many.reads.count >= 4 {
      return (429, [:], ["Retry-After": "60"])
    }
    return try await many.answer(r)
  }
  let limited = account()
  await limited.sync(force: true)
  precondition((1...4).contains(ids(limited, song).count) && w.seen.count <= 9)
  testFile.delete()
  try? FileManager.default.removeItem(at: testFile.folder)
  print("Checkmark: found, absent, unknown, added, changed, paged, offline and disconnected passed")
}
@MainActor func likedAndSigns() async throws {
  let w = World()
  let lib = Library([("gym", "1", [song]), ("run", "1", [])])
  var saved = Set([song, other])
  var asks = [String]()
  var failing: (Int, [String: Any])?
  var during: () async -> Void = {}
  var granted: String? = SpotifyAPI.scopes.joined(separator: " ")
  var tokenAnswer: (Int, [String: Any])?
  let third = made(7)
  w.answer = { r, _ in
    precondition(r.url!.path != "/v1/me/library" && !(r.httpMethod == "PUT" || r.httpMethod == "DELETE"))
    if r.url!.host == "accounts.spotify.com" {
      if let tokenAnswer { return (tokenAnswer.0, tokenAnswer.1, [:]) }
      var o: [String: Any] = ["access_token": "n", "refresh_token": "r2", "expires_in": 3600]
      if let granted { o["scope"] = granted }
      return (200, o, [:])
    }
    guard r.url!.path == "/v1/me/library/contains" else { return try await lib.answer(r) }
    let uri = URLComponents(url: r.url!, resolvingAgainstBaseURL: false)!.queryItems!
    precondition(uri.count == 1 && uri[0].name == "uris")
    asks.append(uri[0].value!)
    await during()
    if let failing { return (failing.0, failing.1, [:]) }
    return (200, ["list": [saved.contains(uri[0].value!)]], [:])
  }
  func account(_ scope: String?) -> SpotifyAccount {
    defaults.set(true, forKey: SpotifyAccount.linkedKey)
    defaults.removeObject(forKey: SpotifyAccount.endedKey)
    let c = w.client()
    w.stored!.scope = scope
    return SpotifyAccount(client: c, file: testFile)
  }
  typealias B = PlaylistButton
  let full = granted
  testFile.delete()
  // Liked, in a playlist, both, and neither.
  var a = account(full)
  await a.checkLiked(other)
  precondition(asks.isEmpty && a.mark(other) == .add)
  await a.sync()
  precondition(a.mark(other) == .saved(liked: true, playlists: []) && !a.needsLibrary)
  precondition(B.symbol(a.mark(other)) == "checkmark.circle.fill")
  precondition(B.label(other, a.mark(other)).contains("Already in Liked Songs."))
  await a.checkLiked(song)
  precondition(B.label(song, a.mark(song)).contains("Already in Liked Songs and gym."))
  await a.checkLiked(third)
  precondition(a.mark(third) == .add && a.mark(other) == .add)
  // The same song isn't asked about over and over.
  let count = asks.count
  await a.checkLiked(third)
  precondition(asks.count == count)
  // A late answer never lands on the next song.
  during = { if asks.last == other { await a.checkLiked(third) } }
  await a.checkLiked(other)
  during = {}
  precondition(a.mark(third) == .add && a.mark(other) == .add)
  // Failures and odd answers are unknown, and playlists keep working.
  for bad in [(500, [String: Any]()), (403, [:]), (200, ["list": [Any]()]), (200, ["x": 1])] {
    failing = bad
    await a.checkLiked(other)
    precondition(a.mark(other) == .add && a.status == .on && !a.holding(song).isEmpty)
    await a.checkLiked(third)
  }
  failing = nil
  // Disconnecting during the question leaves nothing behind.
  during = { a.disconnect() }
  await a.checkLiked(other)
  during = {}
  precondition(a.mark(other) == .add && a.status == .off && !a.ended)

  // A sign-in from before Liked Songs: a clear sign, no refused requests, and adding still works.
  for old in [nil, "playlist-read-private playlist-modify-private"] {
    asks = []
    a = account(old)
    await a.checkLiked(other)
    await a.sync(force: true)
    precondition(a.needsLibrary && asks.isEmpty && a.status == .on)
    precondition(a.mark(other) == .reconnect && a.mark(song) == .saved(liked: false, playlists: a.holding(song)))
    precondition(B.label(other, a.mark(other)) == "Reconnect Spotify")
    precondition(B.symbol(a.mark(other)) == "plus.circle" && B.need(a.mark(other)) == .reconnect)
    a.open(SpotifyTrack(uri: other, title: "t", artist: ""))
    await a.choose(a.playlists.first { $0.id == "run" }!)
    precondition(a.phase == .added("run") && a.mark(other) != .reconnect)
    a.close()
    lib.lists[1] = ("run", "1", [])
    testFile.delete()
  }
  // A refresh reports what was allowed. Without a report, the earlier answer stays.
  for (told, before, reads) in [
    ("playlist-read-private", full, false), (full, nil, true), (nil, full, true), (nil, nil, false),
  ] as [(String?, String?, Bool)] {
    granted = told
    let c = w.client(expired: true)
    w.stored!.scope = before
    _ = try await c.editablePlaylists()
    precondition(c.tokens!.readsLibrary == reads && w.stored!.readsLibrary == reads)
  }
  granted = full
  let c = w.client()
  try await c.signIn(code: "c", login: SpotifyLogin(verifier: "v", state: "s"), clientID: "i")
  precondition(c.tokens!.readsLibrary)
  // Sign-ins saved by the previous version can still be read.
  let earlier = try JSONDecoder().decode(
    SpotifyTokens.self,
    from: Data(#"{"access":"a","refresh":"r","expires":1,"clientID":"c"}"#.utf8))
  precondition(earlier.refresh == "r" && !earlier.readsLibrary)

  // Locked after an update: a lock instead of +, no requests, then unlock finds the song.
  a = account(full)
  w.locked = true
  await a.checkLiked(song)
  await a.sync()
  precondition(w.seen.isEmpty && a.status == .locked && a.mark(song) == .locked)
  precondition(B.symbol(.locked) == "plus.circle" && B.need(.locked) == .lock && B.label(song, .locked).contains("unlock"))
  a.unlock()
  try await Task.sleep(for: .milliseconds(150))
  precondition(a.mark(song) == .saved(liked: true, playlists: a.holding(song)))
  precondition(a.holding(song).map(\.id) == ["gym"])
  w.locked = false

  // Reconnecting that is cancelled keeps the working sign-in.
  a = account("playlist-read-private")
  await a.sync()
  let id = String(repeating: "a1", count: 16)
  defaults.set("", forKey: SpotifyAccount.clientKey)
  a.connect()
  precondition(a.status == .on && !a.problem.isEmpty)
  opened = []
  defaults.set(id, forKey: SpotifyAccount.clientKey)
  a.browser = { opened.append($0) }
  a.connect()
  precondition(a.status == .waiting && a.mark(other) == .waiting)
  a.cancel()
  precondition(a.status == .on && a.mark(other) == .reconnect && w.stored != nil)
  // Another app holding the port is still reported.
  let holder = LoopbackListener(state: "h") { _ in }
  await withCheckedContinuation { c in holder.start { c.resume() } }
  a.connect()
  for _ in 0..<150 where a.status == .waiting { try await Task.sleep(for: .milliseconds(20)) }
  precondition(a.status == .on && a.problem.contains("in use"), "\(a.status) \(a.problem)")
  holder.stop()
  // Approved for real: the browser step is replaced by a local request to the callback port.
  func approve(_ answer: String) async throws {
    opened = []
    a.connect()
    for _ in 0..<100 where opened.isEmpty { try await Task.sleep(for: .milliseconds(20)) }
    precondition(!opened.isEmpty, "\(a.status) \(a.problem)")
    let q = URLComponents(url: opened[0], resolvingAgainstBaseURL: false)!.queryItems!
    let state = q.first { $0.name == "state" }!.value!
    precondition(q.first { $0.name == "scope" }!.value!.contains("user-library-read"))
    _ = try await URLSession.shared.data(
      from: URL(string: SpotifyAPI.redirect + "?" + answer + "&state=" + state)!)
    try await Task.sleep(for: .milliseconds(200))
  }
  try await approve("error=access_denied")
  precondition(a.status == .on && a.needsLibrary && !a.problem.isEmpty)
  tokenAnswer = (503, [:])
  try await approve("code=x")
  precondition(a.status == .on && w.stored != nil)
  tokenAnswer = nil
  await a.checkLiked(other)
  try await approve("code=x")
  precondition(a.status == .on && !a.needsLibrary)
  precondition(a.mark(other) == .saved(liked: true, playlists: []))

  // Spotify ended the sign-in: ask to reconnect, also after a restart, but not after Disconnect.
  tokenAnswer = (400, ["error": "invalid_grant"])
  defaults.set(true, forKey: SpotifyAccount.linkedKey)
  a = SpotifyAccount(client: w.client(expired: true), file: testFile)
  await a.sync()
  precondition(a.status == .off && a.mark(song) == .reconnect)
  let restarted = SpotifyAccount(client: w.client(), file: testFile)
  precondition(restarted.mark(song) == .reconnect)
  restarted.disconnect()
  precondition(restarted.mark(song) == .add)
  precondition(SpotifyAccount(client: w.client(), file: testFile).mark(song) == .add)
  saved = []
  testFile.delete()
  try? FileManager.default.removeItem(at: testFile.folder)
  print("Liked Songs, lock, reconnect, cancelled and ended sign-in checks passed")
}
var opened = [URL]()
@MainActor func barsAndTools() {
  precondition(BarRhythm.speed == 0.72)
  var g = SystemRandomNumberGenerator()
  for (i, old) in [0.24, 0.29, 0.21, 0.18].enumerated() {
    let t = BarRhythm.track(i, using: &g)
    let step = t.duration / Double(t.times.count - 1)
    // The middle of the random range is 1.1 times the pace. Slower means longer steps.
    precondition(abs(step / (old * 1.1) - 1 / 0.72) < 0.2, "bar \(i): \(step)")
  }
  print("Bars run at \(Int(BarRhythm.speed * 100))% of the original speed")
  let m = host.m
  let grouped = toolGroups.flatMap(\.tools)
  precondition(grouped.count == Set(grouped).count && Set(grouped) == Set(tabs))
  for t in [
    "Today", "Calendar", "Tray", "Files", "Clipboard", "Notes", "Snippets", "Music", "Mirror",
    "Apps", "Shortcuts", "Claude", "Timers", "Trackers", "System", "Settings",
  ] { precondition(grouped.contains(t) && symbol(t) != "questionmark", t) }
  for t in tabs {
    precondition(NSImage(systemSymbolName: symbol(t), accessibilityDescription: nil) != nil, t)
  }
  precondition(Overview.quick.allSatisfy(tabs.contains))
  m.tab = "Home"
  precondition(m.sidebar == grouped)
  defaults.set(true, forKey: "HiddenApps")
  precondition(!m.sidebar.contains("Apps"))
  m.tab = "Apps"
  precondition(m.sidebar.contains("Apps"))
  // The arrow keys reach every tool and stop at both ends.
  defaults.removeObject(forKey: "HiddenApps")
  m.tab = "Home"
  var visited = [m.tab]
  for _ in 0..<30 {
    m.step(1)
    if m.tab != visited.last { visited.append(m.tab) }
  }
  precondition(visited == grouped)
  for _ in 0..<30 { m.step(-1) }
  precondition(m.tab == "Home")
  print("Every tool is grouped once and reachable by keyboard")
}
@MainActor func island() {
  let m = host.m
  defaults.set(false, forKey: "Music enabled")
  host.window = Panel(
    contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
    defer: false)
  host.openIsland(false)
  host.motion?.invalidate()
  host.motion = nil
  let normal = host.playerHeight
  m.trackURI = song
  m.track = "Song"
  m.openPicker()
  precondition(m.picking && host.playerHeight == host.top + PlaylistPicker.height)
  host.layout()
  precondition(host.window.frame.height == host.playerHeight)
  for _ in 0..<400 { host.hoverTick(.zero, dt: 25) }
  precondition(m.island && m.picking, "the picker must survive ten seconds away")
  for _ in 0..<220 { host.hoverTick(.zero, dt: 25) }
  precondition(!m.expanded && !m.picking && host.playerHeight == normal)
  host.motion?.invalidate()
  host.motion = nil
  host.window.orderOut(nil)
  print("Island grows for the picker, stays open while choosing and closes when abandoned")
}
var finished = false
Task { @MainActor in
  signInValues()
  requests()
  do {
    try await callbackPort()
    try await tokens()
    try await errors()
    try await picking()
    try await checkmark()
    try await likedAndSigns()
  } catch { preconditionFailure("\(error)") }
  finished = true
}
let limit = Date().addingTimeInterval(40)
while !finished && Date() < limit { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
precondition(finished, "timed out")
MainActor.assumeIsolated {
  barsAndTools()
  island()
}
defaults.removePersistentDomain(forName: suite)
print("All Spotify, bar and navigation tests passed")

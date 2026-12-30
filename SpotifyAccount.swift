import AppKit
import Network

// Waits on 127.0.0.1 for the browser to return from Spotify or Google, then closes.
@MainActor final class LoopbackListener {
  private var listener: NWListener?
  private var tries = 0
  private var stopped = false
  private let state: String
  private let done: (SpotifyCallback?) -> Void
  private let port: UInt16
  private let path: String
  private let name: String
  init(state: String, port: UInt16 = SpotifyAPI.port, path: String = "/callback", name: String = "Spotify", done: @escaping (SpotifyCallback?) -> Void) {
    self.state = state
    self.port = port
    self.path = path
    self.name = name
    self.done = done
  }
  // done(nil) reports that the port can't be used.
  func start(ready: @escaping () -> Void) {
    let p = NWParameters.tcp
    p.allowLocalEndpointReuse = true
    p.requiredLocalEndpoint = .hostPort(
      host: .ipv4(.loopback), port: NWEndpoint.Port(rawValue: port)!)
    guard let l = try? NWListener(using: p) else { return again(ready) }
    listener = l
    l.stateUpdateHandler = { [weak self] s in
      MainActor.assumeIsolated {
        guard let self, self.listener != nil else { return }
        if case .ready = s { ready() }
        if case .failed = s {
          self.listener?.cancel()
          self.listener = nil
          self.again(ready)
        }
      }
    }
    l.newConnectionHandler = { [weak self] c in
      c.start(queue: .main)
      MainActor.assumeIsolated { self?.read(c, Data()) }
    }
    l.start(queue: .main)
  }
  // After Cancel, macOS needs a moment to release the port, so try for about a second.
  private func again(_ ready: @escaping () -> Void) {
    tries += 1
    guard tries < 6 else { return done(nil) }
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
      MainActor.assumeIsolated {
        guard let self, !self.stopped else { return }
        self.start(ready: ready)
      }
    }
  }
  func stop() {
    stopped = true
    listener?.cancel()
    listener = nil
  }
  private func read(_ c: NWConnection, _ before: Data) {
    c.receive(minimumIncompleteLength: 1, maximumLength: 8192) { [weak self] data, _, end, error in
      MainActor.assumeIsolated {
        let all = before + (data ?? Data())
        guard let self, self.listener != nil, error == nil, all.count <= 16384 else {
          return c.cancel()
        }
        guard let stop = all.range(of: Data("\r\n\r\n".utf8)) else {
          return end ? c.cancel() : self.read(c, all)
        }
        let answer = SpotifyAPI.callback(
          String(decoding: all[..<stop.lowerBound], as: UTF8.self), state: self.state, port: self.port, path: self.path)
        let text =
          answer == .ignored
          ? "Not found."
          : answer == .denied ? "Orbit was not connected to \(self.name). You can close this tab."
            : "Return to Orbit to finish. You can close this tab."
        let page =
          "<!doctype html><meta charset=utf-8><title>Orbit</title><body style='font:17px -apple-system;margin:15vh auto;max-width:26em;text-align:center'>"
          + text
        let head =
          "HTTP/1.1 \(answer == .ignored ? "404 Not Found" : "200 OK")\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: \(page.utf8.count)\r\nCache-Control: no-store\r\nReferrer-Policy: no-referrer\r\nConnection: close\r\n\r\n"
        c.send(
          content: Data((head + page).utf8), completion: .contentProcessed { _ in c.cancel() })
        if answer != .ignored {
          self.stop()
          self.done(answer)
        }
      }
    }
  }
}

@MainActor final class SpotifyAccount: ObservableObject {
  enum Status: Equatable { case off, waiting, finishing, on, locked }
  enum Phase: Equatable {
    case idle
    case checking(String), adding(String)
    case confirm(Playlist)
    case added(String)
    case failed(String)
  }
  // What the island's button says about the current song.
  enum Mark: Equatable {
    case add, waiting, locked, reconnect
    case saved(liked: Bool, playlists: [Playlist])
  }
  static let clientKey = "Spotify client ID"
  static let linkedKey = "Spotify connected"
  static let recentKey = "Spotify recent playlists"
  // Set when Spotify ended the sign-in, so Orbit can ask to connect again.
  static let endedKey = "Spotify sign-in ended"
  // Kept when settings are restored, like tasks and notes.
  static let savedKeys = [clientKey, linkedKey, recentKey, endedKey]

  @Published private(set) var status: Status
  @Published var problem = ""
  @Published private(set) var playlists = [Playlist]()
  @Published private(set) var loading = false
  @Published private(set) var track: SpotifyTrack?
  @Published private(set) var phase = Phase.idle
  @Published var query = ""
  @Published var highlighted = 0
  let client: SpotifyClient
  // Which playlists hold which songs. Used only while `confirmed` by a recent answer from Spotify.
  @Published private(set) var index = SpotifyIndex()
  @Published private(set) var confirmed = false
  // The sign-in works for playlists but doesn't cover Liked Songs.
  @Published private(set) var needsLibrary = false
  @Published private(set) var ended = false
  // Spotify's answer for one song. Kept in memory only.
  @Published private var liked: (track: String, saved: Bool)?
  private var likedAt = Date.distantPast
  private var asked = ""
  private var asking = ""
  // Where to return when connecting again is cancelled or fails.
  private(set) var resume = Status.off
  private let file: SpotifyIndexFile
  private var indexLoaded = false
  private var syncedAt = Date.distantPast
  private var syncing: Int?
  private var epoch = 0
  // The last song added to a playlist that hasn't been read completely.
  private var added = [String: (snapshot: String, track: String)]()
  static let syncInterval = 180.0
  // Per refresh. A very large library fills in over several refreshes.
  static let pageBudget = 120
  var browser: (URL) -> Void = { NSWorkspace.shared.open($0) }
  private var listener: LoopbackListener?
  private var expiry: Task<Void, Never>?
  private var loadedAt = Date.distantPast
  private var visit = 0

  init(client: SpotifyClient? = nil, file: SpotifyIndexFile = SpotifyIndexFile()) {
    self.file = file
    self.client =
      client ?? SpotifyClient(store: KeychainTokens(), transport: SpotifyClient.live)
    // The Keychain is not touched until Spotify is actually used.
    status = defaults.bool(forKey: Self.linkedKey) ? .on : .off
    ended = status == .off && defaults.bool(forKey: Self.endedKey)
  }
  var clientID: String {
    (defaults.string(forKey: Self.clientKey) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
  }
  private func link(_ on: Bool, ended: Bool = false) {
    defaults.set(on, forKey: Self.linkedKey)
    defaults.set(ended, forKey: Self.endedKey)
    self.ended = ended
    needsLibrary = false
    liked = nil
    asking = ""
    status = on ? .on : .off
    epoch += 1
    playlists = []
    loadedAt = .distantPast
    syncedAt = .distantPast
    confirmed = false
    added = [:]
    if !on {
      index = SpotifyIndex()
      file.delete()
    }
  }

  // MARK: Connecting
  func connect() {
    guard status != .waiting, status != .finishing else { return }
    let id = clientID
    problem = ""
    guard SpotifyAPI.validClientID(id) else {
      problem = "Paste the 32-character Client ID from your Spotify app first."
      return
    }
    guard let login = SpotifyLogin() else { return }
    resume = status
    status = .waiting
    let l = LoopbackListener(state: login.state) { [weak self] answer in
      self?.returned(answer, login: login, clientID: id)
    }
    listener = l
    l.start { [weak self] in self?.browser(SpotifyAPI.authorize(login, clientID: id)) }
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
  private func returned(_ answer: SpotifyCallback?, login: SpotifyLogin, clientID: String) {
    expiry?.cancel()
    listener = nil
    guard status == .waiting else { return }
    guard case .code(let code)? = answer else {
      status = resume
      problem =
        answer == nil
        ? "Port \(SpotifyAPI.port) is in use by another app. Quit it and try again."
        : answer == .denied ? "Spotify access was declined." : "Spotify couldn't sign you in."
      return
    }
    status = .finishing
    Task {
      do {
        try await client.signIn(code: code, login: login, clientID: clientID)
        // This may be another account, so start from nothing.
        link(false)
        link(true)
        await sync(force: true)
      } catch SpotifyError.keychain {
        link(false)
        link(true)
        problem = SpotifyError.keychain.message
      } catch {
        // The earlier sign-in, if there was one, is still in place.
        status = resume
        problem =
          error as? SpotifyError == .clientID
          ? SpotifyError.clientID.message : "Spotify couldn't finish the sign-in. Try again."
      }
    }
  }
  func disconnect() {
    problem = client.disconnect() ? "" : "macOS kept the saved sign-in. Remove it in Keychain Access."
    link(false)
  }
  func unlock() {
    do {
      try client.unlock(interactive: true)
      link(true)
      problem = ""
      Task { await sync(force: true) }
    } catch { settle(error) }
  }
  @discardableResult private func settle(_ error: Error) -> String {
    let e = error as? SpotifyError ?? .server
    if [.notConnected, .locked, .offline].contains(e) { confirmed = false }
    // Don't interrupt a sign-in that is under way in the browser.
    if status == .waiting || status == .finishing {
      if e == .notConnected { resume = .off }
      if e == .locked { resume = .locked }
    } else {
      if e == .notConnected { link(false, ended: true) }
      if e == .locked { status = .locked }
    }
    problem = e.message
    return e.message
  }

  // MARK: Playlists
  func load(force: Bool = false) async {
    guard status == .on, !loading, force || Date().timeIntervalSince(loadedAt) > 300 else { return }
    let mine = epoch
    loading = true
    defer { loading = false }
    do {
      let list = try await client.editablePlaylists()
      guard epoch == mine else { return }
      playlists = list
      loadedAt = Date()
      confirmed = true
      problem = ""
    } catch {
      guard epoch == mine else { return }
      confirmed = false
      settle(error)
    }
  }
  // Refreshes the list, then reads only the playlists that changed since they were last read.
  func sync(force: Bool = false) async {
    guard status == .on, syncing != epoch,
      force || Date().timeIntervalSince(syncedAt) > Self.syncInterval
    else { return }
    let mine = epoch
    syncing = mine
    syncedAt = Date()
    defer { if syncing == mine { syncing = nil } }
    if !indexLoaded {
      index = file.load()
      indexLoaded = true
    }
    await load(force: true)
    guard epoch == mine else { return }
    guard confirmed else {
      // Try again soon instead of waiting for the full interval.
      syncedAt = Date().addingTimeInterval(20 - Self.syncInterval)
      return
    }
    needsLibrary = client.tokens?.readsLibrary == false
    await checkLiked(asked)
    guard epoch == mine else { return }
    let listed = Set(playlists.map(\.id))
    index.playlists = index.playlists.filter { listed.contains($0.key) }
    var budget = Self.pageBudget
    let order = recent
    let waiting = playlists.filter {
      index.playlists[$0.id]?.snapshot != $0.snapshot && !$0.snapshot.isEmpty
    }.sorted {
      (order.firstIndex(of: $0.id) ?? .max, $0.total) < (order.firstIndex(of: $1.id) ?? .max, $1.total)
    }.filter { p in
      let pages = max(1, (p.total + 99) / 100)
      guard pages <= budget else { return false }
      budget -= pages
      return true
    }
    var next = waiting.makeIterator()
    await withTaskGroup(of: (Playlist, Result<Set<String>?, Error>).self) { group in
      func start() {
        guard let p = next.next() else { return }
        group.addTask { @MainActor in
          do { return (p, .success(try await self.client.tracks(in: p))) } catch {
            return (p, .failure(error))
          }
        }
      }
      for _ in 0..<3 { start() }
      while let (p, result) = await group.next() {
        guard epoch == mine else {
          group.cancelAll()
          continue
        }
        switch result {
        case .success(let tracks):
          if let tracks { remember(tracks, for: p) }
          start()
        case .failure(let error):
          // Offline, signed out or rate limited: stop here. The rest stays unknown.
          if !(error is CancellationError) { settle(error) }
          group.cancelAll()
          next = [Playlist]().makeIterator()
        }
      }
    }
    guard epoch == mine else { return }
    if !confirmed { syncedAt = Date().addingTimeInterval(20 - Self.syncInterval) }
    file.save(index)
  }
  // Asks about one song, and again only after a while. Until the first sync there is no sign-in to use.
  func checkLiked(_ uri: String) async {
    asked = uri
    guard status == .on, SpotifyTrack.canAdd(uri), let tokens = client.tokens else { return }
    needsLibrary = !tokens.readsLibrary
    guard !needsLibrary, asking != uri,
      liked?.track != uri || Date().timeIntervalSince(likedAt) > 15
    else { return }
    let mine = epoch
    asking = uri
    defer { if asking == uri { asking = "" } }
    do {
      let answer = try await client.liked(uri)
      // The song may have changed, or Spotify been disconnected, in the meantime.
      guard epoch == mine, asked == uri else { return }
      liked = answer.map { (uri, $0) }
      likedAt = Date()
    } catch {
      guard epoch == mine else { return }
      if liked?.track == uri { liked = nil }
      if let e = error as? SpotifyError, [.locked, .notConnected].contains(e) { settle(e) }
    }
  }
  func mark(_ uri: String) -> Mark {
    switch status {
    case .waiting, .finishing: return .waiting
    case .locked: return .locked
    case .off: return ended ? .reconnect : .add
    case .on:
      let there = holding(uri)
      let loved = liked?.track == uri && liked?.saved == true
      if loved || !there.isEmpty { return .saved(liked: loved, playlists: there) }
      return needsLibrary ? .reconnect : .add
    }
  }
  // Ignored if the playlist changed while it was being read.
  private func remember(_ tracks: Set<String>, for p: Playlist) {
    guard playlists.first(where: { $0.id == p.id })?.snapshot == p.snapshot else { return }
    index.playlists[p.id] = .init(snapshot: p.snapshot, tracks: tracks)
  }
  // Playlists known for certain to contain the song.
  func holding(_ uri: String) -> [Playlist] {
    guard status == .on, confirmed, SpotifyTrack.canAdd(uri) else { return [] }
    return playlists.filter { p in
      index.contains(uri, in: p) == true
        || (!p.snapshot.isEmpty && added[p.id]?.snapshot == p.snapshot
          && added[p.id]?.track == SpotifyIndex.id(uri))
    }
  }
  var recent: [String] { defaults.stringArray(forKey: Self.recentKey) ?? [] }
  var shown: [Playlist] {
    let order = recent
    let first = order.compactMap { id in playlists.first { $0.id == id } }
    let all = first + playlists.filter { !order.contains($0.id) }
    let q = query.trimmingCharacters(in: .whitespaces)
    return q.isEmpty ? all : all.filter { $0.name.localizedCaseInsensitiveContains(q) }
  }

  // MARK: Picker
  var busy: Bool {
    switch phase {
    case .checking, .adding: return true
    default: return false
    }
  }
  // The song is fixed here, so a song change while choosing can't add the wrong one.
  func open(_ song: SpotifyTrack) {
    guard SpotifyTrack.canAdd(song.uri), !busy else { return }
    visit += 1
    track = song
    phase = .idle
    query = ""
    highlighted = 0
    Task { await sync() }
  }
  func close() {
    visit += 1
    track = nil
    if !busy { phase = .idle }
  }
  func back() { if !busy { phase = .idle } }
  func choose(_ p: Playlist) async {
    guard let song = track, !busy, phase == .idle else { return }
    phase = .checking(p.id)
    do {
      var there = index.contains(song.uri, in: p)
      if there == nil, p.total <= SpotifyClient.longestCheck,
        let tracks = try await client.tracks(in: p)
      {
        remember(tracks, for: p)
        there = tracks.contains(SpotifyIndex.id(song.uri))
      }
      if there == true {
        phase = track == song ? .confirm(p) : .idle
        return
      }
    } catch {
      phase = .failed(settle(error))
      return
    }
    // Closed while checking: nothing has been sent, so stop here.
    guard track == song else {
      phase = .idle
      return
    }
    await add(song, to: p)
  }
  func addAnyway() async {
    guard let song = track, case .confirm(let p) = phase else { return }
    await add(song, to: p)
  }
  private func add(_ song: SpotifyTrack, to p: Playlist) async {
    phase = .adding(p.id)
    let mine = visit
    let account = epoch
    do {
      let after = try await client.add(song.uri, to: p)
      if epoch == account, let i = playlists.firstIndex(where: { $0.id == p.id }) {
        // Spotify confirmed the song, so its id is certain even if the rest was never read.
        if var e = index.playlists[p.id], e.snapshot == playlists[i].snapshot {
          e.tracks.insert(SpotifyIndex.id(song.uri))
          e.snapshot = after.snapshot
          index.playlists[p.id] = e
          file.save(index)
        }
        playlists[i] = after
        added[p.id] = (after.snapshot, SpotifyIndex.id(song.uri))
      }
      defaults.set(Array(([p.id] + recent.filter { $0 != p.id }).prefix(20)), forKey: Self.recentKey)
      phase = .added(p.name)
      if mine != visit { host.m.notify("Added “\(song.title)” to \(p.name)") }
    } catch {
      let text = settle(error)
      phase = .failed(text)
      if mine != visit { host.m.notify(text) }
    }
    if mine != visit, track == nil { phase = .idle }
  }
}

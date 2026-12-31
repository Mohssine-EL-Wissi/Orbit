import SwiftUI

// + for a song that isn't saved, a checkmark for one that is, and a sign when Spotify needs the owner.
struct PlaylistButton: View {
  let uri: String
  @ObservedObject var spotify: SpotifyAccount
  @State private var hovered = false
  @State private var work = RingSign.Work.none
  static func symbol(_ mark: SpotifyAccount.Mark) -> String {
    switch mark {
    // The badge says what is missing.
    case .add, .locked, .reconnect: return "plus.circle"
    case .saved: return "checkmark.circle.fill"
    case .waiting: return "ellipsis.circle"
    }
  }
  static func label(_ uri: String, _ mark: SpotifyAccount.Mark) -> String {
    switch mark {
    case .locked: return "Spotify is locked. Click to unlock"
    case .reconnect: return "Reconnect Spotify"
    case .waiting: return "Waiting for Spotify in your browser"
    case .add:
      return SpotifyTrack.canAdd(uri)
        ? "Add to a Spotify playlist" : "This can't be added to a playlist"
    case .saved(let liked, let playlists):
      let lists =
        playlists.count > 1 ? "\(playlists.count) playlists" : playlists.first?.name ?? ""
      let places = [liked ? "Liked Songs" : "", lists].filter { !$0.isEmpty }
      return "Already in \(places.joined(separator: " and ")). Add to another playlist"
    }
  }
  static func need(_ mark: SpotifyAccount.Mark) -> RingSign.Need? { mark == .locked ? .lock : mark == .reconnect ? .reconnect : nil }
  static func hint(_ mark: SpotifyAccount.Mark) -> String { mark == .locked ? "Unlock Spotify" : mark == .reconnect ? "Reconnect Spotify" : "" }
  // macOS may ask in between, and Orbit stands still until it has its answer. The arc has to be there before.
  private func unlock() {
    guard work == .none else { return }
    work = .turning
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
      spotify.unlock()
      guard spotify.status != .locked else { return work = .none }
      work = .opened
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { work = .none }
    }
  }
  func click(_ mark: SpotifyAccount.Mark) {
    switch mark {
    case .add, .saved: host.pickPlaylist()
    case .locked: unlock()
    case .waiting: host.openSettings("Spotify playlists")
    case .reconnect:
      spotify.connect()
      if spotify.status != .waiting { host.openSettings("Spotify playlists") }
    }
  }
  func color(_ mark: SpotifyAccount.Mark) -> Color {
    if case .saved = mark { return UI.saved }
    return .white
  }
  var body: some View {
    let mark = spotify.mark(uri)
    let label = Self.label(uri, mark)
    let ok = mark != .add || SpotifyTrack.canAdd(uri)
    HStack(spacing: 10) {
      // Playlists still work without Liked Songs access, so adding stays within reach.
      if mark == .reconnect && spotify.status == .on {
        icon("text.badge.plus", "Add to a Spotify playlist") { host.pickPlaylist() }
      }
      Button {
        click(mark)
      } label: {
        RingSign(symbol: Self.symbol(mark), need: Self.need(mark), work: work, hint: Self.hint(mark), color: color(mark), hovered: hovered)
      }.buttonStyle(.plain).help(label).accessibilityLabel(label)
        .onHover { hovered = $0 }
        .disabled(!ok).opacity(ok ? 1 : 0.4)
    }.task(id: uri) { await spotify.checkLiked(uri) }
  }
}

// Replaces the player inside the island while a playlist is being chosen.
struct PlaylistPicker: View {
  @ObservedObject var spotify: SpotifyAccount
  let finish: () -> Void
  @FocusState private var searching: Bool
  @FocusState private var listing: Bool
  static let height: CGFloat = 336
  static let longList = 8

  var body: some View {
    VStack(spacing: UI.gap) {
      HStack(spacing: UI.gap) {
        icon("chevron.left", "Back to player", finish).disabled(spotify.busy)
        VStack(alignment: .leading, spacing: 1) {
          Text("Add to playlist").font(UI.heading)
          if let t = spotify.track {
            Text(t.artist.isEmpty ? t.title : t.title + " – " + t.artist).font(.system(size: 11))
              .foregroundStyle(UI.dim).lineLimit(1).help(t.title)
          }
        }
        Spacer(minLength: 0)
        if spotify.loading { ProgressView().controlSize(.small) }
        if let t = spotify.track, let u = AppleMusic.search(t.title, t.artist) {
          icon("magnifyingglass", "Search for it in Apple Music") { NSWorkspace.shared.open(u) }
        }
      }.frame(height: 32)
      content.frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    .onChange(of: spotify.phase) { _, phase in
      guard case .added = phase else { return }
      let song = spotify.track
      DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
        if case .added = spotify.phase, spotify.track == song { finish() }
      }
    }
  }
  @ViewBuilder var content: some View {
    switch spotify.phase {
    case .added(let name):
      message("checkmark.circle.fill", "Added to \(name)", UI.saved) { EmptyView() }
    case .failed(let text):
      message("exclamationmark.triangle", text, UI.warning) {
        Button("Back to playlists") { spotify.back() }
      }
    case .confirm(let p):
      message("music.note.list", "This song is already in \(p.name).") {
        HStack {
          Button("Cancel") { spotify.back() }.keyboardShortcut(.cancelAction)
          Button("Add again") { Task { await spotify.addAnyway() } }
        }
      }
    default:
      if spotify.status == .locked {
        message("lock", SpotifyError.locked.message) { Button("Unlock") { spotify.unlock() } }
      } else if spotify.ended {
        message("link", "Spotify ended the sign-in. Connect again to add songs from here.") {
          Button("Reconnect Spotify") { spotify.connect() }
        }
      } else if spotify.status == .waiting || spotify.status == .finishing {
        message("safari", "Approve Orbit in your browser to continue.") {
          Button("Cancel") { spotify.cancel() }.disabled(spotify.status == .finishing)
        }
      } else if spotify.status != .on {
        message("link", "Connect Spotify once to add songs from here.") {
          Button("Set up Spotify") { host.openSettings("Spotify playlists") }
        }
      } else if spotify.playlists.isEmpty {
        if spotify.loading {
          message("music.note.list", "Loading your playlists…") { EmptyView() }
        } else {
          message(
            "music.note.list",
            spotify.problem.isEmpty ? "You have no playlists you can edit." : spotify.problem
          ) { Button("Try again") { Task { await spotify.load(force: true) } } }
        }
      } else {
        list
      }
    }
  }
  func message<Actions: View>(
    _ symbol: String, _ text: String, _ color: Color = accent, @ViewBuilder _ actions: () -> Actions
  ) -> some View {
    VStack(spacing: UI.pad) {
      Image(systemName: symbol).font(.system(size: 26)).foregroundStyle(color)
      Text(text).font(.system(size: 13)).multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true).frame(maxWidth: 340)
      actions()
    }.frame(maxWidth: .infinity, maxHeight: .infinity)
  }
  var list: some View {
    let rows = spotify.shown
    let holding = Set(spotify.holding(spotify.track?.uri ?? "").map(\.id))
    return VStack(spacing: UI.gap) {
      if spotify.playlists.count > Self.longList {
        TextField("Search playlists", text: $spotify.query, prompt: hint("Search playlists"))
          .focused($searching).onChange(of: spotify.query) { spotify.highlighted = 0 }
          .onAppear { searching = true }
      }
      if rows.isEmpty {
        message("magnifyingglass", "No playlist matches “\(spotify.query)”.") { EmptyView() }
      } else {
        ScrollViewReader { scroll in
          ScrollView {
            LazyVStack(spacing: 2) {
              ForEach(Array(rows.enumerated()), id: \.element.id) { n, p in
                row(p, n, holding.contains(p.id))
              }
            }
          }.onChange(of: spotify.highlighted) { _, n in
            if rows.indices.contains(n) { scroll.scrollTo(rows[n].id) }
          }
        }
      }
    }
    .focusable(spotify.playlists.count <= Self.longList).focused($listing).focusEffectDisabled()
    .onAppear { listing = spotify.playlists.count <= Self.longList }
    .onKeyPress(.downArrow) {
      spotify.highlighted = min(rows.count - 1, spotify.highlighted + 1)
      return .handled
    }
    .onKeyPress(.upArrow) {
      spotify.highlighted = max(0, spotify.highlighted - 1)
      return .handled
    }
    .onKeyPress(.return) {
      if rows.indices.contains(spotify.highlighted) { pick(rows[spotify.highlighted]) }
      return .handled
    }
  }
  func pick(_ p: Playlist) { Task { await spotify.choose(p) } }
  func row(_ p: Playlist, _ n: Int, _ there: Bool) -> some View {
    let working = spotify.phase == .checking(p.id) || spotify.phase == .adding(p.id)
    return Button {
      pick(p)
    } label: {
      HStack(spacing: 10) {
        AsyncImage(url: p.cover) { image in
          image.resizable().scaledToFill()
        } placeholder: {
          UI.field.overlay {
            Image(systemName: "music.note.list").font(.system(size: 11)).foregroundStyle(UI.dim)
          }
        }.frame(width: 30, height: 30).clipShape(RoundedRectangle(cornerRadius: 5))
        VStack(alignment: .leading, spacing: 1) {
          Text(p.name).font(.system(size: 13)).lineLimit(1)
          Text(p.total == 1 ? "1 song" : "\(p.total) songs").font(.system(size: 11))
            .foregroundStyle(UI.dim)
        }
        Spacer(minLength: 0)
        if working {
          ProgressView().controlSize(.small)
        } else {
          Image(systemName: there ? "checkmark" : "plus").foregroundStyle(
            there ? UI.saved : UI.dim)
        }
      }.padding(.horizontal, UI.gap).frame(height: 40).contentShape(Rectangle())
        .background(
          .white.opacity(n == spotify.highlighted ? 0.1 : 0), in: RoundedRectangle(cornerRadius: 8))
    }.buttonStyle(.plain).disabled(spotify.busy).id(p.id).help(p.name)
      .onHover { if $0 { spotify.highlighted = n } }
      .accessibilityLabel(there ? "\(p.name), already contains this song" : "Add to \(p.name)")
  }
}

struct SpotifySettings: View {
  @EnvironmentObject var m: Model
  @ObservedObject var spotify: SpotifyAccount
  var body: some View {
    let on = spotify.status == .on || spotify.status == .locked
    let setup = spotify.status == .off || (!on && spotify.resume == .off)
    HStack(spacing: UI.gap) {
      Image(systemName: on ? "checkmark.circle.fill" : "circle.dashed").foregroundStyle(
        on ? UI.saved : UI.dim)
      Text(status)
      Spacer()
      switch spotify.status {
      case .off: Button("Connect") { spotify.connect() }.buttonStyle(Press(.primary))
      case .waiting: Button("Cancel") { spotify.cancel() }
      case .finishing: ProgressView().controlSize(.small)
      case .locked:
        Button("Unlock") { spotify.unlock() }
        Button("Disconnect") { spotify.disconnect() }
      case .on:
        if spotify.needsLibrary {
          Button("Reconnect Spotify") { spotify.connect() }.buttonStyle(Press(.primary))
        }
        Button("Disconnect") { spotify.disconnect() }
      }
    }
    if !spotify.problem.isEmpty {
      Text(spotify.problem).font(UI.note).foregroundStyle(UI.warning)
        .fixedSize(horizontal: false, vertical: true)
    }
    if spotify.status == .on && spotify.needsLibrary {
      Text(
        "Adding to playlists works. To also show a checkmark for Liked Songs, reconnect and approve it in your browser."
      ).font(UI.note).foregroundStyle(UI.warning).fixedSize(horizontal: false, vertical: true)
    }
    if setup {
      Divider().overlay(UI.line)
      stage(1, "Create an app in Spotify's developer dashboard. Spotify requires a Premium account.")
      Button("Open Spotify dashboard") { openURL("https://developer.spotify.com/dashboard") }
      stage(2, "Add this redirect URI to the app and choose Web API:")
      HStack {
        Text(SpotifyAPI.redirect).font(.system(.callout, design: .monospaced)).textSelection(.enabled)
          .lineLimit(1).minimumScaleFactor(0.8)
        Button("Copy") {
          copy(SpotifyAPI.redirect)
          m.notify("Copied")
        }
      }
      stage(3, "Paste the app's Client ID, then press Connect and approve in your browser:")
      TextField(
        "Client ID", text: setting(SpotifyAccount.clientKey, "") as Binding<String>,
        prompt: hint("Client ID")
      ).disabled(spotify.status != .off)
        .onSubmit { spotify.connect() }
    }
    Text(
      "Orbit can see and edit your playlists, and see whether a song is in your Liked Songs. The sign-in stays in your Keychain. Spotify asks you to connect again about every six months."
    ).font(UI.note).foregroundStyle(UI.dim).fixedSize(horizontal: false, vertical: true)
  }
  var status: String {
    switch spotify.status {
    case .off: return spotify.ended ? "Spotify ended the sign-in" : "Not connected"
    case .waiting: return "Waiting for your browser…"
    case .finishing: return "Finishing sign-in…"
    case .on: return "Connected"
    case .locked: return "Locked since the last Orbit update"
    }
  }
  func stage(_ n: Int, _ text: String) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: UI.gap) {
      Text("\(n)").font(.system(size: 11, weight: .bold)).foregroundStyle(UI.dim)
      Text(text).font(.callout).fixedSize(horizontal: false, vertical: true)
    }
  }
}

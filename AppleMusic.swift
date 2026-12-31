import SwiftUI

// Adds the song playing in Apple's Music app to the library or a playlist, through the app's own scripting.
// Names travel as arguments and never as part of a script, and a checkmark means that Music has it, not
// that Orbit asked for it.
final class AppleMusic: ObservableObject {
  struct Playlist: Equatable, Identifiable { let id: String, name: String, has: Bool }
  struct Song: Equatable { let name: String, artist: String, album: String }
  @Published private(set) var library = false
  @Published private(set) var playlists = [Playlist]()
  @Published private(set) var busy = false
  // Known for this song, and for no other.
  @Published private(set) var known: Song?
  var saved: Bool { library || playlists.contains(where: \.has) }
  // Replaced by tests: the script, its arguments, and what came back.
  var run: (String, [String], @escaping (String) -> Void) -> Void = { s, a, done in command("/usr/bin/osascript", ["-e", s] + a, done) }
  var say: (String) -> Void = { host.m.notify($0) }
  private var asked: Song?

  static let find = """
    on mine(n, a, b)
      tell application id "com.apple.Music"
        return (tracks of library playlist 1 whose name is n and artist is a and album is b)
      end tell
    end mine

    """
  // One line for the library, then one for each playlist of his own.
  static let look = find + """
    on run {n, a, b}
      set fs to character id 31
      set rs to character id 30
      with timeout of 20 seconds
        tell application id "com.apple.Music"
          set out to "library" & fs & ((count of my mine(n, a, b)) > 0)
          repeat with p in (user playlists whose smart is false and genius is false and special kind is none)
            set has to (count of (tracks of p whose name is n and artist is a)) > 0
            set out to out & rs & (persistent ID of p) & fs & has & fs & (name of p)
          end repeat
        end tell
      end timeout
      return out
    end run
    """
  // Into the library first. A playlist takes it from there.
  static let add = find + """
    on run {n, a, b, listID}
      with timeout of 30 seconds
        tell application id "com.apple.Music"
          if (name of current track) is not n or (artist of current track) is not a then return "changed"
          if (count of my mine(n, a, b)) is 0 then
            duplicate current track to source 1
            repeat 20 times
              if (count of my mine(n, a, b)) > 0 then exit repeat
              delay 0.4
            end repeat
          end if
          set found to my mine(n, a, b)
          if (count of found) is 0 then return "missing"
          if listID is not "" then
            set p to first user playlist whose persistent ID is listID
            if (count of (tracks of p whose name is n and artist is a)) is 0 then duplicate (item 1 of found) to p
            if (count of (tracks of p whose name is n and artist is a)) is 0 then return "missing"
          end if
        end tell
      end timeout
      return "added"
    end run
    """
  func look(_ s: Song) {
    guard !s.name.isEmpty, asked != s else { return }
    asked = s
    if known != s { (known, library, playlists) = (nil, false, []) }
    run(Self.look, [s.name, s.artist, s.album]) { [weak self] out in
      guard let self, self.asked == s else { return }
      self.asked = nil
      guard let r = Self.read(out) else { return }
      (self.library, self.playlists, self.known) = (r.library, r.playlists, s)
    }
  }
  static func read(_ out: String) -> (library: Bool, playlists: [Playlist])? {
    let rows = out.components(separatedBy: "\u{1e}").map { $0.components(separatedBy: "\u{1f}") }
    guard let first = rows.first, first.count == 2, first[0] == "library" else { return nil }
    let lists = rows.dropFirst().filter { $0.count == 3 }.map { Playlist(id: $0[0], name: $0[2], has: $0[1] == "true") }
    return (first[1] == "true", lists.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending })
  }
  func add(_ s: Song, to list: Playlist? = nil) {
    guard !busy, !s.name.isEmpty else { return }
    busy = true
    run(Self.add, [s.name, s.artist, s.album, list?.id ?? ""]) { [weak self] out in
      guard let self else { return }
      self.busy = false
      switch out {
      case "added": self.say("Added to \(list?.name ?? "your library")")
      case "changed": self.say("The song changed, so nothing was added.")
      case "missing": self.say("Music didn't add the song. It may need an Apple Music subscription with Sync Library on.")
      case _ where out.contains("-1743"): self.say("Allow Orbit to control Music in System Settings → Privacy & Security → Automation.")
      default: self.say("Music didn't add the song.")
      }
      self.asked = nil
      self.look(s)
    }
  }
  // A song from elsewhere can't be added without a paid developer account. Its search can be opened.
  static func search(_ title: String, _ artist: String) -> URL? {
    var u = URLComponents(string: "music://music.apple.com/search")
    u?.queryItems = [URLQueryItem(name: "term", value: [title, artist].filter { !$0.isEmpty }.joined(separator: " "))]
    return u?.url
  }
}
struct AppleMusicButton: View {
  @EnvironmentObject var m: Model
  @ObservedObject var music: AppleMusic
  @State private var hovered = false
  var body: some View {
    let song = AppleMusic.Song(name: m.track, artist: m.artist, album: m.album), sure = music.known == song, saved = sure && music.saved
    let label = music.busy ? "Adding to Apple Music" : saved ? "Already in Apple Music. Add to another playlist" : "Add to Apple Music"
    Menu {
      Button { music.add(song) } label: {
        if sure && music.library { Label("In your library", systemImage: "checkmark") } else { Text("Add to library") }
      }.disabled(sure && music.library)
      if !music.playlists.isEmpty {
        Divider()
        ForEach(music.playlists) { p in
          Button { music.add(song, to: p) } label: { if p.has { Label(p.name, systemImage: "checkmark") } else { Text(p.name) } }.disabled(p.has)
        }
      }
    } label: {
      RingSign(symbol: saved ? "checkmark.circle.fill" : "plus.circle", work: music.busy ? .turning : .none, color: saved ? UI.saved : .white, hovered: hovered)
    }.menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize().help(label).accessibilityLabel(label)
      .onHover { hovered = $0 }.disabled(music.busy)
      // Asked only once the player has answered, so this never brings up macOS's question by itself.
      .task(id: song) {
        try? await Task.sleep(for: .seconds(0.6))
        if !Task.isCancelled { music.look(song) }
      }
  }
}

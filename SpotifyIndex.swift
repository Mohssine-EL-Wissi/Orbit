import Foundation

// Which songs are in which playlist. Holds only playlist, snapshot and track ids.
struct SpotifyIndex: Codable, Equatable {
  struct Entry: Codable, Equatable {
    var snapshot: String
    var tracks: Set<String>
  }
  var playlists = [String: Entry]()

  // An answer needs the playlist's current snapshot. nil means unknown.
  func contains(_ uri: String, in p: Playlist) -> Bool? {
    guard let e = playlists[p.id], !p.snapshot.isEmpty, e.snapshot == p.snapshot else { return nil }
    return e.tracks.contains(Self.id(uri))
  }
  static func id(_ uri: String) -> String { String(uri.split(separator: ":").last ?? "") }
}
struct SpotifyIndexFile {
  var folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    .appendingPathComponent("Orbit", isDirectory: true)
  var url: URL { folder.appendingPathComponent("spotify-index.json") }
  func load() -> SpotifyIndex {
    (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(SpotifyIndex.self, from: $0) }
      ?? SpotifyIndex()
  }
  func save(_ index: SpotifyIndex) {
    let files = FileManager.default
    try? files.createDirectory(
      at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    guard let data = try? JSONEncoder().encode(index) else { return }
    try? data.write(to: url, options: .atomic)
    try? files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
  }
  func delete() { try? FileManager.default.removeItem(at: url) }
}

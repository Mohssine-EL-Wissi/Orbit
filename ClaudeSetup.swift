import Foundation

// Adds Orbit's hooks to the settings of Claude Code or Codex, and takes out exactly those again.
struct ClaudeSetup {
  enum Trouble: LocalizedError {
    case unreadable, shape, changed, noHelper
    var errorDescription: String? {
      switch self {
      case .unreadable: return "The settings file isn't valid JSON, so Orbit left it alone. Fix it first."
      case .shape: return "The hooks in the settings file aren't laid out as expected, so Orbit left them alone."
      case .changed: return "The settings file changed while you were reading. Check the new preview."
      case .noHelper: return "Orbit's hook program is missing. Reinstall Orbit."
      }
    }
  }
  static let claude: [(name: String, kind: String, seconds: Int)] = [
    ("SessionStart", "event", 5), ("UserPromptSubmit", "event", 5), ("PreToolUse", "event", 5),
    ("PermissionRequest", "ask", 600), ("PostToolUse", "event", 5),
    ("PostToolUseFailure", "event", 5), ("PostToolBatch", "event", 5), ("Notification", "event", 5), ("TaskCreated", "event", 5),
    ("TaskCompleted", "event", 5), ("Stop", "event", 5), ("StopFailure", "event", 5),
    ("Interrupt", "event", 5), ("SessionEnd", "event", 1),
  ]
  // Codex waits for Orbit before it asks by itself, so it gets an answer or nothing within two minutes.
  // It has no events for single tasks. Its plan comes with the tool that writes it.
  static let codex: [(name: String, kind: String, seconds: Int)] = [
    ("SessionStart", "codex-event", 5), ("UserPromptSubmit", "codex-event", 5), ("PreToolUse", "codex-event", 5),
    ("PermissionRequest", "codex-ask", 120), ("PostToolUse", "codex-event", 5), ("Stop", "codex-event", 5),
    ("Interrupt", "codex-event", 3), ("SessionEnd", "codex-event", 3),
  ]
  static func events(_ ai: AITool) -> [(name: String, kind: String, seconds: Int)] { ai == .claude ? claude : codex }
  let ai: AITool
  init(_ ai: AITool = .claude) {
    self.ai = ai
    folder = ai == .claude ? Self.standard : Self.codexFolder
  }
  var events: [(name: String, kind: String, seconds: Int)] { Self.events(ai) }
  static let mark = "/Contents/Helpers/orbit-hook"
  // Tests and previews point this at a temporary folder.
  static var standard = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude")
  static var codexFolder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex")
  var folder: URL
  var helper = Bundle.main.bundlePath + ClaudeSetup.mark
  var file: URL { folder.appendingPathComponent(ai == .claude ? "settings.json" : "hooks.json") }

  func command(_ kind: String) -> String {
    // If Orbit is gone or anything fails, this stays silent and succeeds.
    "'" + helper.replacingOccurrences(of: "'", with: "'\\''") + "' \(kind) 2>/dev/null || true"
  }
  var hooks: [String: Any] {
    Dictionary(
      uniqueKeysWithValues: events.map {
        ($0.name, [["hooks": [handler($0.kind, $0.seconds)]]] as [Any])
      })
  }
  private func handler(_ kind: String, _ seconds: Int) -> [String: Any] {
    ["type": "command", "command": command(kind), "timeout": seconds]
  }
  private static func ours(_ v: Any?) -> Bool {
    ((v as? [String: Any])?["command"] as? String)?.contains(mark) ?? false
  }
  static func parse(_ data: Data?) throws -> [String: Any] {
    guard let data, !data.allSatisfy({ [9, 10, 13, 32].contains($0) }) else { return [:] }
    guard let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
      throw Trouble.unreadable
    }
    return o
  }
  static func write(_ o: [String: Any]) throws -> Data {
    try JSONSerialization.data(
      withJSONObject: o, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
      + Data("\n".utf8)
  }
  func adding(to old: [String: Any]) throws -> [String: Any] {
    var all = try Self.removing(from: old)
    guard all["hooks"] == nil || all["hooks"] is [String: Any] else { throw Trouble.shape }
    var hooks = all["hooks"] as? [String: Any] ?? [:]
    for (name, mine) in self.hooks {
      guard hooks[name] == nil || hooks[name] is [Any] else { throw Trouble.shape }
      hooks[name] = (hooks[name] as? [Any] ?? []) + (mine as! [Any])
    }
    all["hooks"] = hooks
    return all
  }
  // Only what Orbit's own command appears in goes. A container goes with it once it is empty.
  static func removing(from old: [String: Any]) throws -> [String: Any] {
    var all = old
    // Older versions also added a status line. It does nothing now, and leaves with the rest.
    if ours(all["statusLine"]) { all["statusLine"] = nil }
    guard var hooks = all["hooks"] as? [String: Any] else { return all }
    var touched = false
    for (name, value) in hooks {
      guard let groups = value as? [Any] else { continue }
      var changed = false
      let kept = groups.compactMap { g -> Any? in
        guard var group = g as? [String: Any], let list = group["hooks"] as? [Any],
          list.contains(where: ours)
        else { return g }
        changed = true
        let rest = list.filter { !ours($0) }
        if rest.isEmpty { return nil }
        group["hooks"] = rest
        return group
      }
      guard changed else { continue }
      touched = true
      hooks[name] = kept.isEmpty ? nil : kept
    }
    if touched { all["hooks"] = hooks.isEmpty ? nil : hooks }
    return all
  }

  // What the settings say right now.
  struct State {
    var data: Data?
    var connected = false
    var current = false
    var hooksOff = false
    var trouble: String?
  }
  func state() -> State {
    var s = State(data: try? Data(contentsOf: file))
    do {
      let all = try Self.parse(s.data)
      let hooks = all["hooks"] as? [String: Any] ?? [:]
      func has(_ name: String, _ test: (String) -> Bool) -> Bool {
        (hooks[name] as? [Any] ?? []).contains { g in
          ((g as? [String: Any])?["hooks"] as? [Any] ?? []).contains {
            (($0 as? [String: Any])?["command"] as? String).map(test) ?? false
          }
        }
      }
      s.connected = events.contains { has($0.name) { $0.contains(Self.mark) } }
      s.current = events.allSatisfy { e in has(e.name) { $0 == command(e.kind) } }
      s.hooksOff = all["disableAllHooks"] as? Bool ?? false
    } catch { s.trouble = error.localizedDescription }
    return s
  }
  // `seen` is the file as it was when the preview was shown. Returns the backup's name.
  @discardableResult func connect(seen: Data?) throws -> String? {
    guard FileManager.default.isExecutableFile(atPath: helper) else { throw Trouble.noHelper }
    return try replace(seen) { try adding(to: $0) }
  }
  @discardableResult func disconnect() throws -> String? {
    try replace(try? Data(contentsOf: file)) { try Self.removing(from: $0) }
  }
  private func replace(_ seen: Data?, _ change: ([String: Any]) throws -> [String: Any]) throws
    -> String?
  {
    let files = FileManager.default
    // Settings kept elsewhere through a link stay there.
    let target = file.resolvingSymlinksInPath()
    let exists = files.fileExists(atPath: target.path)
    let old = exists ? try Data(contentsOf: target) : nil
    guard old == seen else { throw Trouble.changed }
    let before = try Self.parse(old)
    let after = try change(before)
    if NSDictionary(dictionary: before).isEqual(to: after) { return nil }
    try files.createDirectory(at: folder, withIntermediateDirectories: true)
    var new = try Self.write(after)
    var name: String?
    if let old {
      // Taking Orbit out again gives back the exact file from before, if nothing else changed.
      for b in backups() {
        guard let d = try? Data(contentsOf: b), let o = try? Self.parse(d) else { continue }
        if NSDictionary(dictionary: o).isEqual(to: after) {
          new = d
          break
        }
      }
      let f = DateFormatter()
      f.locale = Locale(identifier: "en_US_POSIX")
      f.dateFormat = "yyyyMMdd-HHmmss-SSS"
      let stem = file.lastPathComponent + ".orbit-backup-" + f.string(from: Date())
      var copy = folder.appendingPathComponent(stem)
      var n = 1
      while files.fileExists(atPath: copy.path) {
        n += 1
        copy = folder.appendingPathComponent("\(stem)-\(n)")
      }
      try old.write(to: copy, options: .withoutOverwriting)
      try files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: copy.path)
      name = copy.lastPathComponent
    }
    let mode = (try? files.attributesOfItem(atPath: target.path))?[.posixPermissions] ?? 0o600
    try new.write(to: target, options: .atomic)
    try files.setAttributes([.posixPermissions: mode], ofItemAtPath: target.path)
    return name
  }
  private func backups() -> [URL] {
    ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
      .filter { $0.lastPathComponent.hasPrefix(file.lastPathComponent + ".orbit-backup-") }
      .sorted { $0.lastPathComponent > $1.lastPathComponent }
  }
  // The exact text that Connect adds.
  func preview(_ data: Data?) throws -> String {
    _ = try adding(to: Self.parse(data))
    return String(decoding: try Self.write(["hooks": hooks]), as: UTF8.self)
  }
}

import SwiftUI

// A checklist another program on this Mac writes into a small file. Orbit only shows it. Nothing in
// it can allow, run or open anything.
struct LocalList: Equatable {
  var id: String
  var title: String
  var source: String
  var updated: Date
  var steps: [ClaudeStep]
  // Whose work it is. nil when nobody said, and then it shows under no AI.
  var owner: AITool?
  // Only Claude ever wrote this before lists had an owner.
  static let ours = "From the project chat"
  static let bytes = 32 * 1024
  static let most = 40
  static let stale = 30 * 60.0
  var done: Bool { !steps.isEmpty && steps.allSatisfy { $0.state == .done } }

  // Strict: whatever isn't exactly as expected makes the whole file count as broken.
  static func read(_ data: Data, now: Date = Date()) -> LocalList? {
    guard !data.isEmpty, data.count <= bytes, let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
      Set(o.keys).subtracting(["owner"]) == ["id", "title", "source", "updated", "steps"],
      let id = o["id"] as? String, (1...64).contains(id.utf8.count), id.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }),
      let title = text(o["title"], 80), let source = text(o["source"], 40),
      let at = o["updated"] as? Double, at.isFinite, at > 1_600_000_000, at < now.timeIntervalSince1970 + 300,
      let list = o["steps"] as? [Any], (1...most).contains(list.count)
    else { return nil }
    let owner = (o["owner"] as? String).flatMap(AITool.init(rawValue:)) ?? (o["owner"] == nil && source == ours ? .claude : nil)
    guard owner != nil || o["owner"] == nil else { return nil }
    var steps = [ClaudeStep]()
    for (n, s) in list.enumerated() {
      guard let s = s as? [String: Any], Set(s.keys) == ["text", "state"], let t = text(s["text"], 120),
        let state = ["waiting": ClaudeStep.State.waiting, "current": .now, "done": .done][s["state"] as? String ?? ""]
      else { return nil }
      steps.append(ClaudeStep(id: "\(n)", title: t, state: state))
    }
    return LocalList(id: id, title: title, source: source, updated: Date(timeIntervalSince1970: at), steps: steps, owner: owner)
  }
  // One line of plain text, or nothing.
  private static func text(_ v: Any?, _ most: Int) -> String? {
    guard let s = v as? String, !s.isEmpty, s.count <= most, !s.contains(where: \.isNewline), plain(s) == s else { return nil }
    return s
  }
  // Shown like the checklist of any session.
  func session(_ now: Date) -> ClaudeSession {
    let moving = steps.contains { $0.state == .now } && now.timeIntervalSince(updated) < Self.stale
    var s = ClaudeSession(id: "list " + id, project: title, state: moving ? .working : done ? .finished : .ready, updated: updated)
    s.steps = steps
    s.whole = true
    s.fresh = steps.filter { $0.state == .done }.map(\.title)
    s.ai = owner?.rawValue ?? ""
    return s
  }
}

// Watches the file through an event of its folder, so nothing is ever polled.
final class ChecklistKeeper: ObservableObject {
  @Published private(set) var list: LocalList?
  private(set) var reads = 0
  private var folder: DispatchSourceFileSystemObject?
  private var url = ChecklistKeeper.standard
  static let told = "Checklist told"
  static var standard: URL {
    FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Orbit/checklist/list.json")
  }
  func open(_ url: URL = ChecklistKeeper.standard) {
    close()
    self.url = url
    let dir = url.deletingLastPathComponent(), files = FileManager.default
    try? files.createDirectory(at: dir, withIntermediateDirectories: true)
    try? files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dir.path)
    let fd = Darwin.open(dir.path, O_EVTONLY | O_NOFOLLOW)
    guard fd >= 0 else { return }
    let s = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: .write, queue: .main)
    s.setEventHandler { [weak self] in self?.look() }
    s.setCancelHandler { Darwin.close(fd) }
    s.resume()
    folder = s
    look()
  }
  func close() {
    folder?.cancel()
    folder = nil
  }
  // A real file of this user's that nobody else can touch.
  static func load(_ url: URL) -> Data? {
    let fd = Darwin.open(url.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK)
    guard fd >= 0 else { return nil }
    let h = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
    var i = stat()
    guard fstat(fd, &i) == 0, i.st_mode & S_IFMT == S_IFREG, i.st_uid == getuid(), i.st_mode & 0o077 == 0, i.st_size <= LocalList.bytes else { return nil }
    return try? h.read(upToCount: LocalList.bytes + 1)
  }
  func look(_ now: Date = Date()) {
    reads += 1
    guard FileManager.default.fileExists(atPath: url.path) else {
      if list != nil { list = nil }
      return
    }
    // Broken or half a file: what was there stays.
    guard let data = Self.load(url), let new = LocalList.read(data, now: now), new != list else { return }
    let known = defaults.string(forKey: Self.told) == new.id
    if new.done {
      if !known {
        defaults.set(new.id, forKey: Self.told)
        host.m.claude.ledger.add(new.session(now), now: now)
        host.m.messages.post(
          Message(
            kind: .claude, text: (new.owner.map { $0.rawValue + " finished " } ?? "") + "\(new.title): all \(new.steps.count) steps done",
            short: (new.owner?.rawValue ?? "Someone") + " finished a checklist", page: new.owner == nil ? "" : "Claude", ai: new.owner))
      }
      // From now on it is among the finished ones.
      list = nil
      return
    }
    list = new
  }
}

// One checklist: whose project it is, how far it is, and its steps.
struct StepCard: View {
  let session: ClaudeSession
  // Beside the project's name.
  let note: String
  let now: Date
  var body: some View {
    let s = session, late = now.timeIntervalSince(s.updated) >= LocalList.stale
    VStack(alignment: .leading, spacing: 6) {
      HStack(spacing: UI.gap) {
        Image(systemName: "checklist").font(.system(size: 12))
        Text(verbatim: s.heading.isEmpty ? s.project : s.heading).font(UI.heading).lineLimit(1).layoutPriority(1)
        Text(verbatim: note).font(.system(size: 12)).foregroundStyle(UI.dim).lineLimit(1)
        Spacer(minLength: 4)
        Text((late ? "Last update " : "") + ago(s.updated, now)).font(UI.note).foregroundStyle(late ? UI.warning : UI.dim).fixedSize()
      }
      HStack(spacing: 10) {
        if let total = s.total { Bar(value: Double(s.done) / Double(total)) }
        Text(s.progress ?? "").font(.system(size: 12, weight: .medium)).monospacedDigit().fixedSize()
        if s.total == nil { Spacer(minLength: 0) }
      }.padding(.top, 2)
      if !s.whole { Text("Orbit joined midway, so there may be more steps.").font(UI.note).foregroundStyle(UI.dim) }
      StepList(session: s)
    }.frame(maxWidth: .infinity, alignment: .leading).tile().accessibilityElement(children: .contain)
  }
}

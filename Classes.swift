import AVFoundation
import IOKit.ps
import SwiftUI

// One recorded class, kept in a folder of its own.
struct Lecture: Codable, Identifiable, Equatable {
  struct Piece: Codable, Equatable {
    var from: Double, to: Double
    // nil while it waits.
    var text: String?
    // How often it was asked for again, because the text didn't reach this far.
    var again: Int?
  }
  enum State: String, Codable { case recording, paused, working, ready }
  var id = UUID(), course = "", started = Date(), seconds = 0.0
  var state = State.recording
  var hearing = Hearing.gemini, writer = Writer.gemini, language = "English", live = false
  var pieces = [Piece]()
  var notes = "", noted = 0, final = false
  // What went wrong while recording, in plain words.
  var gaps = [String]()
  var sound = true
  var on: Bool { state == .recording || state == .paused }
  var transcript: String { pieces.compactMap(\.text).filter { !$0.isEmpty }.joined(separator: "\n\n") }
  var waiting: Int { pieces.filter { $0.text == nil }.count }
}
// Records, sends the pieces one after another, and keeps what couldn't be sent until it can.
final class ClassBook: ObservableObject {
  static let hearKey = "Class hearing", writeKey = "Class writer", liveKey = "Class updates", languageKey = "Class language", nameKey = "Class name", agreedKey = "Class agreed"
  static let during = "During class", after = "Only at the end"
  @Published private(set) var all = [Lecture]()
  @Published var problem = ""
  @Published private(set) var busy = ""
  // Something only the person can put right. Nothing is sent until then.
  @Published private(set) var stuck = false
  @Published private(set) var hasKey = false
  @Published private(set) var loud: Float = 0
  @Published private(set) var troubles = [Writer: String]()
  @Published private(set) var macTrouble: String?
  let folder: URL
  let gemini = Gemini()
  var keys: KeyKeeper = KeychainKey()
  // Changed only by tests, which have neither a microphone nor an AI.
  var listens = true
  var macText: (Data, URL) async throws -> String = { try await MacSpeech.text($0, in: $1) }
  var tool: (Writer, String, String, String, URL) async throws -> String = { try await ClassTool.write($0, $1, $2, course: $3, in: $4) }
  var space: () -> Int64 = {
    (try? FileManager.default.homeDirectoryForCurrentUser.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?.volumeAvailableCapacityForImportantUsage ?? .max
  }
  var first = 20.0
  private var key: String?
  private var file: ClassFile?
  private let line = DispatchQueue(label: "orbit.class")
  private var cutter = Cutter(aim: 180, most: 240)
  private let mic = Mic()
  private var clock: Timer?
  private var awake: NSObjectProtocol?
  private var heard = Date(), warned = Set<String>(), checked = Date.distantPast
  private var until = Date.distantPast, strikes = 0, refused = 0
  private var job: Task<Void, Never>?
  private var paused = false

  init(_ folder: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Orbit/Classes")) {
    self.folder = folder
  }
  var now: Lecture? { all.first(where: \.on) }
  func place(_ l: Lecture) -> URL { folder.appendingPathComponent(l.id.uuidString) }
  func sound(_ l: Lecture) -> URL { place(l).appendingPathComponent("class.aac") }

  // MARK: On disk
  func open() {
    let f = FileManager.default
    for n in (try? f.contentsOfDirectory(atPath: folder.path)) ?? [] {
      guard let d = try? Data(contentsOf: folder.appendingPathComponent(n + "/class.json")), var l = try? JSONDecoder().decode(Lecture.self, from: d) else { continue }
      if l.on {
        // Orbit or the Mac stopped in the middle. What is on disk counts.
        l.seconds = AAC.seconds(sound(l))
        l.gaps.append("Orbit or the Mac stopped during this class. Everything up to \(formatTime(Int(l.seconds))) is here.")
        close(&l)
      }
      all.append(l)
    }
    all.sort { $0.started > $1.started }
    all.forEach(save)
    hasKey = defaults.bool(forKey: "Gemini key")
    pump()
  }
  private func save(_ l: Lecture) {
    let f = FileManager.default, p = place(l)
    try? f.createDirectory(at: p, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    let u = p.appendingPathComponent("class.json")
    guard let d = try? JSONEncoder().encode(l) else { return }
    do { try d.write(to: u, options: .atomic) } catch { problem = "Orbit couldn't save the class. Is the disk full?" }
    try? f.setAttributes([.posixPermissions: 0o600], ofItemAtPath: u.path)
  }
  private func change(_ id: UUID, _ work: (inout Lecture) -> Void) {
    guard let n = all.firstIndex(where: { $0.id == id }) else { return }
    var l = all[n]
    work(&l)
    guard l != all[n] else { return }
    all[n] = l
    save(l)
  }

  // MARK: Recording
  var hearing: Hearing { Hearing(rawValue: defaults.string(forKey: Self.hearKey) ?? "") ?? (hasKey ? .gemini : .mac) }
  var writer: Writer { Writer(rawValue: defaults.string(forKey: Self.writeKey) ?? "") ?? (hasKey ? .gemini : .none) }
  var live: Bool { defaults.string(forKey: Self.liveKey) != Self.after }
  // What still has to be agreed to before anything leaves the Mac.
  func asks(_ h: Hearing, _ w: Writer) -> [String] {
    let ok = defaults.stringArray(forKey: Self.agreedKey) ?? []
    return ([h == .gemini ? "Gemini sound" : ""] + [w == .none ? "" : w.rawValue + " text"]).filter { !$0.isEmpty && !ok.contains($0) }
  }
  func agree(_ a: [String]) {
    defaults.set(Array(Set((defaults.stringArray(forKey: Self.agreedKey) ?? []) + a)).sorted(), forKey: Self.agreedKey)
    objectWillChange.send()
  }
  func withdraw() {
    defaults.removeObject(forKey: Self.agreedKey)
    objectWillChange.send()
  }
  func record(_ course: String) {
    guard now == nil, Recorder.now == .orbit else { return }
    problem = ""
    guard listens else { return begin(course) }
    Mic.allowed { [weak self] ok in
      guard let self else { return }
      if ok { begin(course) } else { problem = "Allow the microphone for Orbit in System Settings → Privacy & Security → Microphone." }
    }
  }
  private func begin(_ course: String) {
    guard now == nil else { return }
    guard space() > 500_000_000 else { return problem = "There is less than 0.5 GB free on this Mac. Make some room first." }
    let name = course.trimmingCharacters(in: .whitespacesAndNewlines)
    var l = Lecture(course: name.isEmpty ? "Class" : name)
    (l.hearing, l.writer, l.live) = (hearing, writer, live)
    l.language = defaults.string(forKey: Self.languageKey) ?? "English"
    // On this Mac the text comes every half minute. For Gemini a request every three minutes is enough,
    // and at the end twenty minutes at once cost the fewest.
    cutter = l.hearing == .mac ? Cutter(aim: 20, most: 40) : l.live ? Cutter(aim: 180, most: 240) : Cutter(aim: 1200, most: 1500)
    save(l)
    do {
      let f = try ClassFile(sound(l))
      line.sync { file = f; paused = false }
      if listens { try listen() }
    } catch {
      line.sync { file?.close(); file = nil }
      try? FileManager.default.removeItem(at: place(l))
      if case ClassTrouble.stop(let s) = error { problem = s } else { problem = "The recording didn't start." }
      return
    }
    all.insert(l, at: 0)
    defaults.set(l.course, forKey: Self.nameKey)
    (heard, warned, checked) = (Date(), [], .distantPast)
    awake = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .idleSystemSleepDisabled], reason: "Recording a class")
    let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.tick() }
    RunLoop.main.add(t, forMode: .common)
    clock = t
    sign()
  }
  private func listen() throws {
    try mic.start({ [weak self] b in self?.hear(b) }, changed: { [weak self] in self?.again() })
    heard = Date()
  }
  // On the microphone's own thread, and written before anything else happens.
  func hear(_ b: AVAudioPCMBuffer) {
    line.sync {
      guard let file, !paused else { return }
      guard let r = try? file.add(b) else {
        DispatchQueue.main.async { self.trouble("The recording can't be written. Is the disk full?") }
        return
      }
      let at = file.seconds, cut = cutter.hear(r.loud, r.seconds)
      DispatchQueue.main.async { self.took(at, r.loud, cut) }
    }
  }
  private func took(_ at: Double, _ loud: Float, _ cut: Double?) {
    heard = Date()
    self.loud = loud
    guard let l = now, let n = all.firstIndex(where: { $0.id == l.id }) else { return }
    if Int(at) != Int(l.seconds) { all[n].seconds = at; sign() }
    if let cut {
      change(l.id) { $0.seconds = at; $0.pieces.append(.init(from: $0.pieces.last?.to ?? 0, to: cut)) }
      pump()
    }
  }
  // Another microphone, or back from sleep.
  private func again() {
    guard listens, now?.state == .recording else { return }
    do { try listen(); if warned.remove("mic") != nil { problem = "" } } catch {
      if warned.insert("mic").inserted { trouble("The microphone is gone. Orbit keeps trying, and what you have is safe.") }
    }
  }
  func tick() {
    guard let l = now else { return }
    if l.state == .recording, listens, Date().timeIntervalSince(heard) > 4 {
      let since = heard
      again()
      let gone = Date().timeIntervalSince(since)
      if gone > 10, warned.isDisjoint(with: ["mic"]) {
        change(l.id) { $0.gaps.append("Nothing was recorded for \(Int(gone)) seconds at \(formatTime(Int(l.seconds))). The Mac slept or the microphone changed.") }
      }
    }
    guard Date().timeIntervalSince(checked) > 10 else { return }
    checked = Date()
    let free = space()
    if free < 200_000_000 {
      done()
      return trouble("The disk is almost full, so Orbit finished the recording. Everything until now is safe.")
    }
    if free < 1_000_000_000, warned.insert("disk").inserted { trouble("There is less than 1 GB free on this Mac.") }
    if let p = Self.battery(), p <= 10, warned.insert("battery").inserted { trouble("Battery at \(p)%. Plug in your Mac, a class is being recorded.") }
  }
  // Only while running on it.
  static func battery() -> Int? {
    guard let i = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(), IOPSGetProvidingPowerSourceType(i)?.takeUnretainedValue() as String? == kIOPMBatteryPowerKey,
      let s = (IOPSCopyPowerSourcesList(i)?.takeRetainedValue() as? [CFTypeRef])?.first,
      let d = IOPSGetPowerSourceDescription(i, s)?.takeUnretainedValue() as? [String: Any]
    else { return nil }
    return d[kIOPSCurrentCapacityKey] as? Int
  }
  private func trouble(_ s: String) {
    problem = s
    host.m.notify(s)
  }
  func pause() {
    guard let l = now else { return }
    let on = l.state == .paused
    line.sync { paused = !on }
    change(l.id) { $0.state = on ? .recording : .paused }
    if on { again() } else { mic.stop(); loud = 0 }
    sign()
  }
  func done() {
    guard let l = now else { return }
    mic.stop()
    clock?.invalidate()
    clock = nil
    line.sync { file?.close(); file = nil }
    if let awake { ProcessInfo.processInfo.endActivity(awake) }
    awake = nil
    loud = 0
    change(l.id) { $0.seconds = AAC.seconds(sound($0)); close(&$0) }
    sign()
    pump()
  }
  // Quit or shut down: the file is finished and the rest goes on next time.
  func stop() {
    job?.cancel()
    done()
  }
  private func close(_ l: inout Lecture) {
    let from = l.pieces.last?.to ?? 0
    if l.seconds - from > 0.3 { l.pieces.append(.init(from: from, to: l.seconds)) }
    l.state = .working
  }
  // The red dot, for as long as it records, also on the closed island. The time is on the page only.
  private func sign() {
    let l = now, m = host.m
    let s = l.map { ClassSign(paused: $0.state == .paused) }
    if m.recording != s { m.recording = s; if host.window != nil { host.layout() } }
  }

  // MARK: Text and notes, one thing at a time
  private enum Work { case hear(UUID, Int), write(UUID, final: Bool) }
  private var next: Work? {
    // The oldest first.
    for l in all.reversed() where l.state != .ready {
      guard !l.on || l.live else { continue }
      if let n = l.pieces.firstIndex(where: { $0.text == nil }) { return .hear(l.id, n) }
      if !l.on { return .write(l.id, final: true) }
      // While it goes on, only Gemini rewrites the notes, about every six minutes.
      if l.writer == .gemini, let last = l.pieces.last, last.to - (l.noted > 0 ? l.pieces[l.noted - 1].to : 0) >= 340 { return .write(l.id, final: false) }
    }
    return nil
  }
  func pump() {
    guard job == nil, !stuck, until <= Date(), let w = next else { return }
    job = Task { @MainActor [weak self] in
      guard let self else { return }
      do {
        switch w {
        case .hear(let id, let n): try await take(id, n)
        case .write(let id, let final): try await write(id, final)
        }
        (strikes, problem, until) = (0, "", .distantPast)
      } catch { fell(error, w) }
      busy = ""
      job = nil
      if until > Date() {
        // By the clock on the wall, which also goes on while the Mac sleeps.
        DispatchQueue.main.asyncAfter(wallDeadline: .now() + until.timeIntervalSinceNow + 0.05) { [weak self] in self?.pump() }
      } else { pump() }
    }
  }
  private func secret() throws -> String {
    if let key { return key }
    key = try keys.load(interactive: false)
    guard let key else { throw ClassTrouble.stop("Add your Gemini key in Settings → Class notes.") }
    return key
  }
  @MainActor private func take(_ id: UUID, _ n: Int) async throws {
    guard let l = all.first(where: { $0.id == id }) else { return }
    let p = l.pieces[n]
    busy = "Listening to \(l.course), part \(n + 1)"
    // Two seconds of the part before, so nothing is lost at the seam.
    guard let part = AAC.slice(sound(l), l.hearing == .gemini && n > 0 ? max(0, p.from - 2) : p.from, p.to) else {
      return change(id) { $0.pieces[n].text = "[This part of the recording is missing]" }
    }
    let before = l.pieces[..<n].last { !($0.text ?? "").isEmpty }?.text ?? ""
    var text: String, now = [p]
    if l.hearing == .mac { text = try await macText(part, place(l)); now[0].text = text == ClassWords.silence ? "" : text } else {
      guard let clip = Clip(part, in: place(l)) else { throw ClassTrouble.refused("This part can't be read.") }
      let ask = ClassWords.hear(after: n > 0 ? ClassWords.tail(before) : ""), start = n > 0 ? max(0, p.from - 2) : p.from
      let a = try await gemini.ask(secret(), ask.system, ask.ask, sound: clip) { Task { @MainActor [weak self] in self?.busy = "Google is slow, asking its other model too" } }
      now = Self.fit(p, a, clip, start: start, before: n > 0 ? before : "")
    }
    // Still the same part, and nobody else filled it.
    change(id) { if n < $0.pieces.count, $0.pieces[n].from == p.from, $0.pieces[n].to == p.to, $0.pieces[n].text == nil { $0.pieces.replaceSubrange(n...n, with: now) } }
    refused = 0
  }
  // Words for each second of speech. A teacher says two or three.
  static var fewest = 0.4
  // Does the text reach the end of what was said? What is missing is asked for again, and after three times it is named.
  static func fit(_ p: Lecture.Piece, _ a: Gemini.Answer, _ clip: Clip, start: Double, before: String) -> [Lecture.Piece] {
    var (parts, end) = a.text == ClassWords.silence ? ([], nil) : ClassWords.timed(a.text, from: start)
    // The two seconds before can be in the first paragraphs.
    while !before.isEmpty, let one = parts.first {
      let said = ClassWords.bare(one), rest = ClassWords.join(before, said)
      if !rest.isEmpty {
        if rest != said { parts[0] = (one.prefixMatch(of: #/\[[\d:]+\] /#).map { String($0.0) } ?? "") + rest }
        break
      }
      parts.removeFirst()
    }
    var one = p, text = parts.joined(separator: "\n\n")
    let words = text.split(whereSeparator: \.isWhitespace).count, long = p.to - p.from, tries = p.again ?? 0
    func missing(_ from: Double, _ to: Double, _ what: String = "No text") -> String { "[\(what) for \(formatTime(Int(from))) to \(formatTime(Int(to))). It is still in the recording.]" }
    func done(_ s: String) -> [Lecture.Piece] { one.text = s; return [one] }
    // Hardly a word for minutes of speech.
    if clip.speech > 40, Double(words) < clip.speech * fewest {
      guard tries < 3, long > 60 else { return done(([text] + [missing(p.from, p.to, "Hardly any text")]).filter { !$0.isEmpty }.joined(separator: "\n\n")) }
      let mid = (p.from + p.to) / 2
      return [.init(from: p.from, to: mid, again: tries + 1), .init(from: mid, to: p.to, again: tries + 1)]
    }
    var reach = Double.infinity
    if let h = a.heard(of: clip.seconds), h < clip.seconds - 1 { reach = h }
    // Its own times drift a little in a long part.
    if let end, end < clip.last - max(4, clip.seconds * 0.03) { reach = min(reach, end) }
    guard clip.last - reach > 0.5, start + reach < p.to - 0.5 else { return done(text) }
    let from = max(p.from, start + reach)
    guard tries < 3, from > p.from else { return done(([text] + [missing(from, p.to)]).filter { !$0.isEmpty }.joined(separator: "\n\n")) }
    (one.to, one.text) = (from, text)
    return [one, .init(from: from, to: p.to, again: tries + 1)]
  }
  @MainActor private func write(_ id: UUID, _ final: Bool) async throws {
    guard let l = all.first(where: { $0.id == id }) else { return }
    let count = l.pieces.count
    if l.writer == .none || l.transcript.isEmpty { return finish(id, "", final) }
    busy = "Writing the notes for \(l.course)"
    // The last ones come from the whole class, not from notes about notes.
    let said = final ? l.transcript : l.pieces[l.noted...].compactMap(\.text).joined(separator: "\n\n")
    let ask = ClassWords.notes(l.course, l.language, said, before: final ? "" : l.notes, final: final)
    let text = l.writer == .gemini ? try await gemini.ask(secret(), ask.system, ask.ask).text : try await tool(l.writer, ask.system, ask.ask, l.course, folder)
    change(id) { $0.notes = text; $0.noted = count }
    finish(id, text, final)
  }
  @MainActor private func finish(_ id: UUID, _ text: String, _ final: Bool) {
    refused = 0
    guard final, let l = all.first(where: { $0.id == id }) else { return }
    change(id) { $0.final = !text.isEmpty; $0.state = .ready }
    host.m.messages.post(
      Message(kind: .note, text: text.isEmpty ? "The transcript of \(l.course) is ready." : "Your notes for \(l.course) are ready.", short: "Class notes are ready", page: "Notes"))
  }
  @MainActor private func fell(_ e: Error, _ w: Work) {
    switch e {
    case ClassTrouble.stop(let s):
      (problem, stuck) = (s, true)
    case ClassTrouble.long, ClassTrouble.refused:
      guard case .hear(let id, let n) = w, let l = all.first(where: { $0.id == id }) else {
        (problem, stuck) = ("The notes couldn't be written from this class. The transcript is here.", true)
        return
      }
      let p = l.pieces[n]
      // Half of it may work where the whole didn't.
      if p.to - p.from > 60 {
        let mid = (p.from + p.to) / 2
        change(id) { $0.pieces.replaceSubrange(n...n, with: [.init(from: p.from, to: mid), .init(from: mid, to: p.to)]) }
      } else if refused == 0 { refused = 1 } else {
        refused = 0
        change(id) { $0.pieces[n].text = "[No text for \(formatTime(Int(p.from))) to \(formatTime(Int(p.to))). It is still in the recording.]" }
      }
    default:
      var (s, d) = ("That didn't work", nil as Double?)
      if case ClassTrouble.wait(let a, let b) = e { (s, d) = (a, b) }
      strikes += 1
      // Soon at first, then less often, and never quite on the beat, as Google asks for. An answer that it is
      // busy seems to count for the free limit of the day too, so nobody knocks all the time.
      let pause = max(d ?? 0, min(900, first * pow(2, Double(min(strikes, 12) - 1))) * .random(in: 0.8...1.2))
      until = Date().addingTimeInterval(pause)
      problem = Self.waits(s, pause, until)
    }
  }
  static func waits(_ s: String, _ pause: Double, _ until: Date) -> String {
    let time = until.formatted(date: .omitted, time: .shortened), today = Calendar.current.isDateInToday(until)
    let when = pause < 60 ? "" : today ? " at about \(time)" : Calendar.current.isDateInTomorrow(until) ? " tomorrow at about \(time)" : " on \(until.formatted(date: .abbreviated, time: .shortened))"
    return s + ", trying again\(when). Nothing is lost."
  }
  func retry() {
    (stuck, until, strikes, problem) = (false, .distantPast, 0, "")
    // The Keychain may ask now, because this was a click.
    if key == nil, hasKey { key = try? keys.load(interactive: true) }
    pump()
  }
  // Somebody else writes them, from the same transcript.
  func rewrite(_ l: Lecture, _ w: Writer) {
    guard !l.on, l.waiting == 0 else { return }
    change(l.id) { $0.writer = w; $0.language = defaults.string(forKey: Self.languageKey) ?? "English"; $0.state = .working }
    retry()
  }
  // Without waiting for text that doesn't come.
  func hearing(_ l: Lecture, _ h: Hearing) {
    guard !l.on else { return }
    change(l.id) { $0.hearing = h; $0.state = .working }
    retry()
  }

  // MARK: The key
  func keep(_ s: String) -> Bool {
    let k = s.trimmingCharacters(in: .whitespacesAndNewlines)
    // One word of plain characters, so nothing else can end up in the request.
    guard k.count >= 20, k.count < 400, k.allSatisfy({ $0.isASCII && !$0.isWhitespace && !$0.isNewline }), keys.save(k) else { return false }
    key = k
    hasKey = true
    defaults.set(true, forKey: "Gemini key")
    retry()
    return true
  }
  func forgetKey() {
    guard keys.clear() else { return problem = "The Keychain didn't remove the key." }
    key = nil
    hasKey = false
    defaults.removeObject(forKey: "Gemini key")
  }
  func look() {
    Task { @MainActor in
      macTrouble = await MacSpeech.ready()
      try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
      for w in [Writer.claude, .codex] { troubles[w] = await ClassTool.trouble(w, in: folder) }
    }
  }

  // MARK: Afterwards
  func dropSound(_ l: Lecture) {
    guard !l.on, l.waiting == 0, (try? FileManager.default.trashItem(at: sound(l), resultingItemURL: nil)) != nil else { return }
    change(l.id) { $0.sound = false }
  }
  func remove(_ l: Lecture) {
    guard !l.on, (try? FileManager.default.trashItem(at: place(l), resultingItemURL: nil)) != nil else { return }
    all.removeAll { $0.id == l.id }
  }
  static func page(_ l: Lecture) -> String {
    "# \(l.course)\n\(l.started.formatted(date: .long, time: .shortened)) · \(formatTime(Int(l.seconds)))\n\n"
      + (l.notes.isEmpty ? "" : l.notes + "\n\n") + "# Transcript\n\n" + l.transcript + (l.gaps.isEmpty ? "" : "\n\n" + l.gaps.joined(separator: "\n")) + "\n"
  }
}
struct ClassSign: Equatable { var paused: Bool }
// Full while it records, a ring while it is paused.
struct ClassDot: View {
  let sign: ClassSign
  var body: some View {
    ZStack { if sign.paused { Circle().strokeBorder(.red, lineWidth: 1.5) } else { Circle().fill(.red) } }
      .frame(width: 8, height: 8).help(words).accessibilityElement().accessibilityLabel(words)
  }
  private var words: String { sign.paused ? "Class recording paused" : "Recording a class" }
}

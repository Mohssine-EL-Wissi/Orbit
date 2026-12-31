import SwiftUI
import UniformTypeIdentifiers

// Notes, page two: one button records a class, and its notes appear below.
struct ClassPage: View {
  @EnvironmentObject var m: Model
  @ObservedObject var book: ClassBook
  @State private var name = defaults.string(forKey: ClassBook.nameKey) ?? ""
  @State private var asking = false
  // Agreed to for an older class, so nothing starts to record.
  @State private var again: (lecture: Lecture, writer: Writer)?
  @State private var open: UUID?
  @State private var side = "Notes"
  @State private var granola: Granola.Result?
  private var byGranola: Bool { Recorder.now == .granola }
  var body: some View {
    let l = book.all.first { $0.id == open } ?? book.now
    ScrollView {
      VStack(alignment: .leading, spacing: UI.gap) {
        if asking {
          ClassAgreement(book: book, hearing: again == nil ? book.hearing : .mac, writer: again?.writer ?? book.writer, records: again == nil) { yes in
            let old = again
            (asking, again) = (false, nil)
            guard yes else { return }
            if let old { book.rewrite(old.lecture, old.writer) } else { book.record(name) }
          }
        } else if let on = book.now { recording(on) } else { start }
        if let granola, book.now == nil { GranolaNote(result: granola) { self.granola = nil } }
        if !book.problem.isEmpty {
          HStack(alignment: .firstTextBaseline) {
            Text(book.problem).foregroundStyle(UI.warning).fixedSize(horizontal: false, vertical: true)
            Spacer()
            if book.problem.contains("Settings → Class") { Button("Settings") { host.openSettings("Class notes") } }
            if book.stuck { Button("Try again") { book.retry() } }
          }.tile()
        }
        if let l { detail(l) } else if book.all.isEmpty, !asking {
          EmptyNote(symbol: "waveform", text: "Press Record class when the lecture starts. Your notes appear " + (byGranola ? "in Granola." : "here.")).frame(height: 150).tile()
        }
        if open == nil, book.all.contains(where: { !$0.on }) {
          Text("Classes").font(UI.heading)
          ForEach(book.all.filter { !$0.on }) { row($0) }
        }
      }
    }.onAppear { book.look() }
  }
  private var start: some View {
    VStack(alignment: .leading, spacing: UI.gap) {
      HStack {
        Text("Record with").foregroundStyle(UI.dim)
        Segments(options: Recorder.allCases.map(\.rawValue), selection: Binding(get: { Recorder.now.rawValue }, set: { set(Recorder.key, $0); granola = nil })).frame(width: 180)
      }
      HStack {
        if byGranola { Text("Opens a new note in Granola, which records it.").foregroundStyle(UI.dim).frame(maxWidth: .infinity, alignment: .leading) } else {
          TextField("Class name", text: $name, prompt: hint("Class name, for example Biology"))
        }
        Button { press() } label: {
          Label("Record class", systemImage: "record.circle")
        }.buttonStyle(Press(.primary)).fixedSize()
      }
      if !byGranola { HStack(spacing: 6) {
        Dropdown("Who listens", Hearing.allCases.map { ($0.rawValue, $0.title) }, Binding(get: { book.hearing.rawValue }, set: { set(ClassBook.hearKey, $0) }))
        Dropdown("Who writes the notes", Writer.allCases.map { ($0.rawValue, "Notes: " + $0.title) }, Binding(get: { book.writer.rawValue }, set: { set(ClassBook.writeKey, $0) }))
      } }
      if !byGranola, let s = trouble { Text(s).font(UI.note).foregroundStyle(UI.warning).fixedSize(horizontal: false, vertical: true) }
    }.tile()
  }
  // Why the chosen ones wouldn't work, before the class and not after it.
  private var trouble: String? {
    if (book.hearing == .gemini || book.writer == .gemini) && !book.hasKey { return "Gemini needs your key first. Add it in Settings → Class notes. You can already record: the text comes once the key is there." }
    if book.hearing == .mac, let s = book.macTrouble { return s }
    return book.troubles[book.writer].map { $0 + " You can already record. Settings → Class notes shows how to sign in." }
  }
  private func set(_ key: String, _ v: String) {
    defaults.set(v, forKey: key)
    book.objectWillChange.send()
  }
  private func press() {
    granola = nil
    if byGranola {
      // Never both at once.
      guard book.now == nil else { return }
      Task { granola = await Granola.record() }
      return
    }
    if book.asks(book.hearing, book.writer).isEmpty { book.record(name) } else { asking = true }
    open = nil
  }
  private func recording(_ l: Lecture) -> some View {
    HStack(spacing: 12) {
      Circle().fill(l.state == .paused ? UI.dim : .red).frame(width: 12, height: 12)
      VStack(alignment: .leading, spacing: 2) {
        Text(l.course).font(UI.heading).lineLimit(1)
        Text((l.state == .paused ? "Paused" : "Recording") + " · " + formatTime(Int(l.seconds))).monospacedDigit().foregroundStyle(UI.dim)
      }
      Bar(value: Double(min(1, book.loud * 8))).frame(width: 70).opacity(l.state == .paused ? 0.3 : 1).accessibilityLabel("Microphone level")
      Spacer()
      Button(l.state == .paused ? "Go on" : "Pause") { book.pause() }
      Button("Done") { book.done(); open = l.id }.buttonStyle(Press(.primary))
    }.tile()
  }
  private func row(_ l: Lecture) -> some View {
    HStack {
      Button { open = l.id; side = l.notes.isEmpty ? "Transcript" : "Notes" } label: {
        VStack(alignment: .leading, spacing: 2) {
          Text(l.course).lineLimit(1)
          Text(l.started.formatted(date: .abbreviated, time: .shortened) + " · " + formatTime(Int(l.seconds)) + (l.state == .working ? " · in work" : ""))
            .font(UI.note).foregroundStyle(UI.dim)
        }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
      }.buttonStyle(.plain)
      icon("trash", "Move to the Trash", danger: true) { book.remove(l) }
    }.tile()
  }
  private func detail(_ l: Lecture) -> some View {
    VStack(alignment: .leading, spacing: UI.gap) {
      if !l.on {
        HStack {
          icon("chevron.left", "All classes") { open = nil }
          Text(l.course).font(UI.heading).lineLimit(1)
          Text(formatTime(Int(l.seconds))).font(UI.note).monospacedDigit().foregroundStyle(UI.dim)
          Spacer()
          Button("Copy") { copy(side == "Notes" && !l.notes.isEmpty ? l.notes : l.transcript); m.notify("Copied") }
          Button("Export") { export(l) }
          Menu {
            Button("Copy and open claude.ai") { copy(ClassBook.page(l)); openURL("https://claude.ai/new") }
            Divider()
            ForEach([Writer.gemini, .claude, .codex], id: \.self) { w in
              Button("Write the notes again with " + w.title) { if book.asks(.mac, w).isEmpty { book.rewrite(l, w) } else { (again, asking) = ((l, w), true) } }
            }.disabled(l.waiting > 0 || l.state == .working && !book.stuck)
            if l.waiting > 0 { Button("Get the text on this Mac instead, English only") { book.hearing(l, .mac) } }
          } label: { Image(systemName: "ellipsis") }.menuStyle(.button).menuIndicator(.hidden).fixedSize().accessibilityLabel("More")
        }
      }
      if l.state == .ready, l.sound, l.waiting == 0 {
        HStack {
          Text("Keep the recording?").foregroundStyle(UI.dim)
          Spacer()
          Button("Show it") { NSWorkspace.shared.activateFileViewerSelecting([book.sound(l)]) }
          Button("Delete the recording") { book.dropSound(l) }.buttonStyle(Press(.danger))
        }.font(UI.note)
      }
      if l.state == .working || !book.busy.isEmpty {
        HStack(spacing: 8) {
          if !book.busy.isEmpty { ProgressView().controlSize(.small) }
          Text(!book.busy.isEmpty ? book.busy : l.waiting > 0 ? "\(l.waiting) of \(l.pieces.count) parts wait for their text" : "The notes are waiting").foregroundStyle(UI.dim)
        }.font(UI.note)
      }
      Segments(options: ["Notes", "Transcript"], selection: $side).frame(width: 220)
      if side == "Notes" {
        if l.notes.isEmpty {
          Text(l.on ? (l.live && l.writer == .gemini ? "The first notes come after about six minutes." : "The notes come when you press Done.") : l.state == .working ? "Not there yet." : "There are no notes for this class. The transcript is beside them.").foregroundStyle(UI.dim)
        } else { NoteText(text: l.notes) }
      } else {
        Text(l.transcript.isEmpty ? (l.on && !l.live ? "The text comes when you press Done." : "Nothing yet.") : l.transcript).foregroundStyle(l.transcript.isEmpty ? UI.dim : .white)
          .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
      }
      ForEach(l.gaps, id: \.self) { Text($0).font(UI.note).foregroundStyle(UI.warning).fixedSize(horizontal: false, vertical: true) }
    }.tile()
  }
  private func export(_ l: Lecture) {
    let p = NSSavePanel()
    p.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText]
    p.nameFieldStringValue = l.course.replacingOccurrences(of: "/", with: "-") + " " + l.started.formatted(.iso8601.year().month().day()) + ".md"
    NSApp.activate(ignoringOtherApps: true)
    if p.runModal() == .OK, let u = p.url {
      do { try ClassBook.page(l).write(to: u, atomically: true, encoding: .utf8) } catch { m.notify("The file couldn't be written.") }
    }
  }
}
// The few things notes are made of. Nothing in them can be clicked.
struct NoteText: View {
  let text: String
  var body: some View {
    let lines = text.split(separator: "\n").map(String.init)
    VStack(alignment: .leading, spacing: 5) {
      ForEach(lines.indices, id: \.self) { n in
        let s = lines[n].trimmingCharacters(in: .whitespaces), deep = CGFloat(min(4, lines[n].prefix { $0 == " " }.count / 2))
        if s.hasPrefix("#") {
          Text(rich(s.drop { $0 == "#" || $0 == " " })).font(UI.heading).padding(.top, n == 0 ? 0 : 8)
        } else if s.hasPrefix("- ") || s.hasPrefix("* ") {
          HStack(alignment: .firstTextBaseline, spacing: 7) {
            Circle().fill(UI.dim).frame(width: 4, height: 4).alignmentGuide(.firstTextBaseline) { $0[.bottom] + 3 }
            Text(rich(s.dropFirst(2)))
          }.padding(.leading, deep * 14)
        } else { Text(rich(Substring(s))) }
      }
    }.frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
      .environment(\.openURL, OpenURLAction { _ in .discarded })
  }
  private func rich(_ s: Substring) -> AttributedString {
    (try? AttributedString(markdown: String(s), options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(String(s))
  }
}
// Once, before anything leaves the Mac.
struct ClassAgreement: View {
  @ObservedObject var book: ClassBook
  let hearing: Hearing, writer: Writer
  var records = true
  let done: (Bool) -> Void
  static func points(_ h: Hearing, _ w: Writer) -> [String] {
    var s = [String]()
    if h == .gemini {
      s = [
        "The sound of the class goes to Google's Gemini, under your own key.",
        "With a free key, Google may use it to improve its products, and people at Google may listen to it. Don't record anything private with one. With a paid key, Google says it doesn't use it for that.",
        "A paid key costs very roughly $0.35 for an hour of class, or $0.60 with notes during class. A free key costs nothing but has a daily limit.",
        "Google asks that you are 18 or older.",
      ]
    } else { s = ["The sound stays on this Mac. It becomes text here, in English only."] }
    switch w {
    case .gemini where h == .mac: s.append("Only the text goes to Google's Gemini, under your own key. With a free key, Google may use it to improve its products.")
    case .claude, .codex: s.append("The text goes to \(w.title) under your own account and counts toward its limits." + (w == .claude ? " Each class name gets one conversation there." : ""))
    case .none: s.append("Nobody writes notes. You get the transcript.")
    default: break
    }
    return s + ["Check that your teacher and your school allow recording."]
  }
  var body: some View {
    VStack(alignment: .leading, spacing: UI.gap) {
      Text(records ? "Before your first class" : "Before \(writer.title) writes").font(UI.heading)
      ForEach(records ? Self.points(hearing, writer) : Array(Self.points(hearing, writer).dropFirst().dropLast()), id: \.self) { s in
        HStack(alignment: .firstTextBaseline, spacing: 8) {
          Circle().fill(UI.dim).frame(width: 4, height: 4).alignmentGuide(.firstTextBaseline) { $0[.bottom] + 3 }
          Text(s).fixedSize(horizontal: false, vertical: true)
        }
      }
      HStack {
        Button("Not now") { done(false) }
        Spacer()
        Button(records ? "Agree and record" : "Agree") { book.agree(book.asks(hearing, writer)); done(true) }.buttonStyle(Press(.primary))
      }
    }.tile()
  }
}
struct ClassSettings: View {
  @ObservedObject var book: ClassBook
  @State private var key = ""
  @State private var failed = false
  private func pick(_ key: String, _ now: String) -> Binding<String> {
    Binding(get: { now }, set: { defaults.set($0, forKey: key); book.objectWillChange.send() })
  }
  var body: some View {
    entry("Record with") { Dropdown("Record with", Recorder.allCases.map { ($0.rawValue, $0.rawValue) }, pick(Recorder.key, Recorder.now.rawValue)) }
    note("With Granola, Record class opens a new note there. You stop it in Granola, and its notes stay there. The choices below are for Orbit.")
    entry("Who listens") { Dropdown("Who listens", Hearing.allCases.map { ($0.rawValue, $0.title) }, pick(ClassBook.hearKey, book.hearing.rawValue)) }
    entry("Who writes the notes") { Dropdown("Who writes the notes", Writer.allCases.map { ($0.rawValue, $0.title) }, pick(ClassBook.writeKey, book.writer.rawValue)) }
    entry("Text and notes") { Dropdown("Text and notes", [ClassBook.during, ClassBook.after], pick(ClassBook.liveKey, book.live ? ClassBook.during : ClassBook.after)) }
    entry("Notes in") { Dropdown("Notes in", ClassWords.languages, pick(ClassBook.languageKey, defaults.string(forKey: ClassBook.languageKey) ?? "English")) }
    note("During class, Gemini gets a part about every three minutes. Only at the end needs the fewest requests, which suits a free key.")
    if book.hasKey {
      HStack {
        Text("Your Gemini key is in your Keychain")
        Spacer()
        Button("Remove key") { book.forgetKey() }.buttonStyle(Press(.danger))
      }
    } else {
      HStack {
        SecureField("Gemini key", text: $key, prompt: hint("Paste your Gemini key")).textFieldStyle(FieldStyle())
        Button("Save key") {
          failed = !book.keep(key)
          if !failed { key = "" }
        }.buttonStyle(Press(.primary)).disabled(key.isEmpty)
      }
      Button("Get a key at Google AI Studio") { openURL("https://aistudio.google.com/apikey") }
      note("Sign in there, choose Create API key and copy it. Orbit keeps it in your Keychain and sends it only to Google.")
    }
    if failed { Text("That doesn't look like a key, or the Keychain didn't take it.").font(UI.note).foregroundStyle(UI.danger) }
    ForEach([Writer.claude, .codex], id: \.self) { w in
      HStack {
        Text(w.title)
        Spacer()
        Text(book.troubles[w] ?? "Ready").font(UI.note).foregroundStyle(UI.dim).multilineTextAlignment(.trailing)
        if book.troubles[w] != nil, let c = ClassTool.signIn(w) { Button("Copy sign-in command") { copy(c); host.m.notify("Copied. Paste it into Terminal and press Return.") } }
      }
    }
    if !(defaults.stringArray(forKey: ClassBook.agreedKey) ?? []).isEmpty { Button("Take back what I agreed to") { book.withdraw() } }
    note("Closing the lid puts the Mac to sleep, and then nothing is recorded. Orbit goes on when you open it and notes the gap. A chat on claude.ai can't be linked. In a class, ⋯ → Copy and open claude.ai is the way there.")
    Color.clear.frame(height: 0).onAppear { book.look() }
  }
  private func note(_ s: String) -> some View {
    Text(s).font(UI.note).foregroundStyle(UI.dim).fixedSize(horizontal: false, vertical: true)
  }
}

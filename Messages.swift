import EventKit
import SwiftUI

// Everything Orbit has to say goes through here once, and the character says it.
struct Message: Identifiable, Equatable {
  enum Kind { case note, claude, needs, task, event, timer, reminder }
  let id = UUID()
  var kind: Kind
  var text: String
  // Said instead while details are hidden.
  var short: String
  // The tool a click opens. Empty for plain notes.
  var page = ""
  var app = ""
  var session = ""
  // Whose page a click opens.
  var ai: AITool?
  var day: Date?
  var at = Date()
  // Which task it was, for the list on Home. The character only says that it is done.
  var detail = ""
  // A permission request, which also shows while a video fills the screen.
  var asks = false
  var urgent: Bool { asks || kind == .timer }
  // Several that came together.
  var parts = [Message]()
  // Worth keeping when nobody saw it.
  var kept: Bool { kind != .note }
  var seconds: Double { [.needs, .reminder].contains(kind) ? 20 : kind == .note ? 5 : 8 }
}

// Kept in memory only, and gone when Orbit quits.
final class Messages: ObservableObject {
  @Published private(set) var current: Message?
  // Shown today without a click. Listed on Home.
  @Published private(set) var missed = [Message]()
  private(set) var queue = [Message]()
  private var shown = 0.0
  static let most = 50

  func post(_ m: Message) {
    // The same short note again only stays a little longer.
    if m.kind == .note, let c = current, c.kind == .note, c.text == m.text {
      shown = 0
      return
    }
    if queue.count >= Self.most {
      if m.kept { miss(m) }
      return
    }
    if m.urgent { objectWillChange.send() }
    queue.append(m)
  }
  // A video fills the screen: what is being told goes back in line, unless it can't wait.
  func hold() {
    guard let c = current, !c.urgent else { return }
    current = nil
    var back = c.parts.isEmpty ? [c] : c.parts
    // It gets a new phrase when its turn comes.
    if c.parts.isEmpty, c.kind == .claude, !c.detail.isEmpty { back[0].text = c.detail }
    queue.insert(contentsOf: back, at: 0)
  }
  func note(_ text: String) { post(Message(kind: .note, text: text, short: text)) }
  // What needs an answer comes first. More than three others become one.
  func next(urgent: Bool = false) {
    guard current == nil, !queue.isEmpty else { return }
    shown = 0
    if urgent {
      if let i = queue.firstIndex(where: \.asks) ?? queue.firstIndex(where: \.urgent) { current = queue.remove(at: i) }
      return
    }
    if let i = queue.firstIndex(where: { $0.kind == .needs }) {
      current = queue.remove(at: i)
      return
    }
    let done = queue.filter { $0.kind == .claude }
    if done.count > 1 {
      queue.removeAll { $0.kind == .claude }
      let text = Phrases.several(done.count), one = Set(done.map(\.ai)).count == 1
      current = Message(kind: .claude, text: text, short: text, page: "Claude", ai: one ? done[0].ai : nil, parts: done)
      return
    }
    let kept = queue.filter(\.kept)
    if kept.count > 3 {
      queue.removeAll(where: \.kept)
      let lines = kept.prefix(3).map(\.text) + (kept.count > 3 ? ["and \(kept.count - 3) more"] : [])
      current = Message(
        kind: .task, text: "\(kept.count) things happened\n" + lines.joined(separator: "\n"),
        short: "\(kept.count) things happened", page: "Home", parts: kept)
    } else {
      var m = queue.removeFirst()
      if m.kind == .claude {
        m.detail = m.text
        m.text = Phrases.next()
        m.short = m.text
      }
      current = m
    }
  }
  // Counts only the time it can really be seen.
  func seen(_ dt: Double) {
    guard let c = current else { return }
    shown += dt
    if shown >= c.seconds {
      if c.kept { (c.parts.isEmpty ? [c] : c.parts).forEach(miss) }
      current = nil
    }
  }
  func close() { current = nil }
  private func miss(_ m: Message) {
    tidy()
    missed.insert(m, at: 0)
    missed = Array(missed.prefix(Self.most))
  }
  func forget(_ id: UUID? = nil) { missed.removeAll { id == nil || $0.id == id } }
  // Yesterday's are gone.
  func tidy(_ now: Date = Date()) {
    if missed.contains(where: { !Calendar.current.isDate($0.at, inSameDayAs: now) }) {
      missed.removeAll { !Calendar.current.isDate($0.at, inSameDayAs: now) }
    }
  }
  // Claude moved on, so there is nothing left to answer.
  func settle(_ session: String) {
    queue.removeAll { $0.kind == .needs && $0.session == session }
    if let c = current, c.kind == .needs, c.session == session { current = nil }
    if missed.contains(where: { $0.kind == .needs && $0.session == session }) {
      missed.removeAll { $0.kind == .needs && $0.session == session }
    }
  }
}
extension Host {
  // Opens what a message is about. Never answers anything.
  func open(_ message: Message) {
    if message.kind == .needs, appName(message.app) != nil,
      let app = NSRunningApplication.runningApplications(withBundleIdentifier: message.app).first
    {
      app.activate()
      return
    }
    guard !message.page.isEmpty else { return }
    if let d = message.day { m.day = d }
    if let ai = message.ai, ai != AITool(m) { m.use(ai) }
    m.choose(message.page)
    show(true, true)
  }
}

// Tasks and events whose time has come.
extension Model {
  static let checkedKey = "Due checked"
  // Covers the time Orbit was closed or the Mac slept, up to a day back. Nothing is told twice.
  func checkDue(_ now: Date = Date()) {
    messages.tidy(now)
    let saved = defaults.object(forKey: Self.checkedKey) as? Date
    guard let last = dueSince ?? saved, last <= now else {
      // The very first time, or the clock was set back.
      dueSince = now
      defaults.set(now, forKey: Self.checkedKey)
      return
    }
    let from = max(last, now.addingTimeInterval(-86400))
    dueSince = now
    let tasks = items.filter { $0.kind == "Today" && !$0.done && $0.date > from && $0.date <= now }
      .sorted { $0.date < $1.date }
    let events = upcoming.filter { e in
      e.start > from && e.start <= now
        // A task that was scheduled as an event is only told once.
        && !tasks.contains { $0.title == e.title && abs($0.date.timeIntervalSince(e.start)) < 60 }
    }
    // Also those from days when Orbit was closed.
    let mine = items.filter { $0.kind == Remind.kind && !$0.done }.compactMap { i -> (Item, Date)? in
      guard let d = Remind.times(i, from: last.addingTimeInterval(0.001), to: now.addingTimeInterval(0.001)).last, d > last else { return nil }
      return (i, d)
    }.sorted { $0.1 < $1.1 }
    func late(_ d: Date) -> Bool { now.timeIntervalSince(d) > 300 }
    func time(_ d: Date) -> String { clockText(d, flag("12-hour")) }
    for t in tasks {
      let title = oneLine(t.title)
      messages.post(
        Message(
          kind: .task, text: late(t.date) ? "Was due at \(time(t.date)): \(title)" : "It's time: \(title)",
          short: late(t.date) ? "A task was due at \(time(t.date))" : "A task is due", page: "Today", at: now))
    }
    for e in events {
      let title = oneLine(e.title)
      messages.post(
        Message(
          kind: .event, text: late(e.start) ? "Started at \(time(e.start)): \(title)" : "Starting now: \(title)",
          short: late(e.start) ? "An event started at \(time(e.start))" : "An event is starting",
          page: "Calendar", day: e.start, at: now))
    }
    for (i, d) in mine {
      let when = Calendar.current.isDate(d, inSameDayAs: now) ? time(d) : d.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)) + ", " + time(d)
      messages.post(
        Message(
          kind: .reminder, text: (late(d) ? "Reminder from \(when): " : "Reminder: ") + oneLine(i.title), short: "You have a reminder",
          page: "Calendar", day: d, at: now))
    }
    finishEnded(since: last, now)
    if !tasks.isEmpty || !events.isEmpty || !mine.isEmpty || saved == nil || now.timeIntervalSince(saved!) >= 60 {
      defaults.set(now, forKey: Self.checkedKey)
    }
  }
}

// The bubble under the character. Only the bubble itself takes clicks.
struct Bubble: View {
  static let tail: CGFloat = 6
  static let most: CGFloat = 264
  let message: Message
  let hidden: Bool
  // Where the tail points, from the left. nil without a character.
  let at: CGFloat?
  let open: () -> Void
  let close: () -> Void
  var body: some View {
      HStack(alignment: .top, spacing: 4) {
        Button(action: open) {
          Text(verbatim: hidden ? message.short : message.text).font(.system(size: 12.5, weight: .medium))
            .foregroundStyle(.white).lineLimit(5).multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(minWidth: 60, minHeight: 20, alignment: .leading).contentShape(Rectangle())
        }.buttonStyle(.plain).help(message.page.isEmpty ? "" : "Open \(message.page)")
        Button(action: close) {
          Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).frame(width: 20, height: 20)
        }.buttonStyle(Press(.icon)).help("Close").accessibilityLabel("Close")
      }.padding(.leading, 12).padding(.trailing, 7).padding(.vertical, 7)
    .padding(.top, at == nil ? 0 : Self.tail)
    .background { Shape(tail: at).fill(.black) }
    .overlay { Shape(tail: at).stroke(Color.white.opacity(0.22), lineWidth: 1).padding(0.5) }
    .preferredColorScheme(.dark).focusEffectDisabled()
  }
  struct Shape: SwiftUI.Shape {
    let tail: CGFloat?
    func path(in r: CGRect) -> Path {
      let h: CGFloat = tail == nil ? 0 : Bubble.tail
      let box = CGRect(x: r.minX, y: r.minY + h, width: r.width, height: r.height - h)
      let c = min(12, box.height / 2)
      var p = Path()
      p.move(to: CGPoint(x: box.minX + c, y: box.minY))
      if let t = tail {
        p.addLine(to: CGPoint(x: t - h, y: box.minY))
        p.addLine(to: CGPoint(x: t, y: r.minY))
        p.addLine(to: CGPoint(x: t + h, y: box.minY))
      }
      p.addArc(tangent1End: CGPoint(x: box.maxX, y: box.minY), tangent2End: CGPoint(x: box.maxX, y: box.maxY), radius: c)
      p.addArc(tangent1End: CGPoint(x: box.maxX, y: box.maxY), tangent2End: CGPoint(x: box.minX, y: box.maxY), radius: c)
      p.addArc(tangent1End: CGPoint(x: box.minX, y: box.maxY), tangent2End: CGPoint(x: box.minX, y: box.minY), radius: c)
      p.addArc(tangent1End: CGPoint(x: box.minX, y: box.minY), tangent2End: CGPoint(x: box.maxX, y: box.minY), radius: c)
      p.closeSubpath()
      return p
    }
  }
}
final class BubbleKeeper {
  // Works with the first click, without its window ever becoming the active one.
  final class Hosting: NSHostingView<Bubble> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  }
  private(set) var window: PipKeeper.Window?
  private var view: Hosting?
  private var shown: (id: UUID, hidden: Bool, tail: CGFloat?)?
  private var size = CGSize.zero
  // Below this point, inside this part of the screen.
  func show(_ m: Message, hidden: Bool, x: CGFloat, top: CGFloat, tail: Bool, in screen: NSRect) {
    if window == nil {
      let w = PipKeeper.Window.make(clicks: true)
      // In front of the closed island and of Home.
      w.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.statusWindow)) + 3)
      window = w
    }
    guard let window else { return }
    let view: (CGFloat?) -> Bubble = { at in
      Bubble(
        message: m, hidden: hidden, at: at,
        open: {
          host.m.messages.close()
          host.open(m)
        }, close: { host.m.messages.close() })
    }
    if shown?.id != m.id || shown?.hidden != hidden {
      let probe = NSHostingController(rootView: view(tail ? 20 : nil))
      size = probe.sizeThatFits(in: CGSize(width: Bubble.most, height: 400))
      size = CGSize(width: size.width.rounded(.up), height: size.height.rounded(.up))
    }
    let left = min(screen.maxX - size.width - 8, max(screen.minX + 8, x - size.width / 2)).rounded()
    let at = tail ? min(size.width - 20, max(20, x - left)).rounded() : nil
    if shown == nil || shown! != (m.id, hidden, at) {
      shown = (m.id, hidden, at)
      if let v = self.view { v.rootView = view(at) } else {
        let v = Hosting(rootView: view(at))
        v.sizingOptions = []
        window.contentView = v
        self.view = v
      }
    }
    let frame = NSRect(x: left, y: (top - size.height).rounded(), width: size.width, height: size.height)
    if window.frame != frame { window.setFrame(frame, display: true) }
    if !window.isVisible { window.orderFrontRegardless() }
  }
  func hide() {
    guard shown != nil else { return }
    shown = nil
    window?.orderOut(nil)
  }
}

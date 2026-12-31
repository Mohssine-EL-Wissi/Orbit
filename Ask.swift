import SwiftUI

// An AI's question, asked by the character: a card under him with the exact command or file. Only a
// real click on it answers, and it never takes the keyboard. Without him the island asks instead.
struct AskCard: View {
  static let width: CGFloat = 360
  static let low: CGFloat = 112, high: CGFloat = 400
  @ObservedObject var claude: ClaudeStore
  let request: ClaudeRequest
  // How much of the text shows, and how much there is.
  let text: CGFloat
  let needed: CGFloat
  let tall: Bool
  let covered: Bool
  let at: CGFloat?
  let grow: () -> Void
  let uncover: () -> Void
  // Only measured, never shown, so it starts no wait of its own.
  var measured = false
  @State private var ready = false
  var body: some View {
    let r = request
    VStack(alignment: .leading, spacing: 9) {
      HStack(alignment: .top, spacing: 8) {
        VStack(alignment: .leading, spacing: 2) {
          Text(verbatim: r.title).font(.system(size: 14, weight: .semibold))
          Text(verbatim: r.whose).font(.system(size: 11)).foregroundStyle(UI.dim).lineLimit(1).help(Text(verbatim: r.folder))
        }
        Spacer(minLength: 0)
        if claude.requests.count > 1 {
          Text("1 of \(claude.requests.count)").font(.system(size: 11, weight: .semibold)).monospacedDigit().padding(.horizontal, 8)
            .frame(height: 20).background(UI.fill, in: Capsule())
        }
      }
      HStack {
        Text(verbatim: r.tool).font(.system(size: 12.5, weight: .semibold)).lineLimit(2)
        Spacer(minLength: 4)
        if !covered, needed > text {
          if tall { Text("Scroll to read all").font(UI.note).foregroundStyle(UI.warning).fixedSize() } else {
            Button(action: grow) { Text("Show all, \(r.lines) lines").foregroundStyle(UI.warning) }.buttonStyle(Press(.link)).font(UI.note).fixedSize()
          }
        }
      }
      if covered {
        Button("Show what it wants to do", action: uncover).buttonStyle(Press(.secondary)).frame(maxWidth: .infinity)
      } else {
        PlainText(parts: r.parts).frame(height: text).background(UI.field, in: RoundedRectangle(cornerRadius: UI.small))
          .clipShape(RoundedRectangle(cornerRadius: UI.small))
      }
      HStack(spacing: UI.gap) {
        Button("Answer in " + r.ai.rawValue) { r.later(claude) }.buttonStyle(Press(.link)).font(UI.note).fixedSize()
          .help("Orbit gives no answer, and \(r.ai.rawValue) asks you itself.")
        Spacer(minLength: 0)
        RealClick("Deny", primary: false, ready: ready) { claude.answer(r.id, allow: false) }
        // Nobody allows what they haven't been shown.
        RealClick("Allow once", primary: true, ready: ready && !covered) { claude.answer(r.id, allow: true) }
      }
    }.padding(12).padding(.top, at == nil ? 0 : Bubble.tail).frame(width: Self.width).foregroundStyle(.white)
      .background { Bubble.Shape(tail: at).fill(.black) }
      .overlay { Bubble.Shape(tail: at).stroke(Color.white.opacity(0.22), lineWidth: 1).padding(0.5) }
      .preferredColorScheme(.dark).focusEffectDisabled()
      .modifier(Claim(claude: claude, id: r.id, ready: $ready, off: measured)).id(r.id)
  }
}
extension ClaudeRequest {
  // Project, app and helper.
  var whose: String {
    [project, appName(app) ?? "", agent.isEmpty ? "" : "helper: " + agent].filter { !$0.isEmpty }.joined(separator: " · ")
  }
  func later(_ claude: ClaudeStore) {
    claude.dismiss()
    if appName(app) != nil { NSRunningApplication.runningApplications(withBundleIdentifier: app).first?.activate() }
  }
}
// The buttons count only a moment after this card first showed this request. While one card replaces
// another, the newer one keeps its claim.
struct Claim: ViewModifier {
  let claude: ClaudeStore
  let id: UUID
  @Binding var ready: Bool
  var off = false
  @State private var me = UUID()
  func body(content: Content) -> some View {
    content.onDisappear { if claude.holder == me { claude.shown = nil } }
      .task(id: id) {
        guard !off else { return }
        ready = false
        claude.holder = me
        claude.shown = (id, Date())
        try? await Task.sleep(for: .seconds(ClaudeStore.pause))
        if !Task.isCancelled { ready = true }
      }
  }
}

final class AskKeeper {
  final class Hosting: NSHostingView<AskCard> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  }
  private struct State: Equatable { var id: UUID, count: Int, tail: CGFloat?, tall: Bool, covered: Bool }
  private(set) var window: PipKeeper.Window?
  private(set) var view: Hosting?
  private var shown: State?
  private var size = CGSize.zero
  // The ones made tall, or uncovered while details are hidden.
  private var tall: UUID?, open: UUID?
  var visible: Bool { shown != nil }

  static func height(_ parts: [ClaudeRequest.Part]) -> CGFloat {
    // The insets and the scroller take the rest.
    let box = PlainText.build(parts).boundingRect(with: NSSize(width: AskCard.width - 24 - 12 - 10 - 17, height: 1e6), options: [.usesLineFragmentOrigin, .usesFontLeading])
    return box.height.rounded(.up) + 16
  }
  func show(_ r: ClaudeRequest, _ claude: ClaudeStore, hidden: Bool, x: CGFloat, top: CGFloat, in screen: NSRect) {
    let window = window ?? {
      let w = PipKeeper.Window.make(clicks: true)
      w.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.statusWindow)) + 3)
      self.window = w
      return w
    }()
    let left = min(screen.maxX - AskCard.width - 8, max(screen.minX + 8, x - AskCard.width / 2)).rounded()
    let new = State(
      id: r.id, count: claude.requests.count, tail: min(AskCard.width - 20, max(20, x - left)).rounded(), tall: tall == r.id, covered: hidden && open != r.id)
    if shown != new {
      let needed = Self.height(r.parts), room = min(AskCard.high, screen.height - 260)
      let card = AskCard(
        claude: claude, request: r, text: min(needed, new.tall ? room : AskCard.low), needed: needed, tall: new.tall, covered: new.covered, at: new.tail,
        grow: { [weak self] in self?.tall = r.id; host.pip.poke(0.001) }, uncover: { [weak self] in self?.open = r.id; host.pip.poke(0.001) })
      var probe = card
      probe.measured = true
      size = NSHostingController(rootView: probe).sizeThatFits(in: CGSize(width: AskCard.width, height: 900))
      size.height = size.height.rounded(.up)
      if let view { view.rootView = card } else {
        let v = Hosting(rootView: card)
        v.sizingOptions = []
        window.contentView = v
        view = v
      }
      shown = new
    }
    let frame = NSRect(x: left, y: (top - size.height).rounded(), width: AskCard.width, height: size.height)
    if window.frame != frame { window.setFrame(frame, display: true) }
    if !window.isVisible { window.orderFrontRegardless() }
    window.keep()
  }
  func hide() {
    guard shown != nil else { return }
    shown = nil
    window?.orderOut(nil)
    // The next one starts its wait anew.
    window?.contentView = nil
    view = nil
  }
}

extension PipKeeper {
  // He is there, free, and can be seen. Otherwise the island asks, as before.
  var canAsk: Bool {
    host.m.flag("Pip") && input.on && visible && away == false && trip == nil && !dark && !host.cinema.closed && !hands.busy && !host.m.expanded
  }
  func ask() -> Bool {
    guard canAsk else { return false }
    if !asking {
      asking = true
      asked = 0
      poke(0.001)
    }
    return true
  }
  func answered() {
    asking = false
    card.hide()
  }
  // True while the bubble belongs to a request.
  func question(_ dt: Double) -> Bool {
    guard asking else { return false }
    guard let r = host.m.claude.current else {
      answered()
      return false
    }
    asked += dt
    let there = brain.x != nil && ![.gone, .fadeOut].contains(brain.act)
    // He can't be seen, found no room, or takes too long to get there.
    guard canAsk, card.visible || asked < (there ? 6 : 2.5) else {
      answered()
      host.showRequests(island: true)
      return false
    }
    if there, brain.speaking, let x = brain.x, let screen = stage {
      card.show(r, host.m.claude, hidden: host.m.flag("Hide details"), x: x, top: screen.frame.maxY - top - 2, in: screen.frame)
    } else if card.visible, !there {
      answered()
      host.showRequests(island: true)
      return false
    }
    return true
  }
}

import EventKit
import SwiftUI

struct ToolGroup {
  let title: String
  let tools: [String]
}
let toolGroups = [
  ToolGroup(title: "", tools: ["Home", "Claude"]),
  ToolGroup(title: "Plan", tools: ["Today", "Calendar", "Notes", "Timers", "Trackers"]),
  ToolGroup(title: "Files & text", tools: ["Tray", "Files", "Clipboard", "Snippets"]),
  ToolGroup(title: "Tools", tools: ["Apps", "Shortcuts"]),
  ToolGroup(title: "Music & Mac", tools: ["Music", "Mirror", "System"]),
  ToolGroup(title: "", tools: ["Settings"]),
]
func symbol(_ tool: String) -> String {
  tabs.firstIndex(of: tool).map { icons[$0] } ?? "questionmark"
}
extension Model {
  // Orbit's window code runs on the main thread, where the Spotify account lives.
  var picking: Bool { MainActor.assumeIsolated { spotify.track != nil } }
  var pickerBusy: Bool { MainActor.assumeIsolated { spotify.busy } }
  func openPicker() {
    MainActor.assumeIsolated {
      spotify.open(SpotifyTrack(uri: trackURI, title: track, artist: artist))
    }
  }
  // Runs at most every few minutes, however often the island opens.
  func syncSpotify() {
    guard flag("Music enabled"), str("Player") == "Spotify" else { return }
    MainActor.assumeIsolated {
      _ = Task {
        await spotify.sync()
        await spotify.checkLiked(trackURI)
      }
    }
  }
  func closePicker() { MainActor.assumeIsolated { spotify.close() } }
  // Home and Settings can't be hidden. The open tool stays listed even when hidden.
  func listed(_ tool: String) -> Bool {
    ["Home", "Settings", tab].contains(tool)
      || (!flag("Hidden" + tool) && !(tool == "Clipboard" && flag("Combine with snippets")))
  }
  var sidebar: [String] { toolGroups.flatMap { $0.tools }.filter(listed) }
  func step(_ by: Int) {
    let all = sidebar
    guard let i = all.firstIndex(of: tab) else { return }
    choose(all[min(all.count - 1, max(0, i + by))])
  }
}
extension Model {
  static let bar = "Sidebar width"
  // The page keeps enough room for the week view, whatever the window's width.
  static func bar(_ wanted: CGFloat, window: CGFloat) -> CGFloat {
    let most = max(UI.named, min(260, window - 2 * 14 - 25 - 440))
    if wanted < (UI.icons + UI.named) / 2 { return UI.icons }
    return min(most, max(UI.named, wanted)).rounded()
  }
  var pageWidth: CGFloat { full ? host.screen.frame.width : CGFloat(num("Width")) }
  var barWidth: CGFloat { Self.bar(dragging ?? CGFloat(num(Self.bar)), window: pageWidth) }
  var narrow: Bool { barWidth == UI.icons }
  func setBar(_ w: CGFloat) {
    defaults.set(Int(Self.bar(w, window: pageWidth)), forKey: Self.bar)
    keyRevision += 1
  }
  func endDrag() {
    guard let w = dragging else { return }
    dragging = nil
    setBar(w)
  }
}
// The line between the bar and the page. Easier to grab than it looks.
struct SidebarEdge: View {
  @EnvironmentObject var m: Model
  @State private var hover = false
  @State private var from: CGFloat?
  static let grab: CGFloat = 25
  var body: some View {
    let on = hover || m.dragging != nil
    Rectangle().fill(on ? UI.ring : UI.line).frame(width: on ? 2 : 1).frame(width: Self.grab)
      .contentShape(Rectangle().inset(by: 6)).pointerStyle(.columnResize).onHover { hover = $0 }
      .gesture(
        DragGesture(minimumDistance: 1, coordinateSpace: .global).onChanged { v in
          if from == nil { from = m.barWidth }
          m.dragging = from! + v.translation.width
        }.onEnded { _ in
          from = nil
          m.endDrag()
        }
      )
      .simultaneousGesture(TapGesture(count: 2).onEnded { withAnimation(UI.quick) { m.setBar(UI.sidebar) } })
      .animation(UI.quick, value: on).help("Drag to change the width. Double-click to reset.")
      .accessibilityElement().accessibilityLabel("Width of the bar").accessibilityValue("\(Int(m.barWidth))")
      .accessibilityAdjustableAction { d in m.setBar(m.barWidth + (d == .increment ? 14 : m.barWidth <= UI.named ? -60 : -14) + (d == .increment && m.narrow ? 60 : 0)) }
  }
}
// The same in Settings, for the keyboard.
struct SidebarWidth: View {
  @EnvironmentObject var m: Model
  var body: some View {
    let most = Model.bar(1000, window: m.pageWidth)
    HStack(spacing: 10) {
      Text("Left bar")
      Spacer(minLength: UI.gap)
      Slider(value: Binding(get: { m.barWidth }, set: { m.setBar($0) }), in: UI.icons...most)
        .frame(maxWidth: 170).accessibilityLabel("Width of the left bar")
      Button("Icons only") { m.setBar(UI.icons) }
      Button("Default") { m.setBar(UI.sidebar) }
    }
  }
}
struct Sidebar: View {
  @EnvironmentObject var m: Model
  @FocusState private var focused: Bool
  var body: some View {
    let narrow = m.narrow
    VStack(spacing: UI.gap) {
      ScrollViewReader { scroll in
        ScrollView(showsIndicators: false) {
          VStack(alignment: .leading, spacing: 1) {
            ForEach(toolGroups.dropLast().indices, id: \.self) { g in
              let tools = toolGroups[g].tools.filter(m.listed)
              if !tools.isEmpty {
                if !toolGroups[g].title.isEmpty {
                  if narrow {
                    Rectangle().fill(UI.line).frame(height: 1).padding(.horizontal, 10).padding(.vertical, 5).accessibilityHidden(true)
                  } else {
                    Text(toolGroups[g].title).font(.system(size: 11, weight: .semibold)).lineLimit(1)
                      .foregroundStyle(UI.dim).padding(.leading, UI.gap).padding(.top, 10)
                      .padding(.bottom, 2).accessibilityAddTraits(.isHeader)
                  }
                }
                ForEach(tools, id: \.self) { row($0) }
              }
            }
          }.padding(.bottom, UI.gap)
        }.onChange(of: m.tab) { _, t in scroll.scrollTo(t) }
          .onAppear { scroll.scrollTo(m.tab) }
      }
      Divider().overlay(UI.line)
      row("Settings").keyboardShortcut(",", modifiers: .command)
    }
    .frame(width: m.barWidth)
    .focusable().focused($focused).focusEffectDisabled()
    .onMoveCommand { d in
      if d == .down { m.step(1) }
      if d == .up { m.step(-1) }
    }
  }
  func row(_ t: String) -> some View {
    let on = m.tab == t, narrow = m.narrow
    return Button {
      m.choose(t)
      focused = true
    } label: {
      HStack(spacing: UI.gap) {
        Image(systemName: symbol(t)).font(.system(size: narrow ? 14 : 12)).frame(width: 18)
        if !narrow {
          Text(m.title(t)).font(.system(size: 13)).lineLimit(1)
          Spacer(minLength: 0)
        }
      }.padding(.horizontal, UI.gap).frame(maxWidth: .infinity).frame(height: 26)
    }.buttonStyle(Press(.row(selected: on), ring: false)).id(t).help(narrow ? m.title(t) : "").accessibilityLabel(m.title(t))
      .accessibilityAddTraits(on ? .isSelected : [])
  }
}
struct Overview: View {
  @EnvironmentObject var m: Model
  @State private var title = ""
  static let quick = ["Claude", "Tray", "Clipboard", "Notes", "Timers"]
  // Cards show three rows and grow with the window.
  static let card: CGFloat = 182
  static func rows(_ height: CGFloat) -> Int { 3 + max(0, Int((height - card) / 30)) }
  var body: some View {
    GeometryReader { g in page(max(Self.card, g.size.height - 152)) }
  }
  func page(_ card: CGFloat) -> some View {
    ScrollView(showsIndicators: false) {
      VStack(alignment: .leading, spacing: UI.pad) {
        music
        MissedList(messages: m.messages)
        HStack(alignment: .top, spacing: UI.pad) {
          tasks(Self.rows(card))
          agenda(Self.rows(card) + 1)
        }.frame(height: card)
        HStack(spacing: UI.gap) {
          ForEach(Self.quick.filter { !m.flag("Hidden" + $0) }, id: \.self) { t in
            Button {
              m.choose(t)
            } label: {
              VStack(spacing: 5) {
                Image(systemName: symbol(t)).font(.system(size: 15)).frame(height: 18)
                Group { if t == "Claude" { ClaudeLabel(claude: m.claude) } else { Text(t) } }.font(UI.note).lineLimit(1).minimumScaleFactor(0.85)
              }.frame(maxWidth: .infinity).frame(height: 52)
            }.buttonStyle(Press(.card))
          }
        }
      }.padding(.bottom, UI.gap)
    }
  }
  func header(_ name: String, _ tab: String) -> some View {
    Button {
      m.choose(tab)
    } label: {
      HStack(spacing: 4) {
        Text(name).font(UI.heading).foregroundStyle(.white)
        Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold))
        Spacer(minLength: 0)
      }
    }.buttonStyle(Press(.link)).help("Open \(tab)")
  }
  var music: some View {
    let on = m.flag("Music enabled") && !m.track.isEmpty && !m.track.hasPrefix("Open ")
      && !m.track.hasPrefix("Allow ")
    return HStack(spacing: UI.pad) {
      Button {
        m.choose("Music")
      } label: {
        HStack(spacing: UI.pad) {
          Group {
            if on, let art = m.art {
              Image(nsImage: art).resizable().scaledToFill()
            } else {
              UI.field.overlay {
                Image(systemName: "music.note").foregroundStyle(UI.dim)
              }
            }
          }.frame(width: 44, height: 44).clipShape(RoundedRectangle(cornerRadius: UI.small))
          VStack(alignment: .leading, spacing: 2) {
            Text(on ? m.track : "Nothing playing").font(UI.heading)
              .lineLimit(1)
            Text(on ? m.artist : m.flag("Music enabled") ? "Start a song in \(m.str("Player") == "Browser" ? "your browser" : m.str("Player"))" : "Music is off")
              .font(.system(size: 12)).foregroundStyle(UI.dim).lineLimit(1)
          }
          Spacer(minLength: 0)
        }.contentShape(Rectangle())
      }.buttonStyle(.plain).help("Open Music")
      if on {
        icon("backward.fill", "Previous track") { host.readMusic("previous track") }
        icon(m.playing ? "pause.fill" : "play.fill", m.playing ? "Pause" : "Play") {
          host.readMusic("playpause")
        }
        icon("forward.fill", "Next track") { host.readMusic("next track") }
      }
    }.tile()
  }
  func tasks(_ rows: Int) -> some View {
    let open = m.items.filter { $0.kind == "Today" && !$0.done }.sorted { $0.date < $1.date }
    return VStack(alignment: .leading, spacing: UI.gap) {
      header(open.isEmpty ? "Tasks" : "Tasks · \(open.count)", "Today")
      if open.isEmpty {
        EmptyNote(symbol: "checkmark.circle", text: "All clear. Add a task below.")
      } else {
        ForEach(open.prefix(rows)) { i in
          HStack(spacing: 6) {
            icon("circle", "Complete \(i.title)") {
              var v = i
              v.done = true
              m.save(v)
            }
            Text(i.title).font(.system(size: 12)).lineLimit(1).help(i.title)
            Spacer(minLength: 4)
            Text(due(i.date)).font(.system(size: 11)).monospacedDigit().foregroundStyle(
              i.date < m.now ? UI.warning : UI.dim
            ).fixedSize()
          }.frame(height: 22)
        }
        Spacer(minLength: 0)
      }
      TextField("Add a task", text: $title, prompt: hint("Add a task"))
        .onSubmit {
          let s = title.trimmingCharacters(in: .whitespacesAndNewlines)
          guard !s.isEmpty else { return }
          m.save(Item(kind: "Today", title: s, date: Date().addingTimeInterval(3600)))
          title = ""
        }
    }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).tile()
  }
  func due(_ d: Date) -> String {
    Calendar.current.isDateInToday(d)
      ? clockText(d, m.flag("12-hour")) : d.formatted(.dateTime.day().month(.abbreviated))
  }
  func agenda(_ rows: Int) -> some View {
    let next = m.events.filter { $0.isAllDay || $0.endDate > m.now }
    return VStack(alignment: .leading, spacing: UI.gap) {
      header("Events", "Calendar")
      if m.calendars.isEmpty {
        EmptyNote(symbol: "calendar.badge.plus", text: "See your Google Calendar here.")
        Button("Connect Google Calendar") { m.choose("Calendar") }.frame(maxWidth: .infinity)
      } else if next.isEmpty {
        EmptyNote(symbol: "calendar", text: "No more events today.")
      } else {
        ForEach(next.prefix(rows)) { e in
          HStack(spacing: UI.gap) {
            RoundedRectangle(cornerRadius: 1.5).fill(Color(cgColor: e.calendar.cgColor)).frame(
              width: 3, height: 16)
            Text(e.title ?? "Event").font(.system(size: 12)).lineLimit(1).help(e.title ?? "Event")
            Spacer(minLength: 4)
            Text(e.isAllDay ? "All day" : clockText(e.startDate, m.flag("12-hour"))).font(
              .system(size: 11)
            ).monospacedDigit().foregroundStyle(UI.dim).fixedSize()
          }.frame(height: 22)
        }
        Spacer(minLength: 0)
      }
    }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).tile()
  }
}

// What the character said today while nobody clicked. Only there when there is something.
struct MissedList: View {
  @EnvironmentObject var m: Model
  @ObservedObject var messages: Messages
  @State private var all = false
  private func row(_ x: Message, time: Bool) -> some View {
    Button {
      messages.forget(x.id)
      host.open(x)
    } label: {
      HStack(spacing: UI.gap) {
        if time { Image(systemName: symbol(x.page)).font(.system(size: 11)).foregroundStyle(UI.dim).frame(width: 16) }
        Text(verbatim: m.flag("Hide details") ? x.short : (x.detail.isEmpty ? x.text : x.detail).replacingOccurrences(of: "\n", with: " · "))
          .font(.system(size: 12)).lineLimit(1)
        Spacer(minLength: 4)
        if time { Text(clockText(x.at, m.flag("12-hour"))).font(UI.note).monospacedDigit().foregroundStyle(UI.dim) }
      }.padding(.horizontal, 6).frame(height: 24)
    }.buttonStyle(Press(.row(selected: false)))
  }
  var body: some View {
    let list = messages.missed
    if !list.isEmpty {
      VStack(alignment: .leading, spacing: 4) {
        // One line until it is opened, so everything else on Home stays in place.
        HStack(spacing: UI.gap) {
          Text("Missed · \(list.count)").font(UI.heading).fixedSize()
          if all { Spacer() } else { row(list[0], time: false) }
          if list.count > 1 {
            Button(all ? "Show less" : "Show all") { all.toggle() }.buttonStyle(Press(.link)).font(UI.note).fixedSize()
          }
          Button("Clear") { messages.forget() }.buttonStyle(Press(.link)).font(UI.note).fixedSize()
        }.frame(height: 24)
        if all { ForEach(list) { row($0, time: true) } }
      }.tile()
    }
  }
}

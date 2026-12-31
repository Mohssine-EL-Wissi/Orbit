import EventKit
import SwiftUI

func chosenColor(_ key: String) -> Color {
  switch defaults.string(forKey: key) {
  case "Mint": return Color(red: 0.47, green: 0.94, blue: 0.77)
  case "Blue": return Color(red: 0.45, green: 0.7, blue: 1)
  case "Orange": return .orange
  case "Pink": return .pink
  case "White": return .white
  default: return accent
  }
}
func clockText(_ d: Date, _ short: Bool) -> String {
  let c = Calendar.current
  let h = c.component(.hour, from: d)
  let m = c.component(.minute, from: d)
  return short
    ? String(format: "%d:%02d %@", h % 12 == 0 ? 12 : h % 12, m, h < 12 ? "AM" : "PM")
    : String(format: "%02d:%02d", h, m)
}
extension Model {
  // Whether the title ends before the timer in the middle of the open window.
  var titleFits: Bool {
    guard running || paused, tab != "Timers" else { return true }
    let words = (title(tab) as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 20, weight: .semibold)]).width
    return barWidth + 39 + words + 8 < (pageWidth - FlipSize.small.size(flipText(seconds)).width) / 2
  }
}
struct Root: View {
  @EnvironmentObject var m: Model
  @ObservedObject var morph = host.m.morph
  @ObservedObject var pace = host.m.pace
  @ObservedObject var claude = host.m.claude
  private var playerOpacity: Double {
    let t = min(1, max(0, (m.reveal - 0.38) / 0.62))
    return t * t * (3 - 2 * t)
  }
  private var outline: IslandOutline {
    if m.island || m.closingPlayer {
      let small = host.compactInset
      return IslandOutline(
        inset: small + (IslandOutline.shoulder - small) * m.reveal, radius: 9 + 14 * m.reveal)
    }
    if morph.active { return IslandOutline(inset: morph.now.inset, radius: morph.now.radius) }
    if m.expanded { return IslandOutline(inset: host.homeShoulder, radius: CGFloat(m.num("Radius"))) }
    // The hidden island still needs its full width to notice the pointer.
    return IslandOutline(
      inset: m.idleHidden ? IslandOutline.compactShoulder : host.compactInset, radius: 9,
      width: m.idleHidden ? nil : host.compactWidth)
  }
  var body: some View {
    VStack(spacing: 0) {
      if m.island || m.closingPlayer {
        Color.black.overlay(alignment: .top) {
          ZStack(alignment: .top) {
            if m.reveal < 0.6 && m.notchBusy {
              CompactNotch().frame(
                width: host.compactWidth - 2 * host.compactInset,
                height: host.top
              )
              .opacity(max(0, 1 - m.reveal / 0.54)).allowsHitTesting(false)
            }
            MusicIsland().frame(width: IslandOutline.bodyWidth, height: host.playerHeight)
              .opacity(playerOpacity).scaleEffect(0.95 + 0.05 * m.reveal, anchor: .top)
              .offset(y: -9 * (1 - playerOpacity))
          }
        }.clipped().overlay(alignment: .topLeading) {
          // Beside the camera, over the house.
          if let r = m.recording {
            ClassDot(sign: r).frame(height: host.top).padding(.leading, 44).opacity(playerOpacity)
          }
        }
      } else if m.expanded || morph.closing {
        // An overlay keeps everything pinned to the top middle while the window is still small.
        Color.clear.overlay(alignment: .top) { ZStack(alignment: .top) {
          if morph.active && morph.behind > 0 {
            Group {
              if morph.overPlayer {
                MusicIsland().frame(width: IslandOutline.bodyWidth, height: host.playerHeight)
              } else if m.notchBusy {
                CompactNotch().frame(
                  width: host.compactWidth - 2 * host.compactInset, height: host.top)
              }
            }.opacity(morph.behind).allowsHitTesting(false)
          }
          // Laid out once at its full size, then uncovered.
          home.padding(.horizontal, morph.active ? morph.shoulder : host.homeShoulder).frame(
            width: morph.active ? morph.size.width : nil,
            height: morph.active ? morph.size.height : nil
          ).opacity(morph.active ? morph.home : 1)
        } }.clipped()
      } else {
        CompactNotch().frame(
          width: m.idleHidden ? nil : max(0, host.compactWidth - 2 * host.compactInset)
        ).frame(maxWidth: .infinity)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background {
      if m.island || m.closingPlayer {
        Color.black
      } else if m.expanded || morph.closing {
        ZStack {
          if m.flag("Glass") { Rectangle().fill(.ultraThinMaterial) } else { UI.page }
          if morph.active && m.flag("Glass") { Color.black.opacity(1 - morph.home) }
        }
      } else {
        (m.idleHidden || (m.flag("Transparent") && !m.notchBusy))
          ? Color.black.opacity(0.001) : .black
      }
    }
    .opacity(morph.active ? morph.fade : host.calm && !m.expanded && m.compactMusic && host.restWidth == 0 && m.recording == nil ? m.presence : 1)
    .clipShape(outline)
    .contentShape(outline)
    .font(UI.body).buttonStyle(Press(.secondary)).toggleStyle(SwitchStyle())
    .textFieldStyle(FieldStyle()).focusEffectDisabled()
    .preferredColorScheme(.dark).tint(UI.tint)
  }
  var home: some View {
    VStack(spacing: 0) {
      HStack {
        if let r = m.recording { ClassDot(sign: r).padding(.leading, m.narrow ? m.barWidth : 0) }
        // The whole date or none. Over the icons there is no room for it.
        if !m.narrow {
          Text(m.now, format: .dateTime.weekday(.abbreviated).day().month(.abbreviated))
            .foregroundStyle(chosenColor("Date color")).lineLimit(1).fixedSize()
        }
        Spacer()
        if m.flag("Battery") {
          Text(String(m.battery.prefix(4))).font(UI.note).foregroundStyle(UI.dim)
        }
      }.padding(.horizontal, 19).frame(height: host.top + 6)
      HStack(spacing: 0) {
        Sidebar().padding(.top, m.narrow ? 14 - host.top - 6 : 0)
        SidebarEdge()
        VStack(alignment: .leading, spacing: UI.pad) {
          HStack {
            // Where the timer in the middle needs its place, the marked name in the bar says it.
            Text(m.title(m.tab)).font(UI.title).opacity(m.titleFits ? 1 : 0)
              .accessibilityAddTraits(.isHeader)
            Spacer()
            if m.flag("Window clock") {
              Text(clockText(m.now, m.flag("12-hour"))).foregroundStyle(chosenColor("Clock color"))
                .monospacedDigit().transition(.opacity)
            }
            if m.tab == "Timers" { SmallClockButton() }
          }
          content.id(m.tab).transition(.opacity).frame(
            maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading
          ).animation(UI.quick, value: m.tab)
        }
      }.padding(.horizontal, 14).padding(.bottom, 14)
    }
    // In the middle, right under the camera. The page of the timers has the big one.
    .overlay(alignment: .top) {
      if (m.running || m.paused) && m.tab != "Timers" {
        Button { m.choose("Timers") } label: { FlipClock(seconds: m.seconds, color: m.timerTint).opacity(m.running ? 1 : 0.4) }
          .buttonStyle(Press(.label)).help("Open Timers").accessibilityLabel("Timer, " + formatTime(m.seconds))
          .padding(.top, host.top + 4).transition(.opacity)
      }
    }
    .disabled(claude.current != nil || Welcome.due(m))
    .overlay {
      if claude.current == nil, Welcome.due(m) {
        ZStack {
          Color.black.opacity(0.7)
          Welcome().padding(18).frame(width: 482).fixedSize(horizontal: false, vertical: true)
            .background(.black, in: RoundedRectangle(cornerRadius: 18))
            .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(UI.line) }
        }
      }
      if claude.current != nil {
        ZStack {
          Color.black.opacity(0.7)
          RequestCard(claude: claude).padding(16).frame(width: 482, height: RequestCard.height)
            .background(.black, in: RoundedRectangle(cornerRadius: 18))
            .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(UI.line) }
        }
      }
    }
  }
  @ViewBuilder var content: some View {
    switch m.tab {
    case "Home": Overview()
    case "Claude": ClaudeView(claude: claude)
    case "Calendar": CalendarView()
    case "Today": Planner()
    case "Timers", "Trackers", "System": Utilities()
    case "Settings": Preferences()
    case "Music", "Mirror": Studio()
    default: LibraryView()
    }
  }
}
struct Planner: View {
  @EnvironmentObject var m: Model
  @State var title = ""
  @State var date = Date().addingTimeInterval(3600)
  @State var done = false
  @State private var reminder: Item?
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack {
        TextField("Add a task", text: $title, prompt: hint("Add a task")).onSubmit(add)
        DatePicker("", selection: $date).labelsHidden()
        Button("Add", action: add).buttonStyle(Press(.primary)).disabled(
          title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
      }
        ScrollView {
          LazyVStack(alignment: .leading, spacing: 10) {
            Group {
              let a = m.items.filter { $0.kind == "Today" && $0.done == done }
              HStack {
                Text(done ? "Completed" : "My tasks").font(UI.heading)
                Spacer()
                Menu {
                  Button("Import tasks from clipboard") {
                    guard let text = NSPasteboard.general.string(forType: .string) else { return }
                    let lines = text.split(whereSeparator: { $0.isNewline }).map {
                      $0.trimmingCharacters(in: .whitespaces)
                    }.filter { !$0.isEmpty }
                    m.items.insert(
                      contentsOf: lines.prefix(500).map {
                        Item(kind: "Today", title: $0, date: date)
                      }, at: 0)
                    done = false
                    m.notify("Added \(min(500,lines.count)) tasks")
                  }
                } label: {
                  Image(systemName: "plus.square.on.square")
                }.menuStyle(.button).buttonStyle(Press(.icon)).menuIndicator(.hidden).fixedSize().help("Add multiple tasks, one per line")
                Button(done ? "Show open" : "Completed") { done.toggle() }
                  .buttonStyle(Press(.link))
              }
              if a.isEmpty {
                EmptyNote(
                  symbol: "checkmark.circle",
                  text: done ? "No completed tasks." : "All clear. Add a task above.")
              }
              ForEach(a) { i in TaskRow(item: i) }
            }
            HStack {
              Text("Agenda").font(UI.heading)
              Spacer()
              Button("Calendar") { m.choose("Calendar") }.buttonStyle(Press(.link))
              icon("arrow.clockwise", "Refresh") { m.reload() }
            }
            if m.calendars.isEmpty {
              Button("Connect Google Calendar") { m.choose("Calendar") }
            } else if agenda.isEmpty {
              EmptyNote(symbol: "calendar", text: "No events today.")
            }
            ForEach(agenda) { e in
              HStack {
                Circle().fill(Color(cgColor: e.calendar.cgColor)).frame(width: 8)
                Text(
                  e.isAllDay ? "All day" : clockText(e.startDate, m.flag("12-hour"))
                ).monospacedDigit().foregroundStyle(UI.dim)
                Text(e.title ?? "Event")
                Spacer()
              }.tile()
            }
            Divider().overlay(UI.line)
            HStack {
              Text("Reminders").font(UI.heading)
              Spacer()
              Button("Add reminder") { reminder = Item(kind: Remind.kind, date: Date().addingTimeInterval(3600)) }
                .popover(item: $reminder) { r in ReminderEditor(item: r) { reminder = nil }.font(UI.body).buttonStyle(Press(.secondary)).textFieldStyle(FieldStyle()) }
            }
            ForEach(m.reminding) { ReminderRow(item: $0) }
            if m.lists.isEmpty {
              Button("Connect Apple Reminders") { m.access(.reminder) }
            } else {
              Text("In Apple Reminders").font(UI.heading)
              let own = Set(m.reminding.map(\.body))
              ForEach(m.reminders.filter { !own.contains($0.calendarItemIdentifier) }, id: \.calendarItemIdentifier) { r in
                Button {
                  do {
                    r.isCompleted = true
                    try m.store.save(r, commit: true)
                    m.refresh()
                  } catch {
                    r.isCompleted = false
                    m.notify(error.localizedDescription)
                  }
                } label: {
                  Label(r.title ?? "Reminder", systemImage: "circle")
                    .frame(maxWidth: .infinity, alignment: .leading).padding(UI.gap)
                }.buttonStyle(Press(.row(selected: false)))
              }
            }
          }.padding(.trailing, 4)
        }
    }
  }
  private var agenda: [DayEvent] { m.events.filter { $0.reminder == nil } }
  func add() {
    let s = title.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !s.isEmpty else { return }
    m.save(Item(kind: "Today", title: s, date: date))
    title = ""
    done = false
  }
}
struct TaskRow: View {
  @EnvironmentObject var m: Model
  let item: Item
  @State var edit = false
  var body: some View {
    HStack {
      icon(item.done ? "checkmark.circle.fill" : "circle", "Toggle task") {
        var v = item
        v.done.toggle()
        m.save(v)
      }
      VStack(alignment: .leading, spacing: 2) {
        Text(item.title).strikethrough(item.done).foregroundStyle(item.done ? UI.dim : .white)
          .lineLimit(2)
        Text(
          item.date.formatted(date: .abbreviated, time: .omitted) + ", "
            + clockText(item.date, m.flag("12-hour"))).font(UI.note)
          .foregroundStyle(item.date < Date() && !item.done ? UI.warning : UI.dim)
      }
      Spacer()
      Menu {
        Button("Review in Google Calendar…") {
          NSWorkspace.shared.open(draft(item, minutes: m.num("Minutes")))
        }
        ForEach(m.calendars.filter { $0.allowsContentModifications }) {
          c in
          Button("Schedule \(m.num("Minutes")) min · \(c.title)") {
            m.schedule(item, on: c)
          }
        }
      } label: {
        Image(systemName: "calendar.badge.plus")
      }.menuStyle(.button).buttonStyle(Press(.icon)).menuIndicator(.hidden).fixedSize().help("Schedule task")
      icon("pencil", "Edit") { edit = true }.popover(isPresented: $edit) {
        Editor(entry: item) { edit = false }
      }
      icon("trash", "Delete", danger: true) { m.remove(item) }
    }.tile()
  }
}
struct Editor: View {
  @EnvironmentObject var m: Model
  @State var entry: Item
  let close: () -> Void
  var body: some View {
    VStack(alignment: .leading, spacing: UI.gap) {
      TextField("Title", text: $entry.title, prompt: hint("Title"))
      if ["Today", "Days left"].contains(entry.kind) { DatePicker("Date", selection: $entry.date) }
      if entry.kind == "Snippets" { TextEditor(text: $entry.body).font(UI.body).scrollContentBackground(.hidden).padding(6)
          .frame(height: 100).background(UI.field, in: RoundedRectangle(cornerRadius: UI.small))
      }
      if entry.kind == "Counter" { TextField("Count", value: $entry.amount, format: .number) }
      if ["Snippets", "Apps", "Shortcuts"].contains(entry.kind) {
        TextField("Collection or group", text: $entry.group, prompt: hint("Collection or group"))
      }
      HStack {
        Button("Cancel", action: close)
        Spacer()
        Button("Save") {
          m.save(entry)
          close()
        }.buttonStyle(Press(.primary)).disabled(entry.title.isEmpty).keyboardShortcut(.defaultAction)
      }.padding(.top, 4)
    }.padding(UI.pad).frame(width: 300).font(UI.body).buttonStyle(Press(.secondary))
      .textFieldStyle(FieldStyle()).focusEffectDisabled()
  }
}

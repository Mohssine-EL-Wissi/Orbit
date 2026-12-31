import IOKit.ps
import SwiftUI

var previous: (Int, Int, Date)?
extension Host {
  func sample(music: Bool = true) {
    if let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
      let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef],
      let first = list.first,
      let d = IOPSGetPowerSourceDescription(info, first)?.takeUnretainedValue() as? [String: Any]
    {
      let percent = d["Current Capacity"] as? Int ?? 0
      let charge = d["Is Charging"] as? Bool ?? false
      let time = d[charge ? "Time to Full Charge" : "Time to Empty"] as? Int ?? -1
      let text =
        "\(percent)%   " + (charge ? "Charging" : d["Power Source State"] as? String ?? "")
        + (time > 0 ? " · \(time) min" : "")
      if m.battery != text { m.battery = text }
    }
    if m.expanded && m.tab == "System" {
      command("/usr/sbin/netstat", ["-ibn"]) { s in
        var down = 0
        var up = 0
        for l in s.split(separator: "\n") where l.hasPrefix("en") && l.contains("<Link") {
          let a = l.split(separator: " ")
          if a.count >= 10 {
            down += Int(a[a.count - 5]) ?? 0
            up += Int(a[a.count - 2]) ?? 0
          }
        }
        if let (x, y, date) = previous {
          let dt = max(0.1, Date().timeIntervalSince(date))
          self.m.traffic = String(
            format: "↓ %.1f KB/s      ↑ %.1f KB/s", Double(max(0, down - x)) / dt / 1000,
            Double(max(0, up - y)) / dt / 1000)
        }
        previous = (down, up, Date())
      }
    }
    if music && m.flag("Music enabled")
      && (m.island || m.flag("Live music") || (["Music", "Home"].contains(m.tab) && m.expanded))
    {
      readMusic()
    }
  }
}
struct Utilities: View {
  @EnvironmentObject var m: Model
  @State var edit: Item?
  @State var laps = [String]()
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: UI.gap) {
        if m.tab == "Timers" {
          timer
        } else if m.tab == "Trackers" {
          tracking
        } else {
          let p = ProcessInfo.processInfo
          HStack(spacing: UI.gap) {
            stat("Battery", m.battery.isEmpty ? "External power" : m.battery)
            Button("Battery settings") {
              openURL("x-apple.systempreferences:com.apple.Battery-Settings.extension")
            }
          }
          stat("Power mode", p.isLowPowerModeEnabled ? "Low power" : "Standard")
          stat("Network", m.traffic.isEmpty ? "Sampling…" : m.traffic)
          stat("Memory", "\(p.physicalMemory/1_073_741_824) GB installed")
          stat("Processor", "\(p.activeProcessorCount) logical cores")
          if let a = try? FileManager.default.attributesOfFileSystem(forPath: NSHomeDirectory()),
            let b = a[.systemFreeSize] as? Int64
          {
            stat("Disk available", ByteCountFormatter.string(fromByteCount: b, countStyle: .file))
          }
          stat("Uptime", formatTime(Int(p.systemUptime)))
        }
      }.padding(.trailing, 4)
    }.popover(item: $edit) { i in Editor(entry: i) { edit = nil } }
  }
  func stat(_ name: String, _ value: String) -> some View {
    HStack {
      Text(name)
      Spacer()
      Text(value).foregroundStyle(UI.dim).monospacedDigit()
    }.tile()
  }
  // A plain clock beside the timers. Looking at it leaves a running timer alone.
  private var clock: Bool { m.flag("Show clock") && m.flag("Clock page") }
  @ViewBuilder var timer: some View {
    VStack(spacing: 14) {
      Segments(
        options: (m.flag("Clock page") ? ["Clock"] : []) + ["Focus", "Short break", "Long break", "Countdown", "Stopwatch"],
        selection: Binding(
          get: { clock ? "Clock" : m.mode },
          set: {
            defaults.set($0 == "Clock", forKey: "Show clock")
            m.keyRevision += 1
            guard $0 != "Clock", $0 != m.mode else { return }
            m.mode = $0
            m.resetTimer()
            laps = []
          }))
      if clock {
        TimelineView(.periodic(from: Date(timeIntervalSinceReferenceDate: Date().timeIntervalSinceReferenceDate.rounded(.down)), by: 1)) { t in
          FlipPanel(line: t.date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))) {
            ViewThatFits(in: .horizontal) {
              ForEach([FlipSize.large, .medium], id: \.self) { FlipClock(time: t.date, twelve: m.flag("12-hour"), size: $0, color: chosenColor("Clock color")) }
            }
          }
        }
      } else {
        FlipPanel(line: m.mode) {
          // Smaller than the clock, so everything below it is in sight as well.
          FlipClock(seconds: m.seconds, size: m.mode == "Stopwatch" ? .large : .medium, color: m.timerTint)
        }
        controls
      }
    }.tile()
  }
  var controls: some View {
    VStack(spacing: 14) {
      if m.mode != "Stopwatch" {
        Bar(value: Double(m.seconds) / Double(max(1, m.num(m.mode) * 60)))
        LengthPicker(name: m.mode, quick: true).disabled(m.running).id(m.mode)
      }
      HStack {
        Button(m.running ? "Pause" : "Start") { NSApp.keyWindow?.makeFirstResponder(nil); m.toggleTimer() }.buttonStyle(Press(.primary))
        Button("Reset") {
          m.resetTimer()
          laps = []
        }
        if m.mode == "Stopwatch" {
          Button("Lap") { laps.insert(formatTime(m.seconds), at: 0) }
        } else if m.mode != "Countdown" {
          Text(m.phase == 1 ? "1 session" : "\(m.phase) sessions").foregroundStyle(UI.dim)
        }
      }
      ForEach(laps.indices, id: \.self) { i in Text("Lap \(laps.count-i)   " + laps[i]) }
    }
  }
  var tracking: some View {
    VStack(alignment: .leading, spacing: 10) {
      let water = m.num("Water")
      let goal = m.num("Daily goal")
      VStack(spacing: UI.pad) {
      HStack {
        Label("Water", systemImage: "drop.fill").font(UI.heading)
        Text("\(water) / \(goal) " + m.str("Unit")).foregroundStyle(UI.dim).monospacedDigit()
        Spacer()
        ForEach([-1, 1], id: \.self) { n in
          Button(n == 1 ? "+ \(m.num("Drink"))" : "−") {
            defaults.set(max(0, water + n * m.num("Drink")), forKey: "Water")
            m.keyRevision += 1
          }
        }
      }
      Bar(value: Double(water) / Double(max(1, goal)))
      }.tile()
      ForEach(["Counter", "Days left"], id: \.self) { kind in
        HStack {
          Text(kind).font(UI.heading)
          Spacer()
          icon("plus", "Add") { edit = Item(kind: kind, title: "") }
        }.padding(.top, UI.gap)
        if !m.items.contains(where: { $0.kind == kind }) {
          Text(kind == "Counter" ? "Count anything. Press + to start." : "Count down to a date. Press + to start.")
            .font(.system(size: 12)).foregroundStyle(UI.dim)
        }
        ForEach(m.items.filter { $0.kind == kind }) { i in
          HStack {
            Text(i.title)
            Spacer()
            if kind == "Counter" {
              Button("−") {
                var v = i
                v.amount -= 1
                m.save(v)
              }
              Text("\(i.amount)").monospacedDigit()
              Button("+") {
                var v = i
                v.amount += 1
                m.save(v)
              }
            } else {
              let c = Calendar.current
              let n =
                c.dateComponents(
                  [.day], from: c.startOfDay(for: Date()), to: c.startOfDay(for: i.date)
                ).day ?? 0
              Text("\(abs(n)) days " + (n < 0 ? "overdue" : "left")).foregroundStyle(n < 0 ? UI.warning : UI.dim)
            }
            icon("pencil", "Edit") { edit = i }
            icon("trash", "Delete", danger: true) { m.remove(i) }
          }.tile()
        }
      }
    }
  }
}
// Any length up to 99 hours: typed, step by step, or one of the usual ones. Kept in minutes.
struct LengthPicker: View {
  static let most = 99 * 60 + 59
  let name: String
  var quick = false
  @EnvironmentObject var m: Model
  @State private var hours = ""
  @State private var minutes = ""
  @FocusState private var at: Part?
  private enum Part { case hours, minutes }
  static func words(_ n: Int) -> String { n < 60 ? "\(n) min" : n % 60 == 0 ? "\(n / 60) h" : "\(n / 60) h \(n % 60)" }
  // What was typed. 90 minutes are fine too, and nothing at all is one minute.
  static func read(_ h: String, _ m: String) -> Int {
    func n(_ s: String) -> Int { Int(s.filter(\.isNumber).prefix(5)) ?? 0 }
    return min(most, max(1, n(h) * 60 + n(m)))
  }
  // Five at a time, and one at a time below that.
  static func step(_ n: Int, _ up: Bool) -> Int { min(most, max(1, up ? n < 5 ? n + 1 : (n / 5 + 1) * 5 : n <= 5 ? n - 1 : (n - 1) / 5 * 5)) }
  var body: some View {
    VStack(spacing: 10) {
      HStack(spacing: 6) {
        if !quick { Text(name); Spacer() }
        icon("minus", "Shorter") { set(Self.step(m.num(name), false)) }
        field("Hours", $hours, .hours, "h")
        field("Minutes", $minutes, .minutes, "min")
        icon("plus", "Longer") { set(Self.step(m.num(name), true)) }
      }
      if quick {
        HStack(spacing: 6) {
          ForEach(name.hasSuffix("break") ? [5, 10, 15, 30, 60] : [15, 25, 45, 60, 90, 120, 180], id: \.self) { n in
            Button(Self.words(n)) { set(n) }.buttonStyle(Press(m.num(name) == n ? .primary : .secondary)).font(UI.note).fixedSize()
          }
        }
      }
    }.onAppear(perform: show).onChange(of: m.num(name)) { show() }
      .onChange(of: at) { old, new in if old != nil, new == nil { typed() } }
  }
  private func field(_ label: String, _ text: Binding<String>, _ part: Part, _ unit: String) -> some View {
    HStack(spacing: 4) {
      TextField(label, text: text, prompt: hint("0")).multilineTextAlignment(.trailing).monospacedDigit().frame(width: 52).focused($at, equals: part).onSubmit(typed)
      Text(unit).font(UI.note).foregroundStyle(UI.dim)
    }
  }
  private func show() { (hours, minutes) = ("\(m.num(name) / 60)", "\(m.num(name) % 60)") }
  private func typed() { set(Self.read(hours, minutes)) }
  private func set(_ n: Int) {
    // Setting the same again would throw away a paused timer.
    if n != m.num(name) { (setting(name) as Binding<Int>).wrappedValue = n }
    show()
  }
}
// In the corner of the Timers page: shows or hides the small running clock at the top left of the screen.
struct SmallClockButton: View {
  @EnvironmentObject var m: Model
  var body: some View {
    let on = m.flag("Strip timer"), words = (on ? "Hide" : "Show") + " the small clock at the top left"
    Button { setting("Strip timer").wrappedValue = !on } label: {
      Image(systemName: on ? "eye" : "eye.slash").font(.system(size: 13, weight: .semibold)).foregroundStyle(on ? .white : UI.dim)
        .frame(width: 30, height: 24).background(on ? UI.fill : .clear, in: RoundedRectangle(cornerRadius: UI.small))
        .overlay { if !on { RoundedRectangle(cornerRadius: UI.small).strokeBorder(UI.line) } }
    }.buttonStyle(Press(.label)).help(words).accessibilityLabel(words).accessibilityValue(on ? "On" : "Off")
  }
}

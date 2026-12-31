import EventKit
import ServiceManagement
import SwiftUI

func setting<T>(_ key: String) -> Binding<T> {
  Binding(
    get: { (defaults.object(forKey: key) ?? false) as! T },
    set: { value in
      if ["Daily goal", "Drink"].contains(key), let n = value as? Int {
        defaults.set(min(100000, max(1, n)), forKey: key)
      } else {
        defaults.set(value, forKey: key)
      }
      host.m.keyRevision += 1
      if key == "Dock" { NSApp.setActivationPolicy(host.m.flag(key) ? .regular : .accessory) }
      if key.hasPrefix("hide") { host.m.refresh() }
      if key.hasPrefix("Off") || key == "Shortcut modifiers" { host.register() }
      if host.m.mode == key && !host.m.running { host.m.resetTimer() }
    })
}
// For keys without a registered default.
func setting<T>(_ key: String, _ fallback: T) -> Binding<T> {
  let plain: Binding<T> = Binding(
    get: { defaults.object(forKey: key) as? T ?? fallback },
    set: {
      defaults.set($0, forKey: key)
      host.m.keyRevision += 1
    })
  return plain
}
func step(_ name: String, _ range: ClosedRange<Int>, _ by: Int = 1) -> some View {
  Stepper(value: setting(name), in: range, step: by) {
    HStack {
      Text(name)
      Spacer()
      Text("\(defaults.integer(forKey:name))").monospacedDigit().foregroundStyle(UI.dim)
    }
  }
}
func choice(_ name: String, _ options: [String], label: String? = nil) -> some View {
  HStack {
    Text(label ?? name)
    Spacer(minLength: UI.gap)
    Dropdown(name, options, setting(name) as Binding<String>)
  }
}
func entry<Field: View>(_ name: String, @ViewBuilder _ field: () -> Field) -> some View {
  let view = field()
  return HStack {
    Text(name)
    Spacer(minLength: UI.gap)
    view.frame(maxWidth: 260)
  }
}
struct Preferences: View {
  @EnvironmentObject var m: Model
  @State var login = SMAppService.mainApp.status == .enabled
  @State var reset = false
  @State var open = Set<String>()
  let colors = ["White", "Orange", "Blue", "Pink", "Mint"]
  func flags(_ names: [String]) -> some View {
    ForEach(names, id: \.self) { s in
      Toggle(s, isOn: setting(s))
    }
  }
  func section<Content: View>(_ name: String, @ViewBuilder _ content: () -> Content) -> some View {
    let view = content()
    let on = open.contains(name)
    return VStack(alignment: .leading, spacing: 0) {
      Button {
        withAnimation(UI.quick) { if on { open.remove(name) } else { open.insert(name) } }
      } label: {
        HStack {
          Text(name).font(UI.heading)
          Spacer()
          Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold))
            .foregroundStyle(UI.dim).rotationEffect(.degrees(on ? 90 : 0))
        }.padding(UI.pad)
      }.buttonStyle(Press(.row(selected: false)))
        .accessibilityValue(on ? "Expanded" : "Collapsed")
      if on {
        VStack(alignment: .leading, spacing: 10) { view }
          .padding([.horizontal, .bottom], UI.pad).padding(.top, 4)
          .frame(maxWidth: .infinity, alignment: .leading).transition(.opacity)
      }
    }.background(UI.card, in: RoundedRectangle(cornerRadius: UI.radius)).id(name)
  }
  var body: some View {
    ScrollViewReader { scroll in
    ScrollView {
      VStack(alignment: .leading, spacing: 8) {
        section("General & display") {
          Toggle("Launch at login", isOn: $login).onChange(of: login) {
            do {
              if login {
                try SMAppService.mainApp.register()
              } else {
                try SMAppService.mainApp.unregister()
              }
            } catch { m.notify(error.localizedDescription) }
          }
          flags([
            "Dock", "Menu bar", "Hover", "Haptics", "Remember tab",
            "Hide fullscreen",
            "Hide mirrored", "Hide without notch",
          ])
          choice("Display", ["Main"] + NSScreen.screens.map { $0.localizedName })
          choice(
            "Right edge", ["Default", "Apps", "Today", "Tray"])
        }
        section("Appearance & timing") {
          flags(["Glass", "Transparent", "Logo", "Battery", "12-hour"])
          choice("Date color", colors)
          choice("Clock color", colors)
          choice("Timer style", ["Digits", "Ring"])
          choice("Focus color", colors)
          choice("Countdown color", colors)
          choice("Stopwatch color", colors)
          SidebarWidth()
          step("Width", 640...1200, 10)
          step("Height", 380...850, 10)
          step("Notch width", 160...400, 2)
          step("Notch height", 24...70)
          step("Radius", 0...40)
          Text("Delays in milliseconds").font(UI.note).foregroundStyle(UI.dim)
          step("Hover delay", 0...2000, 50)
          step("Close delay", 100...3000, 50)
        }
        section("Battery") { SaverSettings() }
        section("Character") { PipSettings() }
        section("Visible tools") {
          ForEach(tabs.filter { !["Home", "Settings"].contains($0) }, id: \.self) { t in
            Toggle(
              m.title(t),
              isOn: Binding(
                get: { !m.flag("Hidden" + t) },
                set: {
                  defaults.set(!$0, forKey: "Hidden" + t)
                  m.keyRevision += 1
                }))
          }
        }
        section("Keyboard shortcuts") {
          choice("Shortcut modifiers", ["⌥⌘", "⌃⌘"])
          ForEach(host.targets, id: \.name) { target in
            let s = target.name
            let caption = s + "   " + m.str("Shortcut modifiers") + target.label
            Toggle(
              caption,
              isOn: Binding<Bool>(
                get: { !m.flag("Off" + s) },
                set: { value in
                  defaults.set(!value, forKey: "Off" + s)
                  host.register()
                  m.keyRevision += 1
                }))
          }
        }
        section("Calendars & reminders") {
          flags(["Hide ended"])
          step("Minutes", 5...240, 5)
          Button("Calendar access") { m.access(.event) }
          Button("Reminders access") { m.access(.reminder) }
          Button("Privacy settings") {
            openURL("x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars")
          }
          ReminderSwitch()
          if !m.direct { GoogleAccountChoice() }
          ForEach(m.calendars.map { ($0.id, $0.title) } + m.lists.map { ($0.calendarIdentifier, ($0.source?.title ?? "Reminders") + " / " + $0.title) }, id: \.0) { id, name in
            let key = "hide" + id
            Toggle(
              name,
              isOn: Binding(
                get: { !m.flag(key) }, set: { (setting(key) as Binding<Bool>).wrappedValue = !$0 }))
          }
        }
        section("Google Calendar, direct") { GoogleSettings(google: m.google) }
        section("Your AI") { AISettings(claude: m.claude) }
        section("Class notes") { ClassSettings(book: m.classes) }
        section("Tray & clipboard") {
          flags(["AirDrop on drop", "Record clipboard", "Preview", "Combine with snippets"])
          step("History", 5...500, 5)
          step("Page size", 1...50)
        }
        section("Music & mirror") {
          choice("Player", ["Music", "Spotify", "Browser"])
          flags(["Live music", "Hide idle", "Art", "Wave", "Mirror video"])
          step("Camera radius", 0...60)
          Button("Automation privacy") {
            openURL("x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")
          }
        }
        section("Spotify playlists") { SpotifySettings(spotify: m.spotify) }
        section("Clock") { ClockSettings() }
        section("Timers & water") {
          ForEach(["Focus", "Short break", "Long break", "Countdown"], id: \.self) { s in
            LengthPicker(name: s)
          }
          step("Segments", 1...10)
          flags(["Auto start", "Timer sound", "Timer alert", "Session sound", "Session alert"])
          entry("Daily goal") {
            TextField("Daily goal", value: setting("Daily goal") as Binding<Int>, format: .number)
          }
          entry("Amount per drink") {
            TextField("Amount per drink", value: setting("Drink") as Binding<Int>, format: .number)
          }
          entry("Unit") { TextField("Unit", text: setting("Unit")) }
        }
        HStack {
          Button("Restore settings") { reset = true }
          Spacer()
          Button("Quit Orbit") { NSApp.terminate(nil) }
        }
      }.padding(.trailing, 6)
    }.onAppear {
      guard let s = m.section else { return }
      m.section = nil
      open.insert(s)
      DispatchQueue.main.async { scroll.scrollTo(s, anchor: .top) }
    }
    }.confirmationDialog("Restore settings and keep saved data?", isPresented: $reset) {
      Button("Restore") {
        for key in defaults.persistentDomain(forName: Bundle.main.bundleIdentifier!)?.keys
          ?? [String: Any]().keys where !(["rtf", "items", "Water", "Water day", "Gemini key"] + SpotifyAccount.savedKeys + GoogleCalendar.savedKeys).contains(key)
        { defaults.removeObject(forKey: key) }
        host.register()
        NSApp.setActivationPolicy(.accessory)
        m.keyRevision += 1
      }
    }
  }
}
// Every clock Orbit shows, one switch each.
struct ClockSettings: View {
  @EnvironmentObject var m: Model
  var body: some View {
    Toggle("Show running timer at the top left", isOn: setting("Strip timer").animation(UI.quick))
    Toggle("Show time in Orbit's window", isOn: setting("Window clock").animation(UI.quick))
    Toggle("Show Clock page in Timers", isOn: setting("Clock page").animation(UI.quick))
    Text("A hidden timer keeps running and still tells you when it ends. While it is hidden at the top left, the closed island shows it.")
      .font(UI.note).foregroundStyle(UI.dim).fixedSize(horizontal: false, vertical: true)
  }
}

import IOKit.ps
import SwiftUI

// When Orbit should do less: on battery, in Low Power Mode, or always, as chosen in Settings.
enum Saver {
  static let key = "Save battery"
  static let choices = ["Automatic", "On", "Off"]
  // Replaced in tests.
  static var onBattery: () -> Bool = {
    guard let all = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(), let kind = IOPSGetProvidingPowerSourceType(all)?.takeUnretainedValue() else { return false }
    return kind as String == kIOPMBatteryPowerKey
  }
  static var lowPower: () -> Bool = { ProcessInfo.processInfo.isLowPowerModeEnabled }
  static func on(_ m: Model) -> Bool {
    switch m.str(key) {
    case "On": true
    case "Off": false
    default: lowPower() || onBattery()
    }
  }
  // How long until Orbit has to look at anything by itself. Timers wait for their next second, and
  // for their end only while nobody can see them. macOS doesn't say when something was copied.
  static func pause(_ m: Model, saving: Bool, dark: Bool, now: Date = Date()) -> (wait: Double, slack: Double) {
    let safari = m.str("Player") == "Safari" && m.flag("Live music")
    var wait: Double = m.expanded ? 1 : safari ? (saving ? 2 : 1) : m.flag("Record clipboard") ? (saving ? 2 : 1) : saving ? 20 : 10
    if dark { wait = 30 }
    var slack = wait * 0.25
    // What is due comes with the minute.
    let minute = 60 - now.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 60) + 0.05
    if minute < wait {
      wait = minute
      slack = min(slack, 1)
    }
    if m.running {
      let second = (dark && m.mode != "Stopwatch" ? max(0, m.deadline.timeIntervalSince(now)) : dark ? 30 : m.nextSecond(now)) + 0.015
      if second < wait {
        wait = second
        slack = 0.02
      }
    }
    return (max(0.01, wait), slack)
  }
}
struct SaverSettings: View {
  @EnvironmentObject var m: Model
  var body: some View {
    HStack {
      Text("Save battery")
      Spacer()
      Segments(options: Saver.choices, selection: setting(Saver.key)).frame(width: 230)
    }
    Text("The character rests more and moves in fewer pictures, stars don't twinkle, and Orbit looks less often for copied text. Automatic does this on battery and in Low Power Mode. He is never hidden for it."
      + (Saver.on(m) ? " Saving right now." : ""))
      .font(UI.note).foregroundStyle(UI.dim).fixedSize(horizontal: false, vertical: true)
  }
}

import SwiftUI

// Day, evening and night, by the clock on this Mac.
enum Night: Equatable {
  case day, evening, sleep
  static let names = ["Camp from", "Sleep from", "Wake at"]
  static let usual = [1200, 1380, 420]
  // Minutes since midnight. Counted from the campfire, so each part may run past midnight. Asleep only
  // where bedtime really lies between the campfire and the morning.
  static func at(_ minute: Int, camp: Int, sleep: Int, wake: Int) -> Night {
    func after(_ n: Int) -> Int { (n - camp + 1440) % 1440 }
    guard after(minute) < after(wake) else { return .day }
    return after(sleep) < after(wake) && after(minute) >= after(sleep) ? .sleep : .evening
  }
  // The longest campfire and the longest night that still sound meant.
  static let longest = 14 * 60
  static func text(_ n: Int) -> String {
    (Calendar.current.date(bySettingHour: n / 60 % 24, minute: n % 60, second: 0, of: Date()) ?? Date()).formatted(date: .omitted, time: .shortened)
  }
  static func part(_ n: Int) -> String {
    switch n {
    case 300..<720: "in the morning"
    case 720..<1020: "in the afternoon"
    case 1020..<1260: "in the evening"
    default: "at night"
    }
  }
  // Why these three times can't be, in the order of `names`. nil when they can.
  static func problem(_ t: [Int], changed i: Int) -> String? {
    guard let why = wrong(t) else { return nil }
    var other = t
    other[i] = (t[i] + 720) % 1440
    return why + (wrong(other) == nil ? " \(text(t[i])) is \(part(t[i])). Did you mean \(text(other[i]))?" : "")
  }
  private static func wrong(_ t: [Int]) -> String? {
    let sleep = (t[1] - t[0] + 1440) % 1440, wake = (t[2] - t[0] + 1440) % 1440
    if sleep == 0 || wake <= sleep { return "Bedtime has to be after the campfire starts (\(text(t[0]))) and before he wakes up (\(text(t[2])))." }
    if sleep > longest { return "That would be \(sleep / 60) hours at the campfire." }
    if wake - sleep > longest { return "He would sleep for \((wake - sleep) / 60) hours." }
    return nil
  }
  // Seconds until the next evening begins.
  static func wait(_ m: Model, _ date: Date = Date(), _ calendar: Calendar = .autoupdatingCurrent) -> Double {
    let c = calendar.dateComponents([.hour, .minute, .second], from: date)
    let now = ((c.hour ?? 0) * 60 + (c.minute ?? 0)) * 60 + (c.second ?? 0)
    return Double((m.num(names[0]) * 60 - now + 86400 - 1) % 86400 + 1)
  }
  // There was one switch for the night. Who had it off gets no sky, and the switch is gone.
  static func moveIn() {
    guard let old = defaults.object(forKey: "Camp") as? Bool else { return }
    if !old { defaults.set(false, forKey: "Night sky") }
    defaults.removeObject(forKey: "Camp")
  }
  static func now(_ m: Model, _ date: Date = Date(), _ calendar: Calendar = .autoupdatingCurrent) -> Night {
    let c = calendar.dateComponents([.hour, .minute], from: date)
    return at((c.hour ?? 12) * 60 + (c.minute ?? 0), camp: m.num(names[0]), sleep: m.num(names[1]), wake: m.num(names[2]))
  }
}

// The campfire and the sleeping bag, drawn for Orbit from pixels.
enum CampArt {
  enum Fire: Hashable { case sticks, spark, flame, embers, smoke }
  static let width = 16
  static let height = 16
  static let colors: [Character: UInt32] = [
    "b": 0x7A4E2B, "B": 0xA06B3C, "k": 0x3B2A20, "r": 0xE4502A, "o": 0xFF8A2B, "y": 0xFFD34E, "w": 0xFFF3C4, "e": 0xB93A22,
    "E": 0x6E2A20, "g": 0x8A8F9A, "G": 0x5C616C,
  ]
  static func fire(_ f: Fire, _ n: Int) -> [Character?] {
    var d = [Character?](repeating: nil, count: width * height)
    func stamp(_ rows: [String], _ x: Int, _ y: Int) {
      for (j, row) in rows.enumerated() { for (i, c) in row.enumerated() where c != "." && y + j >= 0 { d[(y + j) * width + x + i] = c } }
    }
    let logs = [".Bb...bB.", "..BbkBb..", "bbBkkkBbb"]
    let burnt = [".kb...bk.", "..kbkbk..", "bkBkkkBkb"]
    switch f {
    case .sticks: stamp(logs, 3, 13)
    case .spark:
      stamp(logs, 3, 13)
      stamp([["....", ".y..", ".oy."], ["..w.", ".yo.", ".ro."]][n % 2], 6, 11)
    case .flame:
      let flames = [
        ["....y....", "...oy....", "..ooyo...", "..oyyo.o.", ".royywoo.", ".rowwyor.", "..rowyr.."],
        [".....y...", "....oo...", ".o.oyyo..", ".oooyyoo.", ".roywyor.", ".rywwwor.", "..rywor.."],
        ["...y.....", "...oo.y..", "..oyo.o..", ".ooyyoo..", ".oywyyor.", ".rowwwyr.", "..rowyr.."],
        ["......y..", "...y.oo..", "..oo.yo..", ".ooyoyoo.", ".royywyo.", ".rywwwor.", "..royor.."],
      ]
      stamp(flames[n % 4], 3, 7)
      stamp(burnt, 3, 13)
      if n % 4 == 1 { stamp(["o"], 5, 4) }
      if n % 4 == 3 { stamp(["y"], 10, 3) }
    case .embers:
      stamp([["...e.....", ".kbeoebk.", "..korek..", "bkEeoeEkb"], ["....e....", ".kboerbk.", "..kreok..", "bkEoeoEkb"], [".........", ".kbeeebk.", "..kerek..", "bkEeeeEkb"]][n % 3], 3, 12)
    case .smoke:
      stamp(burnt, 3, 13)
      stamp([["..g..", ".gG..", "..g.."], [".g...", "..gG.", ".g..."], ["...g.", ".gg..", "..G.."]][n % 3], 5, 9 - n % 3 * 2)
    }
    return d
  }
  // A sleeping bag with his own head at one end. 0 and 1 are breaths; unrolling goes from 0 to 2.
  static let bag: [Character: UInt32] = ["1": 0x4E6E8E, "2": 0x37506B, "3": 0x7C9CBB, "4": 0xE9DFC8, "5": 0x9B7B4F]
  static func sleeper(_ awake: [Character?], breath: Int) -> [Character?] {
    var d = [Character?](repeating: nil, count: PipArt.width * PipArt.height)
    let w = PipArt.width, ground = PipArt.ground
    // His head and hair, down to the neck, put on a pillow.
    let first = (0..<PipArt.height).first { y in (0..<w).contains { awake[y * w + $0] != nil } } ?? 6
    let rows = 9
    for y in 0..<rows { for x in 7..<25 where x - 3 > 0 {
      if let c = awake[(first + y) * w + x] { d[(ground - rows - 1 + y) * w + x - 4] = c }
    } }
    func set(_ x: Int, _ y: Int, _ c: Character) { d[y * w + x] = c }
    for x in 4..<17 { set(x, ground, "4") }
    // The bag covers him from the chin down, a little higher when he breathes in.
    for x in 14..<29 {
      let round = x > 26 ? x - 26 : 0
      let high = 6 + (breath == 1 && x > 16 && x < 24 ? 1 : 0) - round * 2 - (x == 14 ? 1 : 0)
      for y in 0...high { set(x, ground - y, y == high ? "3" : x % 4 == 2 ? "2" : "1") }
    }
    for y in 0...4 { set(15, ground - y, "4") }
    return d
  }
  static func roll(_ n: Int) -> [String] {
    [
      [".333..", "31213.", "32123.", "31213.", ".555.."], ["......", ".333......", "31213.....", "3212333333", ".111111111"],
      ["......", "......", "......", "333333333333333", "111211121112111"],
    ][min(2, max(0, n))]
  }
}
extension PipPose {
  // What all three share, drawn over their own pictures.
  func extras(_ base: [Character?], _ who: Who) -> [Character?] {
    if let bag { return CampArt.sleeper(base, breath: bag) }
    var d = base
    func stamp(_ rows: [String], _ x: Int, _ y: Int) {
      for (j, row) in rows.enumerated() {
        for (i, c) in row.enumerated() where c != "." && x + i > 0 && x + i < PipArt.width - 1 { d[(y + j) * PipArt.width + x + i] = c }
      }
    }
    if sticks > 0 { stamp(Array(["..77777..", "667667676", ".77777777"].suffix(sticks)), 14, PipArt.ground - 6 + 3 - sticks - lift + (legs == .kneel ? 2 : 0)) }
    if let poke { stamp([["7....", ".7...", "..77.", "....8"], ["7....", ".77..", "...78", "....."]][poke % 2], 25, PipArt.ground - 5) }
    if let roll {
      let r = CampArt.roll(roll)
      stamp(r, 30 - (r.map(\.count).max() ?? 0), PipArt.ground + 1 - r.count)
    }
    fireside(who, &d)
    temper(who, &d)
    return d
  }
  static let extraColors: [Character: UInt32] = CampArt.bag.merging(["6": 0x7A4E2B, "7": 0xA06B3C, "8": 0xFF8A2B]) { a, _ in a }.merging(fireColors) { a, _ in a }
}

// When the evening, the night and the morning begin. A time that can't be is explained and not saved.
struct NightTimes: View {
  @EnvironmentObject var m: Model
  @State var draft: [Int] = Night.names.map { host.m.num($0) }
  @State var changed = 1
  private var saved: [Int] { Night.names.map { m.num($0) } }
  private func time(_ i: Int) -> Binding<Date> {
    Binding(
      get: { Calendar.current.date(bySettingHour: draft[i] / 60, minute: draft[i] % 60, second: 0, of: Date()) ?? Date() },
      set: {
        let c = Calendar.current.dateComponents([.hour, .minute], from: $0)
        changed = i
        draft[i] = (c.hour ?? 0) * 60 + (c.minute ?? 0)
      })
  }
  static func save(_ t: [Int], _ m: Model) {
    guard Night.problem(t, changed: 1) == nil, t != Night.names.map({ m.num($0) }) else { return }
    for (k, v) in zip(Night.names, t) where m.num(k) != v { defaults.set(v, forKey: k) }
    m.keyRevision += 1
  }
  var body: some View {
    let bad = Night.problem(draft, changed: changed)
    ForEach(0..<3, id: \.self) { i in
      HStack {
        Text(["Campfire from", "Sleeping bag from", "Wakes up at"][i])
        Spacer()
        Label(Night.part(draft[i]), systemImage: (420..<1140).contains(draft[i]) ? "sun.max.fill" : "moon.fill")
          .font(UI.note).foregroundStyle(bad != nil && i == changed ? UI.warning : UI.dim)
        DatePicker(Night.names[i], selection: time(i), displayedComponents: .hourAndMinute).labelsHidden().fixedSize()
      }
    }
    Group {
      if let bad {
        Text(bad + " Not saved: Orbit keeps \(Night.text(saved[changed])).").foregroundStyle(UI.warning)
      } else {
        Text("Awake at the fire from \(Night.text(draft[0])) to \(Night.text(draft[1])), then asleep until \(Night.text(draft[2])). The sky is out all that time.").foregroundStyle(UI.dim)
      }
    }.font(UI.note).fixedSize(horizontal: false, vertical: true)
      // Not every step on the way to a time counts.
      .task(id: draft) {
        try? await Task.sleep(for: .seconds(0.7))
        if !Task.isCancelled { Self.save(draft, m) }
      }
      .onDisappear { Self.save(draft, m) }
  }
}

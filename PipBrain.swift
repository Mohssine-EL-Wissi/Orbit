import Foundation

// What the character can see: the strip at the top of the screen, from left to right.
struct PipWorld: Equatable {
  typealias Span = ClosedRange<CGFloat>
  var strip: Span = 0...1000
  // The island and the notch. Nothing is ever drawn on top of it.
  var solid: Span = 400...600
  // Menu names and status icons. nil while the menu bar is hidden.
  var items: [Span]?
  // The pointer is at the very top, so items are about to appear.
  var pointer = false
  // The menu bar has been there for a while without the pointer, as on the desktop.
  var steady = false
  var music = false
  // Reduce Motion.
  var calm = false
  // The island is closed and still, so it can have a door.
  var closed = true
  // He may hang his head out below the strip.
  var peeks = false
  // The pointer's place while it is close to the strip.
  var near: CGFloat?
  // Claude waits for an answer in the open island.
  var request = false
  var night = Night.day
  // Where Nyx rests, if she is close by.
  var pal: CGFloat?
  // Where the others are, and where a panther is that isn't his. See Together.swift.
  var taken = [Span]()
  var pet: Span?

  // Free stretches that are at least this wide.
  func gaps(_ need: CGFloat) -> [Span] {
    var free = [CGFloat]()
    var at = strip.lowerBound
    for b in ((items ?? []) + taken + (pet.map { [$0] } ?? []) + [solid]).sorted(by: { $0.lowerBound < $1.lowerBound }) {
      if b.lowerBound > at { free += [at, min(b.lowerBound, strip.upperBound)] }
      at = max(at, b.upperBound)
    }
    if at < strip.upperBound { free += [at, strip.upperBound] }
    return stride(from: 0, to: free.count, by: 2).compactMap {
      free[$0 + 1] - free[$0] >= need ? free[$0]...free[$0 + 1] : nil
    }
  }
}

// Decides where the character goes and what he does. Knows nothing about windows, so it can be tested alone.
struct PipBrain {
  enum Act: Equatable {
    case idle, walk, run, turn, stop, sit, wave, yawn, sleep, jump, look, swing, dance
    case against, polish, warm, nod, stretch, watch, point, peek, stare
    case knock, opening, enter, inside, leave
    case prop, boot, wrap, hair, pet
    case ring, tell
    case gather, light, camp, toast, poke, gaze, guitar, cook, grill, lay, tidy, unroll, bag, rise, wake, pack
    case hop, fadeOut, fadeIn, gone
    // The pointer: pressed, carried, startled, offended, and looking for whoever is carried.
    case gripped, held, startle, sulk, seek
    // Plays with his panther.
    case romp
    // Several are out: something two of them do, a walk to a friend, and at the fire a song or a bowl of soup.
    case meet, visit, listen, sup
  }
  static let emotes: Set<Act> = [
    .sit, .wave, .yawn, .sleep, .jump, .look, .swing, .dance, .against, .polish, .warm, .nod, .stretch,
    .peek, .knock, .prop, .boot, .wrap, .hair, .pet, .camp, .toast, .poke, .gaze, .guitar, .cook, .grill, .romp,
  ]
  // Where he sits, and on which side of him the fire is.
  struct Camp: Equatable {
    var seat: CGFloat
    var left: Bool
    var lit = false
    var embers = false
    // Seconds since it was made, for the flames.
    var age = 0.0
    // False where only he fits.
    var fire = true
    // A seat at somebody else's fire, and whether it is right at it.
    var guest = false
    var near = true
    // What he put down for a message, and how far he was with it.
    var paused: Paused?
    // When he last ate and last played, by its age, so neither comes again too soon.
    var ate = -1000.0
    var played = -1000.0
  }
  struct Paused: Equatable {
    var act: Act
    var t: Double
    var length: Double
  }
  // The longer things at the fire.
  static let doings: Set<Act> = [.guitar, .cook, .grill]
  // The game they play, and how long ago the last one was.
  private(set) var romp: Romp?
  private var rested = 40.0
  // Shows all of it one after the other, for the button in Settings.
  var demo = false { didSet { if demo != oldValue { shown = 0 } } }
  private var shown = 0
  private(set) var camp: Camp?
  private var carrying = false
  private var hurry = false
  // From the seat to the middle of the fire, and what each part needs around it, in his pixels.
  static let away: CGFloat = 19
  static let half: CGFloat = 13
  static let hearth: CGFloat = 6
  // What the fire looks like now, and where it is.
  func fire(calm: Bool) -> (x: CGFloat, look: CampArt.Fire, n: Int)? {
    guard let c = camp, c.fire else { return nil }
    let x = c.seat + (c.left ? -1 : 1) * Self.away * width / 14
    func beat(_ s: Double, _ n: Int) -> Int { calm ? 0 : Int(c.age / s) % n }
    if act == .pack { return (x, .smoke, beat(0.3, 3)) }
    if !c.lit { return act == .light && t > 1 ? (x, .spark, beat(0.18, 2)) : (x, .sticks, 0) }
    return c.embers ? (x, .embers, beat(0.9, 3)) : (x, .flame, beat(0.16, 4))
  }
  // MARK: Cooking
  enum Stage: Equatable { case sticks, hang, stir, wait, add, taste, eat, share, hold, bite(Int) }
  // Where he is with it at this second.
  var stage: Stage? {
    let end = length - t
    func share(_ a: Double, _ b: Double) -> Bool { pal && end <= a && end > b }
    if act == .cook {
      if t < 1.1 { return .sticks }
      if t < 2.2 { return .hang }
      if end <= 13 { return end > 12 ? .stir : share(6.5, 4) ? .share : .eat }
      let u = (t - 2.2).truncatingRemainder(dividingBy: 9.6)
      return u < 3.6 ? .stir : u < 4.8 ? .add : u < 6.4 ? .stir : u < 8.1 ? .wait : .taste
    }
    if act == .grill {
      if end > 9 { return .hold }
      return end > 6.6 ? .bite(3) : share(6.6, 4.4) ? .share : end > 2.4 ? .bite(2) : .bite(1)
    }
    return nil
  }
  // What is over the fire, and where.
  func pot(calm: Bool) -> (x: CGFloat, look: FireArt.Pot, left: Bool)? {
    guard let c = camp, c.fire, c.lit else { return nil }
    let x = c.seat + (c.left ? -1 : 1) * Self.away * width / 14
    func beat(_ s: Double, _ n: Int) -> Int { calm ? 0 : Int(c.age / s) % n }
    if act == .cook, t > 0.5 { return (x, t < 1.1 ? .sticks : t < 6 ? .hung : .steam(beat(0.45, 3)), c.left) }
    if act == .tidy, cooked { return t < 0.6 ? (x, .hung, c.left) : t < 1.2 ? (x, .sticks, c.left) : nil }
    if let p = c.paused, p.act == .cook, p.t > 1.1 { return (x, .steam(beat(0.45, 3)), c.left) }
    if act == .grill, stage == .hold { return (x, .skewer(calm ? 0 : Int(t / 1.3) % 2, t > (length - 9) * 0.6), c.left) }
    return nil
  }
  // The pot still has to go.
  private var cooked = false
  // A note rises from the strings: how far it is, and which one.
  func note(calm: Bool, saving: Bool) -> (p: Double, n: Int)? {
    guard act == .guitar, !calm, !tuning, length - t > 2 else { return nil }
    let every = saving ? 6.4 : 3.2, u = (t - 1).truncatingRemainder(dividingBy: every)
    return t > 1 && u < 1.8 ? (u / 1.8, Int((t - 1) / every)) : nil
  }
  var tuning: Bool { act == .guitar && (t < 2.2 || length > 26 && abs(t - length * 0.55) < 1.3) }

  // Passing through the island, where he has no gap of his own.
  private static let within: Set<Act> = [.enter, .inside, .leave]
  static let doorWidth: CGFloat = 16
  static let shut = 0.35
  // How wide he is when he stands, in points.
  var width: CGFloat = 14
  // 0.6 calm, 1 normal, 1.6 lively.
  var energy = 1.0
  var who = Who.rook { didSet { heavy = who == .rook } }
  // Music plays on the Mac. He only knows that it does.
  private(set) var lively = false
  // Rook moves with weight.
  var heavy = true
  // Nyx is with him, so doors stay open a little longer.
  var pal = false
  // MARK: Several
  // Not the only one, and not the one who brings messages.
  var party = false
  var guest = false
  // His seat for the evening, the nearest other one, and what is worth looking at.
  var seat: Camp?
  var friend: CGFloat?
  var attend: CGFloat?
  // It can't wait.
  var urgent = false
  // Somebody else plays the guitar, or serves the soup.
  var tune = false
  var feast = false
  // Somebody is at the door, or stands behind it.
  var barred = false
  // Switched off: he waves and goes.
  var farewell = false
  private var staged = PipPose()
  private var stuck = 0
  private static let free: Set<Act> = [.idle, .look, .sit, .wave, .nod, .warm, .polish, .stare, .watch, .prop, .swing, .stretch]
  // Has time for a friend.
  var open: Bool { Self.free.contains(act) && camp == nil && !errand && lost == nil && plan == nil && !farewell }
  mutating func meet(_ seconds: Double) {
    plan = nil
    start(.meet, seconds)
  }
  mutating func stage(_ at: CGFloat, left side: Bool, _ pose: PipPose) {
    x = at
    left = side
    staged = pose
  }
  // Comes in at the nearest free place to a friend.
  mutating func arrive(near at: CGFloat?) {
    forget()
    if let at { x = at }
    start(.gone, 0.4)
  }
  // Out of sight for now.
  mutating func slip() {
    forget()
    start(.fadeOut, 0.25)
  }
  mutating func bye() {
    farewell = true
    forget()
    start(.wave, 1.1)
  }
  // Somebody else has the fire now.
  mutating func leaveFire() {
    guard camp != nil else { return }
    camp = nil
    cooked = false
    carrying = false
    start(.idle, 0.5)
  }
  private var hold: Double { pal ? 0.6 : 0 }
  // It is she who announces a message this time.
  private(set) var roars = false
  // Something has to be told.
  var errand = false
  var random: () -> Double = { Double.random(in: 0..<1) }

  private(set) var x: CGFloat?
  private(set) var left = false
  private(set) var act = Act.gone
  // Seconds into this act, and how long it takes.
  private(set) var t = 0.0
  private(set) var length = 0.0
  private(set) var from: CGFloat = 0
  private(set) var goal: CGFloat = 0
  private var last = Act.idle
  private var next = Act.idle
  // What he does when he gets there.
  private var plan: Act?
  private var rushing = false
  private var rung = false
  private var watched = 0.0
  // Which side of the island the door is on, and a door that is still closing behind him.
  private var doorLeft = false
  private var shutting = 0.0
  // He has rung the bell and stands ready for the bubble.
  var speaking: Bool { errand && act == .tell }
  struct Door: Equatable {
    var left: Bool
    var open: Double
  }
  var door: Door? {
    switch act {
    case .knock: return Door(left: doorLeft, open: 0)
    case .opening: return Door(left: doorLeft, open: min(1, t / length))
    case .enter, .leave: return Door(left: doorLeft, open: 1)
    case .inside:
      if t < hold + Self.shut { return Door(left: !doorLeft, open: min(1, 1 - (t - hold) / Self.shut)) }
      if t > length - Self.shut { return Door(left: doorLeft, open: min(1, 1 - (length - t) / Self.shut)) }
      return nil
    default: return shutting > 0 ? Door(left: doorLeft, open: min(1, shutting / Self.shut)) : nil
    }
  }
  private var wasShowing = false
  private var moved = false

  var alpha: Double {
    switch act {
    case .gone, .inside, .held: return 0
    case .enter: return max(0, min(1, 2 * (1 - t / length)))
    case .leave: return min(1, 2 * t / length)
    case .fadeOut: return max(0, 1 - t / length)
    case .fadeIn: return min(1, t / length)
    default: return 1
    }
  }
  // Where his middle can be. One range for each gap that fits him.
  func places(_ w: PipWorld) -> [PipWorld.Span] {
    w.gaps(width).map { $0.lowerBound + width / 2 ... max($0.lowerBound + width / 2, $0.upperBound - width / 2) }
  }
  private static func distance(_ x: CGFloat, _ s: PipWorld.Span) -> CGFloat {
    max(0, s.lowerBound - x, x - s.upperBound)
  }
  private mutating func start(_ a: Act, _ seconds: Double) {
    if Self.emotes.contains(act) { last = act }
    act = a
    if a == .ring { roars = pal && random() < 0.5 }
    t = 0
    length = seconds
  }
  private func between(_ a: Double, _ b: Double) -> Double { a + (b - a) * random() }
  private mutating func rest(_ w: PipWorld) {
    if w.calm { return start(.idle, between(15, 45)) }
    // Mostly short pauses, sometimes a long one.
    let r = random()
    let long = w.items == nil ? 9.0 : 4.0
    start(.idle, (0.7 + (long - 0.7) * r * r * r + between(0, 0.8)) / energy)
  }

  // Set down here by the hand, or let go again.
  mutating func put(_ at: CGFloat, left side: Bool, calm: Bool) {
    x = at
    left = side
    forget()
    start(calm ? .idle : .wave, calm ? 5 : 1.2)
  }
  // What he has to leave behind, and where the pot hung.
  func litter() -> FireArt.Left? {
    guard camp != nil else { return nil }
    let doing = Self.doings.contains(act) ? act : camp?.paused?.act
    switch doing {
    case .guitar: return .guitar
    case .cook: return camp?.fire == true && (act != .cook || t > 1.1) ? .pot : nil
    case .grill: return camp?.fire == true ? .skewer : nil
    default: return act == .tidy && cooked ? .pot : nil
    }
  }
  mutating func breakCamp() {
    camp = nil
    carrying = false
  }
  // Away. When he is wanted again he appears at the nearest free place.
  mutating func vanish() {
    forget()
    start(.gone, 0)
  }
  private mutating func forget() {
    plan = nil
    aim = nil
    rushing = false
    rung = false
    shutting = 0
    camp = nil
    carrying = false
    cooked = false
    romp = nil
  }

  mutating func step(_ dt: Double, _ w: PipWorld) {
    t += dt
    watched += dt
    lively = w.music
    if act != .romp { rested += dt }
    camp?.age += dt
    if Self.doings.contains(act), let c = camp { left = stage == .share ? !c.left : c.left }
    shutting = max(0, shutting - dt)
    let places = places(w)
    let showing = w.items != nil
    defer { wasShowing = showing }
    guard let here = x else {
      // First seen beside the island, on the icon side.
      guard let p = places.first(where: { $0.lowerBound >= w.solid.upperBound }) ?? places.last else { return }
      x = min(p.upperBound, p.lowerBound + 30)
      return start(.fadeIn, 0.3)
    }
    let mine = places.first { $0.lowerBound - 0.01 <= here && here <= $0.upperBound + 0.01 }

    switch act {
    case .held: return
    case .gone:
      if t >= length {
        guard let p = nearest(here, places) else { return start(.gone, 1) }
        x = min(p.upperBound, max(p.lowerBound, here))
        start(.fadeIn, 0.25)
      }
      return
    case .fadeOut:
      if t >= length { start(.gone, moved ? 0 : 0.05) }
      return
    case .hop:
      // The place he is jumping to can go away as well.
      guard places.contains(where: { $0.contains(goal) }) else { return start(.fadeOut, 0.12) }
      let p = min(1, t / length)
      x = from + (goal - from) * CGFloat(p)
      if p == 1 { start(.stare, 1.2) }
      return
    default: break
    }
    if farewell, act != .wave || t >= length { return start(.fadeOut, 0.35) }

    // Through the door. If the island opens or items appear meanwhile, he is out of there.
    if Self.within.contains(act) && w.closed && !showing { return pass(w, places) }
    if act == .inside {
      shutting = 0
      return start(.gone, 0)
    }
    // Something is where he stands, such as Home that just opened.
    if mine == nil {
      camp = nil
      carrying = false
      moved = false
      guard let p = nearest(here, places) else { return start(.fadeOut, 0.2) }
      let to = min(p.upperBound, max(p.lowerBound, here))
      let half = width / 2
      // The island pushes him aside, however far that is. He jumps in front of it, always in sight.
      let pushed = here + half > w.solid.lowerBound && here - half < w.solid.upperBound
      let blocked = !pushed && (here < w.solid.lowerBound) != (to < w.solid.lowerBound)
      if w.calm || blocked || !pushed && abs(to - here) > 90 { return start(.fadeOut, 0.2) }
      from = here
      goal = to
      if abs(to - here) > 1 { left = to < here }
      plan = nil
      rushing = false
      return start(.hop, min(0.5, 0.2 + Double(abs(to - here)) / 260))
    }
    if let mine, covered(w, mine) { return }
    if act == .gripped { return }
    if let mine, tell(w, mine) { return }
    if act == .startle || act == .sulk, t < length { return }
    if let mine, let l = lost { if search(w, mine, l) { return } } else if act == .seek || plan == .seek {
      plan = nil
      return rest(w)
    }
    // Only the bag fits any more, or it is time for something else: put away what he has in his hands.
    if Self.doings.contains(act) {
      if camp?.fire != true && act != .guitar { return start(.camp, between(5, 10)) }
      if w.night != .evening { return tidy(act == .cook, w) }
    }
    // Icons are about to come, or there is less room now.
    if act == .meet, w.calm || w.pointer || showing { return rest(w) }
    if party, !w.calm, along(here) { return }
    if act == .romp, let r = romp, w.calm || w.pointer || showing || !w.closed || !fits(r, here, w) { return rest(w) }
    if act == .bag, w.night != .sleep { return start(w.night == .day && !w.calm ? .wake : .rise, w.night == .day ? 2.6 : 0.9) }
    // Always between items, as on the desktop: move once to a much larger gap on this side.
    if w.steady, !moved, let mine, act == .idle {
      let side = places.filter { ($0.lowerBound < w.solid.lowerBound) == (here < w.solid.lowerBound) }
      if let big = side.max(by: { size($0) < size($1) }), size(big) > 24, size(big) > 2 * size(mine) + 8 {
        moved = true
        x = here
        aim = min(big.upperBound, max(big.lowerBound, here))
        return start(.fadeOut, 0.25)
      }
    }
    if !showing { moved = false }
    // He notices the items, and stops where he is.
    if showing && !wasShowing && act != .fadeIn && !w.calm && camp == nil {
      plan = nil
      carrying = false
      return start(.look, between(1, 1.8))
    }
    if (w.pointer && !showing || w.calm) && (act == .walk || act == .run) {
      plan = nil
      carrying = false
      return start(.stop, 0.3)
    }
    if [.knock, .opening].contains(act) && (!w.closed || showing || w.pointer) { return start(.stare, 1) }
    if act == .peek && !w.peeks { return start(.idle, 0.5) }
    // Someone is close by, or Claude is waiting in the island.
    if act == .idle && !w.calm && camp == nil {
      if w.request {
        left = here > w.solid.lowerBound
        return start(.point, 3)
      }
      if let p = w.near, watched > 12, abs(p - here) < 70, abs(p - here) > 4 {
        watched = 0
        left = p < here
        return start(.watch, between(1.5, 3))
      }
    }

    switch act {
    case .walk, .run:
      let speed: Double = (act == .run ? (heavy ? 48 : 62) : showing ? (heavy ? 7 : 9) : heavy ? 14 : 19) * (0.85 + 0.15 * energy) * Double(width / 14)
      let move = CGFloat(speed * dt)
      if abs(goal - here) <= move {
        x = goal
        arrive(w, mine)
      } else {
        x = here + (goal > here ? move : -move)
        // Other items can have come closer since he set out.
        if let mine, !mine.contains(goal) { goal = min(mine.upperBound, max(mine.lowerBound, goal)) }
      }
    case .turn:
      if t >= length {
        left.toggle()
        go(next)
      }
    case .idle, .fadeIn:
      if t >= length { act == .fadeIn ? rest(w) : choose(w, mine, places) }
    case .knock: if t >= length { start(.opening, 0.45) }
    case .opening:
      if t >= length {
        from = here
        start(.enter, 0.55)
      }
    case .yawn:
      // A short nap, by day only. In the evening he stays awake until it is time for the bag.
      if t >= length { !w.calm && w.night == .day && random() < 0.4 ? start(.sleep, between(5, 9)) : rest(w) }
    case .gather:
      if t >= length {
        guard let mine, let site = site(w, mine, near: here + (left ? -34 : 34) * width / 14) else { return rest(w) }
        camp = nil
        carrying = true
        plan = .light
        spot = site
        abs(site.seat - here) < 2 ? begin(.light, w) : head(site.seat, .walk)
      }
    case .light:
      if t >= length {
        camp?.lit = true
        start(.toast, between(4, 7))
      }
    case .cook:
      if t >= length {
        let age = camp?.age ?? 0
        camp?.ate = age
        tidy(true, w)
      }
    case .grill, .guitar:
      if t >= length {
        let age = camp?.age ?? 0
        if act == .grill { camp?.ate = age } else { camp?.played = age }
        w.calm ? rest(w) : start(.tidy, 0.9)
      }
    case .tidy:
      if t >= length {
        cooked = false
        rest(w)
      }
    case .unroll: if t >= length { start(.bag, .infinity) }
    case .bag: if t > 4 { camp?.embers = true }
    case .wake: if t >= length { start(.pack, 2.4) }
    case .pack:
      if t >= length {
        camp = nil
        // To a place where it all fits, if there is one on this side.
        if hurry, w.night != .day, !w.calm, let mine {
          let need = (Self.half + Self.away + Self.hearth - 14 + 7) * width / 14 + Self.half * width / 14
          let side = places.filter { ($0.lowerBound < w.solid.lowerBound) == (here < w.solid.lowerBound) && size($0) > need }
          if size(mine) <= need, let to = side.min(by: { Self.distance(here, $0) < Self.distance(here, $1) }) {
            moved = true
            aim = (to.lowerBound + to.upperBound) / 2
            return start(.fadeOut, 0.25)
          }
        }
        hurry = false
        rest(w)
      }
    case .stop:
      if t >= length {
        guard let a = plan else { return rest(w) }
        plan = nil
        begin(a, w)
      }
    default:
      if t >= length { rest(w) }
    }
  }
  // At the end of a walk. At the island he always stops, and looks at what is in his way.
  private mutating func arrive(_ w: PipWorld, _ mine: PipWorld.Span?) {
    if rushing {
      rushing = false
      return start(.ring, 0.9)
    }
    let ran = act == .run
    if plan == nil, let here = x, let mine, edge(w, mine) == here { plan = random() < 0.3 ? .against : .stare }
    if ran { return start(.stop, 0.35) }
    guard let a = plan else { return rest(w) }
    plan = nil
    begin(a, w)
  }
  private func edge(_ w: PipWorld, _ mine: PipWorld.Span) -> CGFloat? {
    let half = width / 2
    if abs(mine.upperBound + half - w.solid.lowerBound) < 1 { return mine.upperBound }
    if abs(mine.lowerBound - half - w.solid.upperBound) < 1 { return mine.lowerBound }
    return nil
  }
  private mutating func begin(_ a: Act, _ w: PipWorld) {
    guard let here = x else { return }
    let before = here < w.solid.lowerBound
    switch a {
    case .light:
      carrying = false
      guard let s = spot, abs(s.seat - here) < 2 else { return rest(w) }
      if s.guest { return sit(s, w) }
      if !s.fire { return settle(s) }
      camp = s
      left = s.left
      start(.light, 2.6)
    case .camp:
      guard let c = camp else { return rest(w) }
      left = c.left
      start(.camp, between(5, 14))
    case .against:
      // His back to the island.
      left = before
      start(.against, between(6, 16))
    case .knock:
      guard w.closed, w.items == nil, !barred else { return start(.stare, 1.5) }
      left = !before
      doorLeft = before
      start(.knock, 1.3)
    default:
      left = !before
      start(.stare, between(1.4, 2.6))
    }
  }
  // In at one side, a moment out of sight, and out at the other.
  private mutating func pass(_ w: PipWorld, _ places: [PipWorld.Span]) {
    let size = width / 14
    func at(_ off: CGFloat) -> CGFloat {
      doorLeft ? w.solid.lowerBound - off * size : w.solid.upperBound + off * size
    }
    let p = CGFloat(min(1, t / length))
    switch act {
    case .enter:
      goal = at(Self.doorWidth / 2)
      x = from + (goal - from) * p
      if p == 1 {
        doorLeft.toggle()
        x = at(Self.doorWidth / 2)
        start(.inside, between(1.3, 2.6) + hold)
      }
    case .inside:
      if t >= length {
        // No room on that side: back out where he came in.
        if !places.contains(where: { $0.contains(at(21)) }) { doorLeft.toggle() }
        x = at(Self.doorWidth / 2)
        from = x!
        left = doorLeft
        start(.leave, 0.6)
      }
    default:
      goal = at(21)
      x = from + (goal - from) * p
      if p == 1 {
        shutting = Self.shut + hold
        rest(w)
      }
    }
  }
  // Goes to a good place, rings, and stands there until everything is told.
  private mutating func tell(_ w: PipWorld, _ mine: PipWorld.Span) -> Bool {
    guard errand else {
      rung = false
      if act == .tell || act == .ring || rushing {
        rushing = false
        rest(w)
      }
      return false
    }
    guard let here = x, act != .fadeIn, !rushing else { return false }
    // Out of the bag first.
    carrying = false
    if [.bag, .unroll].contains(act) {
      start(.rise, 0.9)
      return true
    }
    if act == .rise && t < length { return true }
    // He puts down what he has in his hands. The pot stays where it is.
    if Self.doings.contains(act), camp != nil {
      camp?.paused = Paused(act: act, t: t, length: length)
      start(.lay, w.calm ? 0.1 : 0.6)
      return true
    }
    if act == .lay && t < length || act == .startle && t < length || act == .sulk && t < min(1.5, length) { return true }
    if act == .ring {
      if t >= length {
        rung = true
        start(.tell, .infinity)
      }
      return true
    }
    if act == .tell { return true }
    plan = nil
    if rung {
      start(.tell, .infinity)
      return true
    }
    let room = 140 * max(1, width / 14)
    let spot = min(mine.upperBound, max(mine.lowerBound, min(w.strip.upperBound - room, max(w.strip.lowerBound + room, here))))
    if !w.calm && w.items == nil && camp == nil && abs(spot - here) > 20 {
      rushing = true
      head(spot, .run)
    } else {
      start(.ring, 0.9)
    }
    return true
  }
  // MARK: The pointer
  // How cross he is, 0 to 3.
  var anger = 0
  // Where his panther is while someone carries her.
  var lost: CGFloat?
  private var grumpy = false
  mutating func seize() {
    grumpy = [.bag, .unroll, .sleep].contains(act)
    if Self.doings.contains(act), camp != nil { camp?.paused = Paused(act: act, t: t, length: length) }
    plan = nil
    rushing = false
    rung = false
    carrying = false
    anger = 0
    start(.gripped, .infinity)
  }
  // Let go where he stands. Only a click, and he waves or is surprised.
  mutating func release() {
    if anger > 0 || grumpy { return offended() }
    camp == nil ? start(.wave, 1.2) : start(.startle, 0.9)
  }
  mutating func lift() {
    forget()
    start(.held, .infinity)
  }
  mutating func land(_ at: CGFloat, left side: Bool, room: Bool, calm: Bool) {
    x = at
    left = side
    forget()
    if !room { return start(.gone, 0.3) }
    anger > 0 || grumpy ? offended() : start(calm ? .idle : .stop, calm ? 3 : 0.35)
  }
  private mutating func offended() {
    left.toggle()
    start(.sulk, 2.6 + Double(anger) * 0.8)
    anger = 0
    grumpy = false
  }
  // Looks up at her and walks along below.
  private mutating func search(_ w: PipWorld, _ mine: PipWorld.Span, _ l: CGFloat) -> Bool {
    guard let here = x else { return false }
    let near = 34 * width / 14, to = min(mine.upperBound, max(mine.lowerBound, l))
    if w.calm || camp != nil {
      guard Self.emotes.contains(act) || act == .idle || act == .seek else { return false }
      if camp == nil {
        left = l < here
        if act != .seek { start(.seek, .infinity) }
      }
      return camp == nil
    }
    if act == .walk || act == .run {
      if plan != .seek { plan = .seek }
      if act == .walk, abs(to - here) > 70 * width / 14, w.items == nil { act = .run }
      if (to < here) != left, abs(to - here) > 2 {
        head(to, act)
        return true
      }
      goal = to
      if abs(to - here) < 6 { start(.seek, .infinity) }
      return false
    }
    if act == .turn { return false }
    guard Self.emotes.contains(act) || [.idle, .seek, .stop, .stare, .watch, .point].contains(act) else { return false }
    if abs(to - here) > near {
      plan = .seek
      head(to, abs(to - here) > 70 * width / 14 && w.items == nil ? .run : .walk)
    } else {
      plan = nil
      left = l < here
      if act != .seek { start(.seek, .infinity) }
    }
    return true
  }
  // MARK: Playing
  private func fits(_ r: Romp, _ here: CGFloat, _ given: PipWorld) -> Bool {
    var w = given
    w.pet = nil
    let s = width / 14, half = NyxBrain.wide * s / 2, (hers, his) = r.reach
    let a = here - CGFloat(r.right ? his : hers) * s, b = here + CGFloat(r.right ? hers : his) * s
    return w.gaps(width).contains { $0.lowerBound <= min(a - half, here - width / 2) + 0.01 && max(b + half, here + width / 2) <= $0.upperBound + 0.01 }
  }
  // What they could play here, if she is beside him and there is room.
  private func game(_ given: PipWorld) -> Romp? {
    var w = given
    w.pet = nil
    guard pal || guest, !w.calm, !w.pointer, w.closed, w.items == nil, !errand, lost == nil, let here = x, let p = w.pal,
      let gap = w.gaps(width).first(where: { $0.contains(here) })
    else { return nil }
    let s = width / 14, right = p > here, at = Double(abs(p - here) / s), half = NyxBrain.wide / 2
    // The fire is on the other side, or there is none.
    if let c = camp, c.fire, c.left != right { return nil }
    func room(_ r: Bool) -> Double { Double((r ? gap.upperBound - here : here - gap.lowerBound) / s - half) }
    guard (14...46).contains(at), room(right) >= Romp.least else { return nil }
    return Romp(right: right, begin: at, far: room(right), both: camp == nil && room(!right) > Romp.near + 1, random: random)
  }
  private mutating func play(_ r: Romp) {
    romp = r
    rested = 0
    left = !r.right
    start(.romp, r.length)
  }
  // She was called away.
  mutating func quit() { start(.idle, 0.6) }
  // MARK: The camp
  private mutating func tidy(_ pot: Bool, _ w: PipWorld) {
    cooked = pot
    camp?.paused = nil
    if let c = camp { left = c.left }
    start(.tidy, w.calm ? 0.1 : pot ? 1.8 : 0.9)
  }
  // Sits down to one of the longer things.
  private mutating func take(_ a: Act, _ w: PipWorld) {
    switch a {
    case .cook: start(.cook, demo ? 25 : between(36, 58))
    case .grill: start(.grill, demo ? 19 : w.calm ? between(20, 40) : between(20, 30))
    default: start(.guitar, demo ? 15 : between(18, 48))
    }
  }
  private var spot: Camp?
  // The whole gap around him, not only where his middle can be.
  private func room(_ mine: PipWorld.Span) -> PipWorld.Span { mine.lowerBound - width / 2...mine.upperBound + width / 2 }
  private func fits(_ c: Camp, _ mine: PipWorld.Span, fire: Bool) -> Bool {
    let s = width / 14, r = room(mine)
    let far = c.seat + (c.left ? -1 : 1) * (Self.away + Self.hearth) * s
    let ends = fire ? [c.seat - Self.half * s, c.seat + Self.half * s, far] : [c.seat - Self.half * s, c.seat + Self.half * s]
    return ends.min()! >= r.lowerBound - 0.01 && ends.max()! <= r.upperBound + 0.01
  }
  // The best place for a camp close to this point. Without room for a fire, at least the bag.
  private func site(_ w: PipWorld, _ mine: PipWorld.Span, near x: CGFloat) -> Camp? {
    if party, let seat { return fits(seat, mine, fire: seat.fire) ? seat : nil }
    let s = width / 14, r = room(mine)
    for fire in [true, false] {
      for side in [left, !left] {
        let a = r.lowerBound + (side && fire ? Self.away + Self.hearth : Self.half) * s
        let b = r.upperBound - (!side && fire ? Self.away + Self.hearth : Self.half) * s
        if a <= b {
          // Not right at the island or the end of the screen, if there is a choice.
          let calm = min(30 * s, (b - a) / 2)
          return Camp(seat: min(b - calm, max(a + calm, x)), left: side, fire: fire)
        }
      }
    }
    return nil
  }
  // Something shows where the camp is: keep what fits, or pack up quickly.
  private mutating func covered(_ w: PipWorld, _ mine: PipWorld.Span) -> Bool {
    guard let c = camp, act != .pack else { return false }
    if fits(c, mine, fire: c.fire) { return false }
    if fits(c, mine, fire: false) {
      camp?.fire = false
      return false
    }
    plan = nil
    rushing = false
    if w.calm {
      camp = nil
      rest(w)
    } else {
      hurry = !party
      start(.pack, 0.6)
    }
    return true
  }
  // Evening and night. False when he should do what he does by day.
  private mutating func night(_ w: PipWorld, _ mine: PipWorld.Span, _ here: CGFloat) -> Bool {
    guard w.night != .day else {
      guard camp != nil else { return false }
      if w.calm { camp = nil; return false }
      start(.pack, 2.4)
      return true
    }
    // Another seat is his now.
    if guest, let c = camp, let seat, abs(c.seat - seat.seat) > 1 || c.left != seat.left { camp = nil }
    if party, camp == nil {
      if let seat { return join(seat, w, mine, here) }
      if guest {
        // No room at the fire. He rests where he is.
        guard w.night == .sleep else { return false }
        let own = Camp(seat: here, left: left, lit: true, fire: false, guest: true)
        !w.calm && fits(own, mine, fire: false) ? settle(own) : start(.sleep, between(10, 25))
        return true
      }
    }
    guard var c = camp else {
      guard let site = site(w, mine, near: here) else {
        guard w.night == .sleep else { return false }
        start(.sleep, between(10, 25))
        return true
      }
      if w.calm {
        guard abs(site.seat - here) < 1 || fits(Camp(seat: here, left: site.left), mine, fire: site.fire) else {
          // He doesn't walk with Reduce Motion, so he fades over to where there is room.
          moved = true
          aim = site.seat
          start(.fadeOut, 0.25)
          return true
        }
        camp = Camp(seat: here, left: site.left, lit: true, fire: site.fire)
        left = site.left
        start(w.night == .sleep ? .bag : .camp, w.night == .sleep ? .infinity : between(20, 40))
      } else if site.fire {
        start(.gather, 2.2)
      } else if w.night == .evening {
        return false
      } else {
        spot = site
        plan = .light
        abs(site.seat - here) < 2 ? settle(site) : head(site.seat, .walk)
      }
      return true
    }
    if abs(here - c.seat) > 1 {
      plan = .camp
      head(c.seat, .walk)
      return true
    }
    left = c.left
    // There is room for the fire again, or it was never lit.
    if !c.fire, !w.calm, !guest {
      c.fire = true
      if fits(c, mine, fire: true) {
        c.lit = false
        c.embers = false
        camp = c
        start(.light, 2.6)
        return true
      }
    } else if c.fire, !c.lit {
      start(.light, 2.6)
      return true
    }
    if w.night == .sleep {
      start(w.calm ? .bag : .unroll, w.calm ? .infinity : 1.5)
      return true
    }
    camp?.embers = false
    if let p = c.paused {
      camp?.paused = nil
      if p.act != .guitar, !c.fire { return pause(w) }
      start(p.act, p.length)
      t = p.t
      return true
    }
    if demo, !w.calm, c.fire, shown < 4 {
      shown += 1
      if shown < 4 {
        take([.guitar, .cook, .grill][shown - 1], w)
        return true
      } else if let r = game(w) {
        play(r)
        return true
      }
    }
    var options: [(Act, Double)] = [
      (.camp, 3), (.toast, 2.4), (.poke, 1.2), (.gaze, 1.4), (.yawn, 0.3), (.nod, w.music ? 1 : 0), (.walk, w.calm || w.items != nil ? 0 : 0.5),
    ]
    if w.calm { options = [(.camp, 2), (.toast, 1), (.gaze, 1), (.guitar, 0.8), (.grill, 0.6)] }
    // Not again before a while has passed. With music on he likes to play along.
    if !w.calm, c.age - c.played > (w.music ? 25 : 60) { options.append((.guitar, w.music ? 4 : 2.2)) }
    if !w.calm, c.fire, c.age - c.ate > 150 { options += [(.cook, 1.3), (.grill, 1.1)] }
    let game = rested > 60 ? game(w) : nil
    if game != nil { options.append((.romp, 2.4)) }
    if guest {
      // The cooking is up to whose fire it is.
      options = options.filter { ![.poke, .cook, .grill].contains($0.0) && (c.near || $0.0 != .toast) && !(demo && $0.0 == .guitar) }
    }
    if party { options = options.filter { $0.0 != .walk && !(tune && $0.0 == .guitar) } }
    options = options.filter { $0.0 != last && (c.fire || $0.0 != .grill) }
    var r = random() * options.reduce(0) { $0 + $1.1 }
    switch options.first(where: { r -= $0.1; return r < 0 })?.0 ?? .camp {
    case .toast: start(.toast, w.calm ? between(15, 40) : between(4, 10))
    case .poke: start(.poke, between(1.6, 3))
    case .gaze: start(.gaze, w.calm ? between(15, 40) : between(3, 8))
    case .yawn: start(.yawn, 1.3)
    case .nod: start(.nod, between(3, 8))
    case .romp: play(game!)
    case .guitar: take(.guitar, w)
    case .cook: take(.cook, w)
    case .grill: take(.grill, w)
    case .walk:
      last = .walk
      let to = min(mine.upperBound, max(mine.lowerBound, here + (c.left ? 1 : -1) * CGFloat(between(30, 80)) * width / 14))
      if abs(to - here) < 8 { start(.camp, between(5, 12)) } else { head(to, .walk) }
    default: start(.camp, w.calm ? between(20, 40) : between(5, 14))
    }
    return true
  }
  private mutating func pause(_ w: PipWorld) -> Bool {
    rest(w)
    return true
  }
  // Only the sleeping bag.
  private mutating func settle(_ c: Camp) {
    plan = nil
    camp = c
    left = c.left
    start(.unroll, 1.5)
  }
  // Sits down at somebody else's fire.
  private mutating func sit(_ s: Camp, _ w: PipWorld) {
    camp = s
    // Exactly there, so the next one finds his room.
    x = s.seat
    left = s.left
    w.night == .sleep ? start(w.calm ? .bag : .unroll, w.calm ? .infinity : 1.5) : start(.camp, w.calm ? between(20, 40) : between(3, 8))
  }
  // On the way to his seat. Everyone goes to the next free place until the way is clear.
  private mutating func join(_ s: Camp, _ w: PipWorld, _ mine: PipWorld.Span, _ here: CGFloat) -> Bool {
    let clear = fits(s, mine, fire: s.fire), there = places(w).contains { $0.lowerBound - 0.01 <= s.seat && s.seat <= $0.upperBound + 0.01 }
    func fade() {
      stuck = 0
      moved = true
      aim = s.seat
      start(.fadeOut, 0.25)
    }
    if clear, abs(here - s.seat) < (w.calm ? 1 : 2) {
      stuck = 0
      if s.guest { sit(s, w) } else if w.calm {
        camp = s
        camp?.lit = true
        left = s.left
        start(w.night == .sleep ? .bag : .camp, w.night == .sleep ? .infinity : between(20, 40))
      } else {
        start(.gather, 2.2)
      }
      return true
    }
    if w.calm {
      there ? fade() : start(.idle, 4)
      return true
    }
    if clear {
      stuck = 0
      if !s.guest { start(.gather, 2.2) } else {
        spot = s
        plan = .light
        head(s.seat, .walk)
      }
      return true
    }
    stuck += 1
    if stuck > 7, there {
      fade()
      return true
    }
    let to = min(mine.upperBound, max(mine.lowerBound, s.seat))
    if abs(to - here) > 3 {
      plan = .stare
      head(to, .walk)
    } else {
      left = s.seat < here
      start(.look, between(0.7, 1.2))
    }
    return true
  }
  // What the others are doing. True when it changes what he does.
  private mutating func along(_ here: CGFloat) -> Bool {
    if camp != nil {
      if guest, act == .bag, let seat, let c = camp, abs(c.seat - seat.seat) > 1 {
        start(.rise, 0.9)
        return true
      }
      guard [.camp, .toast, .gaze, .nod].contains(act) else { return false }
      if feast, guest {
        start(.sup, between(5, 8))
        return true
      }
      if tune, act != .nod, t > 0.6 {
        start(random() < 0.8 ? .listen : .nod, between(4, 10))
        return true
      }
      return false
    }
    guard let a = attend, abs(a - here) > 4, urgent ? open && act != .watch : act == .idle && watched > 9 else { return false }
    watched = 0
    left = a < here
    start(.watch, between(2, 4))
    return true
  }
  private var aim: CGFloat?
  private func size(_ s: PipWorld.Span) -> CGFloat { s.upperBound - s.lowerBound }
  private mutating func nearest(_ here: CGFloat, _ places: [PipWorld.Span]) -> PipWorld.Span? {
    if let a = aim, act == .gone {
      aim = nil
      if let p = places.first(where: { $0.contains(a) }) {
        x = a
        return a...a.clamped(p)
      }
    }
    return places.min { Self.distance(here, $0) < Self.distance(here, $1) }
  }
  private mutating func go(_ a: Act) { start(a, .infinity) }
  // Sets off for a place, turning around first if needed.
  private mutating func head(_ to: CGFloat, _ a: Act) {
    guard let here = x else { return }
    goal = to
    if (to < here) != left {
      next = a
      start(.turn, 0.18)
    } else {
      go(a)
    }
  }
  private mutating func choose(_ w: PipWorld, _ mine: PipWorld.Span?, _ places: [PipWorld.Span]) {
    guard let here = x, let mine else { return rest(w) }
    if night(w, mine, here) { return }
    var options: [(Act, Double)] = [
      (.look, 1), (.sit, 0.8), (.wave, 0.6), (.yawn, 0.5 / energy), (.jump, 0.5 * energy),
      (.swing, 0.8), (.dance, w.music ? 1.4 * energy : 0), (.nod, w.music ? 1.6 : 0), (.polish, 0.7),
      (.warm, 0.5), (.stretch, 0.5), (.peek, w.peeks ? 0.7 : 0),
    ]
    if who == .corin {
      options = options.filter { ![.swing, .polish].contains($0.0) }
      options += [(.prop, 0.9), (.boot, 0.5), (.wrap, 0.5), (.hair, 0.6)]
      if let p = w.pal, abs(p - here) < 21 * width / 14, abs(p - here) > 14 * width / 14 { options.append((.pet, 1.2)) }
    }
    if guest { options = options.filter { $0.0 != .pet } }
    if party, !w.calm, !w.pointer, w.items == nil, let friend, (30...420).contains(abs(friend - here) * 14 / width) { options.append((.visit, 2.2 * energy)) }
    let game = rested > 45 ? game(w) : nil
    if game != nil { options.append((.romp, 2.2)) }
    // Close to the closed island he may knock.
    plan = nil
    let edge = self.edge(w, mine)
    if !w.calm, !w.pointer, w.closed, w.items == nil, !barred, let edge, size(mine) > 60 {
      options.append((.knock, abs(edge - here) < 160 ? 1.6 : 0.4))
    }
    if w.calm { options = [(.look, 1), (.sit, 1), (.wave, 0.6), (.yawn, 0.4)] }
    let room = size(mine)
    if !w.calm && !w.pointer || w.items != nil && !w.calm {
      if room >= 2 { options.append((.walk, w.items == nil ? 4 : 1.5)) }
      if room >= 120 && w.items == nil { options.append((.run, 1.3 * energy)) }
    }
    // Not the same thing twice in a row.
    options = options.filter { $0.0 != last }
    var r = random() * options.reduce(0) { $0 + $1.1 }
    let pick = options.first { r -= $0.1; return r < 0 }?.0 ?? .look
    switch pick {
    case .walk, .run:
      last = .idle
      // Mostly on in the same direction, and never too close to be worth it.
      let reach = CGFloat(pick == .run ? between(110, 420) : between(20, 170))
      let on = random() < 0.65
      var to = here + (left == on ? -reach : reach)
      if !mine.contains(to) { to = here + (left == on ? reach : -reach) }
      to = min(mine.upperBound, max(mine.lowerBound, to))
      if abs(to - here) < min(2, room / 2) { return start(.look, between(1, 2)) }
      head(to, pick)
    case .knock:
      guard let edge else { return rest(w) }
      // Leaves room for the door between him and the island.
      let step = Self.doorWidth * width / 14 + 1
      let to = here < w.solid.lowerBound ? edge - step : edge + step
      plan = .knock
      if abs(to - here) < 1 {
        plan = nil
        return begin(.knock, w)
      }
      head(to, .walk)
    case .visit:
      last = .idle
      let to = min(mine.upperBound, max(mine.lowerBound, friend! + (here > friend! ? 24 : -24) * width / 14))
      if abs(to - here) < 3 { return start(.look, between(1, 2)) }
      head(to, abs(to - here) > 120 && random() < 0.6 ? .run : .walk)
    case .romp: play(game!)
    case .polish: start(.polish, between(2, 4))
    case .warm: start(.warm, between(2, 4))
    case .nod: start(.nod, between(3, 9))
    case .stretch: start(.stretch, 1.8)
    case .prop: start(.prop, between(3, 8))
    case .boot: start(.boot, between(1.8, 2.6))
    case .wrap: start(.wrap, between(1.2, 2))
    case .hair: start(.hair, 1.1)
    case .pet:
      if let p = w.pal { left = p < here }
      start(.pet, between(2, 4))
    case .peek: start(.peek, 3.8)
    case .look: start(.look, between(1.2, 3))
    case .sit: start(.sit, between(4, 14))
    case .wave: start(.wave, between(1.2, 2.2))
    case .yawn: start(.yawn, 1.3)
    case .jump: start(.jump, random() < 0.3 ? 0.9 : 0.45)
    case .swing: start(.swing, between(1.2, 2.6))
    case .dance: start(.dance, between(3, 8))
    default: rest(w)
    }
  }

  // Seconds from one beat of his foot to the next.
  var tempo: Double { lively ? 0.22 : 0.3 }
  // The picture for this moment.
  func pose(calm: Bool) -> PipPose {
    var p = PipPose()
    if carrying { p.sticks = 3 }
    func beat(_ seconds: Double, _ count: Int) -> Int { calm ? 0 : Int(t / seconds) % count }
    let breath = beat(0.9, 2)
    p.scarf = .hang(breath)
    switch act {
    case .idle, .fadeIn, .fadeOut, .gone:
      p.sink = breath
      if !calm && t.truncatingRemainder(dividingBy: 3.4) > 3.25 { p.eyes = .closed }
    case .walk:
      let n = beat(heavy ? 0.22 : 0.15, 4)
      p.legs = .step(n)
      p.scarf = .trail(n % 2)
      p.lift = 0
    case .run:
      let n = beat(heavy ? 0.12 : 0.085, 4)
      p.legs = .run(n)
      p.scarf = .fly(beat(0.11, 3))
      p.lantern = .forward
      p.lean = 2
      p.lift = n % 2 == 0 ? 1 : 0
    case .turn: p.facesYou = true
    case .stop:
      p.legs = .brace
      p.scarf = .trail(0)
      p.lantern = .forward
      p.lean = -1
    case .sit:
      p.legs = .sit
      if !calm && t.truncatingRemainder(dividingBy: 4) > 3 { p.eyes = .up }
    case .wave:
      p.facesYou = true
      p.hand = .up(beat(0.18, 2))
    case .yawn:
      p.eyes = .closed
      p.mouth = t > 0.25 && t < 1.05
      p.hand = p.mouth ? .mouth : .rest
    case .sleep:
      p.legs = .sit
      p.eyes = .closed
      p.sink = beat(1.3, 2)
      p.dream = calm ? 0 : Int(t / 0.7) % 4
    case .jump:
      let one = t.truncatingRemainder(dividingBy: 0.45) / 0.45
      if one < 0.2 || one > 0.85 {
        p.sink = 1
      } else {
        p.legs = .tuck
        p.scarf = .trail(0)
        p.lantern = .high
        p.lift = Int((sin((one - 0.2) / 0.65 * .pi) * 5).rounded())
      }
    case .look:
      let n = calm ? 0 : Int(t / 0.55) % 4
      p.eyes = [.behind, .behind, .open, .up][n]
    case .swing: p.lantern = [.forward, .high, .forward, .back][beat(0.2, 4)]
    case .dance:
      let n = beat(0.24, 4)
      p.facesYou = true
      p.legs = n % 2 == 0 ? .stand : .step(n)
      p.sink = n % 2
      p.lean = [0, 1, 0, -1][n]
      p.hand = .up(n / 2)
      p.lantern = n < 2 ? .high : .hold
    case .against:
      p.legs = .against
      p.eyes = !calm && t.truncatingRemainder(dividingBy: 5) > 2.5 ? .closed : .open
    case .polish: p.lantern = .polish(beat(0.22, 2))
    case .warm: p.hand = .rub(beat(0.2, 2))
    case .nod:
      p.sink = beat(0.28, 2)
      p.eyes = .closed
    case .stretch:
      p.facesYou = true
      if t > 0.3 && t < 1.5 {
        p.hand = .up(0)
        p.lantern = .high
        p.eyes = .closed
      } else {
        p.sink = 1
      }
    case .prop:
      p.lantern = .prop
      if !calm && t.truncatingRemainder(dividingBy: 4) > 3 { p.eyes = .up }
    case .boot:
      p.legs = .kneel
      p.hand = .boot(beat(0.25, 2))
    case .wrap: p.hand = .wrap(beat(0.3, 2))
    case .hair:
      p.hand = .hair(beat(0.3, 3))
      p.eyes = t < 0.7 ? .closed : .open
    case .pet:
      p.legs = .kneel
      p.hand = .pet(beat(0.25, 2))
    case .watch: p.eyes = .up
    case .stare: p.eyes = beat(0.7, 2) == 1 ? .up : .open
    case .point: p.hand = beat(0.4, 3) < 2 ? .point : .rest
    case .knock: p.hand = t > 0.2 && beat(0.16, 2) == 0 && t < 1 ? .point : .rest
    case .opening, .inside: break
    case .enter, .leave:
      p.legs = .step(beat(0.15, 4))
    case .ring:
      p.facesYou = true
      p.lantern = who != .corin ? .ring([-1, 0, 1, 0][beat(0.1, 4)]) : roars ? .hold : .ring([1, 0][beat(0.15, 2)])
    case .tell: p.facesYou = true
    case .peek:
      // Down, left, right, a blink, and up again.
      p.peek = max(1, Int((9 * min(1, t / 0.45, max(0, length - t) / 0.35)).rounded()))
      p.glance = t < 0.8 ? 0 : t < 1.6 ? -1 : t < 2.5 ? 1 : 0
      p.eyes = t > 2.7 && t < 2.9 ? .closed : .open
    case .gather:
      p.legs = .kneel
      p.hand = .boot(beat(0.3, 2))
      p.sticks = calm ? 3 : min(3, Int(t / 0.7))
    case .light:
      p.legs = .kneel
      p.hand = .rub(beat(0.1, 2))
    case .camp:
      p.legs = .sit
      if !calm && t.truncatingRemainder(dividingBy: 3.8) > 3.65 { p.eyes = .closed }
    case .toast:
      p.legs = .sit
      p.hand = .rub(beat(0.45, 2))
    case .poke:
      p.legs = .sit
      p.hand = .point
      p.poke = beat(0.3, 2)
    case .gaze:
      p.legs = .sit
      p.eyes = .up
    case .guitar:
      p.legs = .sit
      p.hand = .busy
      p.lantern = .away
      if tuning {
        p.play = .init(tune: true)
        p.eyes = beat(0.8, 2) == 0 ? .closed : .up
      } else {
        let n = beat(tempo, 16)
        p.play = .init(strum: [0, 2, 1, 2][n % 4], fret: [0, 0, 1, 1, 2, 2, 1, 0][n / 2], tap: n % 2 == 1)
        p.sink = n % 4 == 2 ? 1 : 0
        p.eyes = n < 10 ? .open : .closed
      }
    case .cook, .grill:
      p.legs = .sit
      p.hand = .busy
      p.lantern = .away
      switch stage {
      case .sticks, .hang:
        p.legs = .kneel
        p.hand = .boot(beat(0.25, 2))
      case .stir: p.meal = .stir(beat(0.4, 2))
      case .add: p.meal = .add(beat(0.3, 2))
      case .taste:
        p.meal = .taste
        p.eyes = .closed
      case .eat:
        p.meal = .eat(beat(0.7, 2))
        p.eyes = beat(0.7, 2) == 0 ? .closed : .open
      case .share: p.meal = .share
      case .hold:
        p.meal = .skewer(beat(1.3, 2))
        if !calm && t.truncatingRemainder(dividingBy: 7) > 5.5 { p.eyes = .up }
      case .bite(let n):
        p.meal = .bite(n)
        p.sink = beat(0.35, 2)
        p.eyes = beat(0.35, 2) == 0 ? .open : .closed
      case .wait, nil: p.hand = .rub(beat(0.45, 2))
      }
    case .gripped: p = .pressed(anger, t, sits: camp != nil, calm: calm)
    case .startle:
      p = .pressed(0, t, sits: camp != nil, calm: calm)
      p.lift = !calm && t < 0.14 ? 1 : 0
    case .sulk:
      p.legs = .sit
      p.lantern = .away
      p.hand = .busy
      p.arms = .crossed
      p.mood = 1
      p.eyes = .closed
    case .seek: p.eyes = .up
    case .romp: if let romp { p = romp.frame(t).he }
    case .held, .visit: break
    case .meet: p = staged
    case .listen:
      p.legs = .sit
      p.sink = beat(0.44, 2)
      p.lean = [0, 0, 1, 1][beat(0.44, 4)]
      p.eyes = beat(2.2, 3) == 1 ? .open : .closed
    case .sup:
      p.legs = .sit
      p.hand = .busy
      p.lantern = .away
      p.meal = .eat(beat(0.7, 2))
      p.eyes = beat(0.7, 2) == 0 ? .closed : .open
    case .lay, .tidy:
      p.legs = .kneel
      p.lantern = .away
      p.hand = .boot(beat(0.2, 2))
    case .unroll:
      p.legs = .kneel
      p.roll = calm ? 2 : min(2, Int(t / 0.5))
    case .bag:
      p.eyes = .closed
      p.bag = beat(1.8, 2)
    case .rise:
      p.legs = t < 0.6 ? .sit : .stand
      p.eyes = t < 0.3 ? .closed : .open
    case .wake:
      if t < 1 {
        p.legs = .sit
        p.eyes = t < 0.5 ? .closed : .open
      } else {
        p.facesYou = true
        p.hand = .up(0)
        p.lantern = .high
        p.eyes = .closed
        p.mouth = t > 1.3 && t < 2.2
      }
    case .pack:
      p.legs = .kneel
      p.hand = .boot(beat(0.2, 2))
      p.roll = length < 1 ? 0 : max(0, 2 - Int(t / 0.7))
    case .hop:
      p.legs = .tuck
      p.scarf = .trail(0)
      p.lift = Int((sin(min(1, t / length) * .pi) * 5).rounded())
    }
    return p
  }
}
extension CGFloat {
  fileprivate func clamped(_ s: PipWorld.Span) -> CGFloat { Swift.min(s.upperBound, Swift.max(s.lowerBound, self)) }
}

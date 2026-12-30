import Foundation

// What the character says when an AI has finished something. Written for Orbit. Which task it was is in
// the Finished list.
enum Phrases {
  static let all = [
    "Your task is done!", "All finished!", "Done! Come and have a look.", "That's ready for you.", "Finished, just like you asked.",
    "Good news, it's done!", "One less thing to do!", "Ready when you are.", "Job done!", "It's all wrapped up.",
    "That one is finished.", "Everything is finished.", "You can check it now.", "Done! That was the last step.", "Another one off the list!",
  ]
  static let key = "Phrases left"
  static let last = "Phrase last"
  // Each once before any comes again, also after a restart, and never the same twice in a row.
  static func next(_ random: () -> Double = { Double.random(in: 0..<1) }) -> String {
    var left = (defaults.array(forKey: key) as? [Int] ?? []).filter(all.indices.contains)
    if left.isEmpty { left = Array(all.indices) }
    // All of them are new again, only not the one he just said.
    let old = defaults.object(forKey: last) as? Int, can = left.count == all.count ? left.filter { $0 != old } : left
    let n = can[min(can.count - 1, Int(random() * Double(can.count)))]
    left.removeAll { $0 == n }
    defaults.set(left, forKey: key)
    defaults.set(n, forKey: last)
    return all[n]
  }
  static func several(_ n: Int) -> String { "\(n) tasks are done!" }
}

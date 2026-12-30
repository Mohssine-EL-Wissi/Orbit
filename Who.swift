import SwiftUI

// Who lives in the strip.
enum Who: String, CaseIterable {
  case corin = "Corin", rook = "Rook", pip = "Pip"
  init(_ m: Model) { self = Who(rawValue: m.str("Character")) ?? .corin }
  var key: String { "Name " + rawValue }
  static let panther = "Name Nyx"
  static let longest = 20
  // What you typed, as one short plain line. Empty means the usual name.
  static func clean(_ s: String) -> String {
    let plain = s.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) && !CharacterSet.newlines.contains($0) }
    let line = String(String.UnicodeScalarView(plain)).trimmingCharacters(in: .whitespaces)
    return String(line.prefix(longest)).trimmingCharacters(in: .whitespaces)
  }
  static func name(_ key: String, _ usual: String) -> String {
    let s = clean(defaults.string(forKey: key) ?? "")
    return s.isEmpty ? usual : s
  }
  var name: String { Self.name(key, rawValue) }
  static var pantherName: String { name(panther, "Nyx") }
  func dots(_ p: PipPose) -> [Character?] {
    switch self {
    case .corin: p.extras(CorinArt(p).dots, self)
    case .rook: p.extras(RookArt(p).dots, self)
    case .pip: p.extras(PipArt(p).dots, self)
    }
  }
  var colors: [Character: UInt32] {
    Self.palettes[self]!
  }
  private static let palettes: [Who: [Character: UInt32]] = [
    .corin: CorinArt.colors, .rook: RookArt.colors, .pip: PipArt.colors,
  ].mapValues { $0.merging(PipPose.extraColors) { a, _ in a } }
  // Corin moved in with this version. That happens once, and later choices stay.
  static func moveIn() {
    guard !defaults.bool(forKey: "Corin moved in") else { return }
    defaults.set(true, forKey: "Corin moved in")
    defaults.set(Who.corin.rawValue, forKey: "Character")
  }
}

struct NameField: View {
  let title: String
  let key: String
  let usual: String
  @State private var text = ""
  var body: some View {
    HStack {
      Text(verbatim: title)
      Spacer()
      TextField(title, text: $text, prompt: Text(verbatim: usual).foregroundStyle(UI.dim)).frame(width: 150)
        .accessibilityLabel(title)
        .onChange(of: text) {
          if text.count > Who.longest { text = String(text.prefix(Who.longest)) }
          let name = Who.clean(text)
          guard name != defaults.string(forKey: key) ?? "" else { return }
          name.isEmpty ? defaults.removeObject(forKey: key) : defaults.set(name, forKey: key)
          host.m.keyRevision += 1
        }
    }
    .onAppear { text = Who.clean(defaults.string(forKey: key) ?? "") }
  }
}

import SwiftUI

// One set of sizes, type and colors for every screen.
enum UI {
  static let gap: CGFloat = 8
  static let pad: CGFloat = 12
  static let radius: CGFloat = 12
  static let small: CGFloat = 8
  static let control: CGFloat = 28
  static let sidebar: CGFloat = 148
  // The narrowest bar has only icons. Between that and `named` a name would be cut off.
  static let icons: CGFloat = 42
  static let named: CGFloat = 118

  static let title = Font.system(size: 20, weight: .semibold)
  static let heading = Font.system(size: 13, weight: .semibold)
  static let body = Font.system(size: 13)
  static let note = Font.system(size: 11)

  // White on neutral greys. Text on a white fill is always `ink`.
  static let page = Color.black
  static let ink = Color(white: 0.07)
  static let dim = Color.white.opacity(0.62)
  static let card = Color.white.opacity(0.1)
  static let field = Color.white.opacity(0.11)
  static let fill = Color.white.opacity(0.14)
  static let hover = Color.white.opacity(0.2)
  static let press = Color.white.opacity(0.27)
  static let line = Color.white.opacity(0.13)
  static let ring = Color.white.opacity(0.7)
  // For the few system controls that take a tint. White here would hide their white parts.
  static let tint = Color(white: 0.5)
  // Colors that mean something.
  static let saved = Color(red: 0.19, green: 0.82, blue: 0.35)
  static let warning = Color.orange
  static let danger = Color(red: 1, green: 0.55, blue: 0.52)

  static let quick = Animation.easeOut(duration: 0.14)
}
let accent = Color.white

extension View {
  func tile() -> some View {
    self.padding(UI.pad).background(UI.card, in: RoundedRectangle(cornerRadius: UI.radius))
  }
}

// Every button in Orbit. Hover, pressed, focus and disabled look the same everywhere.
struct Press: ButtonStyle {
  enum Kind: Equatable {
    case primary, secondary, icon, danger, link, card
    // Draws its own background.
    case label
    case row(selected: Bool)
  }
  let kind: Kind
  // Off where a container handles the keyboard and the selection already shows the place.
  let ring: Bool
  init(_ kind: Kind, ring: Bool = true) {
    self.kind = kind
    self.ring = ring
  }
  func makeBody(configuration: Configuration) -> some View {
    Face(given: kind, ring: ring, pressed: configuration.isPressed, label: configuration.label)
  }
  static func text(_ kind: Kind, hover: Bool) -> Color {
    switch kind {
    case .primary: return UI.ink
    case .danger: return hover ? UI.danger : .white
    case .link: return hover ? .white : UI.dim
    case .row(let selected): return selected || hover ? .white : .white.opacity(0.8)
    default: return .white
    }
  }
  static func background(_ kind: Kind, hover: Bool, pressed: Bool) -> Color {
    switch kind {
    case .primary: return Color(white: pressed ? 0.72 : hover ? 0.86 : 1)
    case .secondary: return pressed ? UI.press : hover ? UI.hover : UI.fill
    case .icon: return pressed ? UI.press : hover ? UI.fill : .clear
    case .danger: return pressed ? UI.fill : hover ? UI.card : .clear
    case .link, .label: return .clear
    case .card: return pressed ? UI.hover : hover ? UI.fill : UI.card
    case .row(let selected):
      return selected ? UI.hover : pressed ? UI.fill : hover ? UI.card : .clear
    }
  }
  private struct Face<Label: View>: View {
    let given: Kind
    let ring: Bool
    let pressed: Bool
    let label: Label
    @State private var hover = false
    @Environment(\.isEnabled) private var enabled
    @Environment(\.isFocused) private var focused
    // A disabled white button would look like a grey one that works.
    var kind: Kind { given == .primary && !enabled ? .secondary : given }
    var radius: CGFloat {
      switch kind {
      case .card: return UI.radius
      case .icon, .danger: return 6
      default: return UI.small
      }
    }
    @ViewBuilder var sized: some View {
      switch kind {
      case .primary, .secondary:
        label.font(.system(size: 13, weight: kind == .primary ? .semibold : .regular)).lineLimit(1)
          .padding(.horizontal, UI.pad).frame(height: UI.control)
      case .icon, .danger: label.frame(minWidth: 22, minHeight: 22)
      default: label
      }
    }
    var body: some View {
      let shape = RoundedRectangle(cornerRadius: radius)
      sized.foregroundStyle(Press.text(kind, hover: hover && enabled))
        .background(Press.background(kind, hover: hover && enabled, pressed: pressed), in: shape)
        .overlay { if focused && ring { shape.strokeBorder(UI.ring, lineWidth: 1.5) } }
        .contentShape(shape).opacity(enabled ? 1 : 0.4)
        .onHover { hover = $0 }
        .animation(UI.quick, value: hover).animation(UI.quick, value: pressed)
        .animation(UI.quick, value: kind)
    }
  }
}
func icon(_ s: String, _ help: String, danger: Bool = false, _ action: @escaping () -> Void)
  -> some View
{
  Button(action: action) { Image(systemName: s).frame(width: 22, height: 22) }
    .buttonStyle(Press(danger ? .danger : .icon)).help(help).accessibilityLabel(help)
}

struct FieldStyle: TextFieldStyle {
  func _body(configuration: TextField<Self._Label>) -> some View {
    Box { configuration.textFieldStyle(.plain) }
  }
  private struct Box<Content: View>: View {
    @ViewBuilder let content: Content
    @FocusState private var focused: Bool
    var body: some View {
      let shape = RoundedRectangle(cornerRadius: UI.small)
      content.focused($focused).font(UI.body).padding(.horizontal, 10).frame(height: UI.control)
        .background(UI.field, in: shape)
        .overlay { shape.strokeBorder(focused ? UI.ring : UI.line, lineWidth: 1) }
        .animation(UI.quick, value: focused)
    }
  }
}
func hint(_ s: String) -> Text { Text(s).foregroundColor(UI.dim) }

// On is a white track with a dark knob, so the two never blend.
struct SwitchStyle: ToggleStyle {
  func makeBody(configuration: Configuration) -> some View {
    let on = configuration.isOn
    Button {
      configuration.isOn.toggle()
    } label: {
      HStack(spacing: UI.gap) {
        configuration.label
        Spacer(minLength: UI.gap)
        Capsule().fill(on ? Color.white : UI.hover).frame(width: 30, height: 18)
          .overlay(alignment: on ? .trailing : .leading) {
            Circle().fill(on ? UI.ink : .white).frame(width: 14, height: 14).padding(2)
          }.animation(UI.quick, value: on)
      }.contentShape(Rectangle())
    }.buttonStyle(Press(.label))
      .accessibilityRepresentation {
        Toggle(isOn: configuration.$isOn) { configuration.label }.toggleStyle(.switch)
      }
  }
}

struct Dropdown: View {
  let name: String
  let options: [(value: String, title: String)]
  @Binding var selection: String
  init(_ name: String, _ options: [String], _ selection: Binding<String>) {
    self.init(name, options.map { ($0, $0) }, selection)
  }
  init(_ name: String, _ options: [(String, String)], _ selection: Binding<String>) {
    self.name = name
    self.options = options.map { (value: $0.0, title: $0.1) }
    _selection = selection
  }
  var body: some View {
    let current = options.first { $0.value == selection }?.title ?? selection
    Menu {
      ForEach(options, id: \.value) { o in
        Button {
          selection = o.value
        } label: {
          if o.value == selection { Label(o.title, systemImage: "checkmark") } else { Text(o.title) }
        }
      }
    } label: {
      HStack(spacing: 6) {
        Text(current).lineLimit(1)
        Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .semibold))
      }
    }.menuStyle(.button).buttonStyle(Press(.secondary)).menuIndicator(.hidden).fixedSize()
      .accessibilityLabel(name).accessibilityValue(current)
  }
}

struct Segments: View {
  let options: [String]
  @Binding var selection: String
  var body: some View {
    HStack(spacing: 2) {
      ForEach(options, id: \.self) { o in
        let on = o == selection
        Button {
          selection = o
        } label: {
          Text(o).font(.system(size: 12, weight: on ? .semibold : .regular)).lineLimit(1)
            .minimumScaleFactor(0.85).foregroundStyle(on ? UI.ink : .white)
            .frame(maxWidth: .infinity).frame(height: 24)
            .background(on ? Color.white : .clear, in: RoundedRectangle(cornerRadius: 6))
        }.buttonStyle(Press(.row(selected: false))).accessibilityAddTraits(on ? .isSelected : [])
      }
    }.padding(2).background(UI.field, in: RoundedRectangle(cornerRadius: UI.small))
      .animation(UI.quick, value: selection)
  }
}

struct Bar: View {
  let value: Double
  var body: some View {
    GeometryReader { g in
      Capsule().fill(UI.fill).overlay(alignment: .leading) {
        Capsule().fill(.white).frame(width: g.size.width * min(1, max(0, value)))
      }.clipShape(Capsule())
    }.frame(height: 6).accessibilityElement()
      .accessibilityValue("\(Int(min(1, max(0, value)) * 100)) percent")
  }
}

struct EmptyNote<Action: View>: View {
  let symbol: String
  let text: String
  @ViewBuilder var action: Action
  var body: some View {
    VStack(spacing: UI.pad) {
      Image(systemName: symbol).font(.system(size: 22)).foregroundStyle(UI.dim)
      Text(text).font(.system(size: 12)).foregroundStyle(UI.dim).multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true).frame(maxWidth: 320)
      action
    }.frame(maxWidth: .infinity, maxHeight: .infinity).padding(UI.gap)
  }
}
extension EmptyNote where Action == EmptyView {
  init(symbol: String, text: String) { self.init(symbol: symbol, text: text) { EmptyView() } }
}

struct MonthGrid: View {
  @Binding var day: Date
  @State private var shown: Date
  init(day: Binding<Date>) {
    _day = day
    _shown = State(initialValue: day.wrappedValue)
  }
  static func days(of month: Date, _ c: Calendar = .current) -> [Date] {
    let first = c.dateInterval(of: .month, for: month)!.start
    let lead = (c.component(.weekday, from: first) - c.firstWeekday + 7) % 7
    let start = c.date(byAdding: .day, value: -lead, to: first)!
    return (0..<42).map { c.date(byAdding: .day, value: $0, to: start)! }
  }
  var body: some View {
    let c = Calendar.current
    let letters = c.veryShortStandaloneWeekdaySymbols
    VStack(spacing: 6) {
      HStack(spacing: 0) {
        Text(shown, format: .dateTime.month(.wide).year()).font(UI.heading)
        Spacer(minLength: 0)
        icon("chevron.left", "Previous month") { move(-1) }
        icon("chevron.right", "Next month") { move(1) }
      }.padding(.leading, 4)
      LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 2)
      {
        ForEach(0..<7, id: \.self) { n in
          Text(letters[(n + c.firstWeekday - 1) % 7]).font(UI.note).foregroundStyle(UI.dim)
            .frame(height: 16).accessibilityHidden(true)
        }
        ForEach(Self.days(of: shown), id: \.self) { d in
          let on = c.isDate(d, inSameDayAs: day)
          let inside = c.isDate(d, equalTo: shown, toGranularity: .month)
          Button {
            day = d
          } label: {
            Text("\(c.component(.day, from: d))").font(.system(size: 12)).monospacedDigit()
              .foregroundStyle(on ? UI.ink : inside ? .white : .white.opacity(0.35))
              .frame(width: 24, height: 22)
              .background(on ? Color.white : .clear, in: RoundedRectangle(cornerRadius: 6))
              .overlay {
                if c.isDateInToday(d) && !on {
                  RoundedRectangle(cornerRadius: 6).strokeBorder(UI.ring, lineWidth: 1)
                }
              }
          }.buttonStyle(Press(.icon))
            .accessibilityLabel(d.formatted(date: .complete, time: .omitted))
            .accessibilityAddTraits(on ? .isSelected : [])
        }
      }
    }.onChange(of: day) { _, d in shown = d }
  }
  private func move(_ by: Int) {
    shown = Calendar.current.date(byAdding: .month, value: by, to: shown) ?? shown
  }
}

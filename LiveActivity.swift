import CoreImage
import SwiftUI

extension Model {
  var liveMusic: Bool { playing && flag("Music enabled") && flag("Live music") }
  var idleHidden: Bool { !expanded && !compactMusic && !islandTimer && recording == nil && flag("Hide idle") }
  // The closed island has something to show.
  var notchBusy: Bool { compactMusic || islandTimer || recording != nil }
}

// A cover at the size it is shown. Spotify sends 640 pixels, and 110 points is the most Orbit needs.
func cover(_ data: Data) -> NSImage? {
  guard let s = CGImageSourceCreateWithData(data as CFData, nil),
    let i = CGImageSourceCreateThumbnailAtIndex(s, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 330] as CFDictionary)
  else { return NSImage(data: data) }
  return NSImage(cgImage: i, size: .zero)
}
// Prefer the saturated colors in the cover so black borders don't mute the bars.
func coverColor(_ image: NSImage) -> Color {
  guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
    return .orange
  }
  var bytes = [UInt8](repeating: 0, count: 16 * 16 * 4)
  let drawn = bytes.withUnsafeMutableBytes { b -> Bool in
    guard
      let ctx = CGContext(
        data: b.baseAddress, width: 16, height: 16, bitsPerComponent: 8, bytesPerRow: 64,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return false }
    ctx.draw(cg, in: CGRect(x: 0, y: 0, width: 16, height: 16))
    return true
  }
  guard drawn else { return .orange }
  var bins = [SIMD4<Double>](repeating: .zero, count: 24)
  for n in stride(from: 0, to: bytes.count, by: 4) {
    let r = Double(bytes[n]) / 255
    let g = Double(bytes[n + 1]) / 255
    let b = Double(bytes[n + 2]) / 255
    let high = max(r, g, b)
    let low = min(r, g, b)
    let spread = high - low
    guard spread > 0.055, high > 0.10 else { continue }
    let sector =
      high == r ? (g - b) / spread : high == g ? 2 + (b - r) / spread : 4 + (r - g) / spread
    let index = (Int((sector * 4).rounded()) + 24) % 24
    let w = spread * sqrt(high)
    bins[index] += SIMD4(r * w, g * w, b * w, w)
  }
  guard let c = bins.max(by: { $0.w < $1.w }), c.w > 0.15 else { return .white }
  let peak = max(c.x, c.y, c.z)
  let lift = max(0, 0.35 - (0.2126 * c.x + 0.7152 * c.y + 0.0722 * c.z) / peak)
  func channel(_ x: Double) -> Double { lift + (1 - lift) * x / peak }
  return Color(red: channel(c.x), green: channel(c.y), blue: channel(c.z))
}
struct CompactNotch: View {
  @EnvironmentObject var m: Model
  @ObservedObject var pace = host.m.pace
  // Reduce Motion fades the whole island, so its contents don't fade twice.
  var fade: Double { host.calm ? 1 : m.compactFade }
  var barColor: Color {
    m.art == nil && !m.playing ? m.shownArt?.color ?? m.barColor : m.barColor
  }
  var body: some View {
    HStack(spacing: 0) {
      if let r = m.recording { ClassDot(sign: r).padding(.trailing, 6) }
      if m.compactMusic {
        Group {
          if let art = m.art ?? (m.playing ? nil : m.shownArt?.image) {
            Image(nsImage: art).resizable().scaledToFill()
          } else {
            Image(systemName: "music.note").foregroundStyle(barColor)
          }
        }.frame(width: 24, height: 24).clipShape(RoundedRectangle(cornerRadius: 4))
          .opacity(fade).accessibilityLabel(m.track)
      } else if m.flag("Logo") && !m.idleHidden {
        Image(systemName: "circle.hexagongrid.fill").foregroundStyle(.white)
      }
      Spacer(minLength: 0)
      if m.islandTimer {
        if m.str("Timer style") == "Ring" && m.mode != "Stopwatch" {
          ZStack {
            Circle().stroke(.white.opacity(0.15), lineWidth: 3)
            Circle().trim(
              from: 0, to: min(1, Double(m.seconds) / Double(max(1, m.num(m.mode) * 60)))
            )
            .stroke(m.timerTint, lineWidth: 3).rotationEffect(.degrees(-90))
          }.frame(width: 20, height: 20)
        } else {
          Text(formatTime(m.seconds)).monospacedDigit().foregroundStyle(m.timerTint)
        }
      } else if m.compactMusic {
        if m.flag("Wave") { LiveBars(color: barColor, playing: m.playing).opacity(fade) }
      } else if !m.idleHidden && m.flag("Battery") {
        Text(m.battery.components(separatedBy: " ").first ?? "")
      }
    }.padding(.horizontal, 8).frame(maxWidth: .infinity, maxHeight: .infinity)
      .clipped()
      .contentShape(Rectangle()).onTapGesture { point in
        if !m.compactMusic && point.x > host.window.frame.width * 0.78
          && m.str("Right edge") != "Default" && tabs.contains(m.str("Right edge"))
        {
          m.choose(m.str("Right edge"))
          host.show(true, true)
        } else {
          host.openIsland()
        }
      }
  }
}

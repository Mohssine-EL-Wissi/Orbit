import SwiftUI

extension Model {
  func elapsed(at date: Date) -> Double {
    min(duration, max(0, position + (playing ? date.timeIntervalSince(sampleTime) : 0)))
  }
  func updateProgress(_ fields: [String], player: String) {
    let name = fields.count > 4 ? fields[4] : ""
    if album != name { album = name }
    func number(_ index: Int) -> Double {
      guard fields.indices.contains(index),
        let v = Double(fields[index].replacingOccurrences(of: ",", with: ".")), v.isFinite
      else { return 0 }
      return max(0, v)
    }
    let raw = number(5)
    let long = min(604800, player == "Spotify" ? raw / 1000 : raw)
    if duration != long { duration = long }
    position = min(duration, number(6))
    sampleTime = Date()
  }
}

struct MusicIsland: View {
  @EnvironmentObject var m: Model
  @ObservedObject var spotify = host.m.spotify
  @ObservedObject var claude = host.m.claude
  @State private var seeking: Double?
  func time(_ seconds: Double) -> String {
    let t = Int(max(0, seconds))
    return String(format: "%d:%02d", t / 60, t % 60)
  }
  var ready: Bool {
    m.flag("Music enabled") && !m.track.isEmpty && !m.track.hasPrefix("Open ")
      && !m.track.hasPrefix("Allow ")
  }
  var details: String {
    [m.artist, m.album].filter { !$0.isEmpty }.joined(separator: " – ")
  }
  func control(_ symbol: String, _ label: String, _ action: String) -> some View {
    Button {
      host.readMusic(action)
    } label: {
      Image(systemName: symbol).font(.system(size: 18, weight: .semibold)).frame(
        width: 36, height: 30
      ).contentShape(Rectangle())
    }.buttonStyle(.plain).help(label).accessibilityLabel(label)
  }
  @ViewBuilder var body: some View {
    if claude.current != nil {
      RequestCard(claude: claude)
        .padding(.horizontal, 18).padding(.top, host.top + 8).padding(.bottom, 14)
        .foregroundStyle(.white).background(.black)
    } else if spotify.track != nil {
      PlaylistPicker(spotify: spotify) { host.closePicker() }
        .padding(.horizontal, 18).padding(.top, host.top + 8).padding(.bottom, 14)
        .foregroundStyle(.white).background(.black)
    } else {
      player
    }
  }
  var player: some View {
    VStack(spacing: 15) {
      HStack(spacing: 10) {
        icon("house.fill", "Home") {
          host.openHome()
        }
        Spacer()
        if m.str("Player") == "Spotify" && ready {
          PlaylistButton(uri: m.trackURI, spotify: spotify)
        }
        if m.str("Player") == "Music" && ready { AppleMusicButton(music: m.appleMusic) }
      }.frame(height: 22).overlay {
        // In the middle, right under the camera.
        if m.running || m.paused {
          Button {
            m.choose("Timers")
            host.show(true, true)
          } label: { FlipClock(seconds: m.seconds, color: m.timerTint).opacity(m.running ? 1 : 0.4) }
            .buttonStyle(Press(.label)).help("Open Timers").accessibilityLabel("Timer, " + formatTime(m.seconds))
        }
      }
      HStack(spacing: 20) {
        Group {
          if let image = m.art {
            Image(nsImage: image).resizable().scaledToFill()
          } else {
            RoundedRectangle(cornerRadius: 9).fill(.white.opacity(0.09)).overlay {
              Image(systemName: "music.note").font(.system(size: 31)).foregroundStyle(m.barColor)
            }
          }
        }.frame(width: 95, height: 95).clipShape(RoundedRectangle(cornerRadius: 9))
        VStack(spacing: 6) {
          Text(
            !m.flag("Music enabled")
              ? "Music is off" : m.track.isEmpty ? "Nothing playing" : m.track
          )
          .font(.system(size: 17, weight: .semibold)).lineLimit(1).truncationMode(.tail).help(
            m.track)
          Text(
            details.isEmpty ? (m.playing ? "Playing" : ready ? "Paused" : "") : details
          )
          .font(.system(size: 13, weight: .semibold)).foregroundStyle(.white.opacity(0.7))
          .lineLimit(1).help(
            details)
          if m.duration > 0 {
            TimelineView(.periodic(from: .now, by: 0.5)) { tick in
              let elapsed = seeking ?? m.elapsed(at: tick.date)
              HStack(spacing: 7) {
                Text(time(elapsed))
                GeometryReader { g in
                  let width = max(1, g.size.width)
                  Capsule().fill(.white.opacity(0.27))
                    .overlay(alignment: .leading) {
                      Capsule().fill(.white).frame(width: width * min(1, elapsed / m.duration))
                    }
                    .frame(height: 3).frame(maxHeight: .infinity).contentShape(Rectangle())
                    .gesture(
                      DragGesture(minimumDistance: 0).onChanged { v in
                        seeking = min(1, max(0, v.location.x / width)) * m.duration
                        host.lastInput = Date()
                      }.onEnded { v in
                        let seconds = Int(min(1, max(0, v.location.x / width)) * m.duration)
                        seeking = nil
                        m.position = Double(seconds)
                        m.sampleTime = Date()
                        host.readMusic("set player position to " + String(seconds))
                      })
                }.frame(height: 16)
                Text("−" + time(ceil(max(0, m.duration - elapsed))))
              }.font(.system(size: 10, weight: .semibold)).monospacedDigit().frame(maxWidth: 219)
                .padding(.top, 5)
            }
          }
          if ready {
            HStack(spacing: 13) {
              control("backward.end.fill", "Previous track", "previous track")
              control(
                m.playing ? "pause.fill" : "play.fill", m.playing ? "Pause" : "Play", "playpause")
              control("forward.end.fill", "Next track", "next track")
            }
          } else {
            Button("Open Music controls") {
              m.choose("Music")
              host.show(true, true)
            }.controlSize(.small)
          }
        }.frame(maxWidth: .infinity).padding(.trailing, 22)
        if m.flag("Wave") {
          LiveBars(color: m.barColor, large: true, playing: m.playing).offset(y: 17)
        }
      }.frame(height: 105)
      Spacer(minLength: 0)
    }.padding(.horizontal, 18).padding(.top, host.top + 8).padding(.bottom, 12)
      .foregroundStyle(.white).background(.black)
  }
}

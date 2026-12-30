import AVFoundation
import SwiftUI

var reading = false
extension Host {
  @objc func spotifyChanged(_ note: Notification) {
    let state = note.userInfo?["Player State"] as? String
    DispatchQueue.main.async {
      guard self.m.str("Player") == "Spotify", self.m.flag("Music enabled") else { return }
      if let state = state {
        self.m.playing = state.lowercased() == "playing"
        self.layout()
      }
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { self.readMusic() }
    }
  }

  func readMusic(_ action: String = "") {
    let player = m.str("Player")
    guard ["Music", "Spotify", "Safari"].contains(player), !reading || !action.isEmpty else {
      return
    }
    guard
      NSWorkspace.shared.runningApplications.contains(where: {
        $0.localizedName == player
          || $0.bundleIdentifier
            == (player == "Music"
              ? "com.apple.Music" : player == "Safari" ? "com.apple.Safari" : "com.spotify.client")
      })
    else {
      guard m.playing || m.track != "Open " + player || m.art != nil else { return }
      m.playing = false
      m.updateProgress([], player: player)
      m.trackURI = ""
      m.track = "Open " + player
      m.artist = ""
      m.art = nil
      return
    }
    reading = true
    var script =
      "tell application \"\(player)\"\n" + action
      + "\nreturn (name of current track) & linefeed & (artist of current track) & linefeed & (player state as string) & linefeed & linefeed & (album of current track) & linefeed & (duration of current track as string) & linefeed & (player position as string)"
    if player == "Spotify" {
      script = """
        tell application id "com.spotify.client"
        \(action)
        set currentState to "paused"
        if player state is playing then set currentState to "playing"
        set coverURL to ""
        try
          set coverURL to artwork url of current track
        end try
        set trackURI to ""
        try
          set trackURI to id of current track
        end try
        return (name of current track) & linefeed & (artist of current track) & linefeed & currentState & linefeed & coverURL & linefeed & (album of current track) & linefeed & (duration of current track as string) & linefeed & (player position as string) & linefeed & trackURI
        """
    }
    if player == "Safari" {
      let js =
        action == "playpause"
        ? "if(v.paused){v.play()}else{v.pause()}"
        : action == "next track"
          ? "document.querySelector('.ytp-next-button,.next-button')?.click()"
          : action.isEmpty
            ? "" : "document.querySelector('.ytp-prev-button,.previous-button')?.click()"
      script =
        "tell application \"Safari\"\nreturn do JavaScript \"(()=>{let v=document.querySelector('video,audio');if(!v)return 'No media';"
        + js
        + ";return document.title+String.fromCharCode(10)+'Safari'+String.fromCharCode(10)+(v.paused?'paused':'playing')})()\" in current tab of front window"
    }
    script += "\nend tell"
    command("/usr/bin/osascript", ["-e", script]) { s in
      reading = false
      guard self.m.flag("Music enabled"), self.m.str("Player") == player else { return }
      let a = s.components(separatedBy: "\n")
      self.m.updateProgress(a, player: player)
      let uri = player == "Spotify" && a.count > 7 ? a[7] : ""
      if self.m.trackURI != uri { self.m.trackURI = uri }
      if a.count < 3 {
        self.m.playing = false
        self.m.track =
          s.contains("-1743")
          ? "Allow Orbit to control Spotify in System Settings → Privacy & Security → Automation."
          : "Open " + player
        self.m.artist = ""
        self.m.art = nil
        return
      }
      let on = a[2].lowercased() == "playing"
      if self.m.playing != on { self.m.playing = on }
      self.layout()
      let changed = self.m.track != a[0] || self.m.artist != a[1]
      if changed {
        self.m.track = a[0]
        self.m.artist = a[1]
        // Spotify's previous cover stays until the next one has loaded.
        if player != "Spotify" { self.m.art = nil }
      }
      if player == "Spotify", a.count > 3, let url = URL(string: a[3]), url.scheme == "https" {
        if self.coverURL != url {
          self.coverTask?.cancel()
          self.coverTask = nil
          self.coverURL = url
        }
        guard self.m.art == nil || self.artURL != url, self.coverTask == nil else { return }
        self.coverTask = URLSession.shared.dataTask(with: url) { data, _, _ in
          DispatchQueue.main.async {
            guard self.coverURL == url else { return }
            self.coverTask = nil
            if let data, self.m.flag("Music enabled"), self.m.str("Player") == "Spotify",
              self.m.track == a[0]
            {
              self.m.art = NSImage(data: data)
              self.artURL = url
            } else {
              self.m.art = nil
            }
          }
        }
        self.coverTask?.resume()
      } else if player == "Spotify" {
        self.m.art = nil
      }
      guard changed else { return }
      if player == "Music" {
        let src = "tell application \"Music\" to get raw data of artwork 1 of current track"
        DispatchQueue.main.async {
          var error: NSDictionary?
          if let d = NSAppleScript(source: src)?.executeAndReturnError(&error).data {
            self.m.art = NSImage(data: d)
          }
        }
      }
    }
  }
}
struct Camera: NSViewRepresentable {
  let mirror: Bool
  class Live: NSView {
    let session = AVCaptureSession(), queue = DispatchQueue(label: "Orbit.camera")
    lazy var preview = AVCaptureVideoPreviewLayer(session: session)
    override func layout() {
      super.layout()
      preview.frame = bounds
    }
    func start(_ mirrored: Bool) {
      wantsLayer = true
      layer?.addSublayer(preview)
      preview.videoGravity = .resizeAspectFill
      guard let device = AVCaptureDevice.default(for: .video),
        let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input)
      else { return }
      session.addInput(input)
      if let c = preview.connection, c.isVideoMirroringSupported {
        c.automaticallyAdjustsVideoMirroring = false
        c.isVideoMirrored = mirrored
      }
      queue.async { self.session.startRunning() }
    }
  }
  func makeNSView(context: Context) -> Live {
    let v = Live()
    v.start(mirror)
    return v
  }
  func updateNSView(_ v: Live, context: Context) {}
  static func dismantleNSView(_ v: Live, coordinator: ()) {
    v.queue.async { v.session.stopRunning() }
  }
}
struct Studio: View {
  @EnvironmentObject var m: Model
  @State var camera = false
  var body: some View {
    switch m.tab {
    case "Mirror":
      if camera {
        Camera(mirror: m.flag("Mirror video")).clipShape(
          RoundedRectangle(cornerRadius: CGFloat(m.num("Camera radius")))
        ).overlay(alignment: .bottom) { Button("Stop camera") { camera = false }.padding() }
      } else {
        EmptyNote(symbol: "camera", text: "The camera is on only while you use it.") {
          Button("Start mirror") {
            AVCaptureDevice.requestAccess(for: .video) { ok in
              DispatchQueue.main.async {
                camera = ok
                if !ok { m.notify("Allow camera access in System Settings.") }
              }
            }
          }.buttonStyle(Press(.primary))
        }.tile()
      }
    default:
      VStack(spacing: UI.pad) {
        HStack {
          choice("Player", ["Music", "Spotify", "Safari"]).fixedSize()
          Spacer()
          Toggle("Connect", isOn: setting("Music enabled")).fixedSize()
        }
        Spacer(minLength: 0)
        if m.str("Player") == "Safari" {
          Text("Uses the current Safari tab. Requires JavaScript from Apple Events.").font(UI.note)
            .foregroundStyle(UI.dim)
        }
        if let image = m.art {
          Image(nsImage: image).resizable().scaledToFit().frame(height: 110).clipShape(
            RoundedRectangle(cornerRadius: UI.radius))
        } else {
          Image(systemName: "music.note").font(.system(size: 30)).foregroundStyle(UI.dim)
        }
        VStack(spacing: 2) {
          Text(m.track.isEmpty ? "Choose a player and connect" : m.track)
            .font(.system(size: 15, weight: .semibold)).lineLimit(2)
          Text(m.artist).foregroundStyle(.white.opacity(0.75))
        }
        HStack(spacing: 20) {
          icon("backward.fill", "Previous") { host.readMusic("previous track") }
          icon(m.playing ? "pause.fill" : "play.fill", "Play or pause") {
            host.readMusic("playpause")
          }
          icon("forward.fill", "Next") { host.readMusic("next track") }
        }.disabled(!m.flag("Music enabled"))
        Button("Open player") {
          if let u = NSWorkspace.shared.urlForApplication(
            withBundleIdentifier: m.str("Player") == "Music"
              ? "com.apple.Music"
              : m.str("Player") == "Spotify" ? "com.spotify.client" : "com.apple.Safari")
          {
            NSWorkspace.shared.open(u)
          } else {
            m.notify("Player not installed")
          }
        }
        Spacer(minLength: 0)
      }.padding(UI.pad).frame(maxWidth: .infinity, maxHeight: .infinity).background {
        if m.flag("Art"), let a = m.art {
          Image(nsImage: a).resizable().scaledToFill().blur(radius: 40).opacity(0.25)
        }
      }.background(UI.card).clipShape(RoundedRectangle(cornerRadius: UI.radius))
        .onChange(of: m.keyRevision) {
          if m.flag("Music enabled") {
            host.readMusic()
          } else {
            m.playing = false
            m.art = nil
            m.track = ""
            m.artist = ""
          }
        }
    }
  }
}

import SwiftUI

// Music and videos in a browser. macOS asks once for each browser, and only for one that is asked here.
struct Browser: Equatable {
  let id: String, name: String
  // How a window says that it is private. Safari's don't.
  var secret = "mode of w is \"incognito\""
  // shortcut: only these. Firefox can't be asked at all; others need their own script words checked first.
  static let all = [
    Browser(id: "com.brave.Browser", name: "Brave"), Browser(id: "com.google.Chrome", name: "Chrome"),
    Browser(id: "com.apple.Safari", name: "Safari", secret: ""), Browser(id: "com.microsoft.edgemac", name: "Edge"),
    Browser(id: "company.thebrowser.Browser", name: "Arc", secret: "incognito of w"),
    Browser(id: "com.vivaldi.Vivaldi", name: "Vivaldi"), Browser(id: "com.operasoftware.Opera", name: "Opera"),
    Browser(id: "org.chromium.Chromium", name: "Chromium"),
  ]
  static var current: Browser?
  // The tab that had the music, so it stays the one after you go to another tab.
  static var tab = ""
  // The one that plays stays. Otherwise the one in front, then the last one, then any that is open.
  static func pick(front: String?, running: Set<String>, last: Browser?, playing: Bool) -> Browser? {
    let open = all.filter { running.contains($0.id) }
    if playing, let last, open.contains(last) { return last }
    return open.first { $0.id == front } ?? open.first { $0 == last } ?? open.first
  }
  // A browser doesn't say when something changes, so it is asked while it plays or is in front.
  static func watch(_ m: Model) -> Bool {
    guard m.str("Player") == "Browser", m.flag("Live music"), m.flag("Music enabled") else { return false }
    let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
    return m.playing || all.contains { $0.id == front }
  }
  // The page's answer: state, title, artist, length and position, or nothing without music or video.
  static func page(_ action: String = "") -> String {
    let act: String
    switch action {
    case "playpause": act = "if(v.paused){v.play()}else{v.pause()}"
    case "next track": act = "document.querySelector('.ytp-next-button,.next-button')?.click();"
    case "previous track": act = "document.querySelector('.ytp-prev-button,.previous-button')?.click();"
    default:
      let to = Double(action.replacingOccurrences(of: "set player position to ", with: ""))
      act = to.map { "v.currentTime=\($0);" } ?? ""
    }
    return "(()=>{const l=[...document.querySelectorAll('video,audio')].filter(v=>v.readyState>0&&!v.muted);"
      + "const v=l.find(v=>!v.paused)||l.find(v=>v.currentTime>0)||l[0];if(!v)return '';" + act
      + "const d=navigator.mediaSession?.metadata,t=s=>String(s||'').replace(/\\s+/g,' ').trim().slice(0,300),n=x=>isFinite(x)?x:0;"
      + "return [v.paused?'paused':'playing',t(d?.title||document.title||location.hostname),t(d?.artist||location.hostname.replace(/^www\\./,'')),n(v.duration),n(v.currentTime)].join('\\n')})()"
  }
  // What is asked and the tab come in from outside. Nothing from a page is ever part of the script.
  var script: String {
    let safari = id == "com.apple.Safari"
    let run = safari ? "do JavaScript what in t" : "execute t javascript what"
    let add = safari ? "set end of spots to current tab of w" : """
      set shut to true
          try
            set shut to \(secret)
          end try
          if not shut then
            try
              if kept is not "" then set beginning of spots to (first tab of w whose id is kept)
            end try
            set end of spots to active tab of w
          end if
      """
    return """
      on run argv
        set {look, act, kept} to argv
        set {spots, best, pick, trouble} to {{}, "", missing value, "none"}
        tell application id "\(id)"
          with timeout of 4 seconds
            repeat with w in windows
              \(add)
            end repeat
            repeat with one in spots
              set t to contents of one
              set what to look
              try
                set s to (\(run)) as text
                if s starts with "p" then
                  if best is "" or s starts with "playing" then set {best, pick} to {s, t}
                  if s starts with "playing" then exit repeat
                end if
              on error e number n
                if n is -1743 then error e number n
                if e contains "JavaScript" then set trouble to "off"
              end try
            end repeat
            if pick is missing value then return trouble
            if act is not "" then
              set t to pick
              set what to act
              set best to (\(run)) as text
            end if
            set tabID to ""
            \(safari ? "" : "set tabID to (id of pick) as text")
            return best & linefeed & tabID
          end timeout
        end tell
      end run
      """
  }
  // What the player shows: title, artist, state, cover, album, length, position and tab.
  static func read(_ s: String) -> [String]? {
    let a = s.components(separatedBy: "\n")
    guard a.count >= 5, ["playing", "paused"].contains(a[0]) else { return nil }
    return [a[1], a[2], a[0], "", "", a[3], a[4], a.count > 5 ? a[5] : ""]
  }
  func trouble(_ s: String) -> String {
    if s.contains("-1743") { return "Allow Orbit to control \(name) in System Settings → Privacy & Security → Automation." }
    guard s == "off" else { return "Open a page with music or a video in \(name)" }
    return self.id == "com.apple.Safari"
      ? "Allow JavaScript from Apple Events in Safari: Settings → Developer."
      : "Allow JavaScript from Apple Events in \(name): menu View → Developer."
  }
}

extension Host {
  func readBrowser(_ action: String) {
    let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
    let b = Browser.pick(front: NSWorkspace.shared.frontmostApplication?.bundleIdentifier, running: running, last: Browser.current, playing: m.playing)
    if b != Browser.current { Browser.tab = "" }
    Browser.current = b
    guard let b else {
      return showBrowser(nil, running.contains("org.mozilla.firefox") ? "Open another browser. Firefox lets no app see its music." : "Open a browser")
    }
    reading = true
    command("/usr/bin/osascript", ["-e", b.script, Browser.page(), action.isEmpty ? "" : Browser.page(action), Browser.tab]) { s in
      reading = false
      guard self.m.flag("Music enabled"), self.m.str("Player") == "Browser" else { return }
      let a = Browser.read(s)
      if let a { Browser.tab = a[7] }
      self.showBrowser(a, b.trouble(s))
    }
  }
  func showBrowser(_ a: [String]?, _ trouble: String) {
    let on = a?[2] == "playing", title = a?[0] ?? trouble, artist = a?[1] ?? ""
    m.updateProgress(a ?? [], player: "Browser")
    if m.trackURI != "" { m.trackURI = "" }
    if m.track != title { m.track = title }
    if m.artist != artist { m.artist = artist }
    if m.art != nil { m.art = nil }
    if m.playing != on { m.playing = on }
    layout()
  }
}

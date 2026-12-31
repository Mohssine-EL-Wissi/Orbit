// Music in a browser. No browser is opened or asked: the scripts are compiled only, and the page part runs in a page made here.
import WebKit
let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
let suite = "local.OrbitBrowserTest"
defaults.removePersistentDomain(forName: suite)
defaults.set("Safari", forKey: "Player"); defaults.set(true, forKey: AITool.asked); defaults.set(false, forKey: "Hover")
let m = host.m
precondition(Model().str("Player") == "Browser", "the old choice moves along")
func rest(_ s: Double) { RunLoop.main.run(until: Date().addingTimeInterval(s)) }
let brave = Browser.all[0], chrome = Browser.all[1], safari = Browser.all[2]

host.window = Panel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
host.status = NSStatusBar.system.statusItem(withLength: 0); host.status.isVisible = false

// MARK: Which browser
let both: Set = [brave.id, chrome.id, "org.mozilla.firefox"]
precondition(Browser.pick(front: chrome.id, running: both, last: brave, playing: true) == brave, "the one that plays stays")
precondition(Browser.pick(front: chrome.id, running: both, last: brave, playing: false) == chrome)
precondition(Browser.pick(front: "some.app", running: both, last: chrome, playing: false) == chrome)
precondition(Browser.pick(front: chrome.id, running: [chrome.id], last: brave, playing: true) == chrome, "one that quit is let go")
precondition(Browser.pick(front: "org.mozilla.firefox", running: ["org.mozilla.firefox"], last: nil, playing: false) == nil)
m.playing = false; defaults.set("Spotify", forKey: "Player"); m.playing = true; precondition(!Browser.watch(m))
defaults.set("Browser", forKey: "Player"); precondition(Browser.watch(m)); m.playing = false

// MARK: The scripts, compiled with the words of each browser on this Mac
for b in Browser.all where NSWorkspace.shared.urlForApplication(withBundleIdentifier: b.id) != nil {
  let p = Process(), e = Pipe(), out = NSTemporaryDirectory() + UUID().uuidString + ".scpt"
  p.executableURL = URL(fileURLWithPath: "/usr/bin/osacompile"); p.arguments = ["-o", out, "-e", b.script]; p.standardError = e
  try! p.run(); p.waitUntilExit()
  precondition(p.terminationStatus == 0, b.name + String(decoding: e.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self))
  try? FileManager.default.removeItem(atPath: out); print("Compiled for", b.name)
}

// MARK: Choosing the tab, with made-up windows in place of a browser's
func act(_ windows: String, _ action: String = "", _ kept: String = "") -> String {
  var s = brave.script
  for (a, b) in [("tell application id \"com.brave.Browser\"", "tell me"), ("in windows", "in wins"), ("mode of w", "kind of w"), ("(first tab of w whose id is kept)", "my find(w, kept)"),
    ("active tab of w", "front of w"), ("execute t javascript what", "my answer(t, what)"), ("id of pick", "num of pick"), ("on run argv", "property wins : {\(windows)}\non run argv")] { precondition(s.contains(a), a); s = s.replacingOccurrences(of: a, with: b) }
  s += """

    on find(w, n)
      repeat with x in more of w
        if num of x is n then return contents of x
      end repeat
      error "no such tab"
    end find
    on answer(x, js)
      if says of x is "off" then error "Executing JavaScript through AppleScript is turned off."
      if says of x is "no" then error "no" number -1743
      if js is "act" and says of x is not "" then return "paused" & linefeed & "done"
      return says of x
    end answer
    """
  s = s.replacingOccurrences(of: "front of w", with: "face of w")
  let p = Process(), o = Pipe(); p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript"); p.arguments = ["-e", s, "look", action, kept]; p.standardOutput = o; p.standardError = o
  try! p.run(); let d = o.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit()
  return String(decoding: d, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
}
func window(_ says: String, _ n: String, more: String = "", kind: String = "normal") -> String {
  func tab(_ s: String, _ n: String) -> String { "{num:\"\(n)\", says:\"\(s)\"}" }
  return "{kind:\"\(kind)\", face:\(tab(says, n)), more:{\(more.isEmpty ? "" : tab(more, "9"))}}"
}
func expect(_ got: String, _ want: String, line: UInt = #line) { precondition(got == want, got, line: line) }
expect(act(""), "none"); expect(act(window("", "1")), "none"); expect(act(window("off", "1")), "off")
expect(act(window("paused", "1") + "," + window("playing", "2")), "playing\n2")
expect(act(window("playing", "1", kind: "incognito")), "none")
expect(act(window("", "1", more: "playing"), "", "9"), "playing\n9")
expect(act(window("playing", "1", more: "paused"), "", "9"), "playing\n1")
expect(act(window("paused", "1", more: "paused"), "act", "9"), "paused\ndone\n9")
expect(act(window("paused", "1"), "", "9"), "paused\n1")
precondition(act(window("no", "1")).contains("-1743"))

// MARK: Answers
precondition(Browser.read("none") == nil && Browser.read("off") == nil && Browser.read("") == nil && Browser.read("execution error: x (-1743)") == nil)
let evil = "\" & do shell script \"id"
host.showBrowser(Browser.read("playing\n\(evil)\nsite.com\n200\n20.5\n77"), "")
precondition(m.track == evil && m.artist == "site.com" && m.playing && m.duration == 200 && m.position == 20.5)
host.showBrowser(nil, brave.trouble("off")); precondition(m.track.hasPrefix("Allow ") && m.track.contains("Brave") && !m.playing && m.duration == 0)
precondition(brave.trouble("(-1743)").contains("Automation") && safari.trouble("none").hasPrefix("Open "))
precondition(Browser.page("rubbish; alert(1)") == Browser.page() && Browser.page("set player position to 12.5").contains("v.currentTime=12.5;"))

// MARK: The page part, in a real page with a silent sound
func wav(_ s: Int) -> String {
  let n = 8000 * s; var d = Data("RIFF".utf8)
  func le<T: FixedWidthInteger>(_ v: T) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
  le(UInt32(36 + n)); d.append(Data("WAVEfmt ".utf8)); le(UInt32(16)); le(UInt16(1)); le(UInt16(1)); le(UInt32(8000)); le(UInt32(8000)); le(UInt16(1)); le(UInt16(8))
  d.append(Data("data".utf8)); le(UInt32(n)); d.append(Data(repeating: 128, count: n)); return d.base64EncodedString()
}
let c = WKWebViewConfiguration(); c.mediaTypesRequiringUserActionForPlayback = []
let web = WKWebView(frame: NSRect(x: 0, y: 0, width: 200, height: 100), configuration: c)
let win = NSWindow(contentRect: web.frame, styleMask: .borderless, backing: .buffered, defer: false); win.contentView = web; win.setFrameOrigin(NSPoint(x: -4000, y: -4000)); win.orderFrontRegardless()
func ask(_ js: String) -> String { var r: String?; web.evaluateJavaScript(js) { v, e in r = v as? String ?? "error \(String(describing: e))" }; let end = Date().addingTimeInterval(8); while r == nil, Date() < end { rest(0.02) }; return r ?? "no answer" }
web.loadHTMLString("<title>A  page\n title</title><p>nothing", baseURL: URL(string: "https://www.example.com")); rest(1)
precondition(ask(Browser.page()) == "", "a page without media")
web.loadHTMLString("<title>A  page\n title</title><video muted></video><audio id=a src='data:audio/wav;base64,\(wav(60))'></audio><button class=next-button onclick=\"document.title='Next one'\">", baseURL: URL(string: "https://www.example.com"))
var got = ""; for _ in 0..<40 { rest(0.1); got = ask(Browser.page()); if !got.isEmpty { break } }
precondition(Browser.read(got)! == ["A page title", "example.com", "paused", "", "", "60", "0", ""], got)
_ = ask(Browser.page("playpause")); rest(0.4); precondition(ask(Browser.page()).hasPrefix("playing\n"))
precondition(Double(Browser.read(ask(Browser.page("set player position to 30.0")))![6])! >= 30)
_ = ask(Browser.page("next track")); precondition(ask(Browser.page()).contains("Next one"))
_ = ask("navigator.mediaSession.metadata=new MediaMetadata({title:'Song\\nplaying',artist:'Someone'});'ok'")
precondition(Array(Browser.read(ask(Browser.page()))![0...1]) == ["Song playing", "Someone"])
precondition(ask(Browser.page("playpause")).hasPrefix("paused\n"))
win.orderOut(nil); defaults.removePersistentDomain(forName: suite)
print("The browser that plays stays, one line a field, and a page's words never get into a script")

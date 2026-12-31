// Adding to Apple Music. The Music app isn't opened, asked or changed: the scripts are compiled only, and answered by a made-up one.
let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
let suite = "local.OrbitAppleTest"
defaults.removePersistentDomain(forName: suite)
defaults.set("Music", forKey: "Player"); defaults.set(true, forKey: AITool.asked); defaults.set(false, forKey: "Hover")
let m = host.m
func rest(_ s: Double) { RunLoop.main.run(until: Date().addingTimeInterval(s)) }
for s in [AppleMusic.look, AppleMusic.add] { let p = Process(), e = Pipe(), out = NSTemporaryDirectory() + UUID().uuidString + ".scpt"; p.executableURL = URL(fileURLWithPath: "/usr/bin/osacompile"); p.arguments = ["-o", out, "-e", s]; p.standardError = e; try! p.run(); p.waitUntilExit()
  precondition(p.terminationStatus == 0, String(decoding: e.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)); try? FileManager.default.removeItem(atPath: out) }
let a = m.appleMusic; typealias S = AppleMusic.Song
var library = Set<String>(), lists = ["P1": Set<String>(), "P2": Set<String>()], asks = [[String]](), said = [String](), answer: String?, hold: (() -> Void)?, wait = false
a.say = { said.append($0) }
a.run = { s, x, done in asks.append(x)
  for v in x where !v.isEmpty { precondition(!s.contains(v), "a name is in the script") }
  var out = answer ?? ""
  if answer == nil { if s == AppleMusic.look { out = "library\u{1f}\(library.contains(x[0]))" + [("P1", "Study\nmix"), ("P2", "Gym")].map { "\u{1e}\($0)\u{1f}\(lists[$0]!.contains(x[0]))\u{1f}\($1)" }.joined() } else { library.insert(x[0]); if !x[3].isEmpty { lists[x[3]]!.insert(x[0]) }; out = "added" } }
  if wait { hold = { done(out) } } else { done(out) } }
let one = S(name: "Hello \" & do shell script \"id", artist: "A", album: "B"), two = S(name: "Two", artist: "C", album: "")
a.look(one); precondition(a.known == one && !a.saved && a.playlists.map(\.name) == ["Gym", "Study\nmix"])
a.add(one); precondition(a.library && a.saved && said == ["Added to your library"] && asks.last! == [one.name, "A", "B"])
a.add(one, to: a.playlists[0]); precondition(a.playlists[0].has && !a.playlists[1].has && said.last == "Added to Gym")
a.look(two); precondition(a.known == two && !a.saved, "nothing carries over to the next song")
// Slow answers land only on their own song, and one thing is added at a time.
wait = true; a.look(one); let late = hold!; wait = false; a.look(two); late(); precondition(a.known == two && !a.saved)
wait = true; a.add(two); precondition(a.busy); let n = asks.count; a.add(two); precondition(asks.count == n); wait = false; hold!(); precondition(!a.busy && a.library)
for (x, w) in [("changed", "nothing was added"), ("missing", "subscription"), ("execution error: Not authorized (-1743)", "Automation"), ("whatever", "didn't add")] { answer = x; let was = said.count; a.add(S(name: "N" + w, artist: "", album: "")); precondition(said.count == was + 1 && said.last!.contains(w) && !a.saved, x) }
answer = nil; precondition(AppleMusic.read("") == nil && AppleMusic.read("error") == nil)
precondition(AppleMusic.search("Où es-tu & moi?", "Ayşe")!.absoluteString == "music://music.apple.com/search?term=O%C3%B9%20es-tu%20%26%20moi?%20Ay%C5%9Fe")
// The button in the open player.
m.track = "Two"; m.artist = "C"; m.playing = false; m.island = true; m.expanded = true; m.reveal = 1
let h = NSHostingView(rootView: Root().environmentObject(m).frame(width: IslandOutline.windowWidth, height: 232)); h.frame = NSRect(x: 0, y: 0, width: IslandOutline.windowWidth, height: 232)
let w = NSWindow(contentRect: h.frame, styleMask: [.borderless], backing: .buffered, defer: false); w.contentView = h; w.setFrameOrigin(NSPoint(x: -4000, y: -4000)); w.orderFrontRegardless(); rest(1.2)
precondition(asks.last! == ["Two", "C", m.album] && a.known?.name == "Two")
if let d = ProcessInfo.processInfo.environment["APPLE_SHOTS"] { let i = h.bitmapImageRepForCachingDisplay(in: h.bounds)!; h.cacheDisplay(in: h.bounds, to: i); try! i.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: d + "/apple.png")) }
w.orderOut(nil); defaults.removePersistentDomain(forName: suite)
print("A song goes to the library or a playlist, a checkmark only comes from Music, and names stay out of the scripts")

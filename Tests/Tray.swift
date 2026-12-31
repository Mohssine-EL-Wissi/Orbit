// The tray: files go in, stay where they are, and come out as themselves.
import WebKit
let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
defaults.removePersistentDomain(forName: "local.OrbitTrayTest")
for k in ["Hover", "Music enabled"] { defaults.set(false, forKey: k) }
defaults.set(true, forKey: AITool.asked)
let m = host.m, fm = FileManager.default
let folder = URL(fileURLWithPath: String(cString: realpath(fm.temporaryDirectory.path, nil)), isDirectory: true).appendingPathComponent("OrbitTray-" + UUID().uuidString)
try! fm.createDirectory(at: folder, withIntermediateDirectories: true)
func place(_ n: String) -> URL { let u = folder.appendingPathComponent(n); try! Data(n.utf8).write(to: u); return u }
func pass(_ t: Double) { RunLoop.main.run(until: Date(timeIntervalSinceNow: t)) }

// Real drags follow the real pointer, so the last step is caught here and looked at instead.
final class Session: NSObject { @objc var draggingFormation = 0 }
let session = Session(), pb = NSPasteboard(name: .init("local.OrbitTrayTest"))
var began = 0, source: NSDraggingSource?
extension NSView {
  @objc func caught(with items: [NSDraggingItem], event: NSEvent, source s: NSDraggingSource) -> NSDraggingSession {
    began += 1
    source = s
    pb.clearContents()
    precondition(pb.writeObjects(items.map { $0.item as! NSPasteboardWriting }))
    return unsafeBitCast(session, to: NSDraggingSession.self)
  }
}
method_exchangeImplementations(
  class_getInstanceMethod(NSView.self, #selector(NSView.beginDraggingSession(with:event:source:)))!,
  class_getInstanceMethod(NSView.self, #selector(NSView.caught(with:event:source:)))!)
var offered: [URL] { pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? [] }

m.tab = "Tray"
m.expanded = true
let w = Panel(contentRect: NSRect(x: 0, y: 0, width: 700, height: 450), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
w.contentView = NSHostingView(rootView: Root().environmentObject(m).frame(width: 700, height: 450))
w.alphaValue = 0.01
w.orderFrontRegardless()
func handles(_ v: NSView) -> [FileDrag.Handle] { v.subviews.flatMap { ($0 as? FileDrag.Handle).map { [$0] } ?? handles($0) } }
func row(_ n: Int) -> FileDrag.Handle {
  let all = handles(w.contentView!).sorted { $0.convert($0.bounds, to: nil).midY > $1.convert($1.bounds, to: nil).midY }
  return all[n]
}
func send(_ t: NSEvent.EventType, _ p: NSPoint) {
  w.sendEvent(NSEvent.mouseEvent(with: t, location: p, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!)
}
func drag(_ h: FileDrag.Handle, _ part: CGFloat) {
  let r = h.convert(h.bounds, to: nil), p = NSPoint(x: r.minX + r.width * part, y: r.midY)
  send(.leftMouseDown, p)
  for i in 1...6 { send(.leftMouseDragged, NSPoint(x: p.x + CGFloat(i) * 3, y: p.y - CGFloat(i))) }
  send(.leftMouseUp, p)
}

// MARK: One file, from its icon, its name and the empty part
let archive = place("A cliché & more.zip"), text = place("notes.txt")
m.addToTray([archive, archive]); pass(0.5)
precondition(m.tray == [archive] && m.lost.isEmpty)
for part in [0.03, 0.12, 0.7] {
  began = 0; pb.clearContents()
  drag(row(0), part)
  precondition(began == 1 && offered == [archive] && fm.fileExists(atPath: archive.path))
}
precondition(pb.string(forType: .fileURL) != nil && pb.propertyList(forType: .init("NSFilenamesPboardType")) as? [String] == [archive.path])
let real = unsafeBitCast(session, to: NSDraggingSession.self)
precondition(source!.draggingSession(real, sourceOperationMaskFor: .outsideApplication) == .copy)
precondition(source!.draggingSession(real, sourceOperationMaskFor: .withinApplication) == [] && source!.ignoreModifierKeys!(for: real))
// Home closes on the way, and the drag goes on.
weak var gone = row(0)
m.tab = "Home"; pass(0.4)
precondition(handles(w.contentView!).isEmpty && FileDrag.Handle.flying === gone && gone != nil && offered == [archive])
source!.draggingSession!(real, endedAt: .zero, operation: .copy)
precondition(FileDrag.Handle.flying == nil)
m.tab = "Tray"; pass(0.4)
print("A file in the tray is dragged as itself, always as a copy")

// MARK: Several at once
m.addToTray([text]); pass(0.4)
began = 0
drag(handles(w.contentView!).max { $0.convert($0.bounds, to: nil).midY < $1.convert($1.bounds, to: nil).midY }!, 0.5)
precondition(began == 1 && offered == [archive, text])
print("Drag all takes every file")

// MARK: Received by a web page and by a native view
final class Drop: NSObject, NSDraggingInfo {
  var draggingDestinationWindow: NSWindow?
  var draggingSourceOperationMask: NSDragOperation = .copy
  var draggingLocation = NSPoint(x: 100, y: 100), draggedImageLocation = NSPoint.zero
  var draggedImage: NSImage?
  var draggingPasteboard: NSPasteboard { pb }
  var draggingSource: Any?
  var draggingSequenceNumber = 1
  var draggingFormation = NSDraggingFormation.none, animatesToDestination = false, numberOfValidItemsForDrop = 1
  var springLoadingHighlight = NSSpringLoadingHighlight.none
  func slideDraggedImage(to p: NSPoint) {}
  func resetSpringLoading() {}
  func enumerateDraggingItems(options: NSDraggingItemEnumerationOptions, for view: NSView?, classes: [AnyClass], searchOptions: [NSPasteboard.ReadingOptionKey: Any], using block: (NSDraggingItem, Int, UnsafeMutablePointer<ObjCBool>) -> Void) {}
}
let page = WKWebView(frame: NSRect(x: 0, y: 0, width: 200, height: 200))
let site = NSWindow(contentRect: page.frame, styleMask: .borderless, backing: .buffered, defer: false)
site.contentView = page
page.loadHTMLString("<body style='height:200px'><script>got='';document.ondragover=e=>e.preventDefault();document.ondrop=async e=>{e.preventDefault();let a=[];for(const f of [...e.dataTransfer.files])a.push(f.name.normalize('NFC')+'='+(await f.text()).normalize('NFC'));got=a.join('|')}</script>", baseURL: nil)
pass(1.5)
let drop = Drop()
drop.draggingDestinationWindow = site
_ = page.draggingEntered(drop); pass(0.3)
_ = page.draggingUpdated(drop); pass(0.3)
precondition(page.prepareForDragOperation(drop) && page.performDragOperation(drop))
var got = ""
for _ in 0..<40 where got.isEmpty { pass(0.1); page.evaluateJavaScript("got") { v, _ in got = v as? String ?? "" } }
precondition(got == "A cliché & more.zip=A cliché & more.zip|notes.txt=notes.txt", got)
precondition(fm.fileExists(atPath: archive.path) && fm.fileExists(atPath: text.path))
print("A web page receives the names and contents")

// MARK: Moved, deleted, back again
let moved = folder.appendingPathComponent("renamed.zip")
try! fm.moveItem(at: archive, to: moved)
m.checkTray()
precondition(m.tray.map(\.path) == [moved.path, text.path] && m.lost.isEmpty)
try! fm.removeItem(at: moved)
m.checkTray(); pass(0.4)
precondition(m.lost.count == 1 && m.lost[m.tray[0]]!.contains("deleted") && m.ready == [text])
began = 0
drag(row(0), 0.1)
precondition(began == 0 && m.tray.count == 2)
_ = place("renamed.zip")
m.checkTray(); pass(0.4)
precondition(m.lost.isEmpty)
// The first one is Drag all again.
drag(row(1), 0.1)
precondition(began == 1 && offered.map(\.path) == [moved.path])
// The Trash of a made-up home: the file is followed there, but isn't offered.
let trash = folder.appendingPathComponent(".Trash")
try! fm.createDirectory(at: trash, withIntermediateDirectories: true)
let last = place("last.zip")
m.tray = []; m.addToTray([last])
try! fm.moveItem(at: last, to: trash.appendingPathComponent("last.zip"))
m.checkTray(); pass(0.4)
precondition(m.tray == [last] && m.lost[last]!.contains("Trash") && m.outgoing([last]).isEmpty)
began = 0
drag(row(0), 0.1)
precondition(began == 0)
if let out = ProcessInfo.processInfo.environment["TRAY_SHOTS"] {
  m.addToTray([text]); pass(0.4)
  let v = w.contentView!, r = v.bitmapImageRepForCachingDisplay(in: v.bounds)!
  v.cacheDisplay(in: v.bounds, to: r)
  try! r.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
}
try! fm.moveItem(at: trash.appendingPathComponent("last.zip"), to: last)
m.checkTray()
precondition(m.lost.isEmpty)
print("A renamed file is followed. A deleted one says so, isn't dragged, and works again once it is back")

// MARK: Dropped on Orbit's window
Model.kept = folder.appendingPathComponent("Kept")
var kept: [String] { ((try? fm.contentsOfDirectory(atPath: Model.kept.path)) ?? []).sorted() }
host.window = w
w.registerForDraggedTypes(Panel.taken)
drop.draggingDestinationWindow = w
let red = NSImage(size: NSSize(width: 20, height: 20), flipped: false) { NSColor.red.setFill(); $0.fill(); return true }
let tiff = red.tiffRepresentation!, png = NSBitmapImageRep(data: tiff)!.representation(using: .png, properties: [:])!
// Goes over the closed island for a while, where the pointer alone would open the music, then lets go.
func over() -> NSDragOperation {
  host.show(false); pass(0.6)
  m.tab = "Home"
  let op = w.draggingEntered(drop)
  if op == .copy {
    precondition(m.expanded && !m.island && m.tab == "Tray" && m.dropping)
    let mouse = NSPoint(x: w.frame.midX, y: host.screen.frame.maxY - 2)
    for _ in 0..<30 { host.hoverTick(mouse, dt: 25) }
    precondition(!m.island && m.tab == "Tray" && w.draggingUpdated(drop) == .copy)
  }
  return op
}
func letGo() { precondition(w.prepareForDragOperation(drop) && w.performDragOperation(drop)); w.draggingEnded(drop); precondition(!m.dropping && m.expanded && !m.island && m.tab == "Tray") }
m.tray = []
// Like the picture in the corner after a screenshot: a file, a promise and the picture, and the file goes at once.
let corner = folder.appendingPathComponent("NSIRD_test"), shot = corner.appendingPathComponent("Screenshot 1.png")
func floating() {
  try! fm.createDirectory(at: corner, withIntermediateDirectories: true)
  try! png.write(to: shot)
  let i = NSPasteboardItem()
  i.setString(shot.absoluteString, forType: .fileURL)
  i.setData(png, forType: .png)
  pb.clearContents(); pb.writeObjects([i])
}
floating()
precondition(over() == .copy)
letGo()
try! fm.removeItem(at: corner)
m.checkTray(); pass(0.4)
began = 0; pb.clearContents()
drag(row(0), 0.1)
precondition(began == 1 && offered == m.tray && fm.fileExists(atPath: m.tray[0].path))
floating(); precondition(over() == .copy); letGo()
precondition(kept == ["Screenshot 1 2.png", "Screenshot 1.png"] && m.tray.count == 2)
// Gone before the drop, the picture itself is still there.
floating(); precondition(over() == .copy); try! fm.removeItem(at: corner); letGo()
precondition(m.tray.count == 3 && m.tray[2].lastPathComponent.hasPrefix("Picture ") && fm.fileExists(atPath: m.tray[2].path))
print("A screenshot is still there after macOS has cleared it away, and can be dragged out")

// Only the picture itself, as TIFF.
pb.clearContents(); pb.setData(tiff, forType: .tiff)
precondition(over() == .copy); letGo()
precondition(m.tray.count == 4 && m.tray[3].pathExtension == "png" && NSImage(contentsOf: m.tray[3]) != nil)
// A file with a place of its own stays where it is.
let own = URL(fileURLWithPath: "/System/Library/CoreServices/SystemVersion.plist")
let before = kept
pb.clearContents(); pb.writeObjects([own as NSURL])
precondition(over() == .copy); letGo()
precondition(m.tray.last == own && kept == before)
// Promised, as browsers and Mail do. The other app writes only after a real drag, so its part is played here.
var answer = "file"
extension NSFilePromiseReceiver {
  @objc func played(_ to: URL, options: [AnyHashable: Any], queue: OperationQueue, reader: @escaping (URL, Error?) -> Void) {
    let u = to.appendingPathComponent("From the web.png"), how = answer
    queue.addOperation {
      Thread.sleep(forTimeInterval: 0.3)
      if how == "file" { try! png.write(to: u); reader(u, nil) }
      if how == "error" { reader(u, CocoaError(.fileWriteUnknown)) }
    }
  }
}
method_exchangeImplementations(
  class_getInstanceMethod(NSFilePromiseReceiver.self, #selector(NSFilePromiseReceiver.receivePromisedFiles(atDestination:options:operationQueue:reader:)))!,
  class_getInstanceMethod(NSFilePromiseReceiver.self, #selector(NSFilePromiseReceiver.played(_:options:queue:reader:)))!)
final class Promise: NSObject, NSFilePromiseProviderDelegate {
  func filePromiseProvider(_ p: NSFilePromiseProvider, fileNameForType t: String) -> String { "From the web.png" }
  func filePromiseProvider(_ p: NSFilePromiseProvider, writePromiseTo u: URL, completionHandler h: @escaping (Error?) -> Void) { h(nil) }
}
let promise = Promise()
Model.patience = 1.5
for how in ["file", "error", "silence"] {
  answer = how
  let n = m.tray.count
  pb.clearContents(); pb.writeObjects([NSFilePromiseProvider(fileType: "public.png", delegate: promise)])
  precondition(over() == .copy); letGo(); pass(2)
  precondition(m.tray.count == (how == "file" ? n + 1 : n) && (how != "file" || m.tray.last!.lastPathComponent == "From the web.png"), "\(how) \(kept)")
}
pass(0.3)
precondition(!(try! fm.contentsOfDirectory(atPath: Model.kept.path)).contains { $0.hasPrefix(".in-") })
print("Promised files, plain pictures and files in place are all kept")

// No plus sign for what can't be kept, and Orbit's own files don't come back in.
pb.clearContents(); pb.setString("words", forType: .string)
precondition(over() == [] && !m.expanded && !m.dropping)
Model.most = 10; floating()
precondition(over() == [] && !m.expanded); Model.most = 1_000_000_000
drop.draggingSourceOperationMask = []
precondition(over() == []); drop.draggingSourceOperationMask = .copy
// Carried away again, it closes by itself.
precondition(over() == .copy); w.draggingExited(drop)
for _ in 0..<200 where m.expanded { host.hoverTick(NSPoint(x: 5, y: 5), dt: 25); pass(0.02) }
precondition(!m.dropping && !m.expanded)
// The copies are back after a restart. Removed ones leave the folder, files in place don't move.
let copies = kept
m.tray = [own]; m.openTray()
precondition(m.tray.count == copies.count + 1)
m.untray(m.tray)
precondition(m.tray.isEmpty && kept.isEmpty && fm.fileExists(atPath: own.path))
print("The plus sign shows only for what can be kept, and removing a copy clears it")
w.orderOut(nil)
defaults.removePersistentDomain(forName: "local.OrbitTrayTest")
try? fm.removeItem(at: folder)

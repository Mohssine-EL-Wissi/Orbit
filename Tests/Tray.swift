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
w.orderOut(nil)
defaults.removePersistentDomain(forName: "local.OrbitTrayTest")
try? fm.removeItem(at: folder)

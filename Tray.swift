import SwiftUI

// The tray holds places of files, never copies. A file that was moved or renamed is followed, and one that
// is gone says so, because macOS would start a drag for it with nothing inside.
extension Model {
  func addToTray(_ urls: [URL]) {
    for u in urls where !tray.contains(u) {
      tray.append(u)
      // Follows the file itself, wherever it is moved on the same disk. Swift's URL would turn it into a path.
      marks[u] = (u as NSURL).perform(#selector(NSURL.fileReferenceURL))?.takeUnretainedValue() as? NSURL
    }
  }
  func checkTray() {
    var list = tray, gone = [URL: String]()
    for (i, u) in tray.enumerated() where !FileManager.default.fileExists(atPath: u.path) {
      let now = marks[u]?.filePathURL
      if let now, now.path != u.path, FileManager.default.fileExists(atPath: now.path) || Self.inTrash(now) {
        if Self.inTrash(now) {
          gone[u] = "In the Trash. Put it back to use it."
        } else if list.contains(now) {
          gone[u] = "Moved. It is in this list already."
        } else {
          list[i] = now
          marks[now] = marks[u]
        }
      } else {
        gone[u] = "Not there any more. It was deleted or moved."
      }
    }
    if list != tray { tray = list }
    if gone != lost { lost = gone }
    if marks.count > tray.count { marks = marks.filter { tray.contains($0.key) } }
  }
  static func inTrash(_ u: URL) -> Bool { u.pathComponents.contains { $0 == ".Trash" || $0 == ".Trashes" } }
  var ready: [URL] { tray.filter { lost[$0] == nil } }
  // What may be dragged right now. Says why when there is nothing.
  func outgoing(_ urls: [URL]) -> [URL] {
    let there = urls.filter { FileManager.default.fileExists(atPath: $0.path) }
    checkTray()
    if there.isEmpty, let u = urls.first { notify(u.lastPathComponent + (marks[u]?.filePathURL.map(Self.inTrash) == true ? " is in the Trash" : " isn't there any more")) }
    return there
  }
}

// Drags the files themselves. SwiftUI's own drag hands other apps a copy in a cache folder that it never
// clears, and takes only one file.
struct FileDrag: NSViewRepresentable {
  let urls: () -> [URL]
  var click: () -> Void = {}
  func makeNSView(context: Context) -> Handle { Handle() }
  func updateNSView(_ v: Handle, context: Context) { (v.urls, v.click) = (urls, click) }
  final class Handle: NSView, NSDraggingSource {
    var urls: () -> [URL] = { [] }, click: () -> Void = {}
    private var from: NSPoint?
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    // The button below it is what VoiceOver and the keyboard use.
    override func isAccessibilityElement() -> Bool { false }
    override func mouseDown(with e: NSEvent) { from = e.locationInWindow }
    override func mouseUp(with e: NSEvent) {
      if from != nil { click() }
      from = nil
    }
    override func mouseDragged(with e: NSEvent) {
      guard let a = from, hypot(e.locationInWindow.x - a.x, e.locationInWindow.y - a.y) > 3 else { return }
      from = nil
      let files = urls()
      guard !files.isEmpty else { return }
      let p = convert(e.locationInWindow, from: nil)
      let items = files.enumerated().map { n, u in
        let i = NSDraggingItem(pasteboardWriter: u as NSURL), shift = CGFloat(min(n, 4)) * 4
        i.setDraggingFrame(NSRect(x: p.x - 16 + shift, y: p.y - 16 - shift, width: 32, height: 32), contents: NSWorkspace.shared.icon(forFile: u.path))
        return i
      }
      // Home closes once the pointer has left, and takes this view with it. The drag still needs it.
      Self.flying = self
      beginDraggingSession(with: items, event: e, source: self).draggingFormation = .pile
    }
    private(set) static var flying: Handle?
    func draggingSession(_ s: NSDraggingSession, endedAt p: NSPoint, operation: NSDragOperation) { Self.flying = nil }
    // Always a copy, so no app can move or delete the original. Orbit doesn't take its own files back.
    func draggingSession(_ s: NSDraggingSession, sourceOperationMaskFor c: NSDraggingContext) -> NSDragOperation { c == .outsideApplication ? .copy : [] }
    func ignoreModifierKeys(for s: NSDraggingSession) -> Bool { true }
  }
}

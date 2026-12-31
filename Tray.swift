import SwiftUI
import UniformTypeIdentifiers

// The tray holds places of files. Only what has no lasting place of its own is copied, see take(). A file that was moved or renamed is followed, and one that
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

// What is dropped on Orbit. The picture in the corner after a screenshot is a file that macOS deletes right
// after the drop, a browser only promises one, and some apps give nothing but the picture itself. Orbit
// keeps those in a folder of its own.
extension Model {
  // Tests point this somewhere else.
  static var kept = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Orbit/Tray")
  static var most = 1_000_000_000
  // How long a promised file may take.
  static var patience = 120.0
  static func size(_ u: URL) -> Int {
    let keys: Set<URLResourceKey> = [.fileSizeKey, .isRegularFileKey]
    let inner = FileManager.default.enumerator(at: u, includingPropertiesForKeys: Array(keys))?.compactMap { $0 as? URL } ?? []
    return ([u] + inner).reduce(0) { sum, f in
      let v = try? f.resourceValues(forKeys: keys)
      return sum + (v?.isRegularFile == true ? v?.fileSize ?? 0 : 0)
    }
  }
  static func passing(_ u: URL) -> Bool {
    let p = u.resolvingSymlinksInPath().path
    return ["/var/folders/", "/private/var/folders/", "/tmp/", "/private/tmp/"].contains { p.hasPrefix($0) } || p.contains("/TemporaryItems/")
  }
  private static let promised = Set(NSFilePromiseReceiver.readableDraggedTypes.map { NSPasteboard.PasteboardType($0) })
  private static func files(_ pb: NSPasteboard) -> [URL] {
    (pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []).map { ($0 as NSURL).filePathURL ?? $0 }
  }
  private static func picture(_ i: NSPasteboardItem) -> (type: NSPasteboard.PasteboardType, ending: String)? {
    let all = i.types.compactMap { t in UTType(t.rawValue).flatMap { $0.conforms(to: .image) ? $0.preferredFilenameExtension.map { (t, $0) } : nil } }
    return all.first { $0.0 != .tiff } ?? all.first
  }
  // Why it can't be kept, or nil when it can. Asked before the plus sign shows.
  func refusal(_ pb: NSPasteboard) -> String? {
    let files = Self.files(pb), items = pb.pasteboardItems ?? []
    guard !files.isEmpty || pb.canReadObject(forClasses: [NSFilePromiseReceiver.self]) || items.contains(where: { Self.picture($0) != nil }) else { return "" }
    let copies = files.filter(Self.passing)
    return copies.isEmpty || fits(copies.reduce(0) { $0 + Self.size($1) }) ? nil : Self.full
  }
  private static let full = "The tray has no room for that. Remove something from it first."
  private func fits(_ n: Int) -> Bool { n + Self.size(Self.kept) <= Self.most }
  private struct Full: LocalizedError { var errorDescription: String? { Model.full } }
  private func place(_ name: String) throws -> URL {
    try FileManager.default.createDirectory(at: Self.kept, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    let u = Self.kept.appendingPathComponent(name), base = u.deletingPathExtension().lastPathComponent, end = u.pathExtension
    var free = u, n = 2
    while FileManager.default.fileExists(atPath: free.path) {
      free = Self.kept.appendingPathComponent("\(base) \(n)" + (end.isEmpty ? "" : "." + end))
      n += 1
    }
    return free
  }
  private func keep(_ u: URL, move: Bool = false) throws -> URL {
    guard fits(Self.size(u)) else { throw Full() }
    let to = try place(u.lastPathComponent)
    if move { try FileManager.default.moveItem(at: u, to: to) } else { try FileManager.default.copyItem(at: u, to: to) }
    return to
  }
  private func keep(_ i: NSPasteboardItem, now: Date = Date()) throws -> URL {
    guard let p = Self.picture(i), var data = i.data(forType: p.type) else { throw CocoaError(.fileReadUnknown) }
    var ending = p.ending
    if p.type == .tiff, let png = NSBitmapImageRep(data: data)?.representation(using: .png, properties: [:]) { (data, ending) = (png, "png") }
    guard fits(data.count) else { throw Full() }
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
    let to = try place("Picture \(f.string(from: now)).\(ending)")
    try data.write(to: to, options: .atomic)
    return to
  }
  // done gets everything that came in, once the last promise is kept or broken.
  @discardableResult func take(_ pb: NSPasteboard, done: @escaping ([URL]) -> Void = { _ in }) -> Bool {
    let items = pb.pasteboardItems ?? [], group = DispatchGroup()
    var got = [URL](), waiting = false
    func add(_ what: () throws -> URL) {
      do {
        let u = try what()
        got.append(u)
        addToTray([u])
      } catch { notify("Not kept. " + error.localizedDescription) }
    }
    for o in pb.readObjects(forClasses: [NSURL.self, NSFilePromiseReceiver.self], options: [.urlReadingFileURLsOnly: true]) ?? [] {
      if let u = (o as? NSURL).map({ $0.filePathURL ?? $0 as URL }) {
        // Now, before the other app hears that the drop is over and clears it away.
        add {
          guard Self.passing(u) else { return u }
          do { return try keep(u) } catch {
            guard items.count == 1, !(error is Full), let i = items.first, Self.picture(i) != nil else { throw error }
            return try keep(i)
          }
        }
      } else if let r = o as? NSFilePromiseReceiver {
        let box = Self.kept.appendingPathComponent(".in-" + UUID().uuidString)
        guard (try? FileManager.default.createDirectory(at: box, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])) != nil else {
          notify("Not kept. Orbit can't write to its folder.")
          continue
        }
        // The picture that came along, should the promise be broken.
        let spare = items.count == 1 ? items.first.flatMap { i in Self.picture(i).flatMap { i.data(forType: $0.type) } } : nil
        var left = 1
        func arrived(_ what: () throws -> URL) {
          guard left > 0 else { return }
          left -= 1
          add(what)
          guard left == 0 else { return }
          try? FileManager.default.removeItem(at: box)
          group.leave()
        }
        func broken(_ why: Error) throws -> URL {
          guard let spare, let i = Self.item(spare) else { throw why }
          return try self.keep(i)
        }
        waiting = true
        group.enter()
        r.receivePromisedFiles(atDestination: box, options: [:], operationQueue: Self.receiving) { u, trouble in
          DispatchQueue.main.async { arrived { if let trouble { return try broken(trouble) } else { return try self.keep(u, move: true) } } }
        }
        // Not every app says the names. Then there is one file for each type.
        left = max(1, r.fileNames.isEmpty ? r.fileTypes.count : r.fileNames.count)
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.patience) {
          if left > 0 { left = 1; arrived { try broken(CocoaError(.fileReadUnknown)) } }
        }
      }
    }
    let known = Self.promised.union([.fileURL])
    for i in items where known.isDisjoint(with: i.types) && Self.picture(i) != nil { add { try keep(i) } }
    group.notify(queue: .main) { done(got) }
    return waiting || !got.isEmpty
  }
  private static let receiving = OperationQueue()
  private static func item(_ data: Data) -> NSPasteboardItem? {
    guard let rep = NSBitmapImageRep(data: data), let png = rep.representation(using: .png, properties: [:]) else { return nil }
    let i = NSPasteboardItem()
    i.setData(png, forType: .png)
    return i
  }
  // A copy of Orbit's own goes to the Trash with its line, since it may be the only one.
  func untray(_ urls: [URL]) {
    for u in urls {
      if u.deletingLastPathComponent().path == Self.kept.path, FileManager.default.fileExists(atPath: u.path) {
        do { try FileManager.default.trashItem(at: u, resultingItemURL: nil) } catch {
          notify("Not removed. " + error.localizedDescription)
          continue
        }
      }
      tray.removeAll { $0 == u }
    }
  }
  // The copies of last time, the oldest first.
  func openTray() {
    let all = (try? FileManager.default.contentsOfDirectory(at: Self.kept, includingPropertiesForKeys: [.addedToDirectoryDateKey])) ?? []
    for u in all where u.lastPathComponent.hasPrefix(".in-") { try? FileManager.default.removeItem(at: u) }
    func since(_ u: URL) -> Date { (try? u.resourceValues(forKeys: [.addedToDirectoryDateKey]).addedToDirectoryDate) ?? .distantPast }
    addToTray(all.filter { !$0.lastPathComponent.hasPrefix(".") }.sorted { since($0) < since($1) })
  }
}
// The window itself takes the drop, so it works on every page and on the closed island.
extension Panel: NSDraggingDestination {
  static let taken = [.fileURL, .png, .tiff] + ([UTType.jpeg, .gif, .heic, .webP].map { NSPasteboard.PasteboardType($0.identifier) })
    + NSFilePromiseReceiver.readableDraggedTypes.map { NSPasteboard.PasteboardType($0) }
  func draggingEntered(_ d: NSDraggingInfo) -> NSDragOperation {
    guard d.draggingSourceOperationMask.contains(.copy), !(d.draggingSource is FileDrag.Handle) else { return [] }
    if let no = host.m.refusal(d.draggingPasteboard) {
      if !no.isEmpty { host.m.notify(no) }
      return []
    }
    host.m.dropping = true
    if !host.m.expanded || host.m.island { host.show(true) }
    if host.m.tab != "Tray" { host.m.choose("Tray") }
    return .copy
  }
  func draggingUpdated(_ d: NSDraggingInfo) -> NSDragOperation { host.m.dropping ? .copy : [] }
  func draggingExited(_ d: NSDraggingInfo?) { host.m.dropping = false }
  func draggingEnded(_ d: NSDraggingInfo) { host.m.dropping = false }
  func prepareForDragOperation(_ d: NSDraggingInfo) -> Bool { host.m.dropping }
  func performDragOperation(_ d: NSDraggingInfo) -> Bool {
    let m = host.m
    m.dropping = false
    let ok = m.take(d.draggingPasteboard) { urls in
      if m.flag("AirDrop on drop"), !urls.isEmpty, let s = NSSharingService(named: .sendViaAirDrop), s.canPerform(withItems: urls) { s.perform(withItems: urls) }
    }
    host.show(true, true)
    m.choose("Tray")
    return ok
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

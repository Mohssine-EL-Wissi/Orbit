import SwiftUI

func command(_ path: String, _ args: [String], _ done: @escaping (String) -> Void) {
  DispatchQueue.global(qos: .utility).async {
    let p = Process()
    let pipe = Pipe()
    p.executableURL = URL(fileURLWithPath: path)
    p.arguments = args
    p.standardOutput = pipe
    p.standardError = pipe
    do {
      try p.run()
      let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
      p.waitUntilExit()
      DispatchQueue.main.async { done(output.trimmingCharacters(in: .whitespacesAndNewlines)) }
    } catch { DispatchQueue.main.async { done(error.localizedDescription) } }
  }
}
struct LibraryView: View {
  @EnvironmentObject var m: Model
  @State var query = ""
  @State var group = ""
  @State var editing: Item?
  @State var selected = ""
  @State var page = 0
  @State var options = [Item]()
  @State var folder: URL?
  @State var order = "Name"
  @State var reversed = false
  var saved: [Item] { m.items.filter { $0.kind == m.tab } }
  func matches(_ s: String) -> Bool { query.isEmpty || s.localizedCaseInsensitiveContains(query) }
  var body: some View {
    VStack(alignment: .leading, spacing: UI.pad) {
      switch m.tab {
      case "Tray":
        HStack {
          Button("Add files") { pick(false) }
          Button("AirDrop all") { air(m.outgoing(m.tray)) }.disabled(m.ready.isEmpty)
          if m.ready.count > 1 {
            Button("Drag all") {}.overlay { FileDrag(urls: { m.outgoing(m.tray) }) }.help("Drag every file at once")
          }
          Spacer()
          Button("Clear tray") { m.untray(m.tray) }.disabled(m.tray.isEmpty)
        }
        if m.dropping || m.tray.isEmpty {
          EmptyNote(
            symbol: "tray.and.arrow.down",
            text: m.dropping ? "Let go to keep it here." : "Drop files or pictures here, then drag them out or AirDrop them."
          ).tile().overlay {
            if m.dropping { RoundedRectangle(cornerRadius: UI.radius).strokeBorder(UI.tint, style: StrokeStyle(lineWidth: 1.5, dash: [6, 4])) }
          }
        }
        if !m.tray.isEmpty {
          fileList(m.tray).onAppear { m.checkTray() }
        }
      case "Files":
        HStack {
          Button("Add folder") { pick(true) }
          Menu {
            ForEach(saved) { i in Button(i.title) { folder = URL(fileURLWithPath: i.body) } }
          } label: {
            HStack(spacing: 6) {
              Text(folder?.lastPathComponent ?? "Folders").lineLimit(1)
              Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
            }
          }.menuStyle(.button).menuIndicator(.hidden).disabled(saved.isEmpty)
          if let folder {
            icon("arrow.up", "Parent folder") { self.folder = folder.deletingLastPathComponent() }
            icon("minus.circle", "Unpin folder") {
              m.items.removeAll { $0.kind == "Files" && $0.body == folder.path }
              self.folder = nil
            }
          }
          Spacer()
          Dropdown("Sort", ["Name", "Kind", "Size", "Modified", "Added"], $order)
          icon(reversed ? "arrow.down" : "arrow.up", "Reverse order") { reversed.toggle() }
        }
        if let folder {
          Text(folder.path).font(UI.note).foregroundStyle(UI.dim).lineLimit(1).truncationMode(.middle)
          fileList(files(folder))
        } else {
          EmptyNote(symbol: "folder", text: "Add a folder to browse it here.").tile()
        }
      case "Notes":
        Segments(options: ["My notes", "Classes"], selection: setting("Notes page", "My notes")).frame(width: 240)
        if m.keyRevision >= 0, defaults.string(forKey: "Notes page") == "Classes" { ClassPage(book: m.classes) } else {
        HStack {
          Button("Font") { NSFontManager.shared.orderFrontFontPanel(nil) }
          Button("Color") { NSColorPanel.shared.orderFront(nil) }
          Button("Underline") {
            NSApp.sendAction(#selector(NSTextView.underline(_:)), to: nil, from: nil)
          }
          Spacer()
          Text("Saved automatically").font(UI.note).foregroundStyle(UI.dim)
        }
        RichNotes().background(UI.card, in: RoundedRectangle(cornerRadius: UI.radius))
        }
      case "Clipboard":
        if m.flag("Combine with snippets") { Button("Snippets") { m.choose("Snippets") } }
        clips
      default:
        if m.tab == "Snippets" && m.flag("Combine with snippets") {
          Button("Clipboard history") { m.choose("Clipboard") }
        }
        catalog
      }
    }.onAppear { load() }
  }
  func load() {
    if m.tab == "Files", let i = saved.first { folder = URL(fileURLWithPath: i.body) }
    if m.tab == "Shortcuts" {
      command("/usr/bin/shortcuts", ["list"]) { s in
        options = s.split(separator: "\n").map { Item(kind: "Shortcuts", title: String($0)) }
      }
    }
    if m.tab == "Apps" {
      for path in [
        "/Applications", "/System/Applications", "/System/Applications/Utilities",
        NSHomeDirectory() + "/Applications",
      ] {
        for url
          in (try? FileManager.default.contentsOfDirectory(
            at: URL(fileURLWithPath: path), includingPropertiesForKeys: nil)) ?? []
        where url.pathExtension == "app" {
          options.append(
            Item(kind: "Apps", title: url.deletingPathExtension().lastPathComponent, body: url.path)
          )
        }
      }
      options.sort { $0.title.lowercased() < $1.title.lowercased() }
    }
  }
  func pick(_ directory: Bool) {
    let p = NSOpenPanel()
    p.canChooseDirectories = directory
    p.canChooseFiles = !directory
    p.allowsMultipleSelection = true
    if p.runModal() == .OK {
      for u in p.urls {
        if directory {
          folder = u
          if !saved.contains(where: { $0.body == u.path }) {
            m.save(Item(kind: "Files", title: u.lastPathComponent, body: u.path))
          }
        } else {
          m.addToTray([u])
        }
      }
    }
  }
  func files(_ u: URL) -> [URL] {
    let keys: Set<URLResourceKey> = [
      .fileSizeKey, .contentModificationDateKey, .addedToDirectoryDateKey,
    ]
    let array =
      (try? FileManager.default.contentsOfDirectory(
        at: u, includingPropertiesForKeys: Array(keys), options: .skipsHiddenFiles)) ?? []
    let sorted = array.map { ($0, try? $0.resourceValues(forKeys: keys)) }.sorted { a, b in
      switch order {
      case "Size": return (a.1?.fileSize ?? 0) < (b.1?.fileSize ?? 0)
      case "Kind": return a.0.pathExtension < b.0.pathExtension
      case "Modified":
        return (a.1?.contentModificationDate ?? .distantPast)
          < (b.1?.contentModificationDate ?? .distantPast)
      case "Added":
        return (a.1?.addedToDirectoryDate ?? .distantPast)
          < (b.1?.addedToDirectoryDate ?? .distantPast)
      default:
        return a.0.lastPathComponent.localizedStandardCompare(b.0.lastPathComponent)
          == .orderedAscending
      }
    }.map { $0.0 }
    return reversed ? Array(sorted.reversed()) : sorted
  }
  func air(_ urls: [URL]) {
    if let service = NSSharingService(named: .sendViaAirDrop), service.canPerform(withItems: urls) {
      service.perform(withItems: urls)
    } else {
      m.notify("AirDrop unavailable")
    }
  }
  func fileList(_ urls: [URL]) -> some View {
    ScrollView {
      LazyVStack(spacing: UI.gap) {
        ForEach(urls, id: \.self) { u in
          let gone = m.tab == "Tray" ? m.lost[u] : nil
          let open = {
            if u.hasDirectoryPath && m.tab == "Files" && u.pathExtension != "app" {
              folder = u
            } else if !m.outgoing([u]).isEmpty {
              NSWorkspace.shared.open(u)
            }
          }
          HStack {
            HStack {
              Image(nsImage: NSWorkspace.shared.icon(forFile: u.path)).resizable().frame(
                width: 26, height: 26).opacity(gone == nil ? 1 : 0.4)
              VStack(alignment: .leading, spacing: 2) {
                Button(u.lastPathComponent, action: open).buttonStyle(Press(.label)).lineLimit(1).opacity(gone == nil ? 1 : 0.5)
                if let gone { Text(gone).font(UI.note).foregroundStyle(UI.warning) }
              }
              Spacer(minLength: 0)
            }.contentShape(Rectangle()).overlay { FileDrag(urls: { m.outgoing([u]) }, click: open) }
            if gone == nil {
              icon("magnifyingglass", "Reveal") {
                NSWorkspace.shared.activateFileViewerSelecting([u])
              }
              icon("airplayaudio", "AirDrop") { air([u]) }
            }
            if m.tab == "Tray" { icon("xmark", "Remove") { m.untray([u]) } }
          }.tile()
        }
      }
    }
  }
  var clips: some View {
    let a = m.clipboard.filter(matches)
    let n = m.num("Page size")
    return VStack(alignment: .leading, spacing: UI.pad) {
      HStack {
        Toggle("Record clipboard", isOn: setting("Record clipboard")).fixedSize()
        Spacer()
        Button("Clear") {
          m.clipboard = []
          selected = ""
          page = 0
        }
      }
      Text("Text history is held in memory until you quit.").font(UI.note).foregroundStyle(UI.dim)
      TextField("Search history", text: $query, prompt: hint("Search history")).onChange(of: query) { page = 0 }
      if a.isEmpty {
        EmptyNote(
          symbol: "clipboard",
          text: !query.isEmpty
            ? "Nothing matches “\(query)”."
            : m.flag("Record clipboard")
              ? "Text you copy will show up here." : "Turn on Record clipboard to keep text you copy."
        ).tile()
      }
      HStack(alignment: .top, spacing: UI.pad) {
        ScrollView {
          LazyVStack(spacing: UI.gap) {
            ForEach(Array(a.dropFirst(n * page).prefix(n)), id: \.self) { s in
              HStack {
                Button {
                  selected = s
                  copy(s)
                  m.notify("Copied")
                } label: {
                  Text(s).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                }.buttonStyle(Press(.label))
                icon("plus", "Save snippet") {
                  editing = Item(kind: "Snippets", title: String(s.prefix(24)), body: s)
                }
              }.tile()
            }
          }
        }
        if m.flag("Preview") && !selected.isEmpty {
          ScrollView { Text(selected).textSelection(.enabled) }.frame(width: 180).tile()
        }
      }.frame(maxHeight: a.isEmpty ? 0 : .infinity)
      HStack {
        Spacer()
        Button("Previous") { page -= 1 }.disabled(page == 0)
        Text("\(page+1)").foregroundStyle(UI.dim).monospacedDigit()
        Button("Next") { page += 1 }.disabled((page + 1) * n >= a.count)
        Spacer()
      }
    }.popover(item: $editing) { i in Editor(entry: i) { editing = nil } }
  }
  var catalog: some View {
    let groups = Set(saved.map { $0.group }).subtracting([""]).sorted()
    let rest = options.filter { i in !saved.contains { $0.title == i.title } }
    let rows = (saved + rest).filter {
      (group == "" || group == $0.group || (group == "★" && saved.contains($0)))
        && matches($0.title + " " + $0.body)
    }
    return VStack(spacing: UI.pad) {
      HStack {
        TextField(
          "Search " + m.tab.lowercased(), text: $query, prompt: hint("Search " + m.tab.lowercased()))
        Dropdown("Group", [("", "All"), ("★", "Saved")] + groups.map { ($0, $0) }, $group)
        if m.tab == "Snippets" { Button("Add") { editing = Item(kind: m.tab, title: "") } }
        if m.tab == "Apps" {
          icon("arrow.up.left.and.arrow.down.right", "Full screen") {
            m.full.toggle()
            host.layout()
          }
        }
      }
      if rows.isEmpty {
        EmptyNote(
          symbol: symbol(m.tab),
          text: !query.isEmpty
            ? "Nothing matches “\(query)”."
            : m.tab == "Snippets" ? "Save text you use often. Press Add to start." : "Nothing here yet."
        ).tile()
      }
      ScrollView {
        LazyVGrid(
          columns: [GridItem(.adaptive(minimum: m.tab == "Apps" ? 138 : 200), spacing: UI.gap)],
          spacing: UI.gap
        ) {
          ForEach(rows) { i in
            HStack {
              Button {
                if m.tab == "Apps" {
                  NSWorkspace.shared.open(URL(fileURLWithPath: i.body))
                } else if m.tab == "Snippets" {
                  copy(i.body)
                  m.notify("Copied")
                } else {
                  command("/usr/bin/shortcuts", ["run", i.title]) { s in
                    m.notify(s.isEmpty ? "Finished" : s)
                  }
                }
              } label: {
                HStack {
                  if m.tab == "Apps" {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: i.body)).resizable().frame(
                      width: 30, height: 30)
                  }
                  VStack(alignment: .leading) {
                    Text(i.title).lineLimit(2)
                    if m.tab == "Snippets" { Text(i.body).font(UI.note).lineLimit(2).foregroundStyle(UI.dim) }
                  }
                  Spacer(minLength: 0)
                }
              }.buttonStyle(Press(.label))
              Menu {
                Button("Edit group or content") { editing = i }
                if saved.contains(i) {
                  Button("Remove") { m.remove(i) }
                } else {
                  Button("Save") { m.save(i) }
                }
              } label: {
                Image(systemName: saved.contains(i) ? "star.fill" : "ellipsis")
              }.menuStyle(.button).buttonStyle(Press(.icon)).menuIndicator(.hidden).fixedSize()
            }.tile()
          }
        }
      }.frame(maxHeight: rows.isEmpty ? 0 : .infinity)
    }.popover(item: $editing) { i in Editor(entry: i) { editing = nil } }
  }
}
struct RichNotes: NSViewRepresentable {
  class Handler: NSObject, NSTextViewDelegate {
    func textDidChange(_ n: Notification) {
      guard let t = n.object as? NSTextView else { return }
      defaults.set(t.rtf(from: NSRange(location: 0, length: t.string.utf16.count)), forKey: "rtf")
    }
  }
  func makeCoordinator() -> Handler { Handler() }
  func makeNSView(context: Context) -> NSScrollView {
    let s = NSTextView.scrollableTextView()
    let t = s.documentView as! NSTextView
    t.delegate = context.coordinator
    t.isRichText = true
    t.drawsBackground = false
    s.drawsBackground = false
    t.allowsUndo = true
    t.usesFontPanel = true
    t.usesRuler = true
    t.textContainerInset = NSSize(width: 10, height: 10)
    t.font = NSFont.systemFont(ofSize: 15)
    t.textColor = .labelColor
    if let data = defaults.data(forKey: "rtf") {
      t.replaceCharacters(in: NSRange(location: 0, length: 0), withRTF: data)
    }
    return s
  }
  func updateNSView(_ view: NSScrollView, context: Context) {}
}

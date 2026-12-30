import Foundation

// The socket the hooks of Claude Code and Codex talk to. It is a file in a folder only this user can open.
// Nothing listens on the network and nothing received is written to disk.
final class ClaudeLink {
  enum Kind: UInt8 { case event = 1, ask, codexEvent, codexAsk }
  struct Message {
    let kind: Kind
    let app: String
    let data: Data
  }
  static let limit = 4 << 20
  static var standard: URL {
    FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("Orbit/claude/socket")
  }
  // One waiting hook. Exactly one answer can be sent. Closing without one means no decision.
  final class Reply {
    private let fd: Int32
    private let lock = NSLock()
    private var open = true
    private var watch: DispatchSourceRead?
    init(_ fd: Int32) { self.fd = fd }
    // Calls back once if the hook goes away before it was answered.
    func onGone(_ queue: DispatchQueue, _ gone: @escaping () -> Void) {
      lock.lock()
      defer { lock.unlock() }
      guard open else { return }
      let w = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
      w.setEventHandler { [weak self] in
        guard let self else { return }
        // The hook has nothing more to say, so anything readable means it has ended.
        if self.finish(nil) { gone() }
      }
      let fd = self.fd
      w.setCancelHandler { close(fd) }
      watch = w
      w.resume()
    }
    // True if this call was the one that ended it, and the answer was handed over.
    @discardableResult func finish(_ answer: [UInt8]?) -> Bool {
      lock.lock()
      defer { lock.unlock() }
      guard open else { return false }
      open = false
      var ok = true
      if let answer { ok = write(fd, answer, answer.count) == answer.count }
      if let watch { watch.cancel() } else { close(fd) }
      watch = nil
      return ok
    }
    // No decision.
    func end() { finish(nil) }
    deinit { finish(nil) }
  }

  private let url: URL
  private let handle: (Message, Reply) -> Void
  private var server: DispatchSourceRead?
  private let queue = DispatchQueue(label: "Orbit.claude")
  private let work = DispatchQueue(label: "Orbit.claude.read", attributes: .concurrent)
  private let slots = DispatchSemaphore(value: 24)
  init(_ url: URL = ClaudeLink.standard, _ handle: @escaping (Message, Reply) -> Void) {
    self.url = url
    self.handle = handle
  }
  func start() -> Bool {
    let folder = url.deletingLastPathComponent()
    let files = FileManager.default
    do {
      try files.createDirectory(at: folder, withIntermediateDirectories: true)
      try files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
    } catch { return false }
    var address = sockaddr_un()
    address.sun_family = sa_family_t(AF_UNIX)
    let path = Array(url.path.utf8)
    guard path.count < MemoryLayout.size(ofValue: address.sun_path) else { return false }
    withUnsafeMutableBytes(of: &address.sun_path) { b in
      for (i, c) in path.enumerated() { b[i] = c }
    }
    // Left behind if Orbit was stopped abruptly. Anything that isn't a socket is not ours.
    var info = stat()
    if lstat(url.path, &info) == 0 {
      guard info.st_mode & S_IFMT == S_IFSOCK else { return false }
      unlink(url.path)
    }
    let fd = socket(AF_UNIX, SOCK_STREAM, 0)
    guard fd >= 0 else { return false }
    let bound = withUnsafePointer(to: &address) {
      $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
        bind(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
      }
    }
    guard bound == 0, chmod(url.path, 0o600) == 0, listen(fd, 32) == 0,
      fcntl(fd, F_SETFL, O_NONBLOCK) == 0
    else {
      close(fd)
      return false
    }
    let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
    source.setEventHandler { [weak self] in self?.accept(fd) }
    source.setCancelHandler { close(fd) }
    source.resume()
    server = source
    return true
  }
  func stop() {
    guard let server else { return }
    server.cancel()
    self.server = nil
    unlink(url.path)
  }
  private func accept(_ server: Int32) {
    while true {
      let fd = Darwin.accept(server, nil, nil)
      guard fd >= 0 else { return }
      var on: Int32 = 1
      setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
      _ = fcntl(fd, F_SETFD, FD_CLOEXEC)
      _ = fcntl(fd, F_SETFL, 0)
      var wait = timeval(tv_sec: 2, tv_usec: 0)
      setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &wait, socklen_t(MemoryLayout<timeval>.size))
      setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &wait, socklen_t(MemoryLayout<timeval>.size))
      var uid = uid_t.max
      var gid = gid_t.max
      guard getpeereid(fd, &uid, &gid) == 0, uid == getuid(),
        slots.wait(timeout: .now()) == .success
      else {
        close(fd)
        continue
      }
      let reply = Reply(fd)
      work.async { [slots, handle] in
        let message = Self.read(fd)
        slots.signal()
        if let message { handle(message, reply) } else { reply.finish(nil) }
      }
    }
  }
  private static func read(_ fd: Int32) -> Message? {
    let end = Date().addingTimeInterval(4)
    func take(_ count: Int) -> Data? {
      var out = Data(capacity: count)
      var chunk = [UInt8](repeating: 0, count: min(65536, max(1, count)))
      while out.count < count {
        let n = Darwin.read(fd, &chunk, min(chunk.count, count - out.count))
        if n < 0 && errno == EINTR { continue }
        guard n > 0, Date() < end else { return nil }
        out.append(contentsOf: chunk[0..<n])
      }
      return out
    }
    func size() -> Int? { take(4).map { $0.reduce(0) { $0 << 8 | Int($1) } } }
    guard let head = take(4), Array(head.prefix(3)) == [0x4F, 0x52, 0x42],
      let kind = Kind(rawValue: head[3]), let a = size(), a <= 200, let app = take(a),
      let b = size(), b > 0, b <= limit, let data = take(b)
    else { return nil }
    return Message(kind: kind, app: String(decoding: app, as: UTF8.self), data: data)
  }
}

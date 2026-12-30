// Run by Claude Code or Codex. Hands one hook's input to Orbit over a socket only this user can open.
//
//   orbit-hook event | ask | codex-event | codex-ask  [socket path, for tests]
//
// Whatever goes wrong, it prints nothing and exits 0. The AI then carries on exactly as if Orbit
// weren't installed: for a permission request, that means its own prompt decides.
// Only an explicit answer from Orbit produces a decision, and only these two can be printed.
import Darwin

let allow = #"{"hookSpecificOutput":{"hookEventName":"PermissionRequest","decision":{"behavior":"allow"}}}"#
let deny = #"{"hookSpecificOutput":{"hookEventName":"PermissionRequest","decision":{"behavior":"deny","message":"The user denied this from Orbit."}}}"#

func now() -> Double { Double(clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)) / 1e9 }
func quit() -> Never { exit(0) }
// Waits until the socket or pipe is ready. False when time is up or it broke.
func ready(_ fd: Int32, _ events: Int32, until: Double) -> Bool {
  while true {
    let left = until - now()
    if left <= 0 { return false }
    var p = pollfd(fd: fd, events: Int16(events), revents: 0)
    let n = poll(&p, 1, Int32(min(left, 0.5) * 1000) + 1)
    if n > 0 { return true }
    if n < 0 && errno != EINTR { return false }
    // Claude Code has moved on, for example because you answered there.
    if getppid() == 1 { return false }
  }
}

signal(SIGPIPE, SIG_IGN)
let kinds: [String: UInt8] = ["event": 1, "ask": 2, "codex-event": 3, "codex-ask": 4, "status": 0]
// "status" is from an older version. It reads what it is given and does nothing.
guard CommandLine.arguments.count > 1, let kind = kinds[CommandLine.arguments[1]] else { quit() }
let asks = kind == 2 || kind == 4
var path = CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : ""
if path.isEmpty {
  guard let user = getpwuid(getuid()) else { quit() }
  path = String(cString: user.pointee.pw_dir) + "/Library/Application Support/Orbit/claude/socket"
}

// Always read everything, so Claude never writes into a closed pipe.
let limit = 4 << 20
var input = [UInt8]()
var total = 0
var chunk = [UInt8](repeating: 0, count: 65536)
let reading = now() + 5
while ready(0, POLLIN, until: reading) {
  let n = read(0, &chunk, chunk.count)
  if n < 0 && errno == EINTR { continue }
  if n <= 0 { break }
  total += n
  if total <= limit { input.append(contentsOf: chunk[0..<n]) }
}
guard kind > 0, total > 0, total <= limit else { quit() }

var address = sockaddr_un()
address.sun_family = sa_family_t(AF_UNIX)
let room = MemoryLayout.size(ofValue: address.sun_path)
guard path.utf8.count < room else { quit() }
withUnsafeMutableBytes(of: &address.sun_path) { b in
  for (i, c) in path.utf8.enumerated() { b[i] = c }
}
let s = socket(AF_UNIX, SOCK_STREAM, 0)
guard s >= 0, fcntl(s, F_SETFL, O_NONBLOCK) == 0 else { quit() }
let connected = withUnsafePointer(to: &address) {
  $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
    connect(s, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
  }
}
var uid = uid_t.max
var gid = gid_t.max
guard connected == 0, getpeereid(s, &uid, &gid) == 0, uid == getuid() else { quit() }

func size(_ n: Int) -> [UInt8] { (0..<4).map { UInt8(n >> (24 - 8 * $0) & 255) } }
// macOS names the app a program was started from. Only used to show and open that app.
let from = getenv("__CFBundleIdentifier").map { Array(String(cString: $0).utf8.prefix(200)) } ?? []
let message = [0x4F, 0x52, 0x42, kind] + size(from.count) + from + size(input.count) + input
let sending = now() + (asks ? 2 : 0.3)
var sent = 0
while sent < message.count {
  let n = message[sent...].withUnsafeBytes { write(s, $0.baseAddress, $0.count) }
  if n > 0 {
    sent += n
  } else if errno == EAGAIN {
    guard ready(s, POLLOUT, until: sending) else { quit() }
  } else if errno != EINTR {
    quit()
  }
}
if !asks { quit() }

// Settings give a request 600 seconds from Claude and 120 from Codex. Stop a little earlier, without a decision.
let answering = now() + (kind == 4 ? 114 : 590)
var answer = [UInt8](repeating: 0, count: 256)
guard ready(s, POLLIN, until: answering) else { quit() }
let n = read(s, &answer, answer.count)
if n == 1 && answer[0] == UInt8(ascii: "a") { print(allow) }
if n == 1 && answer[0] == UInt8(ascii: "d") { print(deny) }
quit()

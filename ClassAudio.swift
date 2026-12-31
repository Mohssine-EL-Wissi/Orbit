import AVFoundation
import Accelerate
import Speech

// The sound of a class. Written as a row of small finished frames, so whatever is on disk can be played,
// also after a crash or an empty battery, and a part can be taken out while it is still being written.
enum AAC {
  static let rate = 16000.0, frame = 1024.0 / rate
  // Where each finished frame starts, and the end of the last one.
  static func frames(_ d: Data) -> [Int] {
    var out = [Int](), at = 0
    d.withUnsafeBytes { (b: UnsafeRawBufferPointer) in
      while at + 7 <= b.count, b[at] == 0xFF, b[at + 1] & 0xF6 == 0xF0 {
        let n = Int(b[at + 3] & 3) << 11 | Int(b[at + 4]) << 3 | Int(b[at + 5]) >> 5
        guard n >= 7, at + n <= b.count else { break }
        out.append(at)
        at += n
      }
    }
    return out + [at]
  }
  static func seconds(_ file: URL) -> Double {
    guard let d = try? Data(contentsOf: file, options: .mappedIfSafe) else { return 0 }
    return Double(frames(d).count - 1) * frame
  }
  static func slice(_ file: URL, _ from: Double, _ to: Double) -> Data? {
    guard let d = try? Data(contentsOf: file, options: .mappedIfSafe) else { return nil }
    let f = frames(d), last = f.count - 1
    let a = min(last, max(0, Int(from / frame))), b = min(last, max(a, Int((to / frame).rounded(.up))))
    return b > a ? d.subdata(in: f[a]..<f[b]) : nil
  }
}
// A part as it goes out. A row of bare frames doesn't say how long it is, and a reader that guesses can
// stop early. Here the length is written in the file, and a second of silence follows the last word.
struct Clip {
  var data: Data, kind: String, seconds: Double
  // When the last word ends, and for how long somebody spoke.
  var last = 0.0, speech = 0.0
  private static let silence: Data = {
    let u = FileManager.default.temporaryDirectory.appendingPathComponent("orbit-" + UUID().uuidString + ".aac")
    defer { try? FileManager.default.removeItem(at: u) }
    guard let f = try? ClassFile(u), let b = AVAudioPCMBuffer(pcmFormat: ClassFile.format, frameCapacity: 16000) else { return Data() }
    b.frameLength = 16000
    _ = try? f.add(b)
    f.close()
    return (try? Data(contentsOf: u)) ?? Data()
  }()
  init?(_ part: Data, in folder: URL) {
    let f = FileManager.default, name = folder.appendingPathComponent("part-" + UUID().uuidString)
    let bare = name.appendingPathExtension("aac"), full = name.appendingPathExtension("m4a")
    defer { [bare, full].forEach { try? f.removeItem(at: $0) } }
    let all = part + Self.silence, starts = AAC.frames(all)
    guard starts.count > 1, (try? all.write(to: bare)) != nil, let cookie = Self.cookie(bare) else { return nil }
    var sound = Data(), packets = [AudioStreamPacketDescription]()
    for n in 0..<starts.count - 1 {
      // The head of a frame is 7 bytes, or 9 with a checksum.
      let from = starts[n] + (all[starts[n] + 1] & 1 == 1 ? 7 : 9)
      guard from < starts[n + 1] else { continue }
      packets.append(.init(mStartOffset: Int64(sound.count), mVariableFramesInPacket: 0, mDataByteSize: UInt32(starts[n + 1] - from)))
      sound.append(all[from..<starts[n + 1]])
    }
    var kind = AudioStreamBasicDescription(mSampleRate: AAC.rate, mFormatID: kAudioFormatMPEG4AAC, mFormatFlags: 0, mBytesPerPacket: 0, mFramesPerPacket: 1024, mBytesPerFrame: 0, mChannelsPerFrame: 1, mBitsPerChannel: 0, mReserved: 0)
    var id: AudioFileID?
    guard AudioFileCreateWithURL(full as CFURL, kAudioFileM4AType, &kind, .eraseFile, &id) == noErr, let id else { return nil }
    var count = UInt32(packets.count)
    let ok = cookie.withUnsafeBytes { AudioFileSetProperty(id, kAudioFilePropertyMagicCookieData, UInt32($0.count), $0.baseAddress!) } == noErr
      && sound.withUnsafeBytes { AudioFileWritePackets(id, false, UInt32($0.count), packets, 0, &count, $0.baseAddress!) } == noErr
    guard AudioFileClose(id) == noErr, ok, count == packets.count, let d = try? Data(contentsOf: full) else { return nil }
    (data, self.kind, seconds) = (d, "audio/m4a", Double(count) * AAC.frame)
    // Read back before it goes anywhere.
    guard listen(full) else { return nil }
  }
  private static func cookie(_ u: URL) -> Data? {
    var id: AudioFileID?, size: UInt32 = 0
    guard AudioFileOpenURL(u as CFURL, .readPermission, kAudioFileAAC_ADTSType, &id) == noErr, let id else { return nil }
    defer { AudioFileClose(id) }
    guard AudioFileGetPropertyInfo(id, kAudioFilePropertyMagicCookieData, &size, nil) == noErr, size > 0 else { return nil }
    var d = Data(count: Int(size))
    return d.withUnsafeMutableBytes { AudioFileGetProperty(id, kAudioFilePropertyMagicCookieData, &size, $0.baseAddress!) } == noErr ? d : nil
  }
  private mutating func listen(_ u: URL) -> Bool {
    let step = 4000
    guard let f = try? AVAudioFile(forReading: u), abs(Double(f.length) / AAC.rate - seconds) < 0.3,
      let b = AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: AVAudioFrameCount(step))
    else { return false }
    var loud = [Float]()
    while f.framePosition < f.length, (try? f.read(into: b, frameCount: AVAudioFrameCount(step))) != nil, b.frameLength > 0, let x = b.floatChannelData?[0] {
      var one: Float = 0
      vDSP_rmsqv(x, 1, &one, vDSP_Length(b.frameLength))
      loud.append(one)
    }
    let some = loud.filter { $0 > 0.002 }.sorted()
    guard !some.isEmpty else { return true }
    let line = max(0.002, some[some.count * 4 / 5] * 0.15), each = Double(step) / AAC.rate
    // A single knock is no word.
    for n in loud.indices where loud[n] > line && (n > 0 && loud[n - 1] > line || n + 1 < loud.count && loud[n + 1] > line) {
      speech += each
      last = Double(n + 1) * each
    }
    return true
  }
}
// Writes one class. Any input format goes in, one small file comes out: about 15 MB an hour.
final class ClassFile {
  static let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: AAC.rate, channels: 1, interleaved: false)!
  private var file: AVAudioFile?
  private var converter: AVAudioConverter?
  private(set) var seconds = 0.0
  init(_ url: URL) throws {
    file = try AVAudioFile(
      forWriting: url,
      settings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: AAC.rate, AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 32000],
      commonFormat: .pcmFormatFloat32, interleaved: false)
    try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
  }
  // Returns how loud it was and how long it lasted.
  func add(_ b: AVAudioPCMBuffer) throws -> (loud: Float, seconds: Double) {
    guard let file, b.frameLength > 0 else { return (0, 0) }
    if converter?.inputFormat != b.format { flush(); converter = AVAudioConverter(from: b.format, to: Self.format) }
    let room = AVAudioFrameCount(Double(b.frameLength) * AAC.rate / b.format.sampleRate) + 64
    guard let converter, let out = AVAudioPCMBuffer(pcmFormat: Self.format, frameCapacity: room) else { return (0, 0) }
    var given = false
    converter.convert(to: out, error: nil) { _, status in
      status.pointee = given ? .noDataNow : .haveData
      defer { given = true }
      return given ? nil : b
    }
    guard out.frameLength > 0, let x = out.floatChannelData?[0] else { return (0, 0) }
    try file.write(from: out)
    var sum: Float = 0
    for n in 0..<Int(out.frameLength) { sum += x[n] * x[n] }
    let long = Double(out.frameLength) / AAC.rate
    seconds += long
    return (sqrt(sum / Float(out.frameLength)), long)
  }
  // The converter keeps the last fifth of a second back until it is told that nothing follows.
  private func flush() {
    guard let file, let converter, let out = AVAudioPCMBuffer(pcmFormat: Self.format, frameCapacity: 16000) else { return }
    converter.convert(to: out, error: nil) { _, status in
      status.pointee = .endOfStream
      return nil
    }
    if out.frameLength > 0, (try? file.write(from: out)) != nil { seconds += Double(out.frameLength) / AAC.rate }
    self.converter = nil
  }
  func close() {
    flush()
    file = nil
  }
}
// Finds the pauses to cut at, so no word is split. Without one, it cuts anyway after a while.
struct Cutter {
  var aim: Double, most: Double
  private var from = 0.0, at = 0.0, quiet = 0.0, usual: Float = 0.02
  init(aim: Double, most: Double) { (self.aim, self.most) = (aim, most) }
  mutating func hear(_ loud: Float, _ seconds: Double) -> Double? {
    at += seconds
    if loud < max(0.002, usual * 0.3) { quiet += seconds } else {
      quiet = 0
      usual += (loud - usual) * Float(min(1, seconds / 8))
    }
    let long = at - from
    guard long >= aim, quiet >= 0.45 || long >= most else { return nil }
    from = quiet >= 0.45 ? at - quiet / 2 : at
    return from
  }
}
// The microphone. Open only between Record class and Done.
final class Mic {
  private var engine: AVAudioEngine?
  private var ear: Any?
  static func allowed(_ then: @escaping (Bool) -> Void) {
    AVCaptureDevice.requestAccess(for: .audio) { ok in DispatchQueue.main.async { then(ok) } }
  }
  // `changed` when another microphone took over and it has to start again.
  func start(_ heard: @escaping (AVAudioPCMBuffer) -> Void, changed: @escaping () -> Void) throws {
    stop()
    let e = AVAudioEngine(), f = e.inputNode.outputFormat(forBus: 0)
    guard f.sampleRate > 0, f.channelCount > 0 else { throw ClassTrouble.stop("There is no microphone.") }
    e.inputNode.installTap(onBus: 0, bufferSize: 8192, format: f) { b, _ in heard(b) }
    e.prepare()
    do { try e.start() } catch {
      e.inputNode.removeTap(onBus: 0)
      throw ClassTrouble.stop("The microphone didn't start.")
    }
    engine = e
    ear = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: e, queue: .main) { _ in changed() }
  }
  func stop() {
    if let ear { NotificationCenter.default.removeObserver(ear) }
    ear = nil
    engine?.inputNode.removeTap(onBus: 0)
    engine?.stop()
    engine = nil
  }
}
enum ClassTrouble: Error, Equatable {
  // Passes by itself: the internet, or a limit.
  case wait(String, Double?)
  // Needs the person.
  case stop(String)
  // Too much came out for one answer.
  case long
  // This part won't be answered, however often it is asked.
  case refused(String)
}
// Apple's own speech recognition. It works without internet, and the sound stays on the Mac.
enum MacSpeech {
  static func ready() async -> String? {
    guard #available(macOS 26, *), SpeechTranscriber.isAvailable else { return "This needs macOS 26 on a Mac with an Apple chip." }
    return await language() == nil ? "English for speech recognition isn't on this Mac. Turn on Dictation with English in System Settings → Keyboard, and macOS gets it." : nil
  }
  @available(macOS 26, *) private static func language() async -> Locale? {
    let all = await SpeechTranscriber.installedLocales
    return all.first { $0.identifier(.bcp47) == "en-US" } ?? all.first { $0.language.languageCode?.identifier == "en" }
  }
  static func text(_ sound: Data, in folder: URL) async throws -> String {
    guard #available(macOS 26, *), SpeechTranscriber.isAvailable, let l = await language() else {
      throw ClassTrouble.stop(await ready() ?? "Speech recognition isn't ready.")
    }
    let part = folder.appendingPathComponent("part-" + UUID().uuidString + ".aac")
    try sound.write(to: part)
    defer { try? FileManager.default.removeItem(at: part) }
    let file = try AVAudioFile(forReading: part)
    let t = SpeechTranscriber(locale: l, preset: .transcription), a = SpeechAnalyzer(modules: [t])
    async let said = t.results.reduce(into: "") { $0 += String($1.text.characters) }
    if let end = try await a.analyzeSequence(from: file) { try await a.finalizeAndFinish(through: end) } else { await a.cancelAndFinishNow() }
    return try await said.trimmingCharacters(in: .whitespacesAndNewlines)
  }
}

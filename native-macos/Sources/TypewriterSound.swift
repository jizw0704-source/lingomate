import AVFoundation
import AppKit

enum TypingSoundTone: String, CaseIterable {
  case off, soft, mechanical
  var title: String {
    switch self {
    case .off: return "关闭（默认）"
    case .soft: return "轻柔按键"
    case .mechanical: return "机械打字机"
    }
  }
}

/// Local synthesized audio; settings and notifications never include typed text.
final class TypewriterSound {
  static var current = TypewriterSound(isolated: true)
  private static let channel = Notification.Name("org.local.bilingualcompanion.typewriterSound")
  private let defaults: UserDefaults?
  private var observer: NSObjectProtocol?
  private var players: [AVAudioPlayer] = []
  private let sounds: [TypingSoundTone: [Data]]
  private let unavailable: Bool
  private let trace: Bool
  private(set) var tone: TypingSoundTone
  private(set) var volume: Int

  init(isolated: Bool, store: UserDefaults? = nil, unavailable: Bool = false) {
    defaults = store ?? (isolated ? nil : .standard)
    self.unavailable = isolated && unavailable
    trace = isolated && CommandLine.arguments.contains("--preview-sound-trace")
    if let value = defaults?.string(forKey: "typewriterSoundTone") {
      tone = TypingSoundTone(rawValue: value) ?? .off
    } else {
      tone =
        (defaults?.object(forKey: "typewriterSoundEnabled") as? Bool ?? false)
        ? .mechanical : .off
    }
    let saved = defaults?.object(forKey: "typewriterSoundVolume") as? Int ?? 45
    volume = (0...100).contains(saved) ? saved : 45
    sounds = [
      .soft: [Self.wave(tone: .soft, selection: false), Self.wave(tone: .soft, selection: true)],
      .mechanical: [
        Self.wave(tone: .mechanical, selection: false),
        Self.wave(tone: .mechanical, selection: true),
      ],
    ]
    if !isolated {
      observer = DistributedNotificationCenter.default().addObserver(
        forName: Self.channel, object: nil, queue: .main
      ) { [weak self] note in
        guard let info = note.userInfo, info.count == 2,
          let raw = info["tone"] as? String, let tone = TypingSoundTone(rawValue: raw),
          let volume = info["volume"] as? Int, (0...100).contains(volume)
        else { return }
        self?.apply(tone: tone, volume: volume, broadcast: false)
      }
    }
  }
  deinit {
    if let observer { DistributedNotificationCenter.default().removeObserver(observer) }
  }
  static func configure(isolated: Bool) {
    current = TypewriterSound(
      isolated: isolated,
      unavailable: isolated && CommandLine.arguments.contains("--preview-audio-failure"))
  }
  func apply(tone: TypingSoundTone, volume: Int, broadcast: Bool = true) {
    guard (0...100).contains(volume) else { return }
    self.tone = tone
    self.volume = volume
    defaults?.set(tone.rawValue, forKey: "typewriterSoundTone")
    defaults?.set(tone != .off, forKey: "typewriterSoundEnabled")
    defaults?.set(volume, forKey: "typewriterSoundVolume")
    players.removeAll { !$0.isPlaying }
    if tone == .off {
      for player in players { player.stop() }
      players.removeAll()
    } else {
      for player in players { player.volume = Float(volume) / 100 }
    }
    if defaults != nil && broadcast {
      DistributedNotificationCenter.default().postNotificationName(
        Self.channel, object: nil, userInfo: ["tone": tone.rawValue, "volume": volume],
        deliverImmediately: true)
    }
  }
  func play(selection: Bool = false) {
    guard !unavailable, tone != .off, volume > 0,
      let data = sounds[tone]?[selection ? 1 : 0]
    else { return }
    players.removeAll { !$0.isPlaying }
    guard let player = try? AVAudioPlayer(data: data) else { return }
    player.volume = Float(volume) / 100
    players.append(player)
    if players.count > 16 { players.removeFirst().stop() }
    let started = player.play()
    if trace {
      fputs(
        "SOUND tone=\(tone.rawValue) kind=\(selection ? "selection" : "letter") started=\(started)\n",
        stderr)
    }
  }
  private static func wave(tone: TypingSoundTone, selection: Bool) -> Data {
    let rate = 22_050
    let duration = selection ? 0.065 : 0.045
    let count = Int(Double(rate) * duration)
    var samples = Data(capacity: count * 2)
    var noise: UInt32 = 0x19a4c37
    for i in 0..<count {
      noise = 1_664_525 &* noise &+ 1_013_904_223
      let t = Double(i) / Double(rate)
      let random = Double(noise >> 16) / 32767.5 - 1
      let soft = sin(2 * .pi * (selection ? 510 : 390) * t) * 0.8 + random * 0.2
      let mechanical = random * 0.72 + sin(2 * .pi * (selection ? 1350 : 1750) * t) * 0.28
      let value = (tone == .soft ? soft * 0.22 : mechanical * 0.35) * exp(-t * 90)
      var sample = Int16(max(-1, min(1, value)) * 32767).littleEndian
      withUnsafeBytes(of: &sample) { samples.append(contentsOf: $0) }
    }
    var result = Data()
    func text(_ value: String) { result.append(contentsOf: value.utf8) }
    func word<T: FixedWidthInteger>(_ value: T) {
      var little = value.littleEndian
      withUnsafeBytes(of: &little) { result.append(contentsOf: $0) }
    }
    text("RIFF")
    word(UInt32(36 + samples.count))
    text("WAVEfmt ")
    word(UInt32(16))
    word(UInt16(1))
    word(UInt16(1))
    word(UInt32(rate))
    word(UInt32(rate * 2))
    word(UInt16(2))
    word(UInt16(16))
    text("data")
    word(UInt32(samples.count))
    result.append(samples)
    return result
  }
}

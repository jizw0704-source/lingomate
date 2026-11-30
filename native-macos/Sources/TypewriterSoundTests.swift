import Foundation

enum TypewriterSoundTests {
  static func run() {
    let domain = "org.local.bilingualcompanion.sound-test." + UUID().uuidString
    let store = UserDefaults(suiteName: domain)!
    defer { store.removePersistentDomain(forName: domain) }
    let initial = TypewriterSound(isolated: true, store: store)
    precondition(initial.tone == .off && initial.volume == 45)
    store.set(true, forKey: "typewriterSoundEnabled")
    precondition(TypewriterSound(isolated: true, store: store).tone == .mechanical)
    store.set(false, forKey: "typewriterSoundEnabled")
    precondition(TypewriterSound(isolated: true, store: store).tone == .off)
    let sound = TypewriterSound(isolated: true, store: store)
    sound.apply(tone: .soft, volume: 25)
    precondition(sound.tone == .soft && sound.volume == 25)
    let reopened = TypewriterSound(isolated: true, store: store)
    precondition(reopened.tone == .soft && reopened.volume == 25)
    reopened.apply(tone: .mechanical, volume: 101)
    precondition(reopened.tone == .soft && reopened.volume == 25)
    reopened.apply(tone: .off, volume: 0)
    precondition(TypewriterSound(isolated: true, store: store).tone == .off)
    let unavailable = TypewriterSound(isolated: true, unavailable: true)
    unavailable.apply(tone: .mechanical, volume: 100)
    unavailable.play()
    unavailable.play(selection: true)
    print("PASS sound defaults, legacy migration, tone persistence, volume bounds and off")
  }
}

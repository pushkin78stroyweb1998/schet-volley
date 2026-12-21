import SwiftUI
import WatchConnectivity

#if os(watchOS)
  import WatchKit
#else
  import UIKit
  import AVFoundation
  import AudioToolbox
#endif

@MainActor final class Store: NSObject, ObservableObject, WCSessionDelegate {
  @Published private(set) var library = Library()
  @Published var theme = 0
  @Published var online = false
  @Published var problem = ""
  @Published var closed: UUID?
  let demo = UserDefaults.standard.string(forKey: "demoScreen") ?? ""
  private var db: URL { URL.documentsDirectory.appendingPathComponent("court-v1.json") }
  private var locked = false
  var current: Match? { library.current }
  var palette: Palette { Palette.all[theme] }
  var visible: Match? {
    guard let m = current else { return nil }
    return m.board.done && m.id == closed ? nil : m
  }
  var haptics: Bool { UserDefaults.standard.object(forKey: "haptic") as? Bool ?? true }
  #if os(iOS)
    let speaker = AVSpeechSynthesizer()
    let live = LiveScore()
    @Published var noticeSession = UserDefaults.standard.string(forKey: "rallySession") ?? ""
    @Published var requestingNotice = false
    var handlingNotice = false
  #endif
  override init() {
    super.init()
    let d = UserDefaults.standard
    theme = min(4, max(0, d.integer(forKey: "themeID")))
    if !demo.isEmpty {
      if demo != "setup" && demo != "settings" {
        library.accept(Library.sample(demo == "history" ? "result" : demo))
      }
      if demo == "history" { closed = current?.id }
      return
    }
    if FileManager.default.fileExists(atPath: db.path) {
      do { library = try JSONDecoder().decode(Library.self, from: Data(contentsOf: db)) } catch {
        locked = true
        problem = "Не удалось открыть историю. Перезапустите приложение после разблокировки."
      }
    }
    closed = UUID(uuidString: d.string(forKey: "closed") ?? "")
    if !locked && WCSession.isSupported() {
      let s = WCSession.default
      s.delegate = self
      s.activate()
    }
  }
  func dismissResult() {
    #if os(iOS)
      stopNotices()
    #endif
    closed = current?.id
    UserDefaults.standard.set(closed?.uuidString, forKey: "closed")
  }
  func begin(_ m: Match) {
    guard current?.board.done != false else { return }
    commit(m)
  }
  func perform(_ action: Action) {
    guard var m = current else { return }
    m.add(action)
    commit(m)
  }
  func undo() {
    guard var m = current else { return }
    m.undo()
    commit(m)
  }
  func commit(_ match: Match) {
    var next = library
    next.accept(match)
    save(next)
  }
  func save(_ next: Library) {
    guard !locked, next != library else { return }
    if demo.isEmpty {
      do {
        #if os(iOS)
          try JSONEncoder().encode(next).write(to: db, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        #else
          try JSONEncoder().encode(next).write(to: db, options: .atomic)
        #endif
        problem = ""
      } catch {
        problem = "Не удалось сохранить изменение"
        return
      }
    }
    let old = current
    library = next
    if let m = current, old != m {
      if !m.board.done {
        closed = nil
        UserDefaults.standard.removeObject(forKey: "closed")
      }
      if demo.isEmpty {
        #if os(iOS)
          scoreChanged()
        #endif
        effects(m, previous: old)
      }
    }
    refresh()
  }
  func select(_ i: Int) {
    theme = i
    UserDefaults.standard.set(i, forKey: "themeID")
    refresh()
  }
  func effects(_ m: Match, previous: Match?) {
    let b = m.board
    let special = b.end != nil || b.ball != nil || b.switchDue
    #if os(watchOS)
      if haptics {
        WKInterfaceDevice.current().play(
          b.end != nil
            ? .success : (b.alert == "МАТЧБОЛ" ? .directionUp : (special ? .notification : .click)))
      }
    #else
      if haptics {
        if special {
          UINotificationFeedbackGenerator().notificationOccurred(b.end != nil ? .success : .warning)
        } else {
          UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        }
      }
      guard previous?.id == m.id, previous?.board.points != b.points else { return }
      if special && (UserDefaults.standard.object(forKey: "sound") as? Bool ?? true) {
        AudioServicesPlaySystemSound(1007)
      }
      if UserDefaults.standard.bool(forKey: "voice") {
        speaker.stopSpeaking(at: .immediate)
        let text =
          "\(m.names[0]) \(b.points[0]), \(m.names[1]) \(b.points[1]). "
          + (b.done ? "Матч завершён" : b.alert.lowercased())
        let phrase = AVSpeechUtterance(string: text)
        phrase.voice = AVSpeechSynthesisVoice(language: "ru-RU")
        speaker.speak(phrase)
      }
    #endif
  }
  func refresh() {
    guard demo.isEmpty, !locked else { return }
    #if os(iOS)
      live.apply(current, palette: palette)
      UIApplication.shared.isIdleTimerDisabled =
        current?.board.done == false
        && (UserDefaults.standard.object(forKey: "awake") as? Bool ?? true)
    #endif
    guard WCSession.isSupported() else { return }
    let s = WCSession.default
    guard s.activationState == .activated else { return }
    #if os(iOS)
      guard s.isPaired && s.isWatchAppInstalled else {
        online = false
        return
      }
    #endif
    online = s.isReachable
    do {
      let data = try library.packet()
      var packet: [String: Any] = ["matches": data]
      #if os(iOS)
        packet["theme"] = theme
        packet["haptic"] = haptics
      #endif
      if data.count > 60000 {
        let file = URL.documentsDirectory.appendingPathComponent(UUID().uuidString + ".court")
        try data.write(to: file, options: .atomic)
        s.transferFile(file, metadata: nil)
        return
      }
      try s.updateApplicationContext(packet)
      if s.isReachable { s.sendMessage(packet, replyHandler: nil, errorHandler: { _ in }) }
    } catch { problem = "Счёт сохранён локально. Нет связи с парой." }
  }
  nonisolated func receive(_ packet: [String: Any]) {
    guard let data = packet["matches"] as? Data else { return }
    let index = packet["theme"] as? Int
    let vibration = packet["haptic"] as? Bool
    Task { @MainActor in
      #if os(watchOS)
        if let i = index, Palette.all.indices.contains(i) {
          self.theme = i
          UserDefaults.standard.set(i, forKey: "themeID")
        }
        if let vibration { UserDefaults.standard.set(vibration, forKey: "haptic") }
      #endif
      guard let matches = try? Library.unpack(data) else {
        self.problem = "Ошибка обмена"
        return
      }
      var next = self.library
      for m in matches { next.accept(m) }
      self.save(next)
    }
  }
  nonisolated func session(
    _ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState,
    error: Error?
  ) {
    guard activationState == .activated else { return }
    receive(session.receivedApplicationContext)
    Task { @MainActor in self.refresh() }
  }
  nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
    Task { @MainActor in self.refresh() }
  }
  nonisolated func session(
    _ session: WCSession, didReceiveApplicationContext context: [String: Any]
  ) { receive(context) }
  nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
    receive(message)
  }
  nonisolated func session(_ session: WCSession, didReceive file: WCSessionFile) {
    if let data = try? Data(contentsOf: file.fileURL) { receive(["matches": data]) }
  }
  nonisolated func session(
    _ session: WCSession, didFinish fileTransfer: WCSessionFileTransfer, error: Error?
  ) {
    let u = fileTransfer.file.fileURL
    if u.pathExtension == "court"
      && u.deletingLastPathComponent().standardizedFileURL
        == URL.documentsDirectory.standardizedFileURL
    {
      try? FileManager.default.removeItem(at: u)
    }
  }
  #if os(iOS)
    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}
    nonisolated func sessionDidDeactivate(_ session: WCSession) { session.activate() }
    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
      Task { @MainActor in self.refresh() }
    }
  #endif
}

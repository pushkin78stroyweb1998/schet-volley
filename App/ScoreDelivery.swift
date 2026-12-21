import SwiftUI
import UserNotifications

extension ScoreNotice {
  static let requestID = "schet.rally"
  static func category(_ buttons: [Button]) -> String {
    "schet." + buttons.map(\.rawValue).joined(separator: "-")
  }
  static var categories: Set<UNNotificationCategory> {
    Set(groups.map { group in
      let actions = group.map { UNNotificationAction(identifier: $0.rawValue, title: $0.label, options: []) }
      return UNNotificationCategory(identifier: category(group), actions: actions, intentIdentifiers: [], options: [])
    })
  }
  func request(session: String, delay: TimeInterval) -> UNNotificationRequest {
    let content = UNMutableNotificationContent()
    content.title = title
    content.body = body
    content.sound = .default
    content.categoryIdentifier = Self.category(buttons)
    content.userInfo = ["session": session, "revision": revision]
    let timer = UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false)
    return UNNotificationRequest(identifier: Self.requestID, content: content, trigger: timer)
  }
}

/// Retained at launch, including a cold start from a background action.
@MainActor final class ScoreDelivery: NSObject, UNUserNotificationCenterDelegate {
  @MainActor static let shared = ScoreDelivery()
  @MainActor let store = Store()
  @MainActor func install() {
    let center = UNUserNotificationCenter.current()
    center.delegate = self
    center.setNotificationCategories(ScoreNotice.categories)
  }
  nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completion: @escaping (UNNotificationPresentationOptions) -> Void) {
    completion([.banner, .list, .sound])
  }
  nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse, withCompletionHandler completion: @escaping () -> Void) {
    let req = response.notification.request
    guard req.identifier == ScoreNotice.requestID,
          let session = req.content.userInfo["session"] as? String,
          let revision = req.content.userInfo["revision"] as? String,
          let action = ScoreNotice.Button(rawValue: response.actionIdentifier)
    else { completion(); return }
    Task { @MainActor in
      defer { completion() }
      await self.store.respond(action, session: session, revision: revision)
    }
  }
}

extension Store {
  var controlsOn: Bool {
    guard let m = visible else { return false }
    return !m.board.stopped && noticeSession.hasPrefix(m.id.uuidString + "/")
  }
  func enableNotices() async {
    guard let m = visible, !m.board.done, !requestingNotice, demo.isEmpty else { return }
    requestingNotice = true
    defer { requestingNotice = false }
    do {
      let allowed = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
      guard visible?.id == m.id, visible?.board.done == false else { return }
      guard allowed else {
        stopNotices()
        problem = "Разрешите уведомления: Настройки → Уведомления → Счет. Затем нажмите на колокольчик."
        return
      }
      problem = ""
      noticeSession = m.id.uuidString + "/" + UUID().uuidString
      UserDefaults.standard.set(noticeSession, forKey: "rallySession")
      await sendNotice(after: 8)
    } catch { problem = "Не удалось включить уведомления. Проверьте настройки iPhone." }
  }
  func stopNotices() {
    guard demo.isEmpty else { return }
    noticeSession = ""
    UserDefaults.standard.removeObject(forKey: "rallySession")
    let center = UNUserNotificationCenter.current()
    center.removePendingNotificationRequests(withIdentifiers: [ScoreNotice.requestID])
    center.removeDeliveredNotifications(withIdentifiers: [ScoreNotice.requestID])
  }
  func scoreChanged() {
    guard !noticeSession.isEmpty else { return }
    guard controlsOn else { stopNotices(); return }
    // The delegate must await scheduling before returning to iOS. Other edits
    // (phone, Wi-Fi or native watch) also invalidate the previous card.
    if !handlingNotice { Task { await sendNotice(after: 8) } }
  }
  func sendNotice(after delay: TimeInterval) async {
    guard controlsOn, let m = visible, demo.isEmpty else { return }
    let session = noticeSession
    let req = ScoreNotice(m).request(session: session, delay: delay)
    let center = UNUserNotificationCenter.current()
    center.removeDeliveredNotifications(withIdentifiers: [ScoreNotice.requestID])
    do { try await center.add(req) }
    catch {
      if noticeSession == session { problem = "Уведомление не отправлено. Нажмите на колокольчик ещё раз." }
    }
  }
  func respond(_ button: ScoreNotice.Button, session: String, revision: String) async {
    guard controlsOn, session == noticeSession, let m = visible else { return }
    let card = ScoreNotice(m)
    guard card.revision == revision, let updated = card.apply(button, to: m) else { return }
    handlingNotice = true
    commit(updated)
    handlingNotice = false
    guard current == updated else {
      let warning = UNMutableNotificationContent()
      warning.title = "Очко не сохранено"
      warning.body = "Проверьте счёт на iPhone."
      warning.sound = .default
      try? await UNUserNotificationCenter.current().add(UNNotificationRequest(
        identifier: ScoreNotice.requestID, content: warning, trigger: nil))
      return
    }
    await sendNotice(after: 2)
  }
}

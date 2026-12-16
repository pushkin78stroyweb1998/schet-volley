import ActivityKit
import Foundation

@MainActor final class LiveScore {
  func apply(_ m: Match?, palette p: Palette) {
    let enabled =
      (UserDefaults.standard.object(forKey: "live") as? Bool ?? true)
      && ActivityAuthorizationInfo().areActivitiesEnabled
    let keep = enabled && m?.board.done == false ? m?.id : nil
    let existing = Activity<ScoreAttributes>.activities
    for a in existing where a.attributes.id != keep {
      Task { await a.end(nil, dismissalPolicy: .immediate) }
    }
    guard let m, keep != nil else { return }
    let b = m.board
    let i = b.left
    let j = 1 - i
    let top = "П\(b.number) · \(b.wins[i]):\(b.wins[j])  " + (b.end != nil ? "Перерыв" : b.alert)
    let state = ScoreAttributes.ContentState(
      names: [m.names[i], m.names[j]], scores: [b.points[i], b.points[j]],
      colors: [p.shade(i, m.colors[i]), p.shade(j, m.colors[j])], server: i == b.server ? 0 : 1,
      top: top)
    let content = ActivityContent(state: state, staleDate: nil)
    if let a = existing.first(where: { $0.attributes.id == m.id }) {
      Task { await a.update(content) }
    } else {
      _ = try? Activity.request(
        attributes: ScoreAttributes(id: m.id), content: content, pushType: nil)
    }
  }
}

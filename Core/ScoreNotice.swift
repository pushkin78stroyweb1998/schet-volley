import Foundation

/// Team order is fixed to the setup screen, even after a side switch.
struct ScoreNotice {
  enum Button: String {
    case us = "score.us", them = "score.them", undo = "score.undo"
    case confirm = "score.confirm", resume = "score.resume"
    case serveUs = "score.serveUs", serveThem = "score.serveThem"
    var label: String {
      switch self {
      case .us: return "+1 нам"
      case .them: return "+1 им"
      case .undo: return "Отменить очко"
      case .confirm: return "Сменились"
      case .resume: return "Продолжить"
      case .serveUs: return "Подаём мы"
      case .serveThem: return "Подают они"
      }
    }
  }
  static let groups: [[Button]] = [
    [.us, .them], [.us, .them, .undo], [.confirm, .undo], [.resume],
    [.serveUs, .serveThem, .undo], [.undo], []
  ]
  let revision: String
  let title: String
  let body: String
  let buttons: [Button]

  init(_ m: Match) {
    let b = m.board
    // Both sets of event IDs are append-only, including on merge and undo.
    revision = "\(m.id.uuidString):\(m.log.count):\(m.reverted.count)"
    let points = "\(b.points[0]):\(b.points[1])"
    let sets = "Партии \(b.wins[0]):\(b.wins[1])"
    let names = m.names.map { String($0.prefix(14)) }
    var detail = "Подача: \(names[b.server])"
    if b.done {
      buttons = b.stopped ? [] : [.undo]
      detail = b.stopped ? "Матч остановлен" : "Победа: \(names[b.wins[0] > b.wins[1] ? 0 : 1])"
    } else if b.end != nil {
      buttons = [.serveUs, .serveThem, .undo]
      detail = "Следующая партия: кто подаёт?"
    } else if b.switchDue {
      buttons = [.confirm, .undo]
      detail = "Смена сторон"
    } else if b.pause != nil {
      buttons = [.resume]
      detail = "Тайм-аут · продолжите игру"
    } else {
      buttons = b.total == [0, 0] ? [.us, .them] : [.us, .them, .undo]
      if !b.alert.isEmpty { detail = b.alert + " · " + detail }
    }
    title = points + (b.done ? " · Итог" : " · Партия \(b.number)")
    body = "\(names[0]) — \(names[1])\n\(sets)\n\(detail)"
  }

  func apply(_ button: Button, to match: Match) -> Match? {
    guard revision == ScoreNotice(match).revision, buttons.contains(button) else { return nil }
    var m = match
    switch button {
    case .us: m.add(.point(0))
    case .them: m.add(.point(1))
    case .confirm: m.add(.confirm)
    case .resume: m.add(.resume)
    case .serveUs: m.add(.next(0))
    case .serveThem: m.add(.next(1))
    case .undo: m.undo()
    }
    return m
  }
}

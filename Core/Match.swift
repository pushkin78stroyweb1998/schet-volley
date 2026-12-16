import Foundation

struct Rules: Codable, Equatable {
  var kind = "Классика", need = 3, normal = 25, last = 15, gap = 2
  static let beach = Rules(kind: "Пляж", need: 2, normal: 21)
  var sand: Bool { kind == "Пляж" }
  var interval: TimeInterval { sand ? 60 : 180 }
  var limit: Int { sand ? 1 : 2 }
}

enum Action: Codable, Equatable {
  case point(Int)
  case next(Int)
  case confirm, swap
  case timeout(Int)
  case resume, stop
  case service(Int)
}
struct Event: Codable, Equatable, Identifiable {
  var id = UUID()
  var index: Int
  var date: Date
  var action: Action
}
struct Match: Codable, Identifiable, Equatable {
  var id = UUID()
  var start = Date()
  var rules = Rules()
  var names = ["Мы", "Соперник"]
  var first = 0
  var autoSwap = true
  var colors = [-1, -1]
  private(set) var log: [Event] = []
  private(set) var reverted: Set<UUID> = []
  init(
    start: Date = Date(), rules: Rules = Rules(), names: [String] = ["Мы", "Соперник"],
    first: Int = 0, autoSwap: Bool = true, colors: [Int] = [-1, -1]
  ) {
    self.start = start
    self.rules = rules
    self.names = names
    self.first = first
    self.autoSwap = autoSwap
    self.colors = colors
  }
  var board: Board {
    var b = Board(rules: rules, server: first, opener: first, autoSwap: autoSwap)
    for e in log where !reverted.contains(e.id) { b.apply(e) }
    return b
  }
  mutating func add(_ action: Action, at date: Date = Date()) {
    log.append(Event(index: (log.last?.index ?? 0) + 1, date: date, action: action))
  }
  mutating func undo() {
    guard
      let i = log.lastIndex(where: { e in
        if reverted.contains(e.id) { return false }
        switch e.action {
        case .point, .stop: return true
        default: return false
        }
      })
    else { return }
    reverted.formUnion(log[i...].map(\.id))
  }
  // Logical order survives clock skew; duplicate delivery never creates points.
  mutating func merge(_ peer: Self) {
    guard id == peer.id else { return }
    let seen = Set(log.map(\.id))
    log.append(contentsOf: peer.log.filter { !seen.contains($0.id) })
    log.sort { ($0.index, $0.date, $0.id.uuidString) < ($1.index, $1.date, $1.id.uuidString) }
    reverted.formUnion(peer.reverted)
  }
}
struct Board {
  let rules: Rules
  var server: Int, opener: Int, autoSwap: Bool
  var points = [0, 0], wins = [0, 0], sets = [[Int]](), timeouts = [0, 0]
  var serves = [0, 0], breaksWon = [0, 0], best = [0, 0], run = [0, 0], total = [0, 0]
  var left = 0, number = 1, switchDue = false, stopped = false
  var end: Date?, pause: Date?
  var done: Bool { stopped || wins.contains(rules.need) }
  var deciding: Bool { rules.need > 1 && number == rules.need * 2 - 1 }
  var target: Int { deciding ? rules.last : rules.normal }
  var ball: Int? {
    guard end == nil else { return nil }
    return (0...1).first {
      points[$0] + 1 >= target && points[$0] + 1 - points[1 - $0] >= rules.gap
    }
  }
  var alert: String {
    guard let ball else { return "" }
    return wins[ball] + 1 == rules.need ? "МАТЧБОЛ" : "СЕТБОЛ"
  }
  var results: String { sets.map { "\($0[0]):\($0[1])" }.joined(separator: "  ·  ") }
  var score: String { "\(points[0]) : \(points[1])" }
  var tally: String { "\(wins[0]) : \(wins[1])" }
  mutating func apply(_ event: Event) {
    guard !done else { return }
    let at = event.date
    switch event.action {
    case .stop:
      stopped = true
      end = at
      pause = nil
      switchDue = false
    case .swap:
      left = 1 - left
      switchDue = false
    case .confirm: switchDue = false
    case .service(let s):
      server = s
      if points == [0, 0] { opener = s }
    case .timeout(let t):
      guard end == nil, timeouts[t] < rules.limit, (pause ?? .distantPast) <= at else { return }
      timeouts[t] += 1
      pause = at.addingTimeInterval(30)
    case .resume: pause = nil
    case .next(let t):
      guard end != nil else { return }
      number += 1
      server = t
      opener = t
      points = [0, 0]
      timeouts = [0, 0]
      run = [0, 0]
      end = nil
      pause = nil
      switchDue = false
      if !rules.sand && !deciding && autoSwap { left = 1 - left }
    case .point(let t):
      guard end == nil, (pause ?? .distantPast) <= at else { return }
      pause = nil
      switchDue = false
      serves[server] += 1
      if t == server { breaksWon[t] += 1 }
      server = t
      points[t] += 1
      total[t] += 1
      run[1 - t] = 0
      run[t] += 1
      best[t] = max(best[t], run[t])
      if points[t] >= target && points[t] - points[1 - t] >= rules.gap {
        end = at
        wins[t] += 1
        sets.append(points)
        return
      }
      if rules.sand {
        switchDue = (points[0] + points[1]).isMultiple(of: deciding ? 5 : 7)
      } else if deciding {
        switchDue = points[t] == 8 && points[1 - t] < 8
      }
      if switchDue && autoSwap { left = 1 - left }
    }
  }
}

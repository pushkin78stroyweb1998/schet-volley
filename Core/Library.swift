import Foundation

struct Library: Codable, Equatable {
  private(set) var items = [Match]()
  var current: Match? { items.first }
  mutating func accept(_ m: Match) {
    if let i = items.firstIndex(where: { $0.id == m.id }) {
      items[i].merge(m)
    } else {
      items.append(m)
      items.sort { ($0.start, $0.id.uuidString) > ($1.start, $1.id.uuidString) }
    }
  }
  func packet() throws -> Data {
    let encoder = PropertyListEncoder()
    encoder.outputFormat = .binary
    let both = try encoder.encode(Array(items.prefix(2)))
    if both.count < 54000 { return both }
    return try encoder.encode(Array(items.prefix(1)))
  }
  static func unpack(_ data: Data) throws -> [Match] {
    try PropertyListDecoder().decode([Match].self, from: data)
  }
  static func sample(_ screen: String) -> Match {
    var date = Date().addingTimeInterval(-3600)
    var m = Match(start: date, rules: screen == "switch" ? .beach : Rules())
    func point(_ team: Int) {
      date.addTimeInterval(24)
      m.add(.point(team), at: date)
    }
    func play(_ winner: Int, _ losing: Int, _ winning: Int) {
      for _ in 0..<losing {
        point(winner)
        point(1 - winner)
      }
      for _ in losing..<winning { point(winner) }
    }
    if screen == "switch" {
      play(0, 3, 4)
      return m
    }
    play(0, 21, 25)
    m.add(.next(1), at: date)
    play(1, 22, 25)
    if screen == "interval" { return m }
    m.add(.next(0), at: date)
    play(0, 21, 24)
    if screen == "result" {
      point(0)
      m.add(.next(1), at: date)
      play(0, 24, 26)
    }
    return m
  }
}

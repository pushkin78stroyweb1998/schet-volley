import Foundation

enum CourtRequest {
  static let actions = ["us", "them", "undo", "confirm", "score"]
  static func parse(_ data: Data, pair: String) -> String? {
    guard !pair.isEmpty, data.count <= 8192, let end = data.range(of: Data("\r\n\r\n".utf8)),
      let header = String(data: data[..<end.lowerBound], encoding: .utf8)
    else { return nil }
    let lines = header.components(separatedBy: "\r\n")
    guard let line = lines.first, !lines.contains(where: { $0.lowercased().hasPrefix("origin:") })
    else { return nil }
    return actions.first {
      line == "POST /court/\(pair)/\($0) HTTP/1.1" || line == "POST /court/\(pair)/\($0) HTTP/1.0"
    }
  }
  static func reply(_ text: String, ok: Bool) -> Data {
    let code = ok ? "200 OK" : "403 Forbidden"
    let header =
      "HTTP/1.1 \(code)\r\nContent-Type: text/plain; charset=utf-8\r\nContent-Length: \(text.utf8.count)\r\nConnection: close\r\nCache-Control: no-store\r\n\r\n"
    return Data((header + text).utf8)
  }
}

extension Match {
  mutating func remote(_ command: String, now: Date = Date()) -> String {
    let before = board
    if !before.done {
      switch command {
      case "us", "them":
        if !before.switchDue && before.end == nil && (before.pause ?? .distantPast) <= now {
          add(.point(command == "us" ? 0 : 1), at: now)
        }
      case "undo": if before.total != [0, 0] { undo() }
      case "confirm": if before.switchDue { add(.confirm, at: now) }
      default: break
      }
    }
    let b = board
    let title = "\(b.score) · П\(b.number)\nПартии \(b.tally)"
    if b.done { return title + "\nКонец матча" }
    if b.end != nil { return title + "\nНовая партия — на iPhone" }
    if b.switchDue { return title + "\nСмена сторон → Готово" }
    if (b.pause ?? .distantPast) > now { return title + "\nТайм-аут" }
    return title + (b.alert.isEmpty ? "" : "\n" + b.alert)
  }
}

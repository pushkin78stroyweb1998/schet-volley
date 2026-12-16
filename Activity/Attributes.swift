import ActivityKit
import Foundation

struct ScoreAttributes: ActivityAttributes {
  var id: UUID
  struct ContentState: Codable, Hashable {
    var names: [String], scores: [Int], colors: [Int], server: Int, top: String
  }
}

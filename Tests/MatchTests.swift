import XCTest

@testable import Schet

final class MatchTests: XCTestCase {
  func testDeuce() {
    var m = Match()
    for _ in 0..<24 {
      m.add(.point(0))
      m.add(.point(1))
    }
    XCTAssertNil(m.board.ball)
    m.add(.point(1))
    XCTAssertEqual(m.board.ball, 1)
    XCTAssertNil(m.board.end)
    m.add(.point(1))
    XCTAssertEqual(m.board.wins, [0, 1])
    XCTAssertNotNil(m.board.end)
    m.undo()
    XCTAssertEqual(m.board.points, [24, 25])
    XCTAssertNil(m.board.end)
  }
  func testService() {
    var m = Match()
    m.add(.point(0))
    m.add(.point(1))
    m.add(.point(1))
    XCTAssertEqual(m.board.serves, [2, 1])
    XCTAssertEqual(m.board.breaksWon, [1, 1])
    XCTAssertEqual(m.board.best, [1, 2])
    m.undo()
    m.undo()
    XCTAssertEqual(m.board.server, 0)
    XCTAssertEqual(m.board.serves, [1, 0])
  }
  func testFive() {
    var m = Match()
    for team in [0, 1, 1, 0] {
      for _ in 0..<25 { m.add(.point(team)) }
      m.add(.next(1))
    }
    XCTAssertEqual(m.board.target, 15)
    for _ in 0..<8 { m.add(.point(1)) }
    XCTAssertTrue(m.board.switchDue)
    m.add(.confirm)
    XCTAssertFalse(m.board.switchDue)
    for _ in 0..<6 { m.add(.point(1)) }
    XCTAssertEqual(m.board.alert, "МАТЧБОЛ")
    m.add(.point(1))
    XCTAssertTrue(m.board.done)
    XCTAssertEqual(m.board.wins, [2, 3])
  }
  func testBeach() {
    var m = Match(rules: .beach)
    for _ in 0..<7 { m.add(.point(1)) }
    XCTAssertTrue(m.board.switchDue)
    m.add(.confirm)
    XCTAssertEqual(m.board.left, 1)
    m.undo()
    XCTAssertEqual(m.board.left, 0)
    for _ in 0..<15 { m.add(.point(1)) }
    XCTAssertEqual(m.board.wins, [0, 1])
    m.add(.next(0))
    for _ in 0..<21 { m.add(.point(0)) }
    m.add(.next(1))
    for _ in 0..<5 { m.add(.point(0)) }
    XCTAssertTrue(m.board.switchDue)
    XCTAssertEqual(m.board.target, 15)
  }
  func testConcurrentAndReplay() throws {
    var a = Match()
    var b = a
    a.add(.point(0))
    b.add(.point(1))
    a.merge(b)
    b.merge(a)
    a.merge(b)
    XCTAssertEqual(a.board.points, [1, 1])
    XCTAssertEqual(a.board.server, b.board.server)
    b.undo()
    a.merge(b)
    b.merge(a)
    XCTAssertEqual(a.board.points.reduce(0, +), 1)
    XCTAssertEqual(a.board.points, b.board.points)
    let copy = try JSONDecoder().decode(Match.self, from: JSONEncoder().encode(a))
    XCTAssertEqual(copy.board.points, b.board.points)
  }
  func testStalePacketAndOtherMatch() {
    var m = Match()
    m.add(.point(1))
    let old = m
    m.undo()
    m.merge(old)
    m.merge(Match())
    XCTAssertEqual(m.board.points, [0, 0])
    XCTAssertEqual(m.board.server, 0)
  }
  func testTimeoutAndSides() {
    var m = Match()
    m.add(.swap)
    m.add(.timeout(0))
    m.add(.resume)
    XCTAssertEqual(m.board.left, 1)
    XCTAssertEqual(m.board.timeouts, [1, 0])
    XCTAssertNil(m.board.pause)
  }
  func testCustom() {
    var m = Match(rules: Rules(kind: "Своё", need: 1, normal: 3, last: 2, gap: 1))
    for _ in 0..<3 { m.add(.point(1)) }
    XCTAssertTrue(m.board.done)
    m.undo()
    XCTAssertFalse(m.board.done)
    XCTAssertEqual(m.board.points, [0, 2])
  }
}

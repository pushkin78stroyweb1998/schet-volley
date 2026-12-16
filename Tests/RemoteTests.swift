import XCTest

@testable import Schet

final class RemoteTests: XCTestCase {
  let pair = UUID().uuidString
  func testRemoteRoundTrip() {
    var m = Match()
    m.add(.swap)
    XCTAssertTrue(m.remote("us").contains("1 : 0"))
    XCTAssertEqual(m.board.points, [1, 0])
    XCTAssertTrue(m.remote("them").contains("1 : 1"))
    XCTAssertEqual(m.board.server, 1)
    XCTAssertTrue(m.remote("undo").contains("1 : 0"))
    XCTAssertEqual(m.board.server, 0)
    let last = m
    XCTAssertTrue(m.remote("score").contains("1 : 0"))
    XCTAssertEqual(m, last)
  }
  func testRemoteBlocks() {
    var m = Library.sample("switch")
    let before = m
    XCTAssertTrue(m.remote("us").contains("Смена"))
    XCTAssertEqual(m, before)
    _ = m.remote("confirm")
    XCTAssertFalse(m.board.switchDue)
    m.add(.timeout(0))
    let paused = m
    _ = m.remote("them")
    XCTAssertEqual(m, paused)
    var done = Library.sample("result")
    let old = done
    _ = done.remote("us")
    XCTAssertEqual(old, done)
    var interval = Library.sample("interval")
    let original = interval
    _ = interval.remote("them")
    XCTAssertEqual(original, interval)
  }
  func testOnlyPairedPost() {
    func cmd(_ request: String) -> String? {
      CourtRequest.parse(Data((request + "\r\nHost: local\r\n\r\n").utf8), pair: pair)
    }
    XCTAssertEqual(cmd("POST /court/\(pair)/score HTTP/1.1"), "score")
    XCTAssertNil(cmd("GET /court/\(pair)/us HTTP/1.1"))
    XCTAssertNil(cmd("POST /court/no/undo HTTP/1.1"))
    XCTAssertNil(cmd("POST /court/\(pair)/reset HTTP/1.1"))
    XCTAssertNil(cmd("POST /court/\(pair)/them/extra HTTP/1.1"))
  }
}

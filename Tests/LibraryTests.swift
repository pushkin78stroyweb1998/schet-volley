import XCTest

@testable import Schet

final class LibraryTests: XCTestCase {
  func testOlderMatchDoesNotReplaceNewOne() throws {
    var a = Library()
    var old = Match(start: Date(timeIntervalSince1970: 0))
    let next = Match()
    a.accept(old)
    a.accept(next)
    old.add(.point(0))
    a.accept(old)
    XCTAssertEqual(a.current?.id, next.id)
    XCTAssertEqual(a.items.count, 2)
    XCTAssertEqual(a.items.last?.board.points, [1, 0])
    let data = try a.packet()
    let b = try Library.unpack(data)
    XCTAssertEqual(b.first?.id, next.id)
  }
  func testLongMatchWireSize() throws {
    var a = Library()
    var m = Match()
    for _ in 0..<250 {
      m.add(.point(1))
      m.add(.point(0))
    }
    a.accept(m)
    let p = try a.packet()
    XCTAssertLessThan(p.count, 60000)
    XCTAssertEqual(try Library.unpack(p).first?.board.points, [250, 250])
  }
  func testDemoStates() {
    XCTAssertEqual(Library.sample("live").board.alert, "СЕТБОЛ")
    XCTAssertTrue(Library.sample("result").board.done)
    XCTAssertNotNil(Library.sample("interval").board.end)
    XCTAssertTrue(Library.sample("switch").board.switchDue)
  }
}

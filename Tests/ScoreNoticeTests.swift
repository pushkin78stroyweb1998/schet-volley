import XCTest
#if os(iOS)
import UserNotifications
#endif
@testable import Schet

final class ScoreNoticeTests: XCTestCase {
  func testPhoneInBag() throws {
    var m = Match()
    let first = ScoreNotice(m)
    XCTAssertEqual(first.buttons, [.us, .them])
    m = try XCTUnwrap(first.apply(.us, to: m))
    XCTAssertNil(first.apply(.them, to: m))
    let next = ScoreNotice(m)
    XCTAssertTrue(next.title.contains("1:0"))
    XCTAssertTrue(next.body.contains("Подача: Мы"))
    m = try XCTUnwrap(next.apply(.them, to: m))
    XCTAssertEqual(m.board.points, [1, 1])
    let tie = ScoreNotice(m)
    m = try XCTUnwrap(tie.apply(.undo, to: m))
    XCTAssertEqual(m.board.points, [1, 0])
    XCTAssertNil(tie.apply(.undo, to: m))
    XCTAssertNil(next.apply(.us, to: m))
    XCTAssertNil(first.apply(.us, to: Match()))
    let restored = try JSONDecoder().decode(Match.self, from: JSONEncoder().encode(m))
    XCTAssertEqual(ScoreNotice(restored).revision, ScoreNotice(m).revision)
  }
  func testSwitchAndService() throws {
    var m = Library.sample("switch")
    XCTAssertNil(ScoreNotice(m).apply(.them, to: m))
    m = try XCTUnwrap(ScoreNotice(m).apply(.confirm, to: m))
    XCTAssertEqual(m.board.left, 1)
    m = try XCTUnwrap(ScoreNotice(m).apply(.us, to: m))
    XCTAssertEqual(m.board.points, [5, 3])
    m.add(.timeout(1))
    XCTAssertNil(ScoreNotice(m).apply(.us, to: m))
    m = try XCTUnwrap(ScoreNotice(m).apply(.resume, to: m))
    XCTAssertNil(m.board.pause)
  }
  func testNextAndFinalUndo() throws {
    var m = Match(rules: Rules(need: 2, normal: 2, last: 2))
    for _ in 0..<2 { m = try XCTUnwrap(ScoreNotice(m).apply(.us, to: m)) }
    XCTAssertEqual(ScoreNotice(m).buttons, [.serveUs, .serveThem, .undo])
    m = try XCTUnwrap(ScoreNotice(m).apply(.serveThem, to: m))
    XCTAssertEqual(m.board.server, 1)
    XCTAssertEqual(m.board.number, 2)
    for _ in 0..<2 { m = try XCTUnwrap(ScoreNotice(m).apply(.us, to: m)) }
    XCTAssertTrue(m.board.done)
    XCTAssertEqual(ScoreNotice(m).buttons, [.undo])
    XCTAssertNil(ScoreNotice(m).apply(.them, to: m))
    m = try XCTUnwrap(ScoreNotice(m).apply(.undo, to: m))
    XCTAssertFalse(m.board.done)
    m.add(.stop)
    XCTAssertTrue(ScoreNotice(m).buttons.isEmpty)
  }
  #if os(iOS)
  @MainActor func testNotificationResponseAndReplay() async throws {
    let d = UserDefaults.standard
    let old = d.string(forKey: "demoScreen")
    d.set("live", forKey: "demoScreen")
    defer { d.set(old, forKey: "demoScreen") }
    let s = Store()
    let m = try XCTUnwrap(s.current)
    let session = m.id.uuidString + "/test"
    s.noticeSession = session
    let revision = ScoreNotice(m).revision
    await s.respond(.them, session: "old", revision: revision)
    XCTAssertEqual(s.current?.board.points, [24, 21])
    await s.respond(.them, session: session, revision: revision)
    await s.respond(.them, session: session, revision: revision)
    XCTAssertEqual(s.current?.board.points, [24, 22])
    let next = try XCTUnwrap(s.current)
    await s.respond(.undo, session: session, revision: ScoreNotice(next).revision)
    XCTAssertEqual(s.current?.board.points, [24, 21])
  }
  func testNotificationEnvelope() throws {
    var m = Match()
    m.add(.point(0))
    let n = ScoreNotice(m)
    let session = UUID().uuidString
    let req = n.request(session: session, delay: 8)
    XCTAssertEqual(req.content.userInfo["session"] as? String, session)
    XCTAssertEqual(req.content.userInfo["revision"] as? String, n.revision)
    let cat = try XCTUnwrap(ScoreNotice.categories.first { $0.identifier == req.content.categoryIdentifier })
    XCTAssertEqual(cat.actions.map(\.identifier), n.buttons.map(\.rawValue))
    XCTAssertTrue(cat.actions.allSatisfy { $0.options.isEmpty })
    XCTAssertEqual(cat.actions.map(\.title), ["+1 нам", "+1 им", "Отменить очко"])
    XCTAssertNotNil(req.trigger)
  }
  #endif
}

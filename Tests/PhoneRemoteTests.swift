#if os(iOS)
  import XCTest
  @testable import Schet

  final class PhoneRemoteTests: XCTestCase {
    @MainActor func testLocalRoundTrip() async throws {
      let defaults = UserDefaults.standard
      let old = defaults.string(forKey: "demoScreen")
      defaults.set("live", forKey: "demoScreen")
      defer { defaults.set(old, forKey: "demoScreen") }
      let s = Store()
      let r = CourtRemote()
      r.start(s)
      defer { r.stop() }
      for _ in 0..<50 where r.address.isEmpty { try await Task.sleep(nanoseconds: 100_000_000) }
      XCTAssertFalse(r.address.isEmpty, "No Wi-Fi address on simulator")
      guard !r.address.isEmpty else { return }
      for (command, expected) in [
        ("score", [24, 21]), ("them", [24, 22]), ("undo", [24, 21]), ("us", [25, 21]),
      ] {
        let url = try XCTUnwrap(URL(string: r.address + "/" + command))
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = Data("{}".utf8)
        request.timeoutInterval = 6
        let (data, response) = try await URLSession.shared.data(for: request)
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200)
        XCTAssertEqual(s.current?.board.points, expected)
        XCTAssertTrue(
          String(decoding: data, as: UTF8.self).contains("\(expected[0]) : \(expected[1])"))
      }
    }
  }
#endif

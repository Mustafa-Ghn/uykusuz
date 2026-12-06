import XCTest
@testable import Uykusuz

@MainActor
final class ChatGPTQuotaTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 2_000_000_000)

    private func limits(_ used: Double, minutes: Int? = 300, resetsIn: TimeInterval? = 3600, secondary: Double? = nil, reached: Bool = false) -> ChatGPTRateLimits {
        var windows = [ChatGPTRateLimits.Window(usedPercent: used, minutes: minutes, resetsAt: resetsIn.map { t0.addingTimeInterval($0) })]
        if let secondary {
            windows.append(ChatGPTRateLimits.Window(usedPercent: secondary, minutes: 10080, resetsAt: t0.addingTimeInterval(5 * 86400)))
        }
        return ChatGPTRateLimits(windows: windows, reached: reached)
    }

    // MARK: Parsing

    func testParsesTheHostsLine() throws {
        let json = #"{"limit_id":"codex","primary":{"used_percent":3.0,"window_minutes":43200,"resets_at":2000003600},"secondary":null,"credits":{"has_credits":false},"plan_type":"free","rate_limit_reached_type":null}"#
        let object = try JSONSerialization.jsonObject(with: Data(json.utf8))
        let parsed = try XCTUnwrap(ChatGPTRateLimits.parse(object))
        XCTAssertEqual(parsed.windows, [ChatGPTRateLimits.Window(usedPercent: 3, minutes: 43200, resetsAt: t0.addingTimeInterval(3600))])
        XCTAssertFalse(parsed.reached)
    }

    func testANullOrEmptyLineCarriesNoLimits() {
        XCTAssertNil(ChatGPTRateLimits.parse(NSNull()))
        XCTAssertNil(ChatGPTRateLimits.parse(["primary": NSNull(), "secondary": NSNull()]))
    }

    func testAHitLimitIsReached() {
        let parsed = ChatGPTRateLimits.parse(["primary": ["used_percent": 100], "rate_limit_reached_type": "primary"])
        XCTAssertEqual(parsed?.reached, true)
    }

    // MARK: Ring

    func testTheTightestWindowLeads() {
        let display = ChatGPTQuotaDisplay(limits(30, secondary: 85), now: t0)
        XCTAssertEqual(display?.remaining, 15)
        XCTAssertEqual(display?.level, .low)
        XCTAssertEqual(display?.window.minutes, 10080)
    }

    func testAWindowPastItsResetCountsAsUnused() {
        let display = ChatGPTQuotaDisplay(limits(95, resetsIn: -60, reached: true), now: t0)
        XCTAssertEqual(display?.remaining, 100)
        XCTAssertEqual(display?.level, .normal)
    }

    func testLevels() {
        XCTAssertEqual(ChatGPTQuotaDisplay(limits(79), now: t0)?.level, .normal)
        XCTAssertEqual(ChatGPTQuotaDisplay(limits(80), now: t0)?.level, .low)
        XCTAssertEqual(ChatGPTQuotaDisplay(limits(100), now: t0)?.level, .out)
        XCTAssertEqual(ChatGPTQuotaDisplay(limits(40, reached: true), now: t0)?.level, .out)
        XCTAssertEqual(ChatGPTQuotaDisplay(limits(40, reached: true), now: t0)?.fraction, 0)
    }

    func testWindowNames() {
        XCTAssertEqual(ChatGPTQuotaDisplay.windowName(minutes: 300), "5 saatlik")
        XCTAssertEqual(ChatGPTQuotaDisplay.windowName(minutes: 10080), "haftalık")
        XCTAssertEqual(ChatGPTQuotaDisplay.windowName(minutes: 43200), "aylık")
        XCTAssertEqual(ChatGPTQuotaDisplay.windowName(minutes: 2 * 1440), "2 günlük")
        XCTAssertNil(ChatGPTQuotaDisplay.windowName(minutes: nil))
    }

    func testMenuLine() {
        let display = ChatGPTQuotaDisplay(limits(3, minutes: 300, resetsIn: nil), now: t0)
        XCTAssertEqual(display?.menuLine, "ChatGPT kotası: %97 kaldı (5 saatlik sınır)")
        let items = StatusMenu.items(sessionActive: false, sleepHeld: false, chatGPTQuota: display, machine: nil, actions: nil, throttledBrowsers: [], error: nil)
        XCTAssertEqual(items.first, StatusMenu.Item(title: "ChatGPT kotası: %97 kaldı (5 saatlik sınır)", kind: .info))
    }

    // MARK: Monitor

    private func monitor(enabled: Bool = true, notes: @escaping @MainActor (String, String) -> Void = { _, _ in }, spoken: @escaping @MainActor (String) -> Void = { _ in }) -> ChatGPTQuotaMonitor {
        let m = ChatGPTQuotaMonitor()
        m.configure(enabled: { enabled }, notify: notes, speak: spoken)
        return m
    }

    func testRingShowsWhileChatGPTWorksOrIsUsedUp() {
        let m = monitor()
        m.observe(working: true, limits: limits(10), now: t0)
        XCTAssertEqual(m.display?.remaining, 90)
        m.observe(working: false, limits: limits(10), now: t0)
        XCTAssertNil(m.display)
        m.observe(working: false, limits: limits(100), now: t0)
        XCTAssertEqual(m.display?.level, .out)
        m.observe(working: true, limits: nil, now: t0)
        XCTAssertNil(m.display)
    }

    func testWarnsOncePerWindow() {
        var notes: [String] = []
        var spoken: [String] = []
        let m = monitor(notes: { title, _ in notes.append(title) }, spoken: { spoken.append($0) })
        m.observe(working: true, limits: limits(50), now: t0)
        m.observe(working: true, limits: limits(85), now: t0)
        m.observe(working: true, limits: limits(90), now: t0)
        m.observe(working: true, limits: limits(100), now: t0)
        m.observe(working: false, limits: limits(100), now: t0)
        XCTAssertEqual(notes, ["ChatGPT kotası azaldı", "ChatGPT kotası doldu"])
        XCTAssertEqual(spoken.count, 2)
        // A new window arms the warnings again.
        m.observe(working: true, limits: limits(85, resetsIn: 7200), now: t0)
        XCTAssertEqual(notes.last, "ChatGPT kotası azaldı")
        XCTAssertEqual(notes.count, 3)
    }

    func testOffShowsAndWarnsNothing() {
        var notes: [String] = []
        let m = monitor(enabled: false, notes: { title, _ in notes.append(title) })
        m.observe(working: true, limits: limits(100), now: t0)
        XCTAssertNil(m.display)
        XCTAssertTrue(notes.isEmpty)
    }

    // MARK: Session files

    func testTheReaderKeepsTheNewestLimits() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let day = dir.appendingPathComponent("2026/12/04", isDirectory: true)
        try FileManager.default.createDirectory(at: day, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let lines = [
            #"{"timestamp":"2026-12-04T09:16:36.000Z","type":"event_msg","payload":{"type":"token_count","info":null,"rate_limits":{"primary":{"used_percent":3.0,"window_minutes":43200,"resets_at":2000003600},"secondary":null}}}"#,
            #"{"timestamp":"2026-12-04T09:17:00.000Z","type":"event_msg","payload":{"type":"token_count","info":null,"rate_limits":{"primary":{"used_percent":4.0,"window_minutes":43200,"resets_at":2000003600},"secondary":null}}}"#,
            #"{"timestamp":"2026-12-04T09:18:00.000Z","type":"event_msg","payload":{"type":"token_count","info":null,"rate_limits":null}}"#,
        ]
        try Data((lines.joined(separator: "\n") + "\n").utf8).write(to: day.appendingPathComponent("rollout-ornek.jsonl"))
        let reader = CodexSessionReader(directory: dir)
        _ = reader.turns(now: Date())
        XCTAssertEqual(reader.rateLimits?.windows.first?.usedPercent, 4)
    }

    // MARK: Menu bar label

    func testRingsGoLeftOfTheirAgentsName() {
        XCTAssertEqual(StatusRootView.labelRuns("Claude ve DeepSeek", ringed: ["DeepSeek"]), [.text("Claude ve"), .ring("DeepSeek"), .text("DeepSeek")])
        XCTAssertEqual(
            StatusRootView.labelRuns("Claude, ChatGPT ve DeepSeek", ringed: ["ChatGPT", "DeepSeek"]),
            [.text("Claude,"), .ring("ChatGPT"), .text("ChatGPT ve"), .ring("DeepSeek"), .text("DeepSeek")]
        )
        XCTAssertEqual(StatusRootView.labelRuns("ChatGPT", ringed: ["ChatGPT"]), [.ring("ChatGPT"), .text("ChatGPT")])
        XCTAssertEqual(StatusRootView.labelRuns("Claude", ringed: ["DeepSeek"]), [.text("Claude")])
    }
}

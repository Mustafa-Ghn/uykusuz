import XCTest
@testable import Uykusuz

@MainActor
final class DeepSeekBalanceTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 2_000_000_000)

    private func balance(_ amount: Double, _ currency: String = "USD", available: Bool = true) -> DeepSeekBalance {
        DeepSeekBalance(amount: amount, currency: currency, available: available)
    }

    // MARK: Parsing

    func testParsesTheDocumentedAnswer() {
        let json = #"{"is_available":true,"balance_infos":[{"currency":"USD","total_balance":"3.45","granted_balance":"0.00","topped_up_balance":"3.45"}]}"#
        XCTAssertEqual(DeepSeekBalance.parse(Data(json.utf8)), balance(3.45))
    }

    func testPicksTheCurrencyWithMoneyLeft() {
        let json = #"{"is_available":true,"balance_infos":[{"currency":"CNY","total_balance":"0.00"},{"currency":"USD","total_balance":"2.10"}]}"#
        XCTAssertEqual(DeepSeekBalance.parse(Data(json.utf8)), balance(2.10))
    }

    func testAnEmptyAccountIsOut() {
        let json = #"{"is_available":false,"balance_infos":[]}"#
        XCTAssertEqual(DeepSeekBalance.parse(Data(json.utf8))?.isOut, true)
    }

    func testRejectsAnotherShape() {
        XCTAssertNil(DeepSeekBalance.parse(Data(#"{"error":{"message":"x"}}"#.utf8)))
        XCTAssertNil(DeepSeekBalance.parse(Data("not json".utf8)))
    }

    func testWritesTheAmountTheTurkishWay() {
        XCTAssertEqual(balance(3.456).text, "3,46 USD")
        XCTAssertEqual(balance(-1).text, "0,00 USD")
    }

    // MARK: Key file

    func testReadsTheKeyFileTrimmed() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("deepseek-api-key")
        try Data("sk-ornek000\n".utf8).write(to: file)
        XCTAssertEqual(DeepSeekBalance.readKey(from: file), "sk-ornek000")
        try Data("iki parca\n".utf8).write(to: file)
        XCTAssertNil(DeepSeekBalance.readKey(from: file))
        XCTAssertNil(DeepSeekBalance.readKey(from: dir.appendingPathComponent("yok")))
    }

    // MARK: Background host

    func testTellsACommandLineRunFromTheDesktopApp() {
        let base = "/Applications/DeepSeek Harness.app/Contents/MacOS/DeepSeek Harness --expose-internals /Applications/DeepSeek Harness.app/Contents/Resources/app.asar/dsh/node_modules/@deepseek-ai/dsh-desktop-host/lib/"
        XCTAssertTrue(DeepSeekActivity.isBackgroundHost(arguments: base + "cli.js --profile headless --patch /Users/me/proje"))
        XCTAssertFalse(DeepSeekActivity.isBackgroundHost(arguments: base + "index.js /Applications/DeepSeek Harness.app/Contents/Resources/app.asar"))
    }

    func testReadsEachHostsArgumentsOnce() {
        let monitor = DeepSeekBalanceMonitor()
        var reads = 0
        let cli = BashToolWatcher.Process(pid: 10, ppid: 1, name: "DeepSeek Harness", started: t0)
        let app = BashToolWatcher.Process(pid: 11, ppid: 1, name: "DeepSeek Harness", started: t0)
        let isBackground: (pid_t) -> Bool = { reads += 1; return $0 == 10 }
        XCTAssertTrue(monitor.backgroundRunning(hosts: [cli, app], isBackground: isBackground))
        XCTAssertTrue(monitor.backgroundRunning(hosts: [cli, app], isBackground: isBackground))
        XCTAssertEqual(reads, 2)
        XCTAssertFalse(monitor.backgroundRunning(hosts: [app], isBackground: isBackground))
        // The pid reused by another process is read again.
        let reused = BashToolWatcher.Process(pid: 10, ppid: 1, name: "DeepSeek Harness", started: t0.addingTimeInterval(5))
        _ = monitor.backgroundRunning(hosts: [reused], isBackground: isBackground)
        XCTAssertEqual(reads, 3)
    }

    // MARK: Gauge

    func testWithoutAKnownTopUpTheRingIsTheBalanceOverThePeak() {
        var gauge = DeepSeekBalanceGauge()
        XCTAssertNil(gauge.record(balance(10)))
        XCTAssertEqual(gauge.fraction(balance(10)), 1)
        XCTAssertNil(gauge.record(balance(6)))
        XCTAssertEqual(gauge.fraction(balance(6)), 0.6, accuracy: 1e-9)
        XCTAssertFalse(gauge.topUpKnown)
    }

    func testTheRingIsTheBalanceOverTheLastTopUp() {
        var gauge = DeepSeekBalanceGauge()
        gauge.setTopUp(10)
        _ = gauge.record(balance(3.5))
        XCTAssertEqual(gauge.fraction(balance(3.5)), 0.35, accuracy: 1e-9)
        XCTAssertEqual(gauge.display(balance(3.5)).menuLine, "DeepSeek bakiyesi: 3,50 USD (%35; son yükleme 10,00 USD)")
        // Leftover and top-up together read as full, not more.
        gauge.setTopUp(3)
        XCTAssertEqual(gauge.fraction(balance(3.5)), 1)
        gauge.setTopUp(nil)
        XCTAssertFalse(gauge.topUpKnown)
        gauge.setTopUp(0)
        XCTAssertFalse(gauge.topUpKnown)
    }

    func testARiseIsTakenForTheTopUp() {
        var gauge = DeepSeekBalanceGauge()
        _ = gauge.record(balance(1.5))
        XCTAssertNil(gauge.lastTopUp)
        _ = gauge.record(balance(1.2))
        XCTAssertNil(gauge.record(balance(11.2)))
        XCTAssertEqual(gauge.lastTopUp ?? 0, 10, accuracy: 1e-9)
        XCTAssertEqual(gauge.fraction(balance(5)), 0.5, accuracy: 1e-9)
        // A rise past rounding only is no top-up.
        _ = gauge.record(balance(5.005))
        XCTAssertEqual(gauge.lastTopUp ?? 0, 10, accuracy: 1e-9)
        // Topping up from nothing.
        _ = gauge.record(balance(0, available: false))
        _ = gauge.record(balance(20))
        XCTAssertEqual(gauge.lastTopUp, 20)
    }

    func testReadsAGaugeSavedByAnEarlierVersion() throws {
        let saved = #"{"peak":1.54,"currency":"USD","lowWarned":false,"outWarned":false}"#
        let gauge = try JSONDecoder().decode(DeepSeekBalanceGauge.self, from: Data(saved.utf8))
        XCTAssertEqual(gauge.peak, 1.54)
        XCTAssertNil(gauge.lastTopUp)
    }

    func testLowIsMeasuredAgainstTheTopUp() {
        var gauge = DeepSeekBalanceGauge()
        gauge.setTopUp(10)
        XCTAssertEqual(gauge.record(balance(1.54)), .low)
        XCTAssertEqual(gauge.display(balance(1.54)).menuLine, "\u{26A0} DeepSeek bakiyesi azaldı: 1,54 USD (%15; son yükleme 10,00 USD)")
    }

    func testWarnsOnceWhenLowAndOnceWhenOut() {
        var gauge = DeepSeekBalanceGauge()
        XCTAssertNil(gauge.record(balance(20)))
        XCTAssertEqual(gauge.record(balance(4)), .low)
        XCTAssertNil(gauge.record(balance(3)))
        XCTAssertEqual(gauge.record(balance(0)), .out)
        XCTAssertNil(gauge.record(balance(0, available: false)))
        // A top-up arms both again.
        XCTAssertNil(gauge.record(balance(25)))
        XCTAssertEqual(gauge.record(balance(2)), .low)
    }

    func testOutWithoutALowReadingFirstWarnsOutOnly() {
        var gauge = DeepSeekBalanceGauge()
        XCTAssertNil(gauge.record(balance(20)))
        XCTAssertEqual(gauge.record(balance(0)), .out)
        XCTAssertNil(gauge.record(balance(0)))
    }

    func testASmallFirstReadingIsLow() {
        var gauge = DeepSeekBalanceGauge()
        XCTAssertEqual(gauge.record(balance(0.4)), .low)
        var cny = DeepSeekBalanceGauge()
        XCTAssertEqual(cny.record(balance(5, "CNY")), .low)
        var eur = DeepSeekBalanceGauge()
        XCTAssertNil(eur.record(balance(5, "EUR")))
    }

    func testAnotherCurrencyStartsTheRingOver() {
        var gauge = DeepSeekBalanceGauge()
        _ = gauge.record(balance(100, "CNY"))
        _ = gauge.record(balance(10, "USD"))
        XCTAssertEqual(gauge.peak, 10)
        XCTAssertEqual(gauge.currency, "USD")
        XCTAssertNil(gauge.lastTopUp)
    }

    // MARK: Schedule

    func testScheduleAsksWhileARunGoesOn() {
        func due(_ last: TimeInterval?, running: Bool = true, changed: Bool = false, out: Bool = false, rejected: TimeInterval? = nil) -> Bool {
            DeepSeekBalanceSchedule.isDue(
                now: t0,
                lastAsked: last.map { t0.addingTimeInterval(-$0) },
                backgroundRunning: running,
                runChanged: changed,
                out: out,
                rejectedAt: rejected.map { t0.addingTimeInterval(-$0) }
            )
        }
        XCTAssertTrue(due(nil))
        XCTAssertFalse(due(nil, running: false))
        XCTAssertFalse(due(4 * 60))
        XCTAssertTrue(due(5 * 60))
        XCTAssertTrue(due(90, changed: true))
        XCTAssertFalse(due(30, changed: true))
        XCTAssertFalse(due(10 * 60, running: false))
        XCTAssertTrue(due(15 * 60, running: false, out: true))
        XCTAssertFalse(due(nil, rejected: 3600))
        XCTAssertTrue(due(nil, rejected: 7 * 3600))
    }

    // MARK: Monitor

    private func monitor(enabled: Bool = true, notes: @escaping @MainActor (String, String) -> Void = { _, _ in }, spoken: @escaping @MainActor (String) -> Void = { _ in }, key: String? = "sk-ornek") -> DeepSeekBalanceMonitor {
        let m = DeepSeekBalanceMonitor()
        m.configure(
            enabled: { enabled },
            notify: notes,
            speak: spoken,
            stateFile: nil,
            fetch: { _ in .failure(.failed) },
            readKey: { key }
        )
        return m
    }

    func testRingShowsOnlyWhileARunGoesOnOrTheBalanceIsGone() {
        let m = monitor()
        m.observe(backgroundRunning: true, now: t0)
        m.take(.success(balance(8)), now: t0)
        XCTAssertEqual(m.display?.level, .normal)
        XCTAssertEqual(m.display?.menuLine, "DeepSeek bakiyesi: 8,00 USD (son yükleme tutarı bilinmiyor)")
        m.setTopUp(10)
        XCTAssertEqual(m.topUp, 10)
        XCTAssertEqual(m.display?.menuLine, "DeepSeek bakiyesi: 8,00 USD (%80; son yükleme 10,00 USD)")
        m.observe(backgroundRunning: false, now: t0.addingTimeInterval(15))
        XCTAssertNil(m.display)
        m.take(.success(balance(0)), now: t0.addingTimeInterval(70))
        XCTAssertEqual(m.display?.level, .out)
    }

    func testWarningsAreNotifiedAndSpoken() {
        var notes: [String] = []
        var spoken: [String] = []
        let m = monitor(notes: { title, _ in notes.append(title) }, spoken: { spoken.append($0) })
        m.observe(backgroundRunning: true, now: t0)
        m.take(.success(balance(10)), now: t0)
        m.take(.success(balance(1.5)), now: t0)
        m.take(.success(balance(1.2)), now: t0)
        m.take(.success(balance(0)), now: t0)
        XCTAssertEqual(notes, ["DeepSeek bakiyesi azaldı", "DeepSeek bakiyesi bitti"])
        XCTAssertEqual(spoken.count, 2)
    }

    func testOffShowsNothing() {
        let m = monitor(enabled: false)
        m.observe(backgroundRunning: true, now: t0)
        m.take(.success(balance(8)), now: t0)
        XCTAssertNil(m.display)
    }

    func testARefusedKeyDropsTheRing() {
        let m = monitor()
        m.observe(backgroundRunning: true, now: t0)
        m.take(.success(balance(8)), now: t0)
        m.take(.failure(.rejected), now: t0)
        XCTAssertNil(m.display)
    }

    func testAPassingErrorKeepsTheLastReading() {
        let m = monitor()
        m.observe(backgroundRunning: true, now: t0)
        m.take(.success(balance(8)), now: t0)
        m.take(.failure(.failed), now: t0)
        XCTAssertEqual(m.display?.balance, balance(8))
    }

    func testMenuShowsTheBalanceLine() {
        let low = DeepSeekBalanceDisplay(balance: balance(1.2), fraction: 0.12, level: .low, topUp: balance(10))
        let items = StatusMenu.items(sessionActive: false, sleepHeld: false, deepSeekBalance: low, machine: nil, actions: nil, throttledBrowsers: [], error: nil)
        XCTAssertEqual(items.first, StatusMenu.Item(title: "\u{26A0} DeepSeek bakiyesi azaldı: 1,20 USD (%12; son yükleme 10,00 USD)", kind: .warning))
    }
}

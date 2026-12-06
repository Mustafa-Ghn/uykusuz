import XCTest
@testable import Uykusuz

@MainActor
final class AgentTurnTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 2_000_000_000)
    private func ago(_ seconds: TimeInterval) -> Date { t0.addingTimeInterval(-seconds) }

    // MARK: The rule

    func testNoOpenTurnIsIdleAtOnce() {
        let closed = AgentTurn(open: false, pendingSince: nil, lastWrite: ago(1))
        XCTAssertEqual(AgentTurnRule.state(turns: [closed], treeLastBusy: ago(1), now: t0), .idle, "the turn just ended")
        XCTAssertEqual(AgentTurnRule.state(turns: [], treeLastBusy: nil, now: t0), .idle)
    }

    func testAnOpenTurnIsWorkWhileTheModelThinksQuietly() {
        let thinking = AgentTurn(open: true, pendingSince: nil, lastWrite: ago(5 * 60))
        XCTAssertEqual(AgentTurnRule.state(turns: [thinking], treeLastBusy: nil, now: t0), .working)
        let hung = AgentTurn(open: true, pendingSince: nil, lastWrite: ago(AgentTurnRule.thinkingLimit))
        XCTAssertEqual(AgentTurnRule.state(turns: [hung], treeLastBusy: nil, now: t0), .idle, "a turn a hung host left open")
    }

    func testACommandThatStillRunsIsWorkHoweverQuiet() {
        // A build queued behind another one: nothing written, no CPU.
        let queued = AgentTurn(open: true, pendingSince: nil, lastWrite: ago(40 * 60))
        XCTAssertEqual(AgentTurnRule.state(turns: [queued], treeLastBusy: nil, now: t0), .idle)
        XCTAssertEqual(AgentTurnRule.state(turns: [queued], treeLastBusy: nil, commandRunning: true, now: t0), .working)
        let asked = AgentTurn(open: true, pendingSince: ago(300), lastWrite: ago(300))
        XCTAssertEqual(AgentTurnRule.state(turns: [asked], treeLastBusy: nil, commandRunning: true, now: t0), .working, "the command runs: nothing to approve")
        let hung = AgentTurn(open: true, pendingSince: nil, lastWrite: ago(AgentTurnRule.commandLimit))
        XCTAssertEqual(AgentTurnRule.state(turns: [hung], treeLastBusy: nil, commandRunning: true, now: t0), .idle, "past the limit it hangs")
        let closed = AgentTurn(open: false, pendingSince: nil, lastWrite: ago(300))
        XCTAssertEqual(AgentTurnRule.state(turns: [closed], treeLastBusy: nil, commandRunning: true, now: t0), .idle, "a server left running after the turn")
    }

    func testAnUnansweredCallThatIsQuietAndUsesNoCPUWaitsOnTheUser() {
        let asked = AgentTurn(open: true, pendingSince: ago(200), lastWrite: ago(198))
        XCTAssertEqual(AgentTurnRule.state(turns: [asked], treeLastBusy: nil, now: t0), .waiting(since: ago(198)))
        XCTAssertEqual(AgentTurnRule.state(turns: [asked], treeLastBusy: ago(20), now: t0), .working, "a build that prints nothing")
        let fresh = AgentTurn(open: true, pendingSince: ago(30), lastWrite: ago(30))
        XCTAssertEqual(AgentTurnRule.state(turns: [fresh], treeLastBusy: nil, now: t0), .working, "not quiet for long enough yet")
    }

    func testAParentWaitingOnItsSubagentsWorksWhileTheyWrite() {
        let parent = AgentTurn(open: true, pendingSince: ago(900), lastWrite: ago(900))
        let child = AgentTurn(open: true, pendingSince: nil, lastWrite: ago(4))
        XCTAssertEqual(AgentTurnRule.state(turns: [parent, child], treeLastBusy: nil, now: t0), .working)
        let asking = AgentTurn(open: true, pendingSince: ago(300), lastWrite: ago(300))
        XCTAssertEqual(AgentTurnRule.state(turns: [parent, asking], treeLastBusy: nil, now: t0), .waiting(since: ago(300)),
                       "the wait begins when the last of them went quiet")
    }

    func testAnyoneAtWorkIsWorkOtherwiseTheLongestWait() {
        XCTAssertEqual(AgentTurnRule.combined([.idle, .waiting(since: ago(10)), .working]), .working)
        XCTAssertEqual(AgentTurnRule.combined([.waiting(since: ago(10)), .idle, .waiting(since: ago(50))]), .waiting(since: ago(50)))
        XCTAssertEqual(AgentTurnRule.combined([.idle, .idle]), .idle)
    }

    // MARK: DeepSeek Harness: the state beside a session

    private func stateFile(turnOpen: Any?, pending: [String: Any] = [:]) -> Data {
        var rows: [String: Any] = ["sessionStats": ["ver": 1, "val": ["pendingCalls": pending]], "title": ["val": "Ornek oturum"]]
        if let turnOpen { rows["approvalState"] = ["ver": 1, "val": ["policy": "ask", "turnOpen": turnOpen]] }
        return try! JSONSerialization.data(withJSONObject: ["version": 1, "record": ["rows": rows]])
    }

    func testAStateFileIsReducedToItsTurn() {
        XCTAssertEqual(DeepSeekActivity.turn(fromState: stateFile(turnOpen: false))?.open, false)
        let asked = DeepSeekActivity.turn(fromState: stateFile(turnOpen: true, pending: ["call_b": 1_999_999_950_000, "call_a": 1_999_999_900_000]))
        XCTAssertEqual(asked?.open, true)
        XCTAssertEqual(asked?.pendingSince, ago(100), "the oldest call")
        XCTAssertNil(DeepSeekActivity.turn(fromState: stateFile(turnOpen: false, pending: ["call_a": 1_999_999_900_000]))?.pendingSince,
                     "nothing is pending once the turn is over")
    }

    func testAStateFileOfAnotherShapeIsNotGuessedAt() {
        XCTAssertNil(DeepSeekActivity.turn(fromState: stateFile(turnOpen: nil)))
        XCTAssertNil(DeepSeekActivity.turn(fromState: stateFile(turnOpen: "yes")))
        XCTAssertNil(DeepSeekActivity.turn(fromState: Data("not json".utf8)))
    }

    private func home() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("uykusuz-dsh-home-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        return dir
    }

    /// A session folder with its log and, with `state`, its state file.
    private func session(_ id: String, in home: URL, state: Data?, written: Date) throws -> String {
        let folder = home.appendingPathComponent("sessions/ornek-alan/\(id)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let log = folder.appendingPathComponent("session.v4.jsonl.zstd")
        try Data("x".utf8).write(to: log)
        try FileManager.default.setAttributes([.modificationDate: written], ofItemAtPath: log.path)
        if let state {
            let states = home.appendingPathComponent("storages/session_projcache/sessions", isDirectory: true)
            try FileManager.default.createDirectory(at: states, withIntermediateDirectories: true)
            let file = states.appendingPathComponent("\(id).json")
            try state.write(to: file)
            try FileManager.default.setAttributes([.modificationDate: written], ofItemAtPath: file.path)
        }
        return folder.appendingPathComponent(DeepSeekActivity.lockName).path
    }

    func testAHostsOpenSessionsAreReadWithTheirDates() throws {
        let home = try home()
        let open = try session("oturum-1", in: home, state: stateFile(turnOpen: true), written: ago(7))
        let closed = try session("oturum-2", in: home, state: stateFile(turnOpen: false), written: ago(600))
        let turns = try XCTUnwrap(DeepSeekActivity.turns(host: 7) { _ in ["/dev/null", open, closed] })
        XCTAssertEqual(turns, [
            AgentTurn(open: true, pendingSince: nil, lastWrite: ago(7)),
            AgentTurn(open: false, pendingSince: nil, lastWrite: ago(600)),
        ])
        XCTAssertEqual(DeepSeekActivity.turns(host: 7) { _ in ["/dev/null"] }, [], "a host with no session open")
    }

    func testWhatCannotBeReadIsLeftToTheOlderRule() throws {
        let home = try home()
        let noState = try session("oturum-3", in: home, state: nil, written: ago(7))
        XCTAssertNil(DeepSeekActivity.turns(host: 7) { _ in [noState] }, "a session with no state file yet")
        XCTAssertNil(DeepSeekActivity.turns(host: 7) { _ in nil }, "open files that cannot be listed")
    }

    // MARK: The watcher

    private func process(_ pid: pid_t, parent: pid_t, _ name: String) -> BashToolWatcher.Process {
        .init(pid: pid, ppid: parent, name: name, started: ago(86400))
    }

    func testTheWatcherSaysWhoWaitsAndFreezesNoOneThatWorks() {
        var turns: [pid_t: [AgentTurn]] = [
            21: [AgentTurn(open: true, pendingSince: ago(300), lastWrite: ago(300))],
            40: [AgentTurn(open: true, pendingSince: nil, lastWrite: ago(3))],
        ]
        var published: Set<pid_t> = []
        let w = AgentHostWatcher(
            read: { [self] in [process(21, parent: 1, "DeepSeek Harness"), process(40, parent: 1, "DeepSeek Harness")] },
            isHost: { _ in true },
            cpuTime: { _ in 10 },
            wroteRecently: { _ in
                XCTFail("file dates are not gone by where the sessions can be read")
                return true
            },
            hostWroteRecently: { _, _ in true },
            publish: { published = $0 },
            turns: { pid, _ in turns[pid] }
        )
        XCTAssertEqual(w.state(now: t0), .working, "one host works")
        XCTAssertEqual(published, [40], "the host that waits is not at work")
        turns[40] = [AgentTurn(open: false, pendingSince: nil, lastWrite: ago(1))]
        XCTAssertEqual(w.state(now: t0), .waiting(since: ago(300)))
        XCTAssertEqual(published, [])
        turns[21] = []
        XCTAssertEqual(w.state(now: t0), .idle)
    }

    func testAHostWhoseSessionsCannotBeReadFallsBackOnFileDates() {
        var wrote = true
        let w = AgentHostWatcher(
            read: { [self] in [process(21, parent: 1, "DeepSeek Harness")] },
            isHost: { _ in true },
            cpuTime: { _ in 10 },
            wroteRecently: { _ in wrote },
            hostWroteRecently: { _, _ in wrote },
            publish: { _ in },
            turns: { _, _ in nil }
        )
        XCTAssertEqual(w.state(now: t0), .working)
        wrote = false
        XCTAssertEqual(w.state(now: t0.addingTimeInterval(15)), .idle)
    }

    // MARK: ChatGPT: the session files

    private func line(_ type: String, _ kind: String, call: String? = nil, secondsAgo: TimeInterval = 0, padding: String = "") -> String {
        var payload: [String: Any] = ["type": kind, "text": padding]
        if let call { payload["call_id"] = call }
        let stamp = ISO8601DateFormatter()
        stamp.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let entry: [String: Any] = ["timestamp": stamp.string(from: ago(secondsAgo)), "type": type, "payload": payload]
        return String(decoding: try! JSONSerialization.data(withJSONObject: entry), as: UTF8.self) + "\n"
    }

    private func codexFolder() throws -> (dir: URL, file: URL) {
        let dir = try home().appendingPathComponent("sessions", isDirectory: true)
        let day = dir.appendingPathComponent("2033/05/17", isDirectory: true)
        try FileManager.default.createDirectory(at: day, withIntermediateDirectories: true)
        return (dir, day.appendingPathComponent("rollout-ornek.jsonl"))
    }

    private func append(_ text: String, to file: URL, written: Date) throws {
        if !FileManager.default.fileExists(atPath: file.path) { try Data().write(to: file) }
        let handle = try FileHandle(forWritingTo: file)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data(text.utf8))
        try handle.close()
        try FileManager.default.setAttributes([.modificationDate: written], ofItemAtPath: file.path)
    }

    func testATurnIsFollowedAsTheFileGrows() throws {
        let (dir, file) = try codexFolder()
        let reader = CodexSessionReader(directory: dir)
        try append(line("session_meta", "meta") + line("event_msg", "task_started") + line("response_item", "message", padding: "task_complete"), to: file, written: ago(60))
        XCTAssertEqual(reader.turns(now: t0), [AgentTurn(open: true, pendingSince: nil, lastWrite: ago(60))],
                       "a message that only mentions an event changes nothing")
        try append(line("response_item", "custom_tool_call", call: "call_1", secondsAgo: 40), to: file, written: ago(40))
        let asked = try XCTUnwrap(reader.turns(now: t0)?.first)
        XCTAssertTrue(asked.open)
        XCTAssertEqual(try XCTUnwrap(asked.pendingSince).timeIntervalSince(ago(40)), 0, accuracy: 0.01)
        try append(line("response_item", "custom_tool_call_output", call: "call_1"), to: file, written: ago(20))
        XCTAssertEqual(reader.turns(now: t0), [AgentTurn(open: true, pendingSince: nil, lastWrite: ago(20))])
        // Half a line: it is read once the rest of it is there.
        let end = line("event_msg", "task_complete")
        try append(String(end.prefix(20)), to: file, written: ago(10))
        XCTAssertEqual(reader.turns(now: t0)?.first?.open, true)
        try append(String(end.dropFirst(20)), to: file, written: ago(5))
        XCTAssertEqual(reader.turns(now: t0), [AgentTurn(open: false, pendingSince: nil, lastWrite: ago(5))])
    }

    func testAnInterruptedTurnIsOver() throws {
        let (dir, file) = try codexFolder()
        try append(line("event_msg", "task_started") + line("response_item", "function_call", call: "call_1") + line("event_msg", "turn_aborted"), to: file, written: ago(30))
        XCTAssertEqual(CodexSessionReader(directory: dir).turns(now: t0), [AgentTurn(open: false, pendingSince: nil, lastWrite: ago(30))])
    }

    func testOnlyTheEndOfALongFileIsReadTheFirstTime() throws {
        let (dir, file) = try codexFolder()
        let filler = line("response_item", "message", padding: String(repeating: "a", count: 64 * 1024))
        let early = line("event_msg", "task_started") + line("event_msg", "task_complete")
        try append(early + String(repeating: filler, count: CodexSessionReader.firstRead / filler.utf8.count + 2) + line("event_msg", "task_started"), to: file, written: ago(3))
        XCTAssertEqual(CodexSessionReader(directory: dir).turns(now: t0), [AgentTurn(open: true, pendingSince: nil, lastWrite: ago(3))])
    }

    func testAnOldClosedSessionIsNotFollowedAndAMissingFolderIsUnknown() throws {
        let (dir, file) = try codexFolder()
        try append(line("event_msg", "task_started") + line("event_msg", "task_complete"), to: file, written: ago(CodexSessionReader.trackWindow + 60))
        XCTAssertEqual(CodexSessionReader(directory: dir).turns(now: t0), [])
        XCTAssertNil(CodexSessionReader(directory: dir.appendingPathComponent("yok")).turns(now: t0))
    }

    // MARK: Who is named

    func testTheAlertsNameTheAgentThatWaits() {
        XCTAssertEqual(VoiceAnnouncer.waitingSentence(agent: "DeepSeek", endsAfter: 300),
                       "DeepSeek sizi bekliyor. 5 dakika içinde yanıt vermezseniz oturum biter ve Mac uyur.")
        XCTAssertEqual(VoiceAnnouncer.waitingSentence(agent: "ChatGPT", endsAfter: nil), "ChatGPT sizi bekliyor. Onay ya da yanıt istiyor.")
        XCTAssertEqual(VoiceAnnouncer.endSentence(.agentWaiting, batteryPercent: nil, agent: "ChatGPT"),
                       "ChatGPT hâlâ yanıtınızı bekliyor. Oturum bitiyor, Mac uyuyacak.")
        XCTAssertEqual(VoiceAnnouncer.endSentence(.agentIdle, batteryPercent: nil, agent: "DeepSeek"),
                       "DeepSeek çalışmayı bıraktı. Oturum bitiyor, Mac uyuyacak.")
    }
}

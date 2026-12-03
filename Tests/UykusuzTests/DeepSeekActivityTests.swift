import XCTest
@testable import Uykusuz

@MainActor
final class DeepSeekActivityTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 2_000_000_000)
    private var processes: [BashToolWatcher.Process] = []
    private var cpu: [pid_t: TimeInterval] = [:]
    private var hosts: Set<pid_t> = []
    private var wrote = false
    private var argumentReads = 0
    private var folderReads = 0

    private func watcher() -> DeepSeekWatcher {
        DeepSeekWatcher(
            read: { [unowned self] in self.processes },
            isHost: { [unowned self] in
                self.argumentReads += 1
                return self.hosts.contains($0.pid)
            },
            cpuTime: { [unowned self] in self.cpu[$0] },
            wroteRecently: { [unowned self] _ in
                self.folderReads += 1
                return self.wrote
            }
        )
    }

    private func process(_ pid: pid_t, parent: pid_t, _ name: String, startedAgo: TimeInterval) -> BashToolWatcher.Process {
        .init(pid: pid, ppid: parent, name: name, started: t0.addingTimeInterval(-startedAgo))
    }

    // MARK: The rule

    func testWithoutAHostNothingIsAtWorkAndTheFolderIsNotRead() {
        XCTAssertFalse(DeepSeekActivity.isWorking(hostRunning: false, treeBusy: true) {
            XCTFail("the session folder is not read without a host")
            return true
        })
        XCTAssertTrue(DeepSeekActivity.isWorking(hostRunning: true, treeBusy: false) { true })
        XCTAssertTrue(DeepSeekActivity.isWorking(hostRunning: true, treeBusy: true) { false })
        XCTAssertFalse(DeepSeekActivity.isWorking(hostRunning: true, treeBusy: false) { false })
    }

    // MARK: The watcher

    func testAMacWithoutTheHarnessReadsNeitherArgumentsNorTheFolder() {
        processes = [process(10, parent: 1, "zsh", startedAgo: 60), process(11, parent: 10, "swift-build", startedAgo: 30)]
        cpu = [10: 1, 11: 50]
        wrote = true
        let w = watcher()
        XCTAssertFalse(w.isWorking(now: t0))
        XCTAssertEqual(argumentReads, 0)
        XCTAssertEqual(folderReads, 0)
    }

    func testAnOpenDesktopAppIsNotWorkEvenWhenJustStarted() {
        processes = [process(20, parent: 1, "DeepSeek Harness", startedAgo: 5), process(21, parent: 20, "DeepSeek Harness", startedAgo: 4)]
        hosts = [21]
        cpu = [20: 3, 21: 2]
        let w = watcher()
        XCTAssertFalse(w.isWorking(now: t0), "a host that is new but does nothing")
        XCTAssertFalse(w.isWorking(now: t0.addingTimeInterval(15)))
    }

    func testASessionBeingWrittenIsWork() {
        processes = [process(21, parent: 1, "DeepSeek Harness", startedAgo: 86400)]
        hosts = [21]
        cpu = [21: 200]
        let w = watcher()
        XCTAssertFalse(w.isWorking(now: t0))
        wrote = true
        XCTAssertTrue(w.isWorking(now: t0.addingTimeInterval(15)))
        wrote = false
        XCTAssertFalse(w.isWorking(now: t0.addingTimeInterval(30)))
    }

    func testABuildTheAgentWaitsOnIsWorkWhileTheSessionIsNotWritten() {
        processes = [process(21, parent: 1, "DeepSeek Harness", startedAgo: 86400), process(30, parent: 21, "java", startedAgo: 86400)]
        hosts = [21]
        cpu = [21: 200, 30: 10]
        let w = watcher()
        XCTAssertFalse(w.isWorking(now: t0), "the first reading is only a baseline")
        cpu[30] = 25
        XCTAssertTrue(w.isWorking(now: t0.addingTimeInterval(15)))
        XCTAssertTrue(w.isWorking(now: t0.addingTimeInterval(15 + 240)), "still within the window")
        XCTAssertFalse(w.isWorking(now: t0.addingTimeInterval(16 + BashToolWatcher.activeWindow)))
    }

    func testACommandLineRunStartedByAnotherAgentCounts() {
        // zsh (another agent's tool shell) -> the harness's command-line host.
        processes = [process(10, parent: 1, "zsh", startedAgo: 600), process(40, parent: 10, "DeepSeek Harness", startedAgo: 600)]
        hosts = [40]
        cpu = [10: 0.1, 40: 16]
        wrote = true
        XCTAssertTrue(watcher().isWorking(now: t0))
    }

    func testAProcessIsAskedForItsArgumentsOnce() {
        processes = [process(20, parent: 1, "DeepSeek Harness", startedAgo: 100), process(21, parent: 20, "node", startedAgo: 90)]
        hosts = [21]
        let w = watcher()
        _ = w.isWorking(now: t0)
        _ = w.isWorking(now: t0.addingTimeInterval(15))
        XCTAssertEqual(argumentReads, 2)
        // The pid is used again by another process.
        processes[1] = process(21, parent: 20, "node", startedAgo: -20)
        _ = w.isWorking(now: t0.addingTimeInterval(30))
        XCTAssertEqual(argumentReads, 3)
    }

    // MARK: Session files

    private func sessions() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("uykusuz-dsh-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        return dir
    }

    private func write(_ name: String, in dir: URL, session: String = "ornek-calisma-alani/oturum-1", modified: Date) throws {
        let folder = dir.appendingPathComponent(session, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent(name)
        try Data("x".utf8).write(to: file)
        try FileManager.default.setAttributes([.modificationDate: modified], ofItemAtPath: file.path)
    }

    func testASessionFileWrittenJustNowIsSeen() throws {
        let dir = try sessions()
        try write("session.v4.jsonl.zstd", in: dir, modified: t0.addingTimeInterval(-3600))
        XCTAssertFalse(DeepSeekActivity.wroteRecently(directory: dir, now: t0), "an hour old")
        try write("session.v4.jsonl.zstd", in: dir, session: "baska-alan/oturum-2", modified: t0.addingTimeInterval(-20))
        XCTAssertTrue(DeepSeekActivity.wroteRecently(directory: dir, now: t0))
        XCTAssertFalse(DeepSeekActivity.wroteRecently(directory: dir, now: t0.addingTimeInterval(DeepSeekActivity.writeWindow)))
    }

    func testTheLockAndADateAheadOfTheClockAreNotWork() throws {
        let dir = try sessions()
        try write(DeepSeekActivity.lockName, in: dir, modified: t0.addingTimeInterval(-5))
        try write("session.v4.jsonl.zstd", in: dir, modified: t0.addingTimeInterval(3600))
        XCTAssertFalse(DeepSeekActivity.wroteRecently(directory: dir, now: t0))
    }

    func testAMissingFolderIsNotWork() {
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent("uykusuz-dsh-yok-\(UUID().uuidString)")
        XCTAssertFalse(DeepSeekActivity.wroteRecently(directory: missing, now: t0))
    }

    // MARK: Whose session it is

    func testTheSessionIsNamedAfterWhoeverWorksClaudeFirst() {
        XCTAssertEqual(AgentActivity.agentName(claudeWorking: true, deepSeekWorking: false), "Claude")
        XCTAssertEqual(AgentActivity.agentName(claudeWorking: true, deepSeekWorking: true), "Claude", "a subagent is Claude's work")
        XCTAssertEqual(AgentActivity.agentName(claudeWorking: false, deepSeekWorking: true), "DeepSeek")
        XCTAssertNil(AgentActivity.agentName(claudeWorking: false, deepSeekWorking: false), "the last name stays through the idle grace")
    }

    func testTheStatusItemAndTheMenuNameTheAgent() {
        XCTAssertEqual(StatusRootView.liveText(isAutoSession: true, agent: "DeepSeek", countdown: { "1:59:59" }), "DeepSeek")
        XCTAssertEqual(StatusRootView.liveText(isAutoSession: false, agent: "DeepSeek", countdown: { "1:59:59" }), "1:59:59")
        XCTAssertEqual(MenuBarModel.autoSessionAccessibilityText(agent: "DeepSeek"), "DeepSeek çalıştıkça açık")
        let titles = StatusMenu.items(sessionActive: true, sleepHeld: true, autoSession: true, autoSessionAgent: "DeepSeek", machine: nil,
                                      actions: nil, throttledBrowsers: [], error: nil).map(\.title)
        XCTAssertTrue(titles.contains("DeepSeek çalıştıkça açık; DeepSeek durunca 5 dk sonra biter"))
    }

    func testTheAutomaticSessionTakesTheNameOfTheAgentAtWork() async {
        let h = Harness()
        defer { h.home.destroy() }
        let manager = h.makeManager()
        XCTAssertEqual(manager.autoSessionAgentName, "Claude")
        manager.config.autoSession = false
        let auto = AgentAutoSession(manager: manager, agentState: { _ in .working }, agentName: { "DeepSeek" },
                                    readPower: { (80, true) }, thermal: { .nominal })
        await auto.tick()
        XCTAssertEqual(manager.autoSessionAgentName, "DeepSeek")
        XCTAssertNil(manager.session, "with the feature off nothing starts")
    }

    // MARK: Left alone at the lid close

    func testTheHarnessIsNeverFrozenOrOfferedForQuitting() {
        XCTAssertTrue(FreezePlanner.builtInProtected.contains(DeepSeekActivity.bundleID))
        XCTAssertTrue(Config.defaultAgentList.contains(DeepSeekActivity.bundleID))
        XCTAssertTrue(MacAdvisor.neverQuit.contains(DeepSeekActivity.bundleID))
    }
}

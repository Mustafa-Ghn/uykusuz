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
        XCTAssertEqual(AgentActivity.agentName(claudeWorking: true, deepSeekWorking: true), "Claude ve DeepSeek", "a subagent left in the background shows too")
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

    // MARK: Which host works

    func testOnlyTheHostThatWorksIsNamed() {
        // The desktop app's host (21) idles beside a command-line run (40).
        processes = [
            process(20, parent: 1, "DeepSeek Harness", startedAgo: 86400), process(21, parent: 20, "DeepSeek Harness", startedAgo: 86400),
            process(10, parent: 1, "zsh", startedAgo: 600), process(40, parent: 10, "DeepSeek Harness", startedAgo: 600),
        ]
        hosts = [21, 40]
        cpu = [21: 200, 40: 16]
        wrote = true
        var written: Set<pid_t> = [40]
        let w = DeepSeekWatcher(
            read: { [unowned self] in self.processes },
            isHost: { [unowned self] in self.hosts.contains($0.pid) },
            cpuTime: { [unowned self] in self.cpu[$0] },
            wroteRecently: { [unowned self] _ in self.wrote },
            hostWroteRecently: { pid, _ in written.contains(pid) }
        )
        XCTAssertTrue(w.isWorking(now: t0))
        XCTAssertEqual(w.workingHosts, [40])
        XCTAssertEqual(DeepSeekActivity.workingHosts.withLock { $0 }, [40], "the lid close reads it here")
        // The app's host runs a build; the command-line run has gone quiet.
        written = []
        cpu[21] = 215
        XCTAssertTrue(w.isWorking(now: t0.addingTimeInterval(15)))
        XCTAssertEqual(w.workingHosts, [21])
        DeepSeekActivity.workingHosts.withLock { $0 = [] }
    }

    func testAHostWorksWhileASessionItHoldsOpenIsWritten() throws {
        let dir = try sessions()
        try write("session.v4.jsonl.zstd", in: dir, session: "alan/acik", modified: t0.addingTimeInterval(-20))
        try write("session.v4.jsonl.zstd", in: dir, session: "alan/baskasinin", modified: t0.addingTimeInterval(-5))
        try write("session.v4.jsonl.zstd", in: dir, session: "alan/eski", modified: t0.addingTimeInterval(-3600))
        func lock(_ session: String) -> String { dir.appendingPathComponent("alan/\(session)/\(DeepSeekActivity.lockName)").path }
        XCTAssertTrue(DeepSeekActivity.hostWroteRecently(7, now: t0) { _ in ["/dev/null", lock("acik")] })
        XCTAssertFalse(DeepSeekActivity.hostWroteRecently(7, now: t0) { _ in [lock("eski")] }, "open but quiet for an hour")
        XCTAssertFalse(DeepSeekActivity.hostWroteRecently(7, now: t0) { _ in [] }, "another host's session is not this one's work")
    }

    func testThisProcessOpenFilesReadBack() throws {
        let dir = try sessions()
        let file = dir.appendingPathComponent("acik-dosya")
        try Data("x".utf8).write(to: file)
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        let paths = (DeepSeekActivity.liveOpenPaths(getpid()) ?? []).map { URL(fileURLWithPath: $0).resolvingSymlinksInPath().path }
        XCTAssertTrue(paths.contains(file.resolvingSymlinksInPath().path))
    }

    // MARK: Frozen at the lid close only while idle

    private let harness = RunningApp(pid: 20, bundleId: DeepSeekActivity.bundleID, name: "DeepSeek Harness", activationPolicy: .regular)
    private let tableOfProcesses = [
        ProcessEntry(pid: 20, ppid: 1, startedAt: 2000), ProcessEntry(pid: 21, ppid: 20, startedAt: 2100),
        ProcessEntry(pid: 40, ppid: 10, startedAt: 4000),
    ]

    func testAnIdleHarnessIsFrozenWithTheRestAndAWorkingOneIsLeftAlone() {
        var c = Config()
        c.freezeAllApps = true
        c.freezeList = []
        c.agentList = []
        let idle = FreezePlanner.busyAgentApps(apps: [harness], processes: tableOfProcesses, workingHosts: [])
        XCTAssertEqual(idle, [])
        XCTAssertEqual(FreezePlanner.lidCloseBundleIds(config: c, apps: [harness], busyAgentApps: idle), [DeepSeekActivity.bundleID])
        let busy = FreezePlanner.busyAgentApps(apps: [harness], processes: tableOfProcesses, workingHosts: [21])
        XCTAssertEqual(busy, [DeepSeekActivity.bundleID])
        XCTAssertEqual(FreezePlanner.lidCloseBundleIds(config: c, apps: [harness], busyAgentApps: busy), [])
    }

    func testACommandLineRunBesideItDoesNotKeepTheIdleAppFromFreezing() {
        XCTAssertEqual(FreezePlanner.busyAgentApps(apps: [harness], processes: tableOfProcesses, workingHosts: [40]), [],
                       "pid 40 is not in the app's process tree")
    }

    func testTheHarnessIsNotOnTheListsThatNeverFreeze() {
        XCTAssertFalse(FreezePlanner.isBuiltInProtected(DeepSeekActivity.bundleID))
        XCTAssertFalse(Config.defaultAgentList.contains(DeepSeekActivity.bundleID))
        XCTAssertTrue(FreezePlanner.frozenWhileIdle.contains(DeepSeekActivity.bundleID))
        XCTAssertTrue(MacAdvisor.neverQuit.contains(DeepSeekActivity.bundleID), "the notebook still never offers to quit it")
    }
}

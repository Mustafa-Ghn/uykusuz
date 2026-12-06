import XCTest
@testable import Uykusuz

@MainActor
final class CodexActivityTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 2_000_000_000)
    private var processes: [BashToolWatcher.Process] = []
    private var cpu: [pid_t: TimeInterval] = [:]
    private var wrote = false
    private var wroteThisTurn = false
    private var folderReads = 0

    private func watcher() -> AgentHostWatcher {
        CodexActivity.watcher(
            read: { [unowned self] in self.processes },
            cpuTime: { [unowned self] in self.cpu[$0] },
            wroteRecently: { [unowned self] _ in
                self.folderReads += 1
                return self.wrote
            },
            wroteThisTurn: { [unowned self] _ in self.wroteThisTurn }
        )
    }

    private func process(_ pid: pid_t, parent: pid_t, _ name: String, startedAgo: TimeInterval) -> BashToolWatcher.Process {
        .init(pid: pid, ppid: parent, name: name, started: t0.addingTimeInterval(-startedAgo))
    }

    func testWithoutACodexProcessTheFolderIsNotRead() {
        processes = [process(10, parent: 1, "zsh", startedAgo: 60), process(11, parent: 10, "codex-helper", startedAgo: 60)]
        wrote = true
        XCTAssertFalse(watcher().isWorking(now: t0))
        XCTAssertEqual(folderReads, 0)
    }

    func testASessionBeingWrittenIsWork() {
        processes = [process(50, parent: 1, "ChatGPT", startedAgo: 86400), process(51, parent: 50, "codex", startedAgo: 86400)]
        cpu = [51: 40]
        let w = watcher()
        XCTAssertFalse(w.isWorking(now: t0), "an open app with no task")
        wrote = true
        XCTAssertTrue(w.isWorking(now: t0.addingTimeInterval(15)))
        wrote = false
        XCTAssertFalse(w.isWorking(now: t0.addingTimeInterval(30)))
    }

    func testABuildCarriesATurnOnButBackgroundCPUStartsNothing() {
        processes = [process(51, parent: 1, "codex", startedAgo: 86400), process(60, parent: 51, "swift-build", startedAgo: 86400)]
        cpu = [51: 40, 60: 10]
        let w = watcher()
        XCTAssertFalse(w.isWorking(now: t0))
        cpu[60] = 30
        XCTAssertFalse(w.isWorking(now: t0.addingTimeInterval(15)), "CPU with no session written lately is not a task")
        wroteThisTurn = true
        cpu[60] = 50
        XCTAssertTrue(w.isWorking(now: t0.addingTimeInterval(30)), "the same CPU within a turn is the task's build")
    }

    func testTheCommandLineToolCounts() {
        processes = [process(10, parent: 1, "zsh", startedAgo: 600), process(70, parent: 10, "codex", startedAgo: 600)]
        wrote = true
        XCTAssertTrue(watcher().isWorking(now: t0))
    }

    // MARK: Session files

    private func sessions() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("uykusuz-codex-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        return dir
    }

    private func write(_ path: String, in dir: URL, modified: Date) throws {
        let file = dir.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("x".utf8).write(to: file)
        try FileManager.default.setAttributes([.modificationDate: modified], ofItemAtPath: file.path)
    }

    func testASessionFileWrittenJustNowIsSeenWhateverItsDay() throws {
        let dir = try sessions()
        try write("2033/05/17/rollout-ornek-1.jsonl", in: dir, modified: t0.addingTimeInterval(-3600))
        XCTAssertFalse(CodexActivity.wroteRecently(directory: dir, now: t0), "an hour old")
        XCTAssertTrue(CodexActivity.wroteRecently(directory: dir, now: t0, window: CodexActivity.turnWindow * 3))
        // A session from another day, taken up again today.
        try write("2033/04/02/rollout-ornek-2.jsonl", in: dir, modified: t0.addingTimeInterval(-20))
        XCTAssertTrue(CodexActivity.wroteRecently(directory: dir, now: t0))
        XCTAssertFalse(CodexActivity.wroteRecently(directory: dir, now: t0.addingTimeInterval(CodexActivity.writeWindow)))
    }

    func testOtherFilesDeeperFoldersAndADateAheadOfTheClockAreNotWork() throws {
        let dir = try sessions()
        try write("2033/05/17/notlar.txt", in: dir, modified: t0.addingTimeInterval(-5))
        try write("2033/05/17/ek/derin/rollout-ornek-3.jsonl", in: dir, modified: t0.addingTimeInterval(-5))
        try write("2033/05/17/rollout-ornek-4.jsonl", in: dir, modified: t0.addingTimeInterval(3600))
        XCTAssertFalse(CodexActivity.wroteRecently(directory: dir, now: t0))
    }

    func testAMissingFolderIsNotWork() {
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent("uykusuz-codex-yok-\(UUID().uuidString)")
        XCTAssertFalse(CodexActivity.wroteRecently(directory: missing, now: t0))
    }

    // MARK: Whose session it is

    func testTheSessionIsNamedClaudeThenChatGPTThenDeepSeek() {
        XCTAssertEqual(AgentActivity.agentName(claudeWorking: true, chatGPTWorking: true, deepSeekWorking: true), "Claude, ChatGPT ve DeepSeek")
        XCTAssertEqual(AgentActivity.agentName(claudeWorking: false, chatGPTWorking: true, deepSeekWorking: true), "ChatGPT ve DeepSeek")
        XCTAssertEqual(AgentActivity.agentName(claudeWorking: false, chatGPTWorking: true, deepSeekWorking: false), "ChatGPT")
        XCTAssertNil(AgentActivity.agentName(claudeWorking: false, chatGPTWorking: false, deepSeekWorking: false))
        XCTAssertEqual(StatusMenu.autoSessionLine(agent: "ChatGPT"), "ChatGPT çalıştıkça açık; ChatGPT durunca 5 dk sonra biter")
    }

    func testTheAppIsStillNeverFrozen() {
        XCTAssertTrue(FreezePlanner.isBuiltInProtected(CodexActivity.bundleID))
    }
}

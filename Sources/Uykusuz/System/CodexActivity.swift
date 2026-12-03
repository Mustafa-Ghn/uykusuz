import Foundation

/// Whether a ChatGPT (Codex) agent is at work, read the way
/// `DeepSeekActivity` reads its harness, with no hook and no setting:
///
/// - the agent host is the `codex` process: the ChatGPT app runs one for its
///   agents, and the command-line tool is one;
/// - every session is a `.jsonl` file under `~/.codex/sessions`, by year,
///   month and day, which the host appends to while the model answers or a
///   tool returns.
///
/// An agent is at work while a host runs and a session file was written
/// within `writeWindow`. CPU used by the host's process tree (a long build
/// the agent waits on writes nothing) counts only while a session was
/// written within `turnWindow`: it carries a turn on and never starts one,
/// so whatever an open app does in the background on its own keeps no Mac
/// awake.
///
/// Read-only and local: file dates only, never what a session says. Without
/// a `codex` process nothing else is read. A folder moved with `CODEX_HOME`
/// is not followed; the process tree's CPU still counts then.
enum CodexActivity {
    static let bundleID = "com.openai.codex"
    /// What the status item reads for an automatic session only this agent
    /// keeps on.
    static let name = "ChatGPT"
    static let hostNames: Set<String> = ["codex"]
    static let writeWindow: TimeInterval = 2 * 60
    static let turnWindow: TimeInterval = 30 * 60
    static let sessionSuffix = ".jsonl"
    /// `sessions/<year>/<month>/<day>/<file>`.
    static let depth = 4

    static var defaultSessionsDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex/sessions", isDirectory: true)
    }

    /// True when a session file under `directory` was written within `window`.
    static func wroteRecently(directory: URL = defaultSessionsDirectory, now: Date, window: TimeInterval = writeWindow) -> Bool {
        let keys: [URLResourceKey] = [.contentModificationDateKey, .isDirectoryKey]
        guard let files = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]) else { return false }
        for case let file as URL in files {
            if files.level >= depth { files.skipDescendants() }
            guard file.lastPathComponent.hasSuffix(sessionSuffix),
                  let written = try? file.resourceValues(forKeys: Set(keys)).contentModificationDate else { continue }
            // A date ahead of the clock is no proof of work.
            let age = now.timeIntervalSince(written)
            if age >= 0, age < window { return true }
        }
        return false
    }

    /// The watcher for these hosts. Which host works is not told apart:
    /// nothing here is frozen by it.
    @MainActor
    static func watcher(
        read: @escaping () -> [BashToolWatcher.Process] = BashToolWatcher.liveProcesses,
        cpuTime: @escaping (pid_t) -> TimeInterval? = BashToolWatcher.liveCPUTime,
        wroteRecently: @escaping (Date) -> Bool = { CodexActivity.wroteRecently(now: $0) },
        wroteThisTurn: @escaping (Date) -> Bool = { CodexActivity.wroteRecently(now: $0, window: turnWindow) }
    ) -> AgentHostWatcher {
        AgentHostWatcher(
            hostNames: hostNames,
            read: read,
            isHost: { _ in true },
            cpuTime: cpuTime,
            wroteRecently: wroteRecently,
            hostWroteRecently: { _, _ in false },
            publish: { _ in },
            treeCounts: wroteThisTurn
        )
    }
}

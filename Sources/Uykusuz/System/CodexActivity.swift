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
    /// nothing here is frozen by it. `turns`: where the sessions stand
    /// (`CodexSessionReader`); without it, or when it returns nil, file
    /// dates and CPU are gone by as described above.
    @MainActor
    static func watcher(
        read: @escaping () -> [BashToolWatcher.Process] = BashToolWatcher.liveProcesses,
        cpuTime: @escaping (pid_t) -> TimeInterval? = BashToolWatcher.liveCPUTime,
        wroteRecently: @escaping (Date) -> Bool = { CodexActivity.wroteRecently(now: $0) },
        wroteThisTurn: @escaping (Date) -> Bool = { CodexActivity.wroteRecently(now: $0, window: turnWindow) },
        turns: ((Date) -> [AgentTurn]?)? = nil
    ) -> AgentHostWatcher {
        AgentHostWatcher(
            hostNames: hostNames,
            read: read,
            isHost: { _ in true },
            cpuTime: cpuTime,
            wroteRecently: wroteRecently,
            hostWroteRecently: { _, _ in false },
            publish: { _ in },
            treeCounts: wroteThisTurn,
            turns: turns.map { read in { _, now in read(now) } }
        )
    }
}

/// Where ChatGPT's sessions stand, from the session files themselves. Each
/// is a list of JSON lines, and three kinds matter here: a turn starting
/// (`task_started`), a turn ending (`task_complete`, `turn_aborted`) and a
/// tool call with or without its result. Only the type, the call id and the
/// time of such lines are read; what the session says is not kept. A
/// fourth kind, the `token_count` line each turn ends with, gives the
/// account's usage limits (`ChatGPTRateLimits`); only those numbers are
/// read from it.
///
/// A file is read once, then only what was appended since. Files written
/// within `trackWindow` are followed, and one with a turn open for as long
/// as it exists.
@MainActor
final class CodexSessionReader {
    static let trackWindow: TimeInterval = 12 * 3600
    /// Of a file seen for the first time, at most this much of its end is
    /// read: enough for the last turn of a long session.
    static let firstRead = 2 * 1024 * 1024
    static let turnStart = "task_started"
    static let turnEnds: Set<String> = ["task_complete", "turn_aborted"]
    static let calls: Set<String> = ["function_call", "custom_tool_call"]
    static let results: Set<String> = ["function_call_output", "custom_tool_call_output"]
    static let tokenCount = "token_count"

    struct Session: Equatable {
        var offset: UInt64 = 0
        var open = false
        var pending: [String: Date] = [:]
        /// The next read starts inside a line: a first read of a long file.
        var midLine = false
        /// The newest usage limits this file reported, and when.
        var rateLimits: ChatGPTRateLimits?
        var rateLimitsAt: Date?
    }

    private let directory: URL
    private(set) var sessions: [String: Session] = [:]
    /// The newest usage limits any session reported; kept after its file
    /// is no longer followed.
    private(set) var rateLimits: ChatGPTRateLimits?
    private var rateLimitsAt: Date?

    init(directory: URL = CodexActivity.defaultSessionsDirectory) {
        self.directory = directory
    }

    /// nil when the session folder cannot be listed.
    func turns(now: Date) -> [AgentTurn]? {
        let keys: [URLResourceKey] = [.contentModificationDateKey, .fileSizeKey]
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: directory.path, isDirectory: &isDirectory), isDirectory.boolValue,
              let files = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]) else { return nil }
        var seen: [String: Session] = [:]
        var out: [AgentTurn] = []
        for case let file as URL in files {
            if files.level >= CodexActivity.depth { files.skipDescendants() }
            guard file.lastPathComponent.hasSuffix(CodexActivity.sessionSuffix),
                  let values = try? file.resourceValues(forKeys: Set(keys)),
                  let written = values.contentModificationDate, let size = values.fileSize else { continue }
            var session = sessions[file.path]
            guard session != nil || now.timeIntervalSince(written) < Self.trackWindow else { continue }
            if session == nil {
                let offset = UInt64(max(0, size - Self.firstRead))
                session = Session(offset: offset, midLine: offset > 0)
            }
            if UInt64(size) < session!.offset { session = Session() }
            if UInt64(size) > session!.offset { Self.readAppended(file, into: &session!, written: written) }
            if let limits = session!.rateLimits, let at = session!.rateLimitsAt, at >= (rateLimitsAt ?? .distantPast) {
                rateLimits = limits
                rateLimitsAt = at
            }
            guard session!.open || now.timeIntervalSince(written) < Self.trackWindow else { continue }
            seen[file.path] = session
            out.append(AgentTurn(open: session!.open, pendingSince: session!.open ? session!.pending.values.min() : nil, lastWrite: written))
        }
        sessions = seen
        return out
    }

    /// Reads the whole lines appended since `session.offset`.
    static func readAppended(_ file: URL, into session: inout Session, written: Date) {
        guard let handle = try? FileHandle(forReadingFrom: file) else { return }
        defer { try? handle.close() }
        guard (try? handle.seek(toOffset: session.offset)) != nil, let data = try? handle.readToEnd(), !data.isEmpty,
              let lastNewline = data.lastIndex(of: 0x0A) else { return }
        var lines = data[data.startIndex...lastNewline].split(separator: 0x0A, omittingEmptySubsequences: false)
        if session.midLine, !lines.isEmpty { lines.removeFirst() }
        session.midLine = false
        for line in lines { apply(line, to: &session, written: written) }
        session.offset += UInt64(lastNewline - data.startIndex + 1)
    }

    private static let markers: [Data] = (
        [turnStart, tokenCount] + Array(turnEnds) + Array(calls) + Array(results)
    ).map { Data("\"\($0)\"".utf8) }

    private static let stamp: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    static func apply(_ line: Data.SubSequence, to session: inout Session, written: Date) {
        // Most lines are messages, some of them long: only one that names
        // an event of interest is parsed.
        guard markers.contains(where: { line.range(of: $0) != nil }),
              let entry = try? JSONSerialization.jsonObject(with: Data(line)) as? [String: Any],
              let payload = entry["payload"] as? [String: Any], let kind = payload["type"] as? String else { return }
        switch entry["type"] as? String {
        case "event_msg":
            if kind == turnStart {
                session.open = true
                session.pending = [:]
            } else if turnEnds.contains(kind) {
                session.open = false
                session.pending = [:]
            } else if kind == tokenCount, let limits = ChatGPTRateLimits.parse(payload["rate_limits"]) {
                session.rateLimits = limits
                session.rateLimitsAt = (entry["timestamp"] as? String).flatMap(stamp.date(from:)) ?? written
            }
        case "response_item":
            guard let id = payload["call_id"] as? String else { return }
            if calls.contains(kind) {
                session.pending[id] = (entry["timestamp"] as? String).flatMap(stamp.date(from:)) ?? written
            } else if results.contains(kind) {
                session.pending[id] = nil
            }
        default:
            break
        }
    }
}

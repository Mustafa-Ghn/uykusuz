import Foundation

/// Whether a DeepSeek Harness agent is at work. The harness has no hook
/// system and holds no sleep assertion, so two things it leaves behind are
/// read instead:
///
/// - its agent host, the process that runs a session: one for the desktop
///   app and one per command-line run (the way another agent starts it as a
///   subagent). Its arguments name the host package (`hostMarker`);
/// - the session files under `~/.dsh/sessions`, which the host writes every
///   few seconds while the model answers or a tool returns.
///
/// An agent is at work while a host runs and either a session file was
/// written within `writeWindow`, or the host's process tree used CPU
/// (`BashToolWatcher`'s rule): a long build the agent waits on writes
/// nothing to the session. A desktop app that is merely open does neither.
///
/// Read-only and local. Without the harness on this Mac there is no host and
/// nothing else is read.
enum DeepSeekActivity {
    static let bundleID = "com.deepseek.dsh"
    /// What the status item reads for an automatic session only this agent
    /// keeps on.
    static let name = "DeepSeek"
    /// In the arguments of every agent host, desktop or command line. The
    /// app's window and network helpers name `@deepseek-ai/dsh-desktop`
    /// only: what they use to draw is not the agent's work.
    static let hostMarker = "/@deepseek-ai/dsh-desktop-host/"
    /// The host is the app's own executable run as Node, or Node itself.
    /// A process's short name is cut at 16 characters.
    static let hostNames: Set<String> = ["DeepSeek Harness", "node", "dsh"]
    static let writeWindow: TimeInterval = 2 * 60
    /// Held by the host for as long as a session is open, written or not.
    static let lockName = "session.lock"

    static var defaultSessionsDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".dsh/sessions", isDirectory: true)
    }

    nonisolated static func liveIsHost(_ process: BashToolWatcher.Process) -> Bool {
        hostNames.contains(process.name) && (ClaudeActivity.arguments(process.pid)?.contains(hostMarker) ?? false)
    }

    /// True when a session file under `directory` (`<workspace>/<session>/<file>`)
    /// was written within `window`.
    static func wroteRecently(directory: URL = defaultSessionsDirectory, now: Date, window: TimeInterval = writeWindow) -> Bool {
        let fm = FileManager.default
        let keys: [URLResourceKey] = [.contentModificationDateKey]
        func entries(_ url: URL) -> [URL] {
            (try? fm.contentsOfDirectory(at: url, includingPropertiesForKeys: keys)) ?? []
        }
        for workspace in entries(directory) {
            for session in entries(workspace) {
                for file in entries(session) where file.lastPathComponent != lockName {
                    guard let written = try? file.resourceValues(forKeys: Set(keys)).contentModificationDate else { continue }
                    // A date ahead of the clock is no proof of work.
                    let age = now.timeIntervalSince(written)
                    if age >= 0, age < window { return true }
                }
            }
        }
        return false
    }

    /// The pure rule. `wroteRecently` is not asked without a host, so a Mac
    /// without the harness never reads its folder.
    static func isWorking(hostRunning: Bool, treeBusy: Bool, wroteRecently: () -> Bool) -> Bool {
        hostRunning && (treeBusy || wroteRecently())
    }
}

/// The live reading, once per `AgentAutoSession` tick: it keeps the CPU
/// readings of the hosts' process trees between calls.
@MainActor
final class DeepSeekWatcher {
    private let read: () -> [BashToolWatcher.Process]
    private let isHost: (BashToolWatcher.Process) -> Bool
    private let wroteRecently: (Date) -> Bool
    private let tree: BashToolWatcher
    /// Whether each process seen is a host, so its arguments are read once.
    private var known: [pid_t: (started: Date, isHost: Bool)] = [:]

    init(
        read: @escaping () -> [BashToolWatcher.Process] = BashToolWatcher.liveProcesses,
        isHost: @escaping (BashToolWatcher.Process) -> Bool = DeepSeekActivity.liveIsHost,
        cpuTime: @escaping (pid_t) -> TimeInterval? = BashToolWatcher.liveCPUTime,
        wroteRecently: @escaping (Date) -> Bool = { DeepSeekActivity.wroteRecently(now: $0) }
    ) {
        self.read = read
        self.isHost = isHost
        self.wroteRecently = wroteRecently
        let box = Box()
        // The desktop app's host starts with the app and may never be given
        // a task: being new is not work.
        tree = BashToolWatcher(read: { box.processes }, isToolShell: { box.hosts.contains($0.pid) }, cpuTime: cpuTime, newGrace: 0)
        self.box = box
    }

    /// What this reading found, handed to `tree` so the process table is
    /// read once per tick.
    private final class Box {
        var processes: [BashToolWatcher.Process] = []
        var hosts: Set<pid_t> = []
    }
    private let box: Box

    func isWorking(now: Date, uptime: TimeInterval = ProcessInfo.processInfo.systemUptime) -> Bool {
        let all = read()
        var seen: [pid_t: (started: Date, isHost: Bool)] = [:]
        var hosts: Set<pid_t> = []
        for process in all where DeepSeekActivity.hostNames.contains(process.name) {
            let host: Bool
            if let cached = known[process.pid], cached.started == process.started {
                host = cached.isHost
            } else {
                host = isHost(process)
            }
            seen[process.pid] = (process.started, host)
            if host { hosts.insert(process.pid) }
        }
        known = seen
        box.processes = all
        box.hosts = hosts
        // Read every tick, so the CPU readings stay one tick apart.
        let treeBusy = tree.isWorking(now: now, uptime: uptime)
        return DeepSeekActivity.isWorking(hostRunning: !hosts.isEmpty, treeBusy: treeBusy) { wroteRecently(now) }
    }
}

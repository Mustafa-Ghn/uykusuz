import Darwin
import Foundation
import os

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

    /// True when a session `pid` holds open (its lock is among the files the
    /// host has open) was written within `window`. Unlike `wroteRecently`
    /// this says which host works, so an app that is open and idle can be
    /// told from a command-line run beside it.
    nonisolated static func hostWroteRecently(
        _ pid: pid_t,
        now: Date,
        window: TimeInterval = writeWindow,
        openPaths: (pid_t) -> [String] = liveOpenPaths
    ) -> Bool {
        let fm = FileManager.default
        for path in openPaths(pid) where path.hasSuffix("/" + lockName) {
            let session = URL(fileURLWithPath: path).deletingLastPathComponent()
            let files = (try? fm.contentsOfDirectory(at: session, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
            for file in files where file.lastPathComponent != lockName {
                guard let written = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate else { continue }
                let age = now.timeIntervalSince(written)
                if age >= 0, age < window { return true }
            }
        }
        return false
    }

    /// Paths of the files a process of this user has open.
    nonisolated static func liveOpenPaths(_ pid: pid_t) -> [String] {
        let wanted = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, nil, 0)
        guard wanted > 0 else { return [] }
        let stride = MemoryLayout<proc_fdinfo>.stride
        var fds = [proc_fdinfo](repeating: proc_fdinfo(), count: Int(wanted) / stride + 8)
        let got = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, &fds, Int32(fds.count * stride))
        guard got > 0 else { return [] }
        var paths: [String] = []
        let vnode: UInt32 = 1 // PROX_FDTYPE_VNODE
        let size = Int32(MemoryLayout<vnode_fdinfowithpath>.size)
        for fd in fds.prefix(Int(got) / stride) where fd.proc_fdtype == vnode {
            var info = vnode_fdinfowithpath()
            guard proc_pidfdinfo(pid, fd.proc_fd, PROC_PIDFDVNODEPATHINFO, &info, size) == size else { continue }
            let path = withUnsafeBytes(of: &info.pvip.vip_path) { raw in
                String(decoding: raw.prefix(while: { $0 != 0 }), as: UTF8.self)
            }
            if !path.isEmpty { paths.append(path) }
        }
        return paths
    }

    /// The hosts the last reading found at work (`DeepSeekWatcher`), for the
    /// lid close, which is planned off the main actor: the app is frozen
    /// with the rest unless its own host is among them.
    static let workingHosts = OSAllocatedUnfairLock<Set<pid_t>>(initialState: [])

    /// The pure rule. `wroteRecently` is not asked without a host, so a Mac
    /// without the harness never reads its folder.
    static func isWorking(hostRunning: Bool, treeBusy: Bool, wroteRecently: () -> Bool) -> Bool {
        hostRunning && (treeBusy || wroteRecently())
    }
}

typealias DeepSeekWatcher = AgentHostWatcher

/// The live reading of an agent that has no hooks, once per
/// `AgentAutoSession` tick: it finds the agent's host processes and keeps
/// the CPU readings of their process trees between calls. The defaults are
/// DeepSeek Harness's; `CodexActivity.watcher` makes ChatGPT's.
@MainActor
final class AgentHostWatcher {
    private let hostNames: Set<String>
    private let publish: (Set<pid_t>) -> Void
    private let treeCounts: (Date) -> Bool
    private let read: () -> [BashToolWatcher.Process]
    private let isHost: (BashToolWatcher.Process) -> Bool
    private let wroteRecently: (Date) -> Bool
    private let hostWroteRecently: (pid_t, Date) -> Bool
    /// The hosts at work in the last reading: their process tree used CPU,
    /// or a session they hold open was written.
    private(set) var workingHosts: Set<pid_t> = []
    private let tree: BashToolWatcher
    /// Whether each process seen is a host, so its arguments are read once.
    private var known: [pid_t: (started: Date, isHost: Bool)] = [:]

    /// `hostNames`: the short names a host can have, so `isHost`, which may
    /// read a process's arguments, is asked of few processes. `publish`
    /// receives the hosts at work after each reading. `treeCounts`: whether
    /// CPU used by the hosts' process trees is taken for work now.
    init(
        hostNames: Set<String> = DeepSeekActivity.hostNames,
        read: @escaping () -> [BashToolWatcher.Process] = BashToolWatcher.liveProcesses,
        isHost: @escaping (BashToolWatcher.Process) -> Bool = DeepSeekActivity.liveIsHost,
        cpuTime: @escaping (pid_t) -> TimeInterval? = BashToolWatcher.liveCPUTime,
        wroteRecently: @escaping (Date) -> Bool = { DeepSeekActivity.wroteRecently(now: $0) },
        hostWroteRecently: @escaping (pid_t, Date) -> Bool = { DeepSeekActivity.hostWroteRecently($0, now: $1) },
        publish: @escaping (Set<pid_t>) -> Void = { found in DeepSeekActivity.workingHosts.withLock { $0 = found } },
        treeCounts: @escaping (Date) -> Bool = { _ in true }
    ) {
        self.treeCounts = treeCounts
        self.hostNames = hostNames
        self.publish = publish
        self.hostWroteRecently = hostWroteRecently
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
        for process in all where hostNames.contains(process.name) {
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
        workingHosts = hosts.filter { tree.workingTops.contains($0) || hostWroteRecently($0, now) }
        publish(workingHosts)
        return DeepSeekActivity.isWorking(hostRunning: !hosts.isEmpty, treeBusy: treeBusy && treeCounts(now)) { wroteRecently(now) }
    }
}

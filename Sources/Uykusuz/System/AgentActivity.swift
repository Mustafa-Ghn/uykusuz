import AppKit
import IOKit.pwr_mgt

/// Whether an agent app is at work, read from the power assertions apps
/// hold (fork addition). Claude's desktop app holds a "prevent idle sleep"
/// assertion (Electron's `NoIdleSleepAssertion`) while it runs Claude Code
/// sessions; `pmset -g assertions` lists it under the app's pid.
///
/// Read-only and local: one IOKit call for the assertions and one
/// `NSRunningApplication` lookup per holding pid. No permission is needed.
enum AgentActivity {
    /// Assertion types that keep the system awake. Display-only ones (a
    /// video playing) do not count.
    static let systemSleepTypes: Set<String> = [
        "NoIdleSleepAssertion",
        "PreventUserIdleSystemSleep",
        "PreventSystemSleep",
    ]

    /// Pids holding at least one assertion of `systemSleepTypes`, from a
    /// dictionary shaped like `IOPMCopyAssertionsByProcess`'s: pid to a list
    /// of assertion dictionaries with an `AssertType` entry.
    static func pidsHoldingSleepAssertions(_ byProcess: [NSNumber: [[String: Any]]]) -> Set<pid_t> {
        var pids = Set<pid_t>()
        for (pid, assertions) in byProcess where assertions.contains(where: { a in
            (a[kIOPMAssertionTypeKey] as? String).map(systemSleepTypes.contains) ?? false
        }) {
            pids.insert(pid.int32Value)
        }
        return pids
    }

    /// True when one of `pids` belongs to an app in `bundleIDs`.
    static func isActive(pids: Set<pid_t>, bundleIDs: [String], bundleOf: (pid_t) -> String?) -> Bool {
        guard !bundleIDs.isEmpty else { return false }
        let wanted = Set(bundleIDs)
        return pids.contains { bundleOf($0).map(wanted.contains) ?? false }
    }

    /// The live reading. With this app's Claude Code hooks installed
    /// (`ClaudeHooks`), an agent is at work only while Claude runs a task or
    /// a command it started is doing work (`BashToolWatcher`), and waits
    /// while Claude is stopped for the user (`ClaudeActivity`); without
    /// them, it is at work while an app in `config.autoSessionAgents` holds
    /// a sleep assertion.
    ///
    /// A ChatGPT or DeepSeek Harness agent (`CodexActivity`,
    /// `DeepSeekActivity`) is read either way. Any of the three at work is
    /// work, over another that waits on the user; with none at work, the
    /// one that has waited longest is what the user is told about.
    @MainActor
    static func state(config: Config, paths: Paths) -> ClaudeActivity.State {
        let now = Date()
        let claude: ClaudeActivity.State
        if ClaudeHooks.isInstalled() {
            // Read every tick, so the watcher's CPU readings stay 15 s apart.
            let commandWorking = bashWatcher.isWorking(now: now)
            claude = ClaudeActivity.state(paths: paths, now: now) { commandWorking }
        } else {
            claude = isActive(bundleIDs: config.autoSessionAgents) ? .working : .idle
        }
        // Both read every tick, so their CPU readings stay one tick apart.
        let deepSeek = deepSeekWatcher.state(now: now)
        let chatGPT = codexWatcher.state(now: now)
        let balance = DeepSeekBalanceMonitor.shared
        balance.observe(backgroundRunning: balance.backgroundRunning(hosts: deepSeekWatcher.hostProcesses), now: now)
        ChatGPTQuotaMonitor.shared.observe(working: chatGPT == .working, limits: codexSessions.rateLimits, now: now)
        if let name = agentName(claudeWorking: claude == .working, chatGPTWorking: chatGPT == .working, deepSeekWorking: deepSeek == .working) {
            workingAgentName = name
        }
        let all = AgentTurnRule.combined([claude, chatGPT, deepSeek])
        if let since = all.waitingSince {
            let waiting = [(claudeName, claude), (CodexActivity.name, chatGPT), (DeepSeekActivity.name, deepSeek)]
            waitingAgentName = waiting.first { $0.1.waitingSince == since }?.0 ?? claudeName
            // The session is now held for the one that waits.
            workingAgentName = waitingAgentName
        }
        return all
    }

    /// Whose work an automatic session is kept on for; nil when nobody is at
    /// work, so the name last shown stays through the idle grace. Everyone
    /// at work is named, Claude first: a DeepSeek agent that Claude started
    /// in the background and left running shows beside it.
    static func agentName(claudeWorking: Bool, chatGPTWorking: Bool = false, deepSeekWorking: Bool) -> String? {
        var names: [String] = []
        if claudeWorking { names.append(claudeName) }
        if chatGPTWorking { names.append(CodexActivity.name) }
        if deepSeekWorking { names.append(DeepSeekActivity.name) }
        guard let last = names.popLast() else { return nil }
        return names.isEmpty ? last : "\(names.joined(separator: ", ")) ve \(last)"
    }

    static let claudeName = "Claude"
    /// The agent last seen at work (`agentName`), or the one that waits on
    /// the user while none works: whose session the automatic one is.
    @MainActor private(set) static var workingAgentName = claudeName

    @MainActor static let bashWatcher = BashToolWatcher()
    /// The agent that has waited on the user longest, while one does.
    @MainActor private(set) static var waitingAgentName = claudeName

    @MainActor static let deepSeekWatcher = DeepSeekActivity.watcher()
    @MainActor static let codexSessions = CodexSessionReader()
    @MainActor static let codexWatcher = CodexActivity.watcher(turns: { codexSessions.turns(now: $0) })

    /// The system's assertions now, against `bundleIDs`.
    static func isActive(bundleIDs: [String]) -> Bool {
        isActive(pids: livePids(), bundleIDs: bundleIDs) { pid in
            NSRunningApplication(processIdentifier: pid)?.bundleIdentifier
        }
    }

    private static func livePids() -> Set<pid_t> {
        var unmanaged: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsByProcess(&unmanaged) == kIOReturnSuccess,
              let dict = unmanaged?.takeRetainedValue() as? [NSNumber: [[String: Any]]] else {
            return []
        }
        return pidsHoldingSleepAssertions(dict)
    }
}

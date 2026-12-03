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
    /// A ChatGPT or DeepSeek Harness agent at work (`CodexActivity`,
    /// `DeepSeekActivity`) counts either way, and over a Claude that waits
    /// on the user: work is going on.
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
        let deepSeek = deepSeekWatcher.isWorking(now: now)
        let chatGPT = codexWatcher.isWorking(now: now)
        if let name = agentName(claudeWorking: claude == .working, chatGPTWorking: chatGPT, deepSeekWorking: deepSeek) { workingAgentName = name }
        return deepSeek || chatGPT ? .working : claude
    }

    /// Whose work an automatic session is kept on for; nil when nobody is at
    /// work, so the name last shown stays through the idle grace. Claude
    /// comes first, then ChatGPT: a DeepSeek agent one of them runs as a
    /// subagent is that agent's work.
    static func agentName(claudeWorking: Bool, chatGPTWorking: Bool = false, deepSeekWorking: Bool) -> String? {
        if claudeWorking { return claudeName }
        if chatGPTWorking { return CodexActivity.name }
        return deepSeekWorking ? DeepSeekActivity.name : nil
    }

    static let claudeName = "Claude"
    /// The agent last seen at work (`agentName`).
    @MainActor private(set) static var workingAgentName = claudeName

    @MainActor static let bashWatcher = BashToolWatcher()
    @MainActor static let deepSeekWatcher = DeepSeekWatcher()
    @MainActor static let codexWatcher = CodexActivity.watcher()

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

import Foundation

/// Where one session of an agent without hooks stands, as its own records
/// say: whether a turn is under way, since when a tool call has gone
/// unanswered, and when the session was last written.
struct AgentTurn: Equatable, Sendable {
    var open: Bool
    /// The oldest tool call of the open turn that has no result yet: a
    /// command that runs, or one the user has to approve or answer.
    var pendingSince: Date?
    var lastWrite: Date
}

/// What a host's sessions say about it. With a turn under way the agent is
/// at work, however quiet (the model thinks, a build runs), with two
/// exceptions:
///
/// - a tool call has gone unanswered while nothing was written and the
///   host's process tree used no CPU for `quiet`: the agent waits on the
///   user, for an approval or an answer. A command that neither prints nor
///   uses this Mac's CPU reads the same; `Config.endWhileWaiting` off makes
///   a wait count as work.
/// - no tool call is pending and nothing was written for `thinkingLimit`:
///   the turn was left open by a host that hung or lost its connection.
///
/// With no turn under way the agent is idle the moment the turn ends.
enum AgentTurnRule {
    static let quiet: TimeInterval = 90
    static let thinkingLimit: TimeInterval = 10 * 60

    static func state(turns: [AgentTurn], treeLastBusy: Date?, now: Date) -> ClaudeActivity.State {
        let open = turns.filter(\.open)
        guard !open.isEmpty else { return .idle }
        let lastWrite = turns.map(\.lastWrite).max() ?? .distantPast
        let lastSign = max(lastWrite, treeLastBusy ?? .distantPast)
        if now.timeIntervalSince(lastSign) < quiet { return .working }
        var waiting: Date?
        for turn in open {
            if let pending = turn.pendingSince {
                waiting = min(waiting ?? pending, pending)
            } else if now.timeIntervalSince(turn.lastWrite) < thinkingLimit {
                return .working
            }
        }
        // Not before the last sign of work: a call approved an hour ago
        // whose command has just finished printing waits since then.
        return waiting.map { .waiting(since: max($0, lastSign)) } ?? .idle
    }

    /// Several hosts, or several agents: anyone at work is work; otherwise
    /// the longest wait.
    static func combined(_ states: [ClaudeActivity.State]) -> ClaudeActivity.State {
        if states.contains(.working) { return .working }
        return states.compactMap(\.waitingSince).min().map { .waiting(since: $0) } ?? .idle
    }
}

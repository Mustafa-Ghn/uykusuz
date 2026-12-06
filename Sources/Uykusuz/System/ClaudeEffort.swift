import Foundation

/// How hard Claude thinks before it answers (`output_config.effort`), as the
/// user picks it in Settings for each use. The current models take all five;
/// a higher effort thinks longer, so a request gets more room for tokens and
/// more time before it is given up.
enum ClaudeEffort: String, CaseIterable, Sendable {
    case low, medium, high, xhigh, max

    var name: String {
        switch self {
        // As Claude Code's own effort menu names them.
        case .low: "Low"
        case .medium: "Medium"
        case .high: "High"
        case .xhigh: "Extra high"
        case .max: "Max"
        }
    }

    /// The saved setting, or `fallback` for a value this build does not know.
    static func of(_ raw: String, or fallback: ClaudeEffort) -> ClaudeEffort {
        ClaudeEffort(rawValue: raw) ?? fallback
    }

    /// Room for this effort's thinking and an answer that needs `base` at
    /// low effort. Only the tokens used are billed.
    func maxTokens(base: Int) -> Int {
        switch self {
        case .low: base
        case .medium: Swift.max(base, 8_000)
        case .high: Swift.max(base, 16_000)
        case .xhigh, .max: Swift.max(base, 32_000)
        }
    }

    /// How long a request may wait for its answer, which comes all at once.
    var timeout: TimeInterval {
        switch self {
        case .low: 30
        case .medium: 90
        case .high: 240
        case .xhigh, .max: 600
        }
    }

    /// No cache, no cookies, and a bound on a request that hangs.
    var session: URLSession { Self.sessions[self]! }

    private static let sessions: [ClaudeEffort: URLSession] = Dictionary(uniqueKeysWithValues: allCases.map { effort in
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = effort.timeout
        configuration.timeoutIntervalForResource = effort.timeout * 1.5
        configuration.waitsForConnectivity = false
        return (effort, URLSession(configuration: configuration))
    })
}

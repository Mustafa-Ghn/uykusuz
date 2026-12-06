import Foundation

/// How full a quota ring is drawn: monochrome while there is enough,
/// orange once low, an empty red ring once gone. Shared by the DeepSeek
/// balance and the ChatGPT quota.
enum QuotaLevel: Equatable, Sendable {
    case normal
    case low
    case out
}

/// ChatGPT's usage limits as its agent host last reported them. Every turn
/// of a ChatGPT (Codex) agent appends a `token_count` line to its session
/// file under `~/.codex/sessions`, and that line carries the account's
/// limits: a primary and an optional secondary window, each with the share
/// used, its length and when it starts over. Read from those lines only
/// (`CodexSessionReader`); nothing is asked over the network.
struct ChatGPTRateLimits: Equatable, Sendable {
    struct Window: Equatable, Sendable {
        var usedPercent: Double
        var minutes: Int?
        var resetsAt: Date?
    }

    var windows: [Window]
    /// The host said a limit was hit (`rate_limit_reached_type`).
    var reached: Bool = false

    /// The `rate_limits` object of a `token_count` payload; nil when the
    /// line carries none (`null`, or no window in it).
    static func parse(_ object: Any?) -> ChatGPTRateLimits? {
        guard let limits = object as? [String: Any] else { return nil }
        let windows = ["primary", "secondary"].compactMap { key -> Window? in
            guard let window = limits[key] as? [String: Any], let used = number(window["used_percent"]) else { return nil }
            return Window(
                usedPercent: used,
                minutes: number(window["window_minutes"]).map { Int($0) },
                resetsAt: number(window["resets_at"]).map { Date(timeIntervalSince1970: $0) }
            )
        }
        guard !windows.isEmpty else { return nil }
        let reached = limits["rate_limit_reached_type"].map { !($0 is NSNull) } ?? false
        return ChatGPTRateLimits(windows: windows, reached: reached)
    }

    private static func number(_ value: Any?) -> Double? {
        (value as? NSNumber).map(\.doubleValue)
    }

    /// The window that runs out first: the most used of those not yet
    /// started over at `now`. A window past its reset counts as unused.
    func tightest(now: Date) -> Window? {
        let live = windows.map { window -> Window in
            guard let resetsAt = window.resetsAt, resetsAt <= now else { return window }
            return Window(usedPercent: 0, minutes: window.minutes, resetsAt: nil)
        }
        return live.max { $0.usedPercent < $1.usedPercent }
    }

    /// Whether `reached` still holds: a limit hit before every window
    /// started over no longer does.
    func stillReached(now: Date) -> Bool {
        reached && windows.contains { ($0.resetsAt ?? .distantFuture) > now }
    }
}

/// What the menu bar draws for ChatGPT: what is left of its tightest window.
struct ChatGPTQuotaDisplay: Equatable, Sendable {
    static let lowRemaining = 20.0

    var window: ChatGPTRateLimits.Window
    var level: QuotaLevel

    init(window: ChatGPTRateLimits.Window, reached: Bool) {
        self.window = window
        let left = max(0, 100 - window.usedPercent)
        level = reached || left <= 0 ? .out : (left <= Self.lowRemaining ? .low : .normal)
    }

    init?(_ limits: ChatGPTRateLimits, now: Date) {
        guard let window = limits.tightest(now: now) else { return nil }
        self.init(window: window, reached: limits.stillReached(now: now))
    }

    var remaining: Int { level == .out ? 0 : Int(max(0, min(100, 100 - window.usedPercent)).rounded()) }
    var fraction: Double { Double(remaining) / 100 }

    /// "5 saatlik", "haftalık", "aylık": the window's length.
    static func windowName(minutes: Int?) -> String? {
        guard let minutes, minutes > 0 else { return nil }
        switch minutes {
        case 7 * 24 * 60: return "haftalık"
        case 28 * 24 * 60...31 * 24 * 60: return "aylık"
        case let m where m % (24 * 60) == 0: return "\(m / (24 * 60)) günlük"
        case let m where m % 60 == 0: return "\(m / 60) saatlik"
        default: return "\(minutes) dakikalık"
        }
    }

    private static let resetFormat: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "tr_TR")
        f.dateFormat = "d MMMM HH:mm"
        return f
    }()

    /// "(aylık sınır, yenilenme: 1 Ocak 17:51)", or less when the host did
    /// not say.
    var detail: String {
        var parts: [String] = []
        if let name = Self.windowName(minutes: window.minutes) { parts.append("\(name) sınır") }
        if let resetsAt = window.resetsAt { parts.append("yenilenme: \(Self.resetFormat.string(from: resetsAt))") }
        return parts.isEmpty ? "" : " (\(parts.joined(separator: ", ")))"
    }

    /// The right-click menu's line.
    var menuLine: String {
        switch level {
        case .out: "\u{26A0} ChatGPT kotası doldu\(detail)"
        case .low: "\u{26A0} ChatGPT kotası azaldı: %\(remaining) kaldı\(detail)"
        case .normal: "ChatGPT kotası: %\(remaining) kaldı\(detail)"
        }
    }

    var accessibilityText: String {
        level == .out ? "ChatGPT kotası doldu" : "ChatGPT kotasının yüzde \(remaining)'i kaldı"
    }

    static func notification(_ display: ChatGPTQuotaDisplay) -> (title: String, body: String)? {
        switch display.level {
        case .normal: nil
        case .low: ("ChatGPT kotası azaldı", "Kotanın %\(display.remaining)'i kaldı\(display.detail). Kota dolunca ChatGPT ajanı yenilenmeyi bekler.")
        case .out: ("ChatGPT kotası doldu", "ChatGPT ajanı kota yenilenene kadar yanıt alamaz\(display.detail).")
        }
    }

    static func spoken(_ level: QuotaLevel) -> String? {
        switch level {
        case .normal: nil
        case .low: "ChatGPT kotası azaldı."
        case .out: "ChatGPT kotası doldu."
        }
    }
}

/// The live ChatGPT ring: told once per agent reading whether ChatGPT works
/// and what its host last reported (`AgentActivity`), it publishes what the
/// menu bar draws and warns once per window when it runs low and when it
/// is used up. Does nothing until `configure`.
@MainActor
@Observable
final class ChatGPTQuotaMonitor {
    static let shared = ChatGPTQuotaMonitor()

    /// The ring, while one is shown: ChatGPT is at work, or its quota is
    /// used up (until it starts over).
    private(set) var display: ChatGPTQuotaDisplay?

    @ObservationIgnored private var enabled: @MainActor () -> Bool = { false }
    @ObservationIgnored private var notify: @MainActor (String, String) -> Void = { _, _ in }
    @ObservationIgnored private var speak: @MainActor (String) -> Void = { _ in }
    @ObservationIgnored private var configured = false
    /// The level last warned about, and the reset of the window it was in:
    /// a new window arms both warnings again.
    @ObservationIgnored private var warned: (level: QuotaLevel, resetsAt: Date?)?

    init() {}

    func configure(
        enabled: @escaping @MainActor () -> Bool,
        notify: @escaping @MainActor (String, String) -> Void,
        speak: @escaping @MainActor (String) -> Void
    ) {
        self.enabled = enabled
        self.notify = notify
        self.speak = speak
        configured = true
    }

    func observe(working: Bool, limits: ChatGPTRateLimits?, now: Date = Date()) {
        guard configured else { return }
        let reading = limits.flatMap { ChatGPTQuotaDisplay($0, now: now) }
        let next: ChatGPTQuotaDisplay? = {
            guard enabled(), let reading, working || reading.level == .out else { return nil }
            return reading
        }()
        if next != display { display = next }
        guard let reading, enabled() else { return }
        warn(reading)
    }

    private func warn(_ reading: ChatGPTQuotaDisplay) {
        let resetsAt = reading.window.resetsAt
        if let last = warned, last.resetsAt != resetsAt || reading.level == .normal {
            warned = nil
        }
        guard reading.level != .normal else { return }
        if let last = warned, last.level == .out || last.level == reading.level { return }
        warned = (reading.level, resetsAt)
        Log.info("chatgpt quota: \(reading.level == .out ? "used up" : "low") (\(reading.remaining)% left)")
        if let note = ChatGPTQuotaDisplay.notification(reading) { notify(note.title, note.body) }
        if let text = ChatGPTQuotaDisplay.spoken(reading.level) { speak(text) }
    }
}

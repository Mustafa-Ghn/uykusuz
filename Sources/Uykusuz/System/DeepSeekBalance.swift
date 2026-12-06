import Foundation
import Observation

/// The DeepSeek account balance, shown as a ring in the menu bar while a
/// DeepSeek Harness agent runs in the background: a command-line run (the
/// way Claude Code starts it as a subagent), not a task in the desktop app.
/// Such a run stops with "QUOTA: Insufficient Balance" when the balance is
/// gone and says so only in its own output, so nobody sees it coming.
///
/// The balance is read from DeepSeek's own API (`GET /user/balance`) with
/// the key the harness keeps in `~/.dsh/deepseek-api-key`. The key goes in
/// the request's header to api.deepseek.com and nowhere else; it is not
/// kept, logged or written to config.json. Without the harness's key file
/// nothing is read or sent.
struct DeepSeekBalance: Equatable, Sendable {
    var amount: Double
    var currency: String
    /// `is_available`: whether the account can still be charged.
    var available: Bool

    static let endpoint = URL(string: "https://api.deepseek.com/user/balance")!

    /// The API's answer, reduced to one currency: the one with money left,
    /// else the first. nil when it does not have the documented shape.
    static func parse(_ data: Data) -> DeepSeekBalance? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let available = root["is_available"] as? Bool,
              let infos = root["balance_infos"] as? [[String: Any]] else { return nil }
        let rows: [(currency: String, amount: Double)] = infos.compactMap { info in
            guard let currency = info["currency"] as? String, !currency.isEmpty else { return nil }
            let total: Double?
            switch info["total_balance"] {
            case let text as String: total = Double(text)
            case let number as NSNumber: total = number.doubleValue
            default: total = nil
            }
            guard let total, total.isFinite else { return nil }
            return (currency, total)
        }
        if rows.isEmpty {
            // An account that never had money lists no currency.
            return available ? nil : DeepSeekBalance(amount: 0, currency: "", available: false)
        }
        let row = rows.first { $0.amount > 0 } ?? rows[0]
        return DeepSeekBalance(amount: row.amount, currency: row.currency, available: available)
    }

    var isOut: Bool { !available || amount <= 0 }

    /// "3,45 USD", the way the menu and the notifications write it.
    var text: String {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "tr_TR")
        f.numberStyle = .decimal
        f.minimumFractionDigits = 2
        f.maximumFractionDigits = 2
        let number = f.string(from: NSNumber(value: max(0, amount))) ?? String(format: "%.2f", max(0, amount))
        return currency.isEmpty ? number : "\(number) \(currency)"
    }

    /// The harness's key file. Its first line, trimmed; nil when the file is
    /// missing or does not hold a single token.
    static var defaultKeyFile: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".dsh/deepseek-api-key")
    }

    static func readKey(from file: URL = defaultKeyFile) -> String? {
        guard let data = try? Data(contentsOf: file), data.count < 1024,
              let text = String(data: data, encoding: .utf8) else { return nil }
        let key = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty, key.count < 256, !key.contains(where: { $0.isWhitespace || $0.isNewline }) else { return nil }
        return key
    }

    enum FetchError: Error, Equatable {
        /// 401 or 403: the key is not accepted.
        case rejected
        case failed
    }

    /// One request to DeepSeek's balance endpoint.
    static func liveFetch(key: String) async -> Result<DeepSeekBalance, FetchError> {
        var request = URLRequest(url: endpoint, timeoutInterval: 15)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        guard let (data, response) = try? await session.data(for: request),
              let http = response as? HTTPURLResponse else { return .failure(.failed) }
        if http.statusCode == 401 || http.statusCode == 403 { return .failure(.rejected) }
        guard http.statusCode == 200, let balance = parse(data) else { return .failure(.failed) }
        return .success(balance)
    }
}

/// How full the ring is and when to warn. Pure, so the rule is tested
/// without the network.
///
/// DeepSeek is paid for up front, so the ring is the balance over the last
/// top-up (`lastTopUp`): entered in Settings, or told by a balance that
/// went up, the rise being the top-up. The API gives no history, so until
/// either is known the ring falls back to the highest balance seen
/// (`peak`). It warns once when the balance falls to `lowFraction` of that,
/// or under `lowAmounts` for its currency, and once when it is gone; a
/// top-up above the line arms each warning again.
struct DeepSeekBalanceGauge: Codable, Equatable, Sendable {
    typealias Level = QuotaLevel

    enum Alert: Equatable, Sendable {
        case low
        case out
    }

    static let lowFraction = 0.2
    /// A balance this small is low whatever it is measured against: a
    /// first reading has nothing to compare with.
    static let lowAmounts: [String: Double] = ["USD": 1, "CNY": 7]
    /// The smallest rise taken for a top-up, against rounding.
    static let topUpStep = 0.01

    var peak: Double = 0
    var currency: String = ""
    var lowWarned = false
    var outWarned = false
    /// The last top-up, in `currency`; nil while unknown.
    var lastTopUp: Double?
    /// The balance last read, to tell a top-up by.
    var lastAmount: Double?

    var topUpKnown: Bool { (lastTopUp ?? 0) > 0 }
    /// What a full ring stands for.
    var scale: Double { topUpKnown ? lastTopUp! : peak }

    func level(_ balance: DeepSeekBalance) -> Level {
        if balance.isOut { return .out }
        if scale > 0, balance.amount / scale <= Self.lowFraction { return .low }
        if let floor = Self.lowAmounts[balance.currency], balance.amount < floor { return .low }
        return .normal
    }

    func fraction(_ balance: DeepSeekBalance) -> Double {
        guard !balance.isOut, scale > 0 else { return 0 }
        return min(1, max(0, balance.amount / scale))
    }

    /// The top-up the user typed; nil or zero forgets it.
    mutating func setTopUp(_ amount: Double?) {
        guard let amount, amount.isFinite, amount > 0 else {
            lastTopUp = nil
            return
        }
        lastTopUp = amount
    }

    /// Take a reading in; the warnings it calls for, at most one.
    mutating func record(_ balance: DeepSeekBalance) -> Alert? {
        if balance.currency != currency, !balance.currency.isEmpty {
            // Another currency cannot be measured against the old figures.
            // A first reading only learns it: a top-up typed before then
            // is kept.
            if !currency.isEmpty {
                peak = 0
                lastTopUp = nil
                lastAmount = nil
            }
            currency = balance.currency
        }
        if let previous = lastAmount, balance.amount - previous >= Self.topUpStep {
            lastTopUp = balance.amount - max(0, previous)
            peak = balance.amount
        } else if balance.amount > peak {
            peak = balance.amount
        }
        lastAmount = balance.amount
        switch level(balance) {
        case .out:
            lowWarned = true
            guard !outWarned else { return nil }
            outWarned = true
            return .out
        case .low:
            outWarned = false
            guard !lowWarned else { return nil }
            lowWarned = true
            return .low
        case .normal:
            lowWarned = false
            outWarned = false
            return nil
        }
    }

    func display(_ balance: DeepSeekBalance) -> DeepSeekBalanceDisplay {
        DeepSeekBalanceDisplay(
            balance: balance,
            fraction: fraction(balance),
            level: level(balance),
            topUp: topUpKnown ? DeepSeekBalance(amount: lastTopUp!, currency: balance.currency, available: true) : nil
        )
    }
}

/// What the menu bar draws: the ring and its tint.
struct DeepSeekBalanceDisplay: Equatable, Sendable {
    var balance: DeepSeekBalance
    var fraction: Double
    var level: DeepSeekBalanceGauge.Level
    /// The last top-up the ring is measured against; nil while unknown.
    var topUp: DeepSeekBalance?

    var percent: Int { Int((fraction * 100).rounded()) }

    /// "(%35; son yükleme 10,00 USD)", or what stands in for it.
    private var measure: String {
        guard let topUp else { return " (son yükleme tutarı bilinmiyor)" }
        return " (%\(percent); son yükleme \(topUp.text))"
    }

    /// The right-click menu's line.
    var menuLine: String {
        switch level {
        case .out: "\u{26A0} DeepSeek bakiyesi bitti; arka plandaki DeepSeek ajanı yanıt alamaz"
        case .low: "\u{26A0} DeepSeek bakiyesi azaldı: \(balance.text)\(measure)"
        case .normal: "DeepSeek bakiyesi: \(balance.text)\(measure)"
        }
    }

    var accessibilityText: String {
        if level == .out { return "DeepSeek bakiyesi bitti" }
        guard let topUp else { return "DeepSeek bakiyesi \(balance.text)" }
        return "DeepSeek bakiyesi \(balance.text), son yüklenen \(topUp.text) tutarın yüzde \(percent) kadarı"
    }

    static func notification(_ alert: DeepSeekBalanceGauge.Alert, display: DeepSeekBalanceDisplay) -> (title: String, body: String) {
        switch alert {
        case .low:
            let measure = display.topUp.map { " (%\(display.percent); son yükleme \($0.text))" } ?? ""
            return ("DeepSeek bakiyesi azaldı", "Kalan \(display.balance.text)\(measure). Bakiye bitince arka plandaki DeepSeek ajanı durur.")
        case .out:
            return ("DeepSeek bakiyesi bitti", "Arka planda çalışan DeepSeek ajanı \"Insufficient Balance\" hatasıyla durur. DeepSeek hesabınıza bakiye yükleyin.")
        }
    }

    static func spoken(_ alert: DeepSeekBalanceGauge.Alert) -> String {
        switch alert {
        case .low: "DeepSeek bakiyesi azaldı."
        case .out: "DeepSeek bakiyesi bitti. Arka plandaki DeepSeek ajanı durur."
        }
    }
}

/// When to ask for the balance. Pure.
enum DeepSeekBalanceSchedule {
    /// While a background run goes on.
    static let running: TimeInterval = 5 * 60
    /// After the balance ran out, so a top-up clears the red ring even with
    /// no run going (the run that hit it has stopped).
    static let whileOut: TimeInterval = 15 * 60
    /// A first sighting of a run, or its end, asks sooner than `running`,
    /// but not more often than this.
    static let soonest: TimeInterval = 60
    /// After the key was refused.
    static let afterRejected: TimeInterval = 6 * 3600

    static func isDue(
        now: Date,
        lastAsked: Date?,
        backgroundRunning: Bool,
        runChanged: Bool,
        out: Bool,
        rejectedAt: Date?
    ) -> Bool {
        if let rejectedAt, now.timeIntervalSince(rejectedAt) < afterRejected { return false }
        guard let lastAsked else { return backgroundRunning || out }
        let since = now.timeIntervalSince(lastAsked)
        // A clock set back: ask again rather than wait for it to catch up.
        if since < 0 { return true }
        if runChanged { return since >= soonest }
        if backgroundRunning { return since >= running }
        if out { return since >= whileOut }
        return false
    }
}

/// The live monitor: told once per agent reading whether a background run
/// is going (`AgentActivity`), it asks for the balance on the schedule and
/// publishes what the menu bar draws. Does nothing until `configure`.
@MainActor
@Observable
final class DeepSeekBalanceMonitor {
    static let shared = DeepSeekBalanceMonitor()

    /// The ring, while one is shown: a background run goes on, or the
    /// balance is gone (until a top-up).
    private(set) var display: DeepSeekBalanceDisplay?
    /// The last top-up the ring is measured against, for Settings; nil
    /// while unknown.
    private(set) var topUp: Double?
    /// The currency of the balance last read, for Settings.
    var currency: String { gauge.currency.isEmpty ? "USD" : gauge.currency }

    @ObservationIgnored private var enabled: @MainActor () -> Bool = { false }
    @ObservationIgnored private var notify: @MainActor (String, String) -> Void = { _, _ in }
    @ObservationIgnored private var speak: @MainActor (String) -> Void = { _ in }
    @ObservationIgnored private var fetch: @MainActor (String) async -> Result<DeepSeekBalance, DeepSeekBalance.FetchError> = { await DeepSeekBalance.liveFetch(key: $0) }
    @ObservationIgnored private var readKey: @MainActor () -> String? = { DeepSeekBalance.readKey() }
    @ObservationIgnored private var stateFile: URL?
    @ObservationIgnored private var configured = false

    @ObservationIgnored private(set) var gauge = DeepSeekBalanceGauge()
    @ObservationIgnored private var last: DeepSeekBalance?
    @ObservationIgnored private var lastAsked: Date?
    @ObservationIgnored private var rejectedAt: Date?
    @ObservationIgnored private var wasRunning = false
    @ObservationIgnored private var asking = false
    @ObservationIgnored private var background: [pid_t: (started: Date, isBackground: Bool)] = [:]

    init() {}

    func configure(
        enabled: @escaping @MainActor () -> Bool,
        notify: @escaping @MainActor (String, String) -> Void,
        speak: @escaping @MainActor (String) -> Void,
        stateFile: URL?,
        fetch: (@MainActor (String) async -> Result<DeepSeekBalance, DeepSeekBalance.FetchError>)? = nil,
        readKey: (@MainActor () -> String?)? = nil
    ) {
        self.enabled = enabled
        self.notify = notify
        self.speak = speak
        self.stateFile = stateFile
        if let fetch { self.fetch = fetch }
        if let readKey { self.readKey = readKey }
        if let stateFile, let data = try? Data(contentsOf: stateFile),
           let saved = try? JSONDecoder().decode(DeepSeekBalanceGauge.self, from: data) {
            gauge = saved
        }
        topUp = gauge.lastTopUp
        configured = true
    }

    /// The top-up typed in Settings; nil forgets it. The ring and the next
    /// warning are measured against it.
    func setTopUp(_ amount: Double?) {
        gauge.setTopUp(amount)
        topUp = gauge.lastTopUp
        Log.info("deepseek balance: last top-up \(topUp == nil ? "forgotten" : "set in Settings")")
        save()
        refreshDisplay(running: wasRunning)
    }

    /// Which of the harness's hosts are command-line runs, each process's
    /// arguments read once.
    func backgroundRunning(hosts: [BashToolWatcher.Process], isBackground: (pid_t) -> Bool = DeepSeekActivity.liveIsBackgroundHost) -> Bool {
        var seen: [pid_t: (started: Date, isBackground: Bool)] = [:]
        for host in hosts {
            if let cached = background[host.pid], cached.started == host.started {
                seen[host.pid] = cached
            } else {
                seen[host.pid] = (host.started, isBackground(host.pid))
            }
        }
        background = seen
        return seen.values.contains { $0.isBackground }
    }

    /// One agent reading. Returns at once; a request due runs on its own.
    func observe(backgroundRunning running: Bool, now: Date = Date()) {
        guard configured else { return }
        guard enabled() else {
            if display != nil { display = nil }
            wasRunning = running
            return
        }
        let changed = running != wasRunning
        wasRunning = running
        refreshDisplay(running: running)
        guard !asking, DeepSeekBalanceSchedule.isDue(
            now: now,
            lastAsked: lastAsked,
            backgroundRunning: running,
            runChanged: changed,
            out: last?.isOut ?? gauge.outWarned,
            rejectedAt: rejectedAt
        ) else { return }
        guard let key = readKey() else {
            // No harness key on this Mac: nothing to read, and no ring.
            lastAsked = now
            return
        }
        asking = true
        lastAsked = now
        Task { @MainActor in
            let result = await fetch(key)
            asking = false
            take(result, now: now)
        }
    }

    /// A finished request. Internal so tests can await it.
    func take(_ result: Result<DeepSeekBalance, DeepSeekBalance.FetchError>, now: Date) {
        switch result {
        case let .success(balance):
            rejectedAt = nil
            last = balance
            let before = gauge.lastTopUp
            let alert = gauge.record(balance)
            if gauge.lastTopUp != before {
                topUp = gauge.lastTopUp
                Log.info("deepseek balance: went up; taken for a top-up")
            }
            if let alert {
                let shown = gauge.display(balance)
                let note = DeepSeekBalanceDisplay.notification(alert, display: shown)
                Log.info("deepseek balance: \(alert == .out ? "ran out" : "low") (\(shown.percent)% of the \(gauge.topUpKnown ? "last top-up" : "peak"))")
                notify(note.title, note.body)
                speak(DeepSeekBalanceDisplay.spoken(alert))
            }
            save()
        case .failure(.rejected):
            if rejectedAt == nil { Log.info("deepseek balance: the harness's key was refused; asking again in \(Int(DeepSeekBalanceSchedule.afterRejected / 3600)) h") }
            rejectedAt = now
            last = nil
        case .failure(.failed):
            // Offline or a passing error: keep the last reading.
            break
        }
        refreshDisplay(running: wasRunning)
    }

    private func refreshDisplay(running: Bool) {
        let next: DeepSeekBalanceDisplay? = {
            guard enabled(), let last, running || last.isOut else { return nil }
            return gauge.display(last)
        }()
        if next != display { display = next }
    }

    private func save() {
        guard let stateFile, let data = try? JSONEncoder().encode(gauge) else { return }
        do {
            try data.write(to: stateFile, options: .atomic)
            _ = OwnerOnly.tighten(path: stateFile.path)
        } catch {
            Log.error("deepseek balance: could not save \(stateFile.lastPathComponent): \(error.localizedDescription)")
        }
    }
}

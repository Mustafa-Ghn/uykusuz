import Foundation
import Observation

/// "Claude is waiting for you" on the phone (fork addition): while the user
/// is away from the Mac (the lid closed, the screen locked, or no input for
/// `awayIdle`), a Claude Code session that starts to wait on them (a
/// permission, a question, a plan to approve) or finishes its task is told
/// to their iPhone, so they know to come back: as a reminder whose alert the
/// iPhone shows (`ReminderSender`, the default) or as an iMessage. A turn that
/// ends while work Claude started still runs in the background
/// (`ClaudeBackgroundWork`) is not a finish, and one the user saw at the Mac
/// is not told. With a Claude API key saved, Claude reads the turn, says
/// whether the user has anything to do and writes the message
/// (`AlertWriter`); otherwise it is put together here.
///
/// Sessions are read from the hook markers (`ClaudeActivity.liveSessions`):
/// a marker that turns to waiting is a wait, one the Stop hook removed is a
/// finish. Either has to last `settle` before it counts, so a turn that
/// ends and a new one that starts at once is not a finish. One that comes
/// while the user is at the Mac is told if they leave within
/// `pendingLimit`, and each session gets at most one message per
/// `perSessionGap`. Docker's messages go out the same way (`DockerAlerts`).
@MainActor
@Observable
final class WaitingAlerts {
    static let interval: TimeInterval = 15
    static let settle: TimeInterval = 45
    static let perSessionGap: TimeInterval = 10 * 60
    /// How long a wait or a finish seen at the Mac is still told once the
    /// user leaves.
    static let pendingLimit: TimeInterval = 10 * 60
    /// Longer than the pushes' (`UserPresence.idleLimit`): someone reading
    /// a long reply touches nothing for minutes, and a message to the phone
    /// is louder than a push.
    static let awayIdle: TimeInterval = 10 * 60
    /// Input this long after a wait or a finish means the user was at the
    /// Mac and saw it.
    static let seenGrace: TimeInterval = 2 * 60
    static let testText = "Uykusuz: deneme mesajı. Claude sizi beklerken buraya haber gelecek."

    enum Event: Equatable, Sendable {
        case waiting
        case finished
    }

    @ObservationIgnored private let config: @MainActor () -> Config
    @ObservationIgnored private let sessions: @MainActor () -> [String: ClaudeTaskMarker]
    @ObservationIgnored private let stillOpen: @MainActor (ClaudeTaskMarker) -> Bool
    @ObservationIgnored private let away: @MainActor () -> Bool
    /// When the user last typed or clicked; nil when it cannot be told.
    @ObservationIgnored private let lastInput: @MainActor () -> Date?
    /// Whether work the session started still runs in the background.
    @ObservationIgnored private let stillWorking: @MainActor (_ session: String) async -> Bool
    /// The message, or nil when there is nothing for the user to do.
    @ObservationIgnored private let compose: @MainActor (_ session: String, _ event: Event) async -> String?
    @ObservationIgnored private let sender: any MessageSending
    @ObservationIgnored private let reminders: any MessageSending
    @ObservationIgnored private let clock: @MainActor () -> Date
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var previous: [String: ClaudeTaskMarker] = [:]
    @ObservationIgnored private var pending: [String: (event: Event, at: Date)] = [:]
    @ObservationIgnored private var lastSent: [String: Date] = [:]
    @ObservationIgnored private var ticking = false
    /// Docker's messages, told the same way (`DockerAlerts`).
    @ObservationIgnored private lazy var docker: DockerAlerts = {
        let watcher = DockerWatcher()
        return DockerAlerts(
            config: config,
            activity: { [clock] in await watcher.look(now: clock()) },
            away: away,
            send: { [weak self] text, what in await self?.tell(text, what: what) },
            clock: clock
        )
    }()

    /// The last message sent, or why it was not, for Settings.
    private(set) var lastResult: String?
    private(set) var isSendingTest = false

    init(
        config: @escaping @MainActor () -> Config,
        sessions: @escaping @MainActor () -> [String: ClaudeTaskMarker],
        stillOpen: @escaping @MainActor (ClaudeTaskMarker) -> Bool = { ClaudeActivity.isRunning($0) },
        away: @escaping @MainActor () -> Bool,
        lastInput: @escaping @MainActor () -> Date? = { nil },
        stillWorking: @escaping @MainActor (String) async -> Bool = { _ in false },
        compose: @escaping @MainActor (String, Event) async -> String?,
        sender: any MessageSending = IMessageSender(),
        reminders: any MessageSending = ReminderSender(),
        clock: @escaping @MainActor () -> Date = { Date() }
    ) {
        self.config = config
        self.sessions = sessions
        self.stillOpen = stillOpen
        self.away = away
        self.lastInput = lastInput
        self.stillWorking = stillWorking
        self.compose = compose
        self.sender = sender
        self.reminders = reminders
        self.clock = clock
    }

    func start() {
        guard timer == nil else { return }
        let t = Timer(timeInterval: Self.interval, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.tick() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        docker.start()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        docker.stop()
    }

    /// One look. Internal so tests drive it.
    func tick() async {
        guard !ticking else { return }
        ticking = true
        defer { ticking = false }
        guard let handle = Self.target(config()) else {
            previous.removeAll()
            pending.removeAll()
            return
        }
        let now = clock()
        let current = sessions()
        for (id, marker) in current {
            if marker.waitingSince == nil {
                pending[id] = nil
            } else if previous[id]?.waitingSince != marker.waitingSince {
                pending[id] = (.waiting, now)
            }
        }
        for (id, last) in previous where current[id] == nil {
            pending[id] = Self.finished(last, now: now, stillOpen: stillOpen) ? (.finished, now) : nil
        }
        previous = current

        var isAway: Bool?
        for (id, entry) in pending where now.timeIntervalSince(entry.at) >= Self.settle {
            if isAway == nil { isAway = away() }
            // The user is at the Mac: the session is on the screen. Kept
            // for a while, in case they leave without answering it.
            guard isAway == true else {
                if now.timeIntervalSince(entry.at) >= Self.pendingLimit { pending[id] = nil }
                continue
            }
            pending[id] = nil
            let what = entry.event == .waiting ? "waiting" : "finished"
            if let input = lastInput(), input.timeIntervalSince(entry.at) > Self.seenGrace {
                Log.info("waiting alert skipped (\(what)): the user was at the Mac after it")
                continue
            }
            if let last = lastSent[id], now.timeIntervalSince(last) < Self.perSessionGap { continue }
            if entry.event == .finished, await stillWorking(id) {
                Log.info("waiting alert skipped (finished): work the session started still runs in the background")
                continue
            }
            guard let text = await compose(id, entry.event) else {
                Log.info("waiting alert skipped (\(what)): nothing for the user to do")
                continue
            }
            lastSent[id] = now
            await deliver(text, to: handle, at: now, what: what)
        }
    }

    /// A marker that went away is a finished turn (the Stop hook removes
    /// it), unless the session was waiting (an unanswered wait is not a
    /// finish), the marker went stale (an interrupted turn skips the Stop
    /// hook) or Claude was closed.
    static func finished(_ last: ClaudeTaskMarker, now: Date, stillOpen: (ClaudeTaskMarker) -> Bool) -> Bool {
        last.waitingSince == nil
            && now.timeIntervalSince(last.updatedAt) < ClaudeActivity.markerMaxAge - interval
            && stillOpen(last)
    }

    /// Settings' test button.
    func sendTest() async {
        guard let handle = Self.target(config(), switchedOn: false), !isSendingTest else { return }
        isSendingTest = true
        defer { isSendingTest = false }
        await deliver(Self.testText, to: handle, at: clock(), what: "test")
    }

    /// Sends a message that is not about a Claude session.
    func tell(_ text: String, what: String) async {
        guard let handle = Self.target(config(), switchedOn: false) else { return }
        await deliver(text, to: handle, at: clock(), what: what)
    }

    /// Where the messages go: the iMessage recipient, "" for Reminders, or
    /// nil when they are turned off or iMessage has no recipient.
    nonisolated static func target(_ c: Config, switchedOn: Bool = true) -> String? {
        if switchedOn, !c.imessageAlerts { return nil }
        guard c.phoneAlertRoute == .imessage else { return "" }
        let handle = c.imessageHandle.trimmingCharacters(in: .whitespacesAndNewlines)
        return handle.isEmpty ? nil : handle
    }

    private func deliver(_ text: String, to handle: String, at now: Date, what: String) async {
        do {
            let route = config().phoneAlertRoute
            try await (route == .reminders ? reminders : sender).send(text, to: handle)
            lastResult = "\(Self.clockText(now)): gönderildi"
            Log.info("waiting alert sent (\(what))")
        } catch {
            lastResult = "\(Self.clockText(now)): gönderilemedi: \(error.localizedDescription)"
            Log.error("waiting alert not sent (\(what)): \(error.localizedDescription)")
        }
    }

    // MARK: Live readings

    /// Away: the lid is closed, the screen is locked, or nothing was typed
    /// or clicked for `awayIdle` (the screen gone dark).
    static func liveAway() -> Bool {
        UserPresence.isAway(
            lidClosed: LidObserver.readClamshellState() ?? false,
            screenLocked: UserPresence.screenIsLocked(),
            idle: UserInput.secondsSinceLastInput(),
            idleLimit: awayIdle
        )
    }

    static func liveLastInput() -> Date {
        Date().addingTimeInterval(-UserInput.secondsSinceLastInput())
    }

    /// How every message begins: the session's title, as Claude's own
    /// sidebar and the Claude app on the phone show it, so it is clear
    /// which session to open.
    static func lead(_ title: String?) -> String {
        title.map { "Uykusuz · \($0): " } ?? "Uykusuz: "
    }

    /// What the message says when Claude does not write it: what is needed
    /// first, then the question or the end of Claude's last message.
    static func localText(event: Event, reply: ClaudeReply?) -> String {
        let lead = lead(reply?.title)
        let lines = reply.map { ClaudeReplySpeech.plain($0.text).components(separatedBy: "\n").filter { !$0.isEmpty } } ?? []
        if event == .waiting {
            if reply?.isQuestion == true, let question = lines.first {
                return lead + AlertDecision.label(.question) + " " + ClaudeDigest.clip(question, to: 200, keepingEnd: false)
            }
            if reply?.isPlan == true {
                return lead + AlertDecision.label(.approval) + " Claude bir planı onaylamanızı bekliyor."
            }
            return lead + AlertDecision.label(.approval) + " Claude bir izin ya da yanıt istiyor."
        }
        guard let last = lines.last else {
            return lead + AlertDecision.label(.done) + " Claude işini bitirdi ve yeni isteğinizi bekliyor."
        }
        let kind: AlertDecision.Kind = last.contains("?") ? .question : .done
        return lead + AlertDecision.label(kind) + " " + ClaudeDigest.clip(last, to: 200, keepingEnd: kind == .question)
    }

    /// What Claude is told happened, before the turn.
    static func happened(_ event: Event) -> String {
        event == .waiting
            ? "Olay: oturumda bir izin ya da soru penceresi açık; Claude kullanıcının yanıtını bekliyor."
            : "Olay: Claude turunu bitirip durdu; arka planda başlattığı bir iş kalmadı."
    }

    /// The message from Claude's decision, or nil when there is nothing to
    /// tell. A wait is always told: the window on the Mac is the proof.
    static func message(_ decision: AlertDecision, event: Event, title: String?) -> String? {
        var kind = decision.kind
        if event == .waiting {
            if kind == .working || kind == .done { kind = .approval }
        } else if !decision.send || kind == .working {
            return nil
        }
        let text = decision.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        return lead(title) + AlertDecision.label(kind) + " " + ClaudeDigest.clip(text, to: AlertDecision.maxLength, keepingEnd: false)
    }

    /// The live composer: the session's last turn, Claude's decision and
    /// message when a key is saved, the local text otherwise or when the
    /// request fails. nil: Claude found nothing for the user to do.
    static func liveCompose(
        session id: String,
        event: Event,
        keyStore: any AnthropicKeyStoring,
        model: String,
        effort: ClaudeEffort = AnthropicSummaryClient.defaultEffort,
        projects: URL = ClaudeDigest.defaultProjectsDirectory,
        plans: URL = ClaudeChats.defaultPlansDirectory
    ) async -> String? {
        // A long session's transcript takes a moment to read.
        let found = await Task.detached(priority: .utility) { () -> (reply: ClaudeReply?, turn: String?) in
            guard let file = ClaudeChats.transcript(of: id, in: projects) else { return (nil, nil) }
            let reply = ClaudeChats.reply(in: file, plans: plans)
            return (reply, ClaudeTurn.text(in: file, title: reply?.title ?? id))
        }.value
        let local = localText(event: event, reply: found.reply)
        guard let turn = found.turn, case let .key(key) = await keyStore.read() else { return local }
        do {
            let decision = try await AlertWriter(key: key, model: model, effort: effort).decide(happened(event) + "\n\n" + turn)
            Log.info("waiting alert: Claude says \(decision.kind.rawValue), send \(decision.send)")
            guard let message = message(decision, event: event, title: found.reply?.title) else {
                return event == .waiting ? local : nil
            }
            return message
        } catch {
            Log.error("waiting alert: the API request failed (\(error.localizedDescription)); sending the local text")
            return local
        }
    }

    private static func clockText(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "tr_TR")
        f.dateFormat = "HH:mm"
        return f.string(from: date)
    }
}

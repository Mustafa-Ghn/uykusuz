import Foundation
import Observation

/// Reads aloud what Claude last said in the chat the user is looking at, when
/// they ask for it (fork addition): a system-wide shortcut, or the menu. While
/// the chat waits on the user to approve a plan or answer a question, that is
/// read instead. A
/// side chat is read only while it is on the screen (`ClaudeFront`). It
/// comes in the summary's window (`SummaryPanel`), and nothing is ever read
/// on its own. Pressing again in the same chat ends the reading; pressing in
/// another chat, or once Claude has said something new, reads that instead.
@MainActor
@Observable
final class ClaudeReplyReader {
    /// How long the window stays once the reading is over, for a listen
    /// again. It would otherwise wait on the screen for its close mark.
    static let lingerAfterEnd: TimeInterval = 8
    /// As Settings and the menu show the shortcut.
    static let shortcutLabel = "\u{2303}\u{2325}D"
    nonisolated static let nothingToRead = "Okunacak bir Claude yanıtı bulunamadı."
    /// Before the chat's title in the window, for a plan.
    static let planTitle = "Plan"
    /// Before the chat's title in the window, for a question.
    static let questionTitle = "Soru"
    /// Before the chat's title in the window, for Claude's summary of it.
    static let summaryTitle = "Özet"
    /// How many summaries are kept, so asking again costs nothing.
    static let summariesKept = 5

    /// Whether some of what `reply` says is among the words on the screen,
    /// folded as `ScreenText.words` gives them: a run of words in a row, not
    /// the odd common word.
    nonisolated static func shows(_ reply: ClaudeReply, onScreen screen: [String]) -> Bool {
        let text = ClaudeReplySpeech.plain(reply.text)
        let ns = text as NSString
        let reading = SummaryPlayer.words(in: text).map { WordAligner.fold(ns.substring(with: $0)) }
        return WordAligner.align(reading: reading, screen: screen).contains { $0 != nil }
    }

    /// The window's title: the chat's, and for a plan or a question that it
    /// is one.
    static func title(of reply: ClaudeReply) -> String {
        if reply.isPlan { return "\(planTitle) · \(reply.title)" }
        if reply.isQuestion { return "\(questionTitle) · \(reply.title)" }
        return reply.title
    }

    typealias Present = @MainActor (
        _ reply: ClaudeReply,
        _ summary: ReplySummaryButton?,
        _ onFinish: @escaping @MainActor () -> Void,
        _ onClose: @escaping @MainActor () -> Void
    ) async -> Void
    /// Claude's summary of a reply's turn, asked with the key of the model.
    typealias Summarize = @Sendable (_ key: String, _ model: String, _ effort: ClaudeEffort, _ reply: ClaudeReply) async throws -> ReplyDigest

    @ObservationIgnored private let config: @MainActor () -> Config
    @ObservationIgnored private let find: @Sendable () -> ClaudeFront
    /// Whether a reply is on the screen; nil when that cannot be seen.
    @ObservationIgnored private let onScreen: @MainActor (ClaudeReply) async -> Bool?
    @ObservationIgnored private let present: Present
    @ObservationIgnored private let dismiss: @MainActor () -> Void
    @ObservationIgnored private let resume: @MainActor () -> Void
    @ObservationIgnored private let windowIsReading: @MainActor () -> Bool
    @ObservationIgnored private let setShortcut: @MainActor (Bool) -> Bool
    @ObservationIgnored private let paths: Paths
    @ObservationIgnored private let clock: @MainActor () -> Date
    @ObservationIgnored private let linger: TimeInterval
    @ObservationIgnored private let keyStore: (any AnthropicKeyStoring)?
    @ObservationIgnored private let summarize: Summarize
    @ObservationIgnored private var lingering: Task<Void, Never>?
    /// The reply in the window, or the reply whose summary is. Replacing a
    /// window closes it, and `shownID` keeps that close from counting as the
    /// user's.
    @ObservationIgnored private var shown: ClaudeReply?
    @ObservationIgnored private var shownID: UUID?
    /// The window's summary button, nil when it has none.
    @ObservationIgnored private var button: ReplySummaryButton?
    @ObservationIgnored private var summarizing: Task<Void, Never>?
    /// Kept by the model and effort that wrote them: another is asked anew.
    @ObservationIgnored private var summaries: [(reply: ClaudeReply, asker: Asker, digest: ReplyDigest)] = []

    /// The model and effort a summary is asked with.
    private struct Asker: Equatable {
        var model: String
        var effort: ClaudeEffort
    }

    private var asker: Asker {
        let config = config()
        return Asker(model: config.replySummaryModel, effort: ClaudeEffort.of(config.replySummaryEffort, or: ReplySummaryClient.defaultEffort))
    }

    /// Another app has the shortcut to itself, for Settings.
    private(set) var shortcutTaken = false

    init(
        config: @escaping @MainActor () -> Config,
        find: @escaping @Sendable () -> ClaudeFront = { ClaudeChats.front() },
        onScreen: @escaping @MainActor (ClaudeReply) async -> Bool? = { _ in nil },
        present: @escaping Present,
        dismiss: @escaping @MainActor () -> Void,
        resume: @escaping @MainActor () -> Void,
        windowIsReading: @escaping @MainActor () -> Bool,
        setShortcut: @escaping @MainActor (Bool) -> Bool,
        paths: Paths = .fromEnvironment(),
        clock: @escaping @MainActor () -> Date = { Date() },
        linger: TimeInterval = ClaudeReplyReader.lingerAfterEnd,
        keyStore: (any AnthropicKeyStoring)? = nil,
        summarize: @escaping Summarize = { key, model, effort, reply in
            try await ReplySummaryClient(key: key, model: model, effort: effort).summarize(ClaudeTurn.text(for: reply))
        }
    ) {
        self.config = config
        self.find = find
        self.onScreen = onScreen
        self.present = present
        self.dismiss = dismiss
        self.resume = resume
        self.windowIsReading = windowIsReading
        self.setShortcut = setShortcut
        self.paths = paths
        self.clock = clock
        self.linger = linger
        self.keyStore = keyStore
        self.summarize = summarize
    }

    /// Takes the shortcut, for the life of the app. Builds that read every
    /// reply on their own left them in this folder for a moment.
    func start() {
        try? FileManager.default.removeItem(at: paths.appSupport.appendingPathComponent("claude-replies", isDirectory: true))
        settingChanged()
    }

    func settingChanged() {
        let on = config().listenShortcut
        shortcutTaken = !setShortcut(on)
    }

    /// The shortcut, or the menu's "Son yanıtı dinle".
    func listen() async {
        let front = await Task.detached(priority: .userInitiated) { [find] in find() }.value
        var found = front.reply
        // A side chat whose pane is closed keeps its focus stamp: the screen
        // says whether it is still in front. Nothing is looked at otherwise.
        if front.isSideChat, let main = front.mainChat {
            if let side = found, await onScreen(side) == true {
                Log.info("claude reply: the side chat is on the screen")
            } else {
                found = main
            }
        }
        let reply = found.flatMap { ClaudeReplySpeech.plain($0.text).isEmpty ? nil : $0 }
            ?? ClaudeReply(session: "", title: "Claude", text: Self.nothingToRead, at: clock())
        if reply == shown, shownID != nil {
            if windowIsReading() { dismiss() } else { resume() }
        } else {
            show(reply)
        }
    }

    private func show(_ reply: ClaudeReply) {
        summarizing?.cancel()
        summarizing = nil
        present(reply, as: reply)
    }

    /// Puts `reply` in the window, or with `displayed` its summary.
    private func present(_ reply: ClaudeReply, as displayed: ClaudeReply) {
        let id = UUID()
        shownID = id
        shown = reply
        lingering?.cancel()
        lingering = nil
        let button = reply.session.isEmpty || keyStore == nil ? nil : makeButton(for: reply, id: id, showingSummary: displayed.isSummary)
        self.button = button
        if displayed.isSummary {
            Log.info("claude reply: reading the summary of a reply aloud")
        } else {
            Log.info("claude reply: reading \(reply.session.hasPrefix("chat:") ? "the Chat tab, " : "")\(reply.isPlan ? "a plan of " : reply.isQuestion ? "a question of " : "")\(reply.text.count) characters aloud")
        }
        Task { [weak self, present] in
            await present(displayed, button, { self?.finished(id) }, { self?.closed(id) })
        }
    }

    private func makeButton(for reply: ClaudeReply, id: UUID, showingSummary: Bool) -> ReplySummaryButton {
        let button = ReplySummaryButton(state: showingSummary ? .showingSummary : .checking) { [weak self] in
            self?.summaryTapped(reply, id)
        }
        guard !showingSummary else { return button }
        let asker = asker
        if summaries.contains(where: { $0.reply == reply && $0.asker == asker }) {
            button.set(.ready)
        } else if let keyStore {
            Task { [weak button] in
                let key = await keyStore.read()
                guard let button, button.state == .checking else { return }
                button.set(ReplySummaryButton.state(for: key))
            }
        }
        return button
    }

    /// The summary button: ask Claude for the summary, or go back to the
    /// reply from it.
    private func summaryTapped(_ reply: ClaudeReply, _ id: UUID) {
        guard id == shownID, let button else { return }
        if button.state == .showingSummary {
            present(reply, as: reply)
            return
        }
        let asker = asker
        if let kept = summaries.first(where: { $0.reply == reply && $0.asker == asker }) {
            showSummary(kept.digest, of: reply)
            return
        }
        button.set(.working)
        summarizing?.cancel()
        summarizing = Task { [weak self, keyStore, summarize] in
            let read = await keyStore?.read() ?? .none
            guard case let .key(key) = read else {
                button.set(ReplySummaryButton.state(for: read))
                return
            }
            Log.info("reply summary: asking \(asker.model) at \(asker.effort.rawValue) effort")
            do {
                let digest = try await summarize(key, asker.model, asker.effort, reply)
                guard !Task.isCancelled, let self, id == self.shownID else { return }
                Log.info("reply summary: \(digest.needsAnswer.count) to answer, \(digest.ownDecisions.count) decisions of its own")
                self.keep(digest, for: reply, by: asker)
                self.showSummary(digest, of: reply)
            } catch {
                guard !Task.isCancelled else { return }
                Log.error("reply summary: \(error.localizedDescription)")
                button.set(.failed(error.localizedDescription))
            }
        }
    }

    private func keep(_ digest: ReplyDigest, for reply: ClaudeReply, by asker: Asker) {
        summaries.removeAll { $0.reply == reply && $0.asker == asker }
        summaries.append((reply, asker, digest))
        if summaries.count > Self.summariesKept { summaries.removeFirst() }
    }

    private func showSummary(_ digest: ReplyDigest, of reply: ClaudeReply) {
        let summary = ClaudeReply(
            session: reply.session,
            title: "\(Self.summaryTitle) · \(reply.title)",
            text: digest.spoken,
            at: clock(),
            isSummary: true
        )
        present(reply, as: summary)
    }

    private func finished(_ id: UUID) {
        guard id == shownID else { return }
        lingering?.cancel()
        lingering = Task { [weak self, linger] in
            try? await Task.sleep(for: .seconds(linger))
            guard !Task.isCancelled, let self, id == self.shownID, !self.windowIsReading() else { return }
            self.dismiss()
        }
    }

    private func closed(_ id: UUID) {
        guard id == shownID else { return }
        shownID = nil
        shown = nil
        button = nil
        summarizing?.cancel()
        summarizing = nil
        lingering?.cancel()
        lingering = nil
    }
}

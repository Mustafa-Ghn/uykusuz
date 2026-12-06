import Foundation

/// The last thing Claude said in a chat (fork addition): the message its turn
/// ended on, none of the steps before it. While Claude waits on the user to
/// approve a plan, that plan; while it waits on them to answer its question,
/// that question and its choices.
struct ClaudeReply: Equatable, Sendable {
    /// The Claude Code session it is from.
    var session: String
    var title: String
    /// Markdown, as Claude wrote it (`ClaudeReplySpeech`).
    var text: String
    var at: Date
    /// The plan the chat waits on the user to approve, read instead of the
    /// last message.
    var isPlan = false
    /// The question the chat waits on the user to answer, read instead of
    /// the last message.
    var isQuestion = false
    /// Claude's summary of the turn, asked for in the window
    /// (`ReplySummaryButton`), read instead of the reply.
    var isSummary = false
}

/// The chat in front as the shortcut finds it. A side chat, which Claude's
/// desktop app opens in a pane beside the chat it came from, keeps its focus
/// stamp after its pane is closed, so it is only read while it is on the
/// screen; otherwise the chat it came from is.
struct ClaudeFront: Sendable {
    var reply: ClaudeReply?
    var isSideChat = false
    /// For a side chat, the chat it was opened from.
    var mainChat: ClaudeReply?
}

/// Finds the chat the user is looking at and what Claude last said there
/// (fork addition). Claude's desktop app stamps `lastFocusedAt` in a chat's
/// record when the user goes to it, so the newest stamp is the chat in front
/// of them. Only that stamp, the session's ids and whether it is a side chat
/// opened beside another (`spawnedFrom`, `btw`) are taken from a record, and only the
/// session's title, folder and last message from a transcript, or the plan
/// waiting on the user and that plan's file. Without any record, as with
/// Claude Code in a terminal alone, the transcript written to last stands in.
enum ClaudeChats {
    static var defaultSessionsDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Claude/claude-code-sessions", isDirectory: true)
    }

    /// Where Claude Code writes the plans it makes in plan mode.
    static var defaultPlansDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/plans", isDirectory: true)
    }

    /// The tool Claude hands a plan in with, to wait there for the user's approval.
    static let planTool = "ExitPlanMode"
    /// The tool Claude asks the user a question with, choices and all, to
    /// wait there for their answer.
    static let questionTool = "AskUserQuestion"
    /// A plan file bigger than this is not read; the plan Claude handed in is.
    static let planFileBytes = 1 << 20

    static func lastReply(
        sessions: URL = defaultSessionsDirectory,
        projects: URL = ClaudeDigest.defaultProjectsDirectory,
        plans: URL = defaultPlansDirectory
    ) -> ClaudeReply? {
        front(sessions: sessions, projects: projects, plans: plans).reply
    }

    /// What the shortcut reads: the Chat tab of Claude's app when that is in
    /// front (`ClaudeChatTab`), otherwise the Claude Code chat in front.
    static func frontWithChatTab() -> ClaudeFront {
        ClaudeChatTab.front() ?? front()
    }

    /// The chat in front, and for a side chat the chat it came from too.
    static func front(
        sessions: URL = defaultSessionsDirectory,
        projects: URL = ClaudeDigest.defaultProjectsDirectory,
        plans: URL = defaultPlansDirectory
    ) -> ClaudeFront {
        func read(_ session: String) -> ClaudeReply? {
            transcript(of: session, in: projects).flatMap { reply(in: $0, plans: plans) }
        }
        guard let focus = focusedChat(in: sessions) else {
            return ClaudeFront(reply: newestTranscript(in: projects).flatMap { reply(in: $0, plans: plans) })
        }
        var shown = read(focus.session)
        // A session this one started shows its plan or question in this chat
        // ("Request from …") while it waits on the user, below what this chat
        // said, so that is what the user sees last. The chat's own plan or
        // question still comes first.
        if shown?.isPlan != true, shown?.isQuestion != true,
           let asked = focus.startedSessions.compactMap(read).filter({ $0.isPlan || $0.isQuestion }).max(by: { $0.at < $1.at }) {
            shown = asked
        }
        return ClaudeFront(
            reply: shown,
            isSideChat: focus.isSideChat,
            mainChat: focus.mainSession.flatMap(read)
        )
    }

    struct Focus: Equatable {
        var session: String
        var isSideChat = false
        /// For a side chat: the chat it was opened from, or without its record
        /// the newest focused chat that is not a side chat.
        var mainSession: String?
        /// Sessions the chat started (`start_session`), which ask for the
        /// user's answer inside it.
        var startedSessions: [String] = []
    }

    /// The session of the chat with the newest focus stamp, from the records
    /// at `<account>/<organization>/local_<id>.json`.
    static func focusedSession(in sessions: URL) -> String? {
        focusedChat(in: sessions)?.session
    }

    static func focusedChat(in sessions: URL) -> Focus? {
        struct Record {
            var focus: Double
            var id: String?
            var session: String
            var openedFrom: String?
            var startedBy: String?
        }
        var records: [Record] = []
        for account in children(of: sessions) {
            for organization in children(of: account) {
                for file in children(of: organization) where file.lastPathComponent.hasPrefix("local_") && file.pathExtension == "json" {
                    guard let data = try? Data(contentsOf: file),
                          let record = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                          let session = record["cliSessionId"] as? String else { continue }
                    // A started session the user never went to has no stamp.
                    let focus = record["lastFocusedAt"] as? Double ?? 0
                    let spawn = record["spawnedFrom"] as? [String: Any]
                    // Only a side chat in a pane (`btw`) is read by what is on
                    // the screen; a session another one started is also marked
                    // `sideSession` but opens as a chat of its own.
                    let inPane = spawn?["sideSession"] as? Bool == true && spawn?["btw"] as? Bool == true
                    let openedFrom = inPane ? spawn?["sessionId"] as? String ?? "" : nil
                    let startedBy = inPane || record["isArchived"] as? Bool == true ? nil : spawn?["sessionId"] as? String
                    records.append(Record(focus: focus, id: record["sessionId"] as? String, session: session, openedFrom: openedFrom, startedBy: startedBy))
                }
            }
        }
        records.sort { $0.focus > $1.focus }
        guard let front = records.first, front.focus > 0 else { return nil }
        let started = front.id.map { id in records.filter { $0.startedBy == id }.map(\.session) } ?? []
        guard let from = front.openedFrom else { return Focus(session: front.session, startedSessions: started) }
        let main = records.first { $0.id != nil && $0.id == from } ?? records.first { $0.openedFrom == nil && $0.focus > 0 }
        return Focus(session: front.session, isSideChat: true, mainSession: main?.session)
    }

    static func transcript(of session: String, in projects: URL) -> URL? {
        // It goes into a path.
        guard ClaudeHookCommand.markerName(session) == "\(session).json" else { return nil }
        return children(of: projects)
            .map { $0.appendingPathComponent("\(session).jsonl") }
            .first { FileManager.default.fileExists(atPath: $0.path) }
    }

    static func newestTranscript(in projects: URL) -> URL? {
        func modified(_ file: URL) -> Date {
            (try? file.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
        }
        return children(of: projects)
            .flatMap(children(of:))
            .filter { $0.pathExtension == "jsonl" && !$0.lastPathComponent.hasPrefix("agent-") }
            .max { modified($0) < modified($1) }
    }

    /// What the shortcut reads in a transcript: the plan Claude waits on the
    /// user to approve or the question it waits on them to answer, or else
    /// what Claude last said. nil when Claude has
    /// said nothing.
    static func reply(in file: URL, plans: URL = defaultPlansDirectory) -> ClaudeReply? {
        guard let data = ClaudeDigest.tail(of: file) else { return nil }
        let lines = data.split(separator: UInt8(ascii: "\n"))
        guard let said = pendingCall(in: lines, plans: plans) ?? lastMessage(in: lines) else { return nil }
        return ClaudeReply(
            session: file.deletingPathExtension().lastPathComponent,
            title: title(in: lines) ?? said.folder ?? "Claude",
            text: said.text,
            at: said.at ?? Date(),
            isPlan: said.isPlan,
            isQuestion: said.isQuestion
        )
    }

    private struct Said {
        var text: String
        var at: Date?
        var folder: String?
        var isPlan = false
        var isQuestion = false
    }

    /// What Claude last said. A message is one line per block, sharing the
    /// message's id, and walking back from the end the first with text is the
    /// last thing on the screen: a message that only runs tools says nothing.
    private static func lastMessage(in lines: [Data.SubSequence]) -> Said? {
        var texts: [String] = []
        var message: String?
        var at: Date?
        var folder: String?
        for line in lines.reversed() where line.range(of: assistantMark) != nil {
            guard let entry = object(line), isClaude(entry), let body = entry["message"] as? [String: Any] else { continue }
            let id = body["id"] as? String
            if !texts.isEmpty, id == nil || id != message { break }
            let blocks = (body["content"] as? [[String: Any]] ?? []).compactMap { block -> String? in
                guard block["type"] as? String == "text",
                      let text = (block["text"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
                return text
            }
            guard !blocks.isEmpty else { continue }
            if texts.isEmpty {
                message = id
                at = timestamp(of: entry)
                folder = Self.folder(of: entry)
            }
            texts.insert(contentsOf: blocks, at: 0)
        }
        guard !texts.isEmpty else { return nil }
        return Said(text: texts.joined(separator: "\n\n"), at: at, folder: folder)
    }

    /// The plan the chat waits on the user to approve, or the question it
    /// waits on them to answer: Claude's last message hands one in
    /// (`planTool`, `questionTool`) and nothing has answered that call yet.
    /// Approving or turning the plan down, or answering the question, answers
    /// it, so neither is read again once the chat goes on. A plan is read from
    /// its file, which the user may have changed since, when that is one of
    /// Claude Code's plans; otherwise it is the text Claude handed in.
    private static func pendingCall(in lines: [Data.SubSequence], plans: URL) -> Said? {
        var answered: Set<String> = []
        var seen = false
        var message: String?
        for line in lines.reversed() where line.range(of: assistantMark) != nil || line.range(of: userMark) != nil {
            guard let entry = object(line), entry["isSidechain"] as? Bool != true else { continue }
            if entry["type"] as? String == "user" {
                // The answers to the tools of Claude's last message come after
                // it; anything else from the user means the chat went on.
                let blocks = (entry["message"] as? [String: Any])?["content"] as? [[String: Any]] ?? []
                let results = blocks.filter { $0["type"] as? String == "tool_result" }
                guard !results.isEmpty, results.count == blocks.count else { return nil }
                answered.formUnion(results.compactMap { $0["tool_use_id"] as? String })
                continue
            }
            guard isClaude(entry), let body = entry["message"] as? [String: Any] else { continue }
            let id = body["id"] as? String
            if seen, id == nil || id != message { return nil }
            seen = true
            message = id
            for block in body["content"] as? [[String: Any]] ?? [] where block["type"] as? String == "tool_use" {
                let name = block["name"] as? String
                guard name == planTool || name == questionTool,
                      let call = block["id"] as? String, !answered.contains(call) else { continue }
                let input = block["input"] as? [String: Any] ?? [:]
                if name == questionTool {
                    guard let asked = questions(input) else { continue }
                    return Said(text: asked, at: timestamp(of: entry), folder: folder(of: entry), isQuestion: true)
                }
                guard let plan = planFile(input["planFilePath"] as? String, plans: plans) ?? nonEmpty(input["plan"] as? String) else { continue }
                return Said(text: plan, at: timestamp(of: entry), folder: folder(of: entry), isPlan: true)
            }
        }
        return nil
    }

    /// The questions Claude asks, as markdown to read: each question, then its
    /// choices one per item, a choice's label and what it would do. nil when
    /// no question has any text.
    static func questions(_ input: [String: Any]) -> String? {
        let asked = (input["questions"] as? [[String: Any]] ?? []).compactMap { question -> String? in
            guard let text = nonEmpty(question["question"] as? String) else { return nil }
            let choices = (question["options"] as? [[String: Any]] ?? []).compactMap { option -> String? in
                guard let label = nonEmpty(option["label"] as? String) else { return nil }
                guard let detail = nonEmpty(option["description"] as? String) else { return "- \(label)" }
                return "- \(label): \(detail)"
            }
            return ([text] + choices).joined(separator: "\n")
        }
        return asked.isEmpty ? nil : asked.joined(separator: "\n\n")
    }

    /// A plan's own file, when it is one of Claude Code's: a markdown file in
    /// its plans folder and not too big for a plan. No other file is read.
    private static func planFile(_ path: String?, plans: URL) -> String? {
        guard let path, path.hasPrefix("/") else { return nil }
        let file = URL(fileURLWithPath: path).standardizedFileURL
        guard file.pathExtension == "md",
              file.deletingLastPathComponent().path == plans.standardizedFileURL.path,
              let values = try? file.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
              values.isRegularFile == true, let size = values.fileSize, size <= planFileBytes,
              let data = try? Data(contentsOf: file) else { return nil }
        return nonEmpty(String(data: data, encoding: .utf8))
    }

    /// The chat's newest title in the transcript.
    private static func title(in lines: [Data.SubSequence]) -> String? {
        for line in lines.reversed() where line.range(of: titleMark) != nil {
            if let found = object(line)?["customTitle"] as? String, !found.isEmpty { return found }
        }
        return nil
    }

    private static let titleMark = Data("customTitle".utf8)
    private static let assistantMark = Data("\"assistant\"".utf8)
    private static let userMark = Data("\"user\"".utf8)

    private static func object(_ line: Data.SubSequence) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: Data(line))) as? [String: Any]
    }

    /// What Claude wrote in the chat itself: not a subagent's line, an API
    /// error or one Claude Code made up.
    private static func isClaude(_ entry: [String: Any]) -> Bool {
        entry["type"] as? String == "assistant"
            && entry["isSidechain"] as? Bool != true
            && entry["isApiErrorMessage"] as? Bool != true
            && (entry["message"] as? [String: Any])?["model"] as? String != "<synthetic>"
    }

    private static func timestamp(of entry: [String: Any]) -> Date? {
        (entry["timestamp"] as? String).flatMap(ClaudeDigest.timestamp)
    }

    private static func folder(of entry: [String: Any]) -> String? {
        (entry["cwd"] as? String).flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0).lastPathComponent }
    }

    private static func nonEmpty(_ text: String?) -> String? {
        guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        return text
    }

    private static func children(of folder: URL) -> [URL] {
        (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
    }
}

/// `Uykusuz --last-reply`: prints which chat the shortcut would read and what
/// it would say, to check either in silence.
enum LastReplyCommand {
    static let flag = "--last-reply"
    static let planLine = "Onayınızı bekleyen plan okunur."
    static let questionLine = "Yanıtınızı bekleyen soru okunur."

    static let sideChatLine = "Bu bir yan sohbet: ekranda görünmüyorsa açıldığı sohbet okunur."

    static func run(_ arguments: [String], find: () -> ClaudeFront = { ClaudeChats.frontWithChatTab() }) -> Int32? {
        guard arguments.first == flag else { return nil }
        let front = find()
        guard let reply = front.reply else {
            print(ClaudeReplyReader.nothingToRead)
            return 0
        }
        print("Sohbet: \(reply.title)")
        if front.isSideChat { print(sideChatLine) }
        if reply.isPlan { print(planLine) }
        if reply.isQuestion { print(questionLine) }
        print("")
        print(ClaudeReplySpeech.plain(reply.text))
        return 0
    }
}

/// Claude's markdown as something to listen to (fork addition): the marks
/// are dropped, a code block is named instead of spelled out, a link is its
/// text and a path its file name. Each paragraph, heading and list item is
/// one line, and one that does not end a sentence gets a period so the voice
/// pauses there.
enum ClaudeReplySpeech {
    static let codeBlock = "Kod bloğu atlandı."
    static let link = "bağlantı"

    static func plain(_ markdown: String) -> String {
        var lines: [String] = []
        var paragraph: [String] = []
        var inFence = false

        func endParagraph() {
            guard !paragraph.isEmpty else { return }
            lines.append(paragraph.joined(separator: " "))
            paragraph.removeAll()
        }
        func addOwnLine(_ text: String) {
            endParagraph()
            let spoken = inline(text)
            if !spoken.isEmpty { lines.append(endingASentence(spoken)) }
        }

        for raw in markdown.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("```") || line.hasPrefix("~~~") {
                if !inFence { addOwnLine(codeBlock) }
                inFence.toggle()
            } else if inFence {
                continue
            } else if line.isEmpty {
                endParagraph()
            } else if isRule(line) || isTableDivider(line) {
                endParagraph()
            } else if let rest = withoutPrefix(headingPrefix, line) ?? withoutPrefix(bulletPrefix, line) {
                addOwnLine(rest)
            } else if numberedPrefix.firstMatch(in: line) {
                addOwnLine(line)
            } else if line.hasPrefix("|") {
                addOwnLine(tableCells(line).joined(separator: ", "))
            } else {
                let spoken = inline(withoutPrefix(quotePrefix, line) ?? line)
                if !spoken.isEmpty { paragraph.append(spoken) }
            }
        }
        endParagraph()
        return lines.joined(separator: "\n")
    }

    // MARK: Lines

    private static let headingPrefix = Pattern(#"^#{1,6}\s+"#)
    private static let bulletPrefix = Pattern(#"^[-*+]\s+(\[[ xX]\]\s+)?"#)
    private static let numberedPrefix = Pattern(#"^\d+[.)]\s+"#)
    private static let quotePrefix = Pattern(#"^>+\s?"#)
    private static let rule = Pattern(#"^([-*_])\s*(\1\s*){2,}$"#)
    private static let tableDivider = Pattern(#"^\|?\s*:?-+:?\s*(\|\s*:?-+:?\s*)*\|?$"#)

    private static func withoutPrefix(_ prefix: Pattern, _ line: String) -> String? {
        prefix.firstMatch(in: line) ? prefix.replacing(in: line, with: "") : nil
    }

    private static func isRule(_ line: String) -> Bool { rule.firstMatch(in: line) }

    private static func isTableDivider(_ line: String) -> Bool {
        line.contains("-") && tableDivider.firstMatch(in: line)
    }

    private static func tableCells(_ line: String) -> [String] {
        line.split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    private static func endingASentence(_ text: String) -> String {
        guard let last = text.last, !".!?:;\u{2026}".contains(last) else { return text }
        return text + "."
    }

    // MARK: Within a line

    /// In this order: a link's address and a code span's marks go before a
    /// path is shortened, and a bare address after the links are done.
    private static let replacements: [(Pattern, String)] = [
        (Pattern(#"!?\[([^\]]*)\]\([^)]*\)"#), "$1"),
        (Pattern(#"`+([^`]+)`+"#), "$1"),
        (Pattern(#"https?://[^\s)]+"#), link),
        (Pattern(#"(?:[\w.~-]*/)+([\w-]+\.[A-Za-z]\w*)"#), "$1"),
        (Pattern(#"(?=[\w.~/-]*\p{L})(?:[\w.~-]*/){2,}([\w.-]+)/?"#), "$1"),
        (Pattern(#"([\w-]+\.[A-Za-z]\w*):\d+(?:-\d+)?"#), "$1"),
        (Pattern(#"\*\*(.+?)\*\*"#), "$1"),
        (Pattern(#"(?<!\w)__(?=\S)(.+?)(?<=\S)__(?!\w)"#), "$1"),
        (Pattern(#"(?<![\w*])\*(?=\S)(.+?)(?<=\S)\*(?![\w*])"#), "$1"),
        (Pattern(#"(?<!\w)_(?=\S)(.+?)(?<=\S)_(?!\w)"#), "$1"),
        (Pattern(#"~~(.+?)~~"#), "$1"),
    ]

    private static func inline(_ text: String) -> String {
        replacements.reduce(text) { $1.0.replacing(in: $0, with: $1.1) }
            .trimmingCharacters(in: .whitespaces)
    }

    private struct Pattern: @unchecked Sendable {
        let regex: NSRegularExpression

        init(_ pattern: String) {
            // Fixed strings, covered by the tests.
            regex = try! NSRegularExpression(pattern: pattern)
        }

        func firstMatch(in text: String) -> Bool {
            regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
        }

        func replacing(in text: String, with template: String) -> String {
            regex.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: template)
        }
    }
}

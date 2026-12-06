import Foundation

/// The chat's last turn as Claude is asked to summarize it (`ReplySummaryClient`):
/// what the user last asked, what Claude said along the way, and its steps by
/// name (a command's own description, the name of a file it changed, a
/// question it asked, a plan it handed in). Command lines, their output, file
/// contents and tool results are left out. A Chat tab reply has no transcript,
/// so only the reply itself goes.
enum ClaudeTurn {
    /// Bounds what one request carries; a turn longer than this loses its
    /// oldest steps, never the user's request or Claude's last words.
    static let maxCharacters = 60_000
    static let maxPromptCharacters = 4_000
    static let maxPlanCharacters = 8_000
    static let skipped = "(Önceki adımlar uzun olduğu için atlandı.)"

    /// The text for `reply`: its turn from the transcript when there is one,
    /// otherwise the reply alone.
    static func text(
        for reply: ClaudeReply,
        projects: URL = ClaudeDigest.defaultProjectsDirectory,
        plans: URL = ClaudeChats.defaultPlansDirectory
    ) -> String {
        if !reply.session.hasPrefix("chat:"),
           let file = ClaudeChats.transcript(of: reply.session, in: projects),
           let turn = text(in: file, title: reply.title) {
            return turn
        }
        return "Sohbet: \(reply.title)\n\nClaude'un son mesajı:\n\(reply.text)"
    }

    /// The last turn in a transcript, or nil when Claude said and did nothing
    /// in it.
    static func text(in file: URL, title: String) -> String? {
        guard let data = ClaudeDigest.tail(of: file) else { return nil }
        let entries = data.split(separator: UInt8(ascii: "\n")).compactMap { line in
            (try? JSONSerialization.jsonObject(with: Data(line))) as? [String: Any]
        }.filter { $0["isSidechain"] as? Bool != true }
        let start = entries.lastIndex { prompt(in: $0) != nil }
        let request = start.flatMap { prompt(in: entries[$0]) }
        var steps: [String] = []
        for entry in entries[(start.map { $0 + 1 } ?? 0)...] where isClaude(entry) {
            let blocks = (entry["message"] as? [String: Any])?["content"] as? [[String: Any]] ?? []
            for block in blocks {
                if let step = step(block) { steps.append(step) }
            }
        }
        guard !steps.isEmpty else { return nil }
        var head = "Sohbet: \(title)"
        if let request {
            head += "\n\nKullanıcının son isteği:\n" + ClaudeDigest.clip(request, to: maxPromptCharacters, keepingEnd: false)
        } else {
            head += "\n\nKullanıcının son isteği dökümün başında kalmış, okunamadı."
        }
        return head + "\n\nClaude'un bu turdaki mesajları ve adımları, sırasıyla:\n" + fitted(steps, room: maxCharacters - head.count)
    }

    /// What the user typed, without what Claude Code adds to it; nil for an
    /// entry that is not the user's own message (a tool's result, a note
    /// Claude Code made).
    static func prompt(in entry: [String: Any]) -> String? {
        guard entry["type"] as? String == "user", entry["isMeta"] as? Bool != true,
              let message = entry["message"] as? [String: Any] else { return nil }
        let text: String
        if let plain = message["content"] as? String {
            text = plain
        } else if let blocks = message["content"] as? [[String: Any]],
                  !blocks.contains(where: { $0["type"] as? String == "tool_result" }) {
            text = blocks.filter { $0["type"] as? String == "text" }.compactMap { $0["text"] as? String }.joined(separator: "\n")
        } else {
            return nil
        }
        let cleaned = reminders.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? nil : cleaned
    }

    private static let reminders = try! NSRegularExpression(pattern: #"<system-reminder>[\s\S]*?</system-reminder>"#)

    /// One line for a block of Claude's: its words, or the step by name.
    static func step(_ block: [String: Any]) -> String? {
        switch block["type"] as? String {
        case "text":
            guard let text = (block["text"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
            return "Claude: \(text)"
        case "tool_use":
            let name = block["name"] as? String ?? ""
            let input = block["input"] as? [String: Any] ?? [:]
            switch name {
            case "Bash":
                guard let description = nonEmpty(input["description"] as? String) else { return "[Komut çalıştırdı]" }
                return "[Komut: \(ClaudeDigest.clip(description, to: 200, keepingEnd: false))]"
            case "Edit", "MultiEdit", "NotebookEdit":
                return "[Dosyayı değiştirdi: \(fileName(input))]"
            case "Write":
                return "[Dosyayı yazdı: \(fileName(input))]"
            case ClaudeChats.questionTool:
                return ClaudeChats.questions(input).map { "[Kullanıcıya soru sordu]\n\($0)" }
            case ClaudeChats.planTool:
                guard let plan = nonEmpty(input["plan"] as? String) else { return "[Onay için plan sundu]" }
                return "[Onay için plan sundu]\n" + String(plan.prefix(maxPlanCharacters))
            case "Agent", "Task":
                return "[Alt ajan çalıştırdı: \(nonEmpty(input["description"] as? String) ?? "açıklamasız")]"
            case "":
                return nil
            default:
                return "[Araç: \(name)]"
            }
        default:
            return nil
        }
    }

    /// The steps joined, the same tool used again and again in a row counted
    /// once, and the oldest left out when they do not fit in `room`.
    static func fitted(_ steps: [String], room: Int) -> String {
        var lines: [String] = []
        var repeats = 0
        for step in steps {
            if let last = lines.last, last == step, step.hasPrefix("[Araç:") {
                repeats += 1
                continue
            }
            if repeats > 0, let last = lines.popLast() {
                lines.append("\(last) ×\(repeats + 1)")
            }
            repeats = 0
            lines.append(step)
        }
        if repeats > 0, let last = lines.popLast() { lines.append("\(last) ×\(repeats + 1)") }
        var kept: [String] = []
        var used = 0
        for line in lines.reversed() {
            let cost = line.count + 2
            if used + cost > room, !kept.isEmpty {
                kept.insert(skipped, at: 0)
                break
            }
            // The last message alone may be longer than the room: its end stays.
            kept.insert(used + cost > room ? "…" + String(line.suffix(max(room - 1, 0))) : line, at: 0)
            used += cost
        }
        return kept.joined(separator: "\n\n")
    }

    private static func isClaude(_ entry: [String: Any]) -> Bool {
        entry["type"] as? String == "assistant"
            && entry["isApiErrorMessage"] as? Bool != true
            && (entry["message"] as? [String: Any])?["model"] as? String != "<synthetic>"
    }

    private static func fileName(_ input: [String: Any]) -> String {
        let path = (input["file_path"] as? String) ?? (input["notebook_path"] as? String) ?? ""
        return path.isEmpty ? "adı yok" : URL(fileURLWithPath: path).lastPathComponent
    }

    private static func nonEmpty(_ text: String?) -> String? {
        guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        return text
    }
}

/// Work Claude left running when its turn ended: a command, an agent or a
/// workflow it started in the background, which tells Claude when it is
/// done (a `<task-notification>`) and so starts its next turn. A turn that
/// ended on such work is not a finished task, however long the work takes.
enum ClaudeBackgroundWork {
    /// Work started longer ago than this is taken for lost: its notice may
    /// have gone with a restart.
    static let maxAge: TimeInterval = 6 * 3600
    static let startedMarks = ["running in background with ID", "Async agent launched", "You will be notified when it completes"]
    static let endedStatuses: Set<String> = ["completed", "failed", "killed", "stopped", "cancelled", "error"]

    /// How many background tasks of the session's transcript are still running.
    static func running(session: String, projects: URL = ClaudeDigest.defaultProjectsDirectory, now: Date = Date()) -> Int {
        guard let file = ClaudeChats.transcript(of: session, in: projects) else { return 0 }
        return running(in: file, now: now)
    }

    static func running(in file: URL, now: Date = Date()) -> Int {
        guard let data = ClaudeDigest.tail(of: file) else { return 0 }
        var started: [String: Date] = [:]
        var calls: [String: (background: Bool, at: Date?)] = [:]
        var ended: Set<String> = []
        for line in data.split(separator: UInt8(ascii: "\n")) {
            guard let entry = (try? JSONSerialization.jsonObject(with: Data(line))) as? [String: Any],
                  entry["isSidechain"] as? Bool != true,
                  let message = entry["message"] as? [String: Any] else { continue }
            let at = (entry["timestamp"] as? String).flatMap(ClaudeDigest.timestamp)
            if let text = message["content"] as? String {
                ended.formUnion(endedCalls(in: text))
                continue
            }
            for block in message["content"] as? [[String: Any]] ?? [] {
                switch block["type"] as? String {
                case "tool_use":
                    guard let id = block["id"] as? String else { continue }
                    let input = block["input"] as? [String: Any] ?? [:]
                    calls[id] = (input["run_in_background"] as? Bool == true, at)
                case "tool_result":
                    guard let id = block["tool_use_id"] as? String, block["is_error"] as? Bool != true else { continue }
                    let text = Self.text(of: block["content"])
                    if calls[id]?.background == true || startedMarks.contains(where: text.contains) {
                        started[id] = calls[id]?.at ?? at ?? now
                    }
                case "text":
                    ended.formUnion(endedCalls(in: block["text"] as? String ?? ""))
                default:
                    continue
                }
            }
        }
        return started.filter { !ended.contains($0.key) && now.timeIntervalSince($0.value) < maxAge }.count
    }

    /// The calls a `<task-notification>` in `text` says are over.
    static func endedCalls(in text: String) -> Set<String> {
        guard text.contains("<task-notification>") else { return [] }
        var calls: Set<String> = []
        let ns = text as NSString
        for match in notification.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            let body = ns.substring(with: match.range(at: 1))
            guard let call = value("tool-use-id", in: body) else { continue }
            if let status = value("status", in: body), !endedStatuses.contains(status) { continue }
            calls.insert(call)
        }
        return calls
    }

    private static let notification = try! NSRegularExpression(pattern: #"<task-notification>([\s\S]*?)</task-notification>"#)

    private static func value(_ tag: String, in body: String) -> String? {
        guard let open = body.range(of: "<\(tag)>"), let close = body.range(of: "</\(tag)>", range: open.upperBound..<body.endIndex) else { return nil }
        let value = body[open.upperBound..<close.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }

    private static func text(of content: Any?) -> String {
        if let text = content as? String { return text }
        return (content as? [[String: Any]] ?? []).compactMap { $0["text"] as? String }.joined(separator: "\n")
    }
}

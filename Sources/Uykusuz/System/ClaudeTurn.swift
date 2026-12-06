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

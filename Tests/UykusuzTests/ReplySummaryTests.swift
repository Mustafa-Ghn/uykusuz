import XCTest
@testable import Uykusuz

final class ReplySummaryClientTests: XCTestCase {
    func testTheRequestAsksOpusAtItsHighestEffortForTheThreeParts() throws {
        let request = try ReplySummaryClient(key: "sk-ant-test").request("döküm", fallbacks: true)
        XCTAssertEqual(request.url?.host, "api.anthropic.com")
        XCTAssertEqual(request.value(forHTTPHeaderField: "x-api-key"), "sk-ant-test")
        XCTAssertEqual(request.value(forHTTPHeaderField: "anthropic-beta"), ReplySummaryClient.fallbackBeta)
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(request.httpBody)) as? [String: Any])
        XCTAssertEqual(body["model"] as? String, "claude-opus-5-5")
        XCTAssertNil(body["thinking"], "Opus 5.5 always thinks; effort sets how much")
        XCTAssertNil(body["temperature"])
        XCTAssertEqual(body["fallbacks"] as? String, "default")
        let output = try XCTUnwrap(body["output_config"] as? [String: Any])
        XCTAssertEqual(output["effort"] as? String, "max")
        let schema = try XCTUnwrap((output["format"] as? [String: Any])?["schema"] as? [String: Any])
        XCTAssertEqual(Set(schema["required"] as? [String] ?? []), ["summary", "needs_answer", "own_decisions"])
        let messages = try XCTUnwrap(body["messages"] as? [[String: Any]])
        XCTAssertEqual(messages.first?["content"] as? String, "döküm")
    }

    func testWithoutFallbacksNeitherTheHeaderNorTheFieldGoes() throws {
        let request = try ReplySummaryClient(key: "k").request("x", fallbacks: false)
        XCTAssertNil(request.value(forHTTPHeaderField: "anthropic-beta"))
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(request.httpBody)) as? [String: Any])
        XCTAssertNil(body["fallbacks"])
    }

    private func reply(_ blocks: String, stop: String = "end_turn") -> Data {
        Data(#"{"content":[\#(blocks)],"stop_reason":"\#(stop)"}"#.utf8)
    }

    private let answer = #"{\"summary\":\"Bitti.\",\"needs_answer\":[\"Onaylıyor musunuz?\"],\"own_decisions\":[\"Testi atladı.\"]}"#

    func testTheAnswerIsReadPastThinkingAndAFallback() throws {
        let data = reply(#"{"type":"thinking","thinking":""},{"type":"text","text":"{\"summary\":\"yarım"},{"type":"fallback"},{"type":"text","text":"\#(answer)"}"#)
        let digest = try ReplySummaryClient.parse(data: data, status: 200)
        XCTAssertEqual(digest, ReplyDigest(summary: "Bitti.", needsAnswer: ["Onaylıyor musunuz?"], ownDecisions: ["Testi atladı."]))
    }

    func testARefusalAnErrorAndAnEmptyAnswerAreTold() {
        XCTAssertThrowsError(try ReplySummaryClient.parse(data: reply("", stop: "refusal"), status: 200)) {
            XCTAssertEqual($0 as? SummaryError, .refusal)
        }
        XCTAssertThrowsError(try ReplySummaryClient.parse(data: Data(#"{"error":{"message":"bad key"}}"#.utf8), status: 401)) {
            XCTAssertEqual($0 as? SummaryError, .http(401, "bad key"))
        }
        let blank = reply(#"{"type":"text","text":"{\"summary\":\" \",\"needs_answer\":[],\"own_decisions\":[]}"}"#)
        XCTAssertThrowsError(try ReplySummaryClient.parse(data: blank, status: 200)) {
            XCTAssertEqual($0 as? SummaryError, .empty)
        }
        XCTAssertThrowsError(try ReplySummaryClient.parse(data: reply("", stop: "max_tokens"), status: 200)) {
            XCTAssertEqual($0 as? SummaryError, .empty)
        }
    }

    func testAnAPIThatRefusesFallbacksIsAskedAgainWithout() async throws {
        final class Sent: @unchecked Sendable { var fallbacks: [Bool] = [] }
        let sent = Sent()
        var client = ReplySummaryClient(key: "k")
        let answer = answer
        client.send = { request in
            let first = request.value(forHTTPHeaderField: "anthropic-beta") != nil
            sent.fallbacks.append(first)
            let url = request.url!
            if first {
                return (Data(#"{"error":{"message":"fallbacks: not available"}}"#.utf8), HTTPURLResponse(url: url, statusCode: 400, httpVersion: nil, headerFields: nil)!)
            }
            return (Data(#"{"content":[{"type":"text","text":"\#(answer)"}],"stop_reason":"end_turn"}"#.utf8), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        let digest = try await client.summarize("x")
        XCTAssertEqual(sent.fallbacks, [true, false])
        XCTAssertEqual(digest.summary, "Bitti.")
    }

    func testTheSpokenTextNumbersWhatWaitsAndLeavesOutNoDecisions() {
        let digest = ReplyDigest(summary: " İş bitti. ", needsAnswer: ["Birinci?", " ", "İkinci?"], ownDecisions: [])
        XCTAssertEqual(digest.spoken, "İş bitti.\n\n\(ReplyDigest.needsAnswerTitle)\n1. Birinci?\n2. İkinci?")
        // As the window shows it: one line each, numbers kept.
        XCTAssertEqual(ClaudeReplySpeech.plain(digest.spoken), "İş bitti.\n\(ReplyDigest.needsAnswerTitle)\n1. Birinci?\n2. İkinci?")
    }
}

final class ClaudeEffortTests: XCTestCase {
    private func body(_ request: URLRequest) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(request.httpBody)) as? [String: Any])
    }

    func testEachClientSendsTheChosenEffortWithRoomForIt() throws {
        let away = try body(AnthropicSummaryClient(key: "k", model: "claude-opus-5-5", effort: .high).request(text: "x"))
        XCTAssertEqual((away["output_config"] as? [String: Any])?["effort"] as? String, "high")
        XCTAssertEqual(away["max_tokens"] as? Int, 16_000)
        let advice = try body(AnthropicAdviceClient(key: "k", model: "claude-opus-5-5", effort: .xhigh).request("x", fallbacks: false))
        XCTAssertEqual((advice["output_config"] as? [String: Any])?["effort"] as? String, "xhigh")
        XCTAssertEqual(advice["max_tokens"] as? Int, 32_000)
        let reply = try body(ReplySummaryClient(key: "k", model: "claude-sonnet-5-5", effort: .low).request("x", fallbacks: true))
        XCTAssertEqual(reply["model"] as? String, "claude-sonnet-5-5")
        XCTAssertEqual((reply["output_config"] as? [String: Any])?["effort"] as? String, "low")
        XCTAssertEqual(reply["max_tokens"] as? Int, ReplySummaryClient.maxTokens)
    }

    func testTheDefaultsKeepTheSummaryLowAndTheReplySummaryAtTheTop() {
        let config = Config()
        XCTAssertEqual(config.summaryEffort, "low")
        XCTAssertEqual(config.replySummaryModel, "claude-opus-5-5")
        XCTAssertEqual(config.replySummaryEffort, "max")
    }

    func testAnOlderSettingsFileGetsTheDefaultsAndAnUnknownEffortFallsBack() throws {
        let config = try JSONDecoder().decode(Config.self, from: Data("{}".utf8))
        XCTAssertEqual(config.summaryEffort, "low")
        XCTAssertEqual(config.replySummaryEffort, "max")
        XCTAssertEqual(ClaudeEffort.of("ultra", or: .low), .low)
        XCTAssertEqual(ClaudeEffort.of("xhigh", or: .low), .xhigh)
    }

    func testHaikuIsAskedWithoutFallbacks() async throws {
        final class Sent: @unchecked Sendable { var beta: [String?] = [] }
        let sent = Sent()
        var client = ReplySummaryClient(key: "k", model: "claude-haiku-5-5", effort: .low)
        client.send = { request in
            sent.beta.append(request.value(forHTTPHeaderField: "anthropic-beta"))
            let answer = #"{"content":[{"type":"text","text":"{\"summary\":\"Bitti.\",\"needs_answer\":[],\"own_decisions\":[]}"}],"stop_reason":"end_turn"}"#
            return (Data(answer.utf8), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        _ = try await client.summarize("x")
        XCTAssertEqual(sent.beta, [nil])
    }
}

final class ClaudeBackgroundWorkTests: XCTestCase {
    private func write(_ lines: [[String: Any]]) throws -> URL {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("uykusuz-bg-\(UUID().uuidString).jsonl")
        let text = try lines.map { String(decoding: try JSONSerialization.data(withJSONObject: $0), as: UTF8.self) }.joined(separator: "\n")
        try text.write(to: file, atomically: true, encoding: .utf8)
        return file
    }

    private let at = "2026-12-06T10:00:00Z"
    private var now: Date { ClaudeDigest.timestamp(at)!.addingTimeInterval(60) }

    private func call(_ id: String, background: Bool = false) -> [String: Any] {
        ["type": "assistant", "timestamp": at, "message": ["content": [["type": "tool_use", "id": id, "name": "Bash", "input": ["command": "x", "run_in_background": background]]]]]
    }

    private func result(_ id: String, _ text: String) -> [String: Any] {
        ["type": "user", "timestamp": at, "message": ["content": [["type": "tool_result", "tool_use_id": id, "content": text]]]]
    }

    private func notice(_ id: String, status: String = "completed") -> [String: Any] {
        ["type": "user", "timestamp": at, "message": ["content": "<task-notification>\n<task-id>b1</task-id>\n<tool-use-id>\(id)</tool-use-id>\n<status>\(status)</status>\n</task-notification>"]]
    }

    func testAStartedCommandRunsUntilItsNoticeComes() throws {
        let running = try write([call("t1", background: true), result("t1", "Command running in background with ID: b1. You will be notified when it completes.")])
        XCTAssertEqual(ClaudeBackgroundWork.running(in: running, now: now), 1)
        let done = try write([call("t1", background: true), result("t1", "Command running in background with ID: b1."), notice("t1")])
        XCTAssertEqual(ClaudeBackgroundWork.running(in: done, now: now), 0)
        let failed = try write([call("t1", background: true), result("t1", "Command running in background with ID: b1."), notice("t1", status: "failed")])
        XCTAssertEqual(ClaudeBackgroundWork.running(in: failed, now: now), 0)
    }

    func testAnAgentLaunchedInTheBackgroundCountsAndAPlainCommandDoesNot() throws {
        let file = try write([call("a1"), result("a1", "Async agent launched successfully. agentId: a123"), call("t2"), result("t2", "ok")])
        XCTAssertEqual(ClaudeBackgroundWork.running(in: file, now: now), 1)
    }

    func testANoticeInTextBlocksAndOldLostWorkAreHandled() throws {
        var wrapped = notice("t1")
        wrapped["message"] = ["content": [["type": "text", "text": (notice("t1")["message"] as! [String: Any])["content"] as! String]]]
        let file = try write([call("t1", background: true), result("t1", "Command running in background with ID: b1."), wrapped])
        XCTAssertEqual(ClaudeBackgroundWork.running(in: file, now: now), 0)
        let old = try write([call("t1", background: true), result("t1", "Command running in background with ID: b1.")])
        XCTAssertEqual(ClaudeBackgroundWork.running(in: old, now: now.addingTimeInterval(ClaudeBackgroundWork.maxAge)), 0)
    }
}

final class ClaudeTurnTests: XCTestCase {
    private var root: URL!
    private var projects: URL { root.appendingPathComponent("projects", isDirectory: true) }

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("uykusuz-turn-\(UUID().uuidString)", isDirectory: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: root)
    }

    private func json(_ object: [String: Any]) -> String {
        String(decoding: try! JSONSerialization.data(withJSONObject: object), as: UTF8.self)
    }

    private func user(_ content: Any, meta: Bool = false) -> String {
        var entry: [String: Any] = ["type": "user", "message": ["role": "user", "content": content]]
        if meta { entry["isMeta"] = true }
        return json(entry)
    }

    private func claude(_ blocks: [[String: Any]], sidechain: Bool = false) -> String {
        json(["type": "assistant", "isSidechain": sidechain, "message": ["id": UUID().uuidString, "model": "claude", "content": blocks]])
    }

    private func write(_ lines: [String], session: String = "s1") throws -> URL {
        let dir = projects.appendingPathComponent("-Users-me-proje", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let file = dir.appendingPathComponent("\(session).jsonl")
        try lines.joined(separator: "\n").write(to: file, atomically: true, encoding: .utf8)
        return file
    }

    func testTheLastTurnIsTakenWithStepsByNameOnly() throws {
        let file = try write([
            user("eski istek"),
            claude([["type": "text", "text": "Eski yanıt."]]),
            user("<system-reminder>gizli not</system-reminder>Testleri düzelt"),
            claude([["type": "text", "text": "Bakıyorum."], ["type": "tool_use", "name": "Bash", "input": ["command": "rm -rf /gizli", "description": "Testleri çalıştır"]]]),
            user([["type": "tool_result", "tool_use_id": "x", "content": "ÇIKTI-GİZLİ"]]),
            claude([["type": "tool_use", "name": "Edit", "input": ["file_path": "/Users/me/proje/A.swift", "old_string": "İÇERİK-GİZLİ", "new_string": "y"]]]),
            claude([["type": "tool_use", "name": "Read", "input": ["file_path": "/a"]]]),
            claude([["type": "tool_use", "name": "Read", "input": ["file_path": "/b"]]]),
            claude([["type": "text", "text": "Alt ajan yazısı"]], sidechain: true),
            claude([["type": "thinking", "thinking": "DÜŞÜNCE-GİZLİ"], ["type": "text", "text": "Bitti, push'ladım."]]),
        ])
        let text = try XCTUnwrap(ClaudeTurn.text(in: file, title: "Proje"))
        XCTAssertTrue(text.hasPrefix("Sohbet: Proje\n\nKullanıcının son isteği:\nTestleri düzelt\n"), text)
        XCTAssertTrue(text.contains("Claude: Bakıyorum.\n\n[Komut: Testleri çalıştır]\n\n[Dosyayı değiştirdi: A.swift]\n\n[Araç: Read] ×2\n\nClaude: Bitti, push'ladım."), text)
        for secret in ["eski istek", "Eski yanıt", "gizli not", "rm -rf", "ÇIKTI-GİZLİ", "İÇERİK-GİZLİ", "DÜŞÜNCE-GİZLİ", "Alt ajan yazısı", "/Users/me"] {
            XCTAssertFalse(text.contains(secret), secret)
        }
    }

    func testAQuestionAndAPlanAreTakenWhole() throws {
        let file = try write([
            user("plan yap"),
            claude([["type": "tool_use", "name": "AskUserQuestion", "input": ["questions": [["question": "Hangisi?", "options": [["label": "A", "description": "ilki"]]]]]]]),
            user([["type": "tool_result", "tool_use_id": "q", "content": "A"]]),
            claude([["type": "tool_use", "name": "ExitPlanMode", "input": ["plan": "1. Şunu yap"]]]),
        ])
        let text = try XCTUnwrap(ClaudeTurn.text(in: file, title: "t"))
        XCTAssertTrue(text.contains("[Kullanıcıya soru sordu]\nHangisi?\n- A: ilki"), text)
        XCTAssertTrue(text.contains("[Onay için plan sundu]\n1. Şunu yap"), text)
    }

    func testANoteClaudeCodeMadeIsNotTheUsersRequest() throws {
        let file = try write([
            user("asıl istek"),
            user("Caveat: yerel komut", meta: true),
            claude([["type": "text", "text": "Tamam."]]),
        ])
        let text = try XCTUnwrap(ClaudeTurn.text(in: file, title: "t"))
        XCTAssertTrue(text.contains("Kullanıcının son isteği:\nasıl istek"), text)
    }

    func testATurnWithNothingFromClaudeHasNoText() throws {
        let file = try write([claude([["type": "text", "text": "Eski."]]), user("yeni istek")])
        XCTAssertNil(ClaudeTurn.text(in: file, title: "t"))
    }

    func testALongTurnLosesItsOldestStepsNotItsEnd() {
        let steps = (1...50).map { "Claude: adım \($0) " + String(repeating: "x", count: 100) }
        let fitted = ClaudeTurn.fitted(steps, room: 1_000)
        XCTAssertTrue(fitted.hasPrefix(ClaudeTurn.skipped))
        XCTAssertTrue(fitted.hasSuffix(steps.last!))
        XCTAssertLessThanOrEqual(fitted.count, 1_000 + ClaudeTurn.skipped.count + 2)
        XCTAssertFalse(fitted.contains("adım 1 "))
    }

    func testAChatTabReplyOrOneWithoutATranscriptSendsTheReplyAlone() {
        let chat = ClaudeReply(session: "chat:Sohbet", title: "Sohbet", text: "Yanıt.", at: Date())
        XCTAssertEqual(ClaudeTurn.text(for: chat, projects: projects), "Sohbet: Sohbet\n\nClaude'un son mesajı:\nYanıt.")
        let lost = ClaudeReply(session: "yok", title: "t", text: "Yanıt.", at: Date())
        XCTAssertEqual(ClaudeTurn.text(for: lost, projects: projects), "Sohbet: t\n\nClaude'un son mesajı:\nYanıt.")
    }

    func testTheTurnOfATranscriptIsFoundBySession() throws {
        try write([user("istek"), claude([["type": "text", "text": "Yaptım."]])], session: "abc")
        let reply = ClaudeReply(session: "abc", title: "t", text: "Yaptım.", at: Date())
        XCTAssertTrue(ClaudeTurn.text(for: reply, projects: projects).contains("Kullanıcının son isteği:\nistek"))
    }
}

import AppKit
import Carbon.HIToolbox
import XCTest
@testable import Uykusuz

final class ClaudeChatsTests: XCTestCase {
    private var root: URL!
    private var sessions: URL { root.appendingPathComponent("claude-code-sessions", isDirectory: true) }
    private var projects: URL { root.appendingPathComponent("projects", isDirectory: true) }
    private var plans: URL { root.appendingPathComponent("plans", isDirectory: true) }
    private let fm = FileManager.default

    override func setUpWithError() throws {
        root = fm.temporaryDirectory.appendingPathComponent("uykusuz-chats-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? fm.removeItem(at: root)
    }

    private func record(_ name: String, session: String?, focus: Double?, account: String = "hesap", spawnedFrom: [String: Any]? = nil) throws {
        let dir = sessions.appendingPathComponent("\(account)/kurum", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        var object: [String: Any] = ["title": "yok sayılır", "sessionId": "local_\(name)"]
        if let session { object["cliSessionId"] = session }
        if let focus { object["lastFocusedAt"] = focus }
        if let spawnedFrom { object["spawnedFrom"] = spawnedFrom }
        try JSONSerialization.data(withJSONObject: object).write(to: dir.appendingPathComponent("local_\(name).json"))
    }

    @discardableResult
    private func transcript(_ session: String, folder: String = "-Users-me-proje", lines: [String]) throws -> URL {
        let dir = projects.appendingPathComponent(folder, isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let file = dir.appendingPathComponent("\(session).jsonl")
        try lines.joined(separator: "\n").write(to: file, atomically: true, encoding: .utf8)
        return file
    }

    private func quoted(_ text: String) -> String {
        String(String(decoding: try! JSONSerialization.data(withJSONObject: [text], options: .fragmentsAllowed), as: UTF8.self).dropFirst().dropLast())
    }

    private func said(_ text: String, id: String = "m1", extra: String = "") -> String {
        #"{"type":"assistant","timestamp":"2026-10-31T10:00:00Z","cwd":"/Users/me/proje"\#(extra),"message":{"id":"\#(id)","model":"claude","content":[{"type":"text","text":\#(quoted(text))}]}}"#
    }

    /// Claude hands a plan in and waits for the user's approval.
    private func handedIn(plan: String, path: String? = nil, call: String = "p1", id: String = "m2", extra: String = "") -> String {
        let file = path.map { #","planFilePath":\#(quoted($0))"# } ?? ""
        return #"{"type":"assistant","timestamp":"2026-10-31T11:00:00Z","cwd":"/Users/me/proje"\#(extra),"message":{"id":"\#(id)","model":"claude","content":[{"type":"tool_use","id":"\#(call)","name":"ExitPlanMode","input":{"plan":\#(quoted(plan))\#(file)}}]}}"#
    }

    private func answer(_ call: String, _ text: String = "User has approved your plan.", error: Bool = false) -> String {
        #"{"type":"user","message":{"role":"user","content":[{"type":"tool_result","tool_use_id":"\#(call)","content":\#(quoted(text))\#(error ? #","is_error":true"# : "")}]}}"#
    }

    private func plan(_ name: String, _ text: String) throws -> URL {
        try fm.createDirectory(at: plans, withIntermediateDirectories: true)
        let file = plans.appendingPathComponent(name)
        try text.write(to: file, atomically: true, encoding: .utf8)
        return file
    }

    private func ran(id: String) -> String {
        #"{"type":"assistant","message":{"id":"\#(id)","model":"claude","content":[{"type":"tool_use","name":"Bash","input":{}}]}}"#
    }

    private func thought(id: String) -> String {
        #"{"type":"assistant","message":{"id":"\#(id)","model":"claude","content":[{"type":"thinking","thinking":"gizli"}]}}"#
    }

    private let prompt = #"{"type":"user","message":{"role":"user","content":"yap"}}"#

    func testTheNewestFocusIsTheChatInFront() throws {
        try record("a", session: "eski", focus: 1_000)
        try record("b", session: "yeni", focus: 3_000, account: "baska")
        try record("c", session: "orta", focus: 2_000)
        try record("d", session: "odaksiz", focus: nil)
        try record("e", session: nil, focus: 9_000)
        XCTAssertEqual(ClaudeChats.focusedSession(in: sessions), "yeni")
    }

    func testASideChatInFrontKnowsTheChatItWasOpenedFrom() throws {
        try record("ana", session: "ana-oturum", focus: 1_000)
        try record("baska", session: "baska-oturum", focus: 1_500)
        try record("yan", session: "yan-oturum", focus: 2_000, spawnedFrom: ["sessionId": "local_ana", "sideSession": true, "btw": true, "userFork": true])
        XCTAssertEqual(ClaudeChats.focusedChat(in: sessions), ClaudeChats.Focus(session: "yan-oturum", isSideChat: true, mainSession: "ana-oturum"))
        XCTAssertEqual(ClaudeChats.focusedSession(in: sessions), "yan-oturum")
    }

    func testASideChatWhoseChatIsGoneFallsBackToTheNewestOtherChat() throws {
        try record("baska", session: "baska-oturum", focus: 1_500)
        try record("eski-yan", session: "eski-yan-oturum", focus: 1_800, spawnedFrom: ["sessionId": "local_yok", "sideSession": true, "btw": true])
        try record("yan", session: "yan-oturum", focus: 2_000, spawnedFrom: ["sessionId": "local_yok", "sideSession": true, "btw": true])
        XCTAssertEqual(ClaudeChats.focusedChat(in: sessions)?.mainSession, "baska-oturum")
    }

    func testAChatStartedFromAnotherButNotBesideItIsAnOrdinaryChat() throws {
        try record("ana", session: "ana-oturum", focus: 1_000)
        try record("gorev", session: "gorev-oturum", focus: 2_000, spawnedFrom: ["sessionId": "local_ana", "sideSession": false])
        XCTAssertEqual(ClaudeChats.focusedChat(in: sessions), ClaudeChats.Focus(session: "gorev-oturum"))
    }

    /// A session another session started (`start_session`) is also marked
    /// `sideSession`, but it opens as a chat of its own, not in a pane.
    func testASessionStartedFromAnotherIsAnOrdinaryChatThoughMarkedSide() throws {
        try record("ana", session: "ana-oturum", focus: 1_000)
        try record("gorev", session: "gorev-oturum", focus: 2_000, spawnedFrom: ["sessionId": "local_ana", "taskId": "task_1", "title": "Görev", "sideSession": true, "name": "gorev"])
        XCTAssertEqual(ClaudeChats.focusedChat(in: sessions), ClaudeChats.Focus(session: "gorev-oturum"))
    }

    func testTheFrontOfASideChatCarriesBothReplies() throws {
        try record("ana", session: "ana-oturum", focus: 1_000)
        try record("yan", session: "yan-oturum", focus: 2_000, spawnedFrom: ["sessionId": "local_ana", "sideSession": true, "btw": true])
        try transcript("ana-oturum", lines: [said("Ana sohbetin yanıtı.")])
        try transcript("yan-oturum", folder: "-Users-me-baska", lines: [said("Yan sohbetin yanıtı.")])
        let front = ClaudeChats.front(sessions: sessions, projects: projects, plans: plans)
        XCTAssertTrue(front.isSideChat)
        XCTAssertEqual(front.reply?.text, "Yan sohbetin yanıtı.")
        XCTAssertEqual(front.mainChat?.text, "Ana sohbetin yanıtı.")
        try record("ana", session: "ana-oturum", focus: 3_000)
        let ordinary = ClaudeChats.front(sessions: sessions, projects: projects, plans: plans)
        XCTAssertFalse(ordinary.isSideChat)
        XCTAssertEqual(ordinary.reply?.text, "Ana sohbetin yanıtı.")
        XCTAssertNil(ordinary.mainChat)
    }

    func testARecordThatCannotBeReadIsPassedOver() throws {
        try record("a", session: "iyi", focus: 1_000)
        let broken = sessions.appendingPathComponent("hesap/kurum/local_bozuk.json")
        try "{bozuk".write(to: broken, atomically: true, encoding: .utf8)
        XCTAssertEqual(ClaudeChats.focusedSession(in: sessions), "iyi")
    }

    func testOnlyTheLastMessageIsTakenNotTheStepsBeforeIt() throws {
        let file = try transcript("s1", lines: [
            prompt,
            said("ARA ADIM: komutu çalıştırıyorum.", id: "m1"),
            ran(id: "m1"),
            said("İKİNCİ ADIM: bakıyorum.", id: "m2"),
            ran(id: "m2"),
            thought(id: "m3"),
            said("Bitti, testler geçti.", id: "m3"),
        ])
        let reply = try XCTUnwrap(ClaudeChats.reply(in: file))
        XCTAssertEqual(reply.text, "Bitti, testler geçti.")
        XCTAssertEqual(reply.session, "s1")
        XCTAssertEqual(reply.title, "proje", "the folder, with no title in the transcript")
        XCTAssertEqual(reply.at, ClaudeDigest.timestamp("2026-10-31T10:00:00Z"))
    }

    func testAMessageOfSeveralBlocksIsReadWhole() throws {
        let file = try transcript("s1", lines: [said("Önceki.", id: "m1"), said("Birinci.", id: "m2"), said("İkinci.", id: "m2")])
        XCTAssertEqual(ClaudeChats.reply(in: file)?.text, "Birinci.\n\nİkinci.")
    }

    func testWhileClaudeWorksTheLastThingItSaidIsTaken() throws {
        let file = try transcript("s1", lines: [said("Başlıyorum.", id: "m1"), ran(id: "m1"), ran(id: "m2")])
        XCTAssertEqual(ClaudeChats.reply(in: file)?.text, "Başlıyorum.")
    }

    func testSubagentsAndWhatClaudeDidNotWriteAreLeftOut() throws {
        let synthetic = #"{"type":"assistant","message":{"id":"m3","model":"<synthetic>","content":[{"type":"text","text":"No response requested."}]}}"#
        let file = try transcript("s1", lines: [
            said("Asıl yanıt.", id: "m1"),
            said("Alt ajanın raporu.", id: "m2", extra: #","isSidechain":true"#),
            said("API hatası.", id: "m4", extra: #","isApiErrorMessage":true"#),
            synthetic,
        ])
        XCTAssertEqual(ClaudeChats.reply(in: file)?.text, "Asıl yanıt.")
    }

    func testTheTitleIsTheNewestOneInTheTranscript() throws {
        let title = { (name: String) in #"{"type":"custom-title","customTitle":"\#(name)"}"# }
        let file = try transcript("s1", lines: [title("Eski başlık"), said("Yanıt."), title("Yeni başlık"), prompt])
        XCTAssertEqual(ClaudeChats.reply(in: file)?.title, "Yeni başlık")
        let mentioned = try transcript("s2", lines: [#"{"type":"user","text":"customTitle geçen bir metin"}"#, said("Yanıt.")])
        XCTAssertEqual(ClaudeChats.reply(in: mentioned)?.title, "proje")
    }

    func testAChatWhereClaudeSaidNothingHasNoReply() throws {
        let file = try transcript("s1", lines: [prompt, ran(id: "m1")])
        XCTAssertNil(ClaudeChats.reply(in: file))
        XCTAssertNil(ClaudeChats.reply(in: root.appendingPathComponent("yok.jsonl")))
    }

    func testTheReplyComesFromTheChatInFrontNotTheNewestTranscript() throws {
        try record("a", session: "onde", focus: 2_000)
        try record("b", session: "arkada", focus: 1_000)
        try transcript("onde", lines: [said("Öndeki sohbet.")])
        try transcript("arkada", folder: "-Users-me-baska", lines: [said("Arkadaki sohbet.")])
        XCTAssertEqual(ClaudeChats.lastReply(sessions: sessions, projects: projects)?.text, "Öndeki sohbet.")
    }

    func testAChatInFrontWithNoTranscriptDoesNotReadAnother() throws {
        try record("a", session: "yeni-sohbet", focus: 2_000)
        try transcript("baska", lines: [said("Başka sohbet.")])
        XCTAssertNil(ClaudeChats.lastReply(sessions: sessions, projects: projects))
    }

    func testWithoutTheDesktopAppTheNewestTranscriptStandsIn() throws {
        let old = try transcript("eski", lines: [said("Eski.")])
        try fm.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -600)], ofItemAtPath: old.path)
        try transcript("yeni", folder: "-Users-me-baska", lines: [said("Yeni.")])
        try transcript("agent-1", folder: "-Users-me-baska", lines: [said("Alt ajan.")])
        let agent = projects.appendingPathComponent("-Users-me-baska/agent-1.jsonl")
        try fm.setAttributes([.modificationDate: Date(timeIntervalSinceNow: 60)], ofItemAtPath: agent.path)
        XCTAssertEqual(ClaudeChats.lastReply(sessions: sessions, projects: projects)?.text, "Yeni.")
    }

    func testASessionIDThatIsNotOneGoesIntoNoPath() throws {
        try transcript("gizli", lines: [said("Okunmamalı.")])
        XCTAssertNil(ClaudeChats.transcript(of: "../-Users-me-proje/gizli", in: projects))
        XCTAssertNotNil(ClaudeChats.transcript(of: "gizli", in: projects))
    }

    func testAPlanWaitingForApprovalIsReadInsteadOfTheLastMessage() throws {
        let file = try plan("ornek-plan.md", "# Plan\n\n- Birinci adım\n")
        let chat = try transcript("s1", lines: [
            prompt,
            said("Planı son hâline getiriyorum.", id: "m1"),
            ran(id: "m1"),
            answer("w1", "Dosya yazıldı."),
            handedIn(plan: "# Plan", path: file.path),
            #"{"type":"custom-title","customTitle":"Örnek sohbet"}"#,
        ])
        let reply = try XCTUnwrap(ClaudeChats.reply(in: chat, plans: plans))
        XCTAssertTrue(reply.isPlan)
        XCTAssertEqual(reply.text, "# Plan\n\n- Birinci adım", "its file")
        XCTAssertEqual(reply.title, "Örnek sohbet")
        XCTAssertEqual(reply.session, "s1")
        XCTAssertEqual(reply.at, ClaudeDigest.timestamp("2026-10-31T11:00:00Z"))
        XCTAssertFalse(try XCTUnwrap(ClaudeChats.reply(in: try transcript("s2", lines: [said("Bitti.")]), plans: plans)).isPlan)
    }

    func testAPlanIsReadAsTheUserChangedItsFile() throws {
        let file = try plan("ornek-plan.md", "Değiştirilen plan.")
        let chat = try transcript("s1", lines: [handedIn(plan: "Claude'un verdiği plan.", path: file.path)])
        XCTAssertEqual(ClaudeChats.reply(in: chat, plans: plans)?.text, "Değiştirilen plan.")
    }

    func testAPlanIsReadEvenWhenClaudeSaidNothingBeforeIt() throws {
        let chat = try transcript("s1", lines: [prompt, handedIn(plan: "Tek başına plan.")])
        XCTAssertEqual(ClaudeChats.reply(in: chat, plans: plans)?.text, "Tek başına plan.")
    }

    func testOnlyAPlanFileOfClaudeCodesIsReadOtherwiseThePlanHandedIn() throws {
        let outside = root.appendingPathComponent("baska.md")
        try "Başka bir dosya.".write(to: outside, atomically: true, encoding: .utf8)
        let paths = [
            outside.path,
            plans.path + "/../baska.md",
            "plans/ornek-plan.md",
            try plan("ornek.txt", "Metin dosyası.").path,
            try plan("bos.md", " \n").path,
            try plan("buyuk.md", String(repeating: "a", count: ClaudeChats.planFileBytes + 1)).path,
            plans.appendingPathComponent("yok.md").path,
        ]
        try plan("ornek-plan.md", "Okunmamalı.")
        for (index, path) in paths.enumerated() {
            let chat = try transcript("s\(index)", lines: [handedIn(plan: "Claude'un verdiği plan.", path: path)])
            XCTAssertEqual(ClaudeChats.reply(in: chat, plans: plans)?.text, "Claude'un verdiği plan.", path)
        }
    }

    func testAnApprovedOrTurnedDownPlanIsNotReadAgain() throws {
        let file = try plan("ornek-plan.md", "# Plan").path
        let approved = try transcript("s1", lines: [said("Plan hazır.", id: "m1"), handedIn(plan: "# Plan", path: file), answer("p1")])
        let reply = try XCTUnwrap(ClaudeChats.reply(in: approved, plans: plans))
        XCTAssertEqual(reply.text, "Plan hazır.", "approved: the last message, as before the plan")
        XCTAssertFalse(reply.isPlan)
        let working = try transcript("s2", lines: [handedIn(plan: "# Plan", path: file), answer("p1"), said("Başlıyorum.", id: "m3"), ran(id: "m3")])
        XCTAssertEqual(ClaudeChats.reply(in: working, plans: plans)?.text, "Başlıyorum.")
        let turnedDown = try transcript("s3", lines: [
            said("Plan hazır.", id: "m1"),
            handedIn(plan: "# Plan", path: file),
            answer("p1", "The user doesn't want to proceed with this tool use.", error: true),
            #"{"type":"user","message":{"role":"user","content":[{"type":"text","text":"[Request interrupted by user for tool use]"}]}}"#,
        ])
        XCTAssertEqual(ClaudeChats.reply(in: turnedDown, plans: plans)?.text, "Plan hazır.")
        let revised = try transcript("s4", lines: [
            handedIn(plan: "Birinci plan.", call: "p1", id: "m1"),
            answer("p1", "Şunu değiştir.", error: true),
            said("Düzeltiyorum.", id: "m2"),
            handedIn(plan: "İkinci plan.", call: "p2", id: "m3"),
        ])
        XCTAssertEqual(ClaudeChats.reply(in: revised, plans: plans)?.text, "İkinci plan.", "handed in again: waiting again")
    }

    func testAPlanStillWaitsWhileAnotherToolOfItsMessageIsAnswered() throws {
        let edit = #"{"type":"assistant","message":{"id":"m2","model":"claude","content":[{"type":"tool_use","id":"e1","name":"Edit","input":{}}]}}"#
        let chat = try transcript("s1", lines: [said("Son düzeltme.", id: "m1"), edit, handedIn(plan: "Bekleyen plan.", id: "m2"), answer("e1", "Dosya düzenlendi.")])
        XCTAssertEqual(ClaudeChats.reply(in: chat, plans: plans)?.text, "Bekleyen plan.")
    }

    func testAPlanNothingAnsweredIsNotReadOnceTheChatWentOn() throws {
        let asked = try transcript("s1", lines: [said("Önceki yanıt.", id: "m1"), handedIn(plan: "Eski plan."), prompt])
        XCTAssertEqual(ClaudeChats.reply(in: asked, plans: plans)?.text, "Önceki yanıt.")
        let answered = try transcript("s2", lines: [handedIn(plan: "Eski plan."), prompt, said("Yeni yanıt.", id: "m3")])
        XCTAssertEqual(ClaudeChats.reply(in: answered, plans: plans)?.text, "Yeni yanıt.")
    }

    func testASubagentsPlanOrAnEmptyOneIsNotRead() throws {
        let subagent = try transcript("s1", lines: [said("Asıl yanıt.", id: "m1"), handedIn(plan: "Alt ajanın planı.", extra: #","isSidechain":true"#)])
        XCTAssertEqual(ClaudeChats.reply(in: subagent, plans: plans)?.text, "Asıl yanıt.")
        let empty = try transcript("s2", lines: [said("Asıl yanıt.", id: "m1"), handedIn(plan: " ")])
        XCTAssertEqual(ClaudeChats.reply(in: empty, plans: plans)?.text, "Asıl yanıt.")
    }

    /// Claude asks the user a question with choices and waits for the answer.
    private func asks(_ question: String, options: [(String, String)], call: String = "q1", id: String = "m2") -> String {
        let choices = options.map { #"{"label":\#(quoted($0.0)),"description":\#(quoted($0.1))}"# }.joined(separator: ",")
        return #"{"type":"assistant","timestamp":"2026-10-31T11:00:00Z","cwd":"/Users/me/proje","message":{"id":"\#(id)","model":"claude","content":[{"type":"tool_use","id":"\#(call)","name":"AskUserQuestion","input":{"questions":[{"question":\#(quoted(question)),"header":"Docker","multiSelect":false,"options":[\#(choices)]}]}}]}}"#
    }

    /// A session this chat started asks its question inside this chat
    /// ("Request from …"), below this chat's last reply.
    func testAQuestionOfASessionThisChatStartedIsReadInItsPlace() throws {
        try record("ana", session: "ana-oturum", focus: 2_000)
        try record("gorev", session: "gorev-oturum", focus: nil, spawnedFrom: ["sessionId": "local_ana", "taskId": "task_1", "sideSession": true, "name": "gorev"])
        try record("bitmis", session: "bitmis-oturum", focus: nil, spawnedFrom: ["sessionId": "local_ana", "sideSession": true])
        try record("baskasi", session: "baskasi-oturum", focus: nil, spawnedFrom: ["sessionId": "local_baska", "sideSession": true])
        try transcript("ana-oturum", lines: [said("Görevi başlattım.")])
        try transcript("gorev-oturum", lines: [said("Bakıyorum."), asks("Ekstre görünsün mü?", options: [("Evet", "iOS gibi"), ("Hayır", "Ekstre yok")])])
        try transcript("bitmis-oturum", lines: [said("Bitti.")])
        try transcript("baskasi-oturum", lines: [asks("Başka sohbetin sorusu?", options: [("Evet", "")])])
        XCTAssertEqual(ClaudeChats.focusedChat(in: sessions)?.session, "ana-oturum")
        let front = ClaudeChats.front(sessions: sessions, projects: projects, plans: plans)
        XCTAssertEqual(front.reply?.session, "gorev-oturum")
        XCTAssertTrue(front.reply?.isQuestion == true)
        XCTAssertTrue(front.reply?.text.hasPrefix("Ekstre görünsün mü?") == true)

        // Answered, the chat's own reply is read again.
        try transcript("gorev-oturum", lines: [said("Bakıyorum."), asks("Ekstre görünsün mü?", options: [("Evet", "iOS gibi")]), answer("q1", "Evet"), said("Tamam.", id: "m3")])
        XCTAssertEqual(ClaudeChats.front(sessions: sessions, projects: projects, plans: plans).reply?.text, "Görevi başlattım.")
    }

    func testTheChatsOwnQuestionComesBeforeOneOfASessionItStarted() throws {
        try record("ana", session: "ana-oturum", focus: 2_000)
        try record("gorev", session: "gorev-oturum", focus: nil, spawnedFrom: ["sessionId": "local_ana", "sideSession": true])
        try transcript("ana-oturum", lines: [asks("Ana sohbetin sorusu?", options: [("Evet", "")])])
        try transcript("gorev-oturum", lines: [asks("Görevin sorusu?", options: [("Evet", "")])])
        XCTAssertEqual(ClaudeChats.front(sessions: sessions, projects: projects, plans: plans).reply?.session, "ana-oturum")
    }

    func testAQuestionWaitingForAnAnswerIsReadWithItsChoices() throws {
        // As Claude Code writes it: a message that sends a message and then
        // asks, the send answered before the question.
        let send = #"{"type":"assistant","message":{"id":"m2","model":"claude","content":[{"type":"tool_use","id":"s1","name":"SendMessage","input":{}}]}}"#
        let chat = try transcript("s1", lines: [
            said("Ajan hâlâ çalışıyor.", id: "m1"),
            send,
            answer("s1", "Mesaj iletildi."),
            asks("Yeniden başlatayım mı?", options: [("Evet, yeniden başlat", "Ajan testi koşar."), ("Hayır", "")]),
            #"{"type":"data-flow-records","v":1}"#,
        ])
        let reply = try XCTUnwrap(ClaudeChats.reply(in: chat, plans: plans))
        XCTAssertEqual(reply.text, "Yeniden başlatayım mı?\n- Evet, yeniden başlat: Ajan testi koşar.\n- Hayır")
        XCTAssertTrue(reply.isQuestion)
        XCTAssertFalse(reply.isPlan)
        XCTAssertEqual(ClaudeReplySpeech.plain(reply.text), "Yeniden başlatayım mı?\nEvet, yeniden başlat: Ajan testi koşar.\nHayır.")
    }

    func testAnAnsweredQuestionIsNotReadAgain() throws {
        let question = asks("Yeniden başlatayım mı?", options: [("Evet", "Başlatır.")])
        let answered = try transcript("s1", lines: [said("Soruyorum.", id: "m1"), question, answer("q1", "Your questions have been answered."), said("Başlatıyorum.", id: "m3")])
        let reply = try XCTUnwrap(ClaudeChats.reply(in: answered, plans: plans))
        XCTAssertEqual(reply.text, "Başlatıyorum.")
        XCTAssertFalse(reply.isQuestion)
        let empty = try transcript("s2", lines: [said("Asıl yanıt.", id: "m1"), asks(" ", options: [("Evet", "")])])
        XCTAssertEqual(ClaudeChats.reply(in: empty, plans: plans)?.text, "Asıl yanıt.")
    }

    func testThePlanOfTheChatInFrontIsReadFromItsFile() throws {
        let file = try plan("ornek-plan.md", "Dosyadaki plan.")
        try record("a", session: "onde", focus: 2_000)
        try transcript("onde", lines: [handedIn(plan: "Claude'un verdiği plan.", path: file.path)])
        let reply = try XCTUnwrap(ClaudeChats.lastReply(sessions: sessions, projects: projects, plans: plans))
        XCTAssertEqual(reply.text, "Dosyadaki plan.")
        XCTAssertTrue(reply.isPlan)
    }

    func testTheCommandSaysWhatWouldBeRead() {
        XCTAssertNil(LastReplyCommand.run(["--resume-frozen"]))
        XCTAssertEqual(LastReplyCommand.run([LastReplyCommand.flag], find: { ClaudeFront() }), 0)
    }
}

final class ClaudeReplySpeechTests: XCTestCase {
    private func plain(_ text: String) -> String { ClaudeReplySpeech.plain(text) }

    func testPlainSentencesStayAsTheyAre() {
        XCTAssertEqual(plain("Hazır. Testler geçti."), "Hazır. Testler geçti.")
        XCTAssertEqual(plain("Birinci satır\nikinci satır.\n\nYeni paragraf."), "Birinci satır ikinci satır.\nYeni paragraf.")
    }

    func testTheMarksAreDropped() {
        XCTAssertEqual(plain("**Kalın** ve *eğik* ve __altı__ ve ~~çizik~~ yazı."), "Kalın ve eğik ve altı ve çizik yazı.")
        XCTAssertEqual(plain("**Uykusuz**'u ve **Claude**un yanıtını."), "Uykusuz'u ve Claudeun yanıtını.")
        XCTAssertEqual(plain("snake_case_adı ve 2*3*4 kalır."), "snake_case_adı ve 2*3*4 kalır.")
    }

    func testHeadingsAndListsPauseOnTheirOwnLine() {
        XCTAssertEqual(plain("## Sonuç\n- Birinci\n- İkinci:\n* [x] Üçüncü\n1. Dördüncü"), "Sonuç.\nBirinci.\nİkinci:\nÜçüncü.\n1. Dördüncü.")
        XCTAssertEqual(plain("> Alıntı burada."), "Alıntı burada.")
        XCTAssertEqual(plain("Üst\n\n---\n\nAlt."), "Üst\nAlt.")
    }

    func testACodeBlockIsNamedNotSpelledOut() {
        let text = "Şunu çalıştırın:\n\n```bash\nswift test --filter Foo\n```\n\nSonra bitti."
        XCTAssertEqual(plain(text), "Şunu çalıştırın:\n\(ClaudeReplySpeech.codeBlock)\nSonra bitti.")
        XCTAssertEqual(plain("```\nkapanmamış\nblok"), ClaudeReplySpeech.codeBlock)
    }

    func testLinksAndPathsAreSaidShort() {
        XCTAssertEqual(plain("Bkz. [ClaudeHooks.swift:42](Sources/Uykusuz/System/ClaudeHooks.swift:42)."), "Bkz. ClaudeHooks.swift.")
        XCTAssertEqual(plain("Kaynak: https://ornek.com/a/b?c=d burada."), "Kaynak: \(ClaudeReplySpeech.link) burada.")
        XCTAssertEqual(plain("`~/.claude/settings.json` dosyası."), "settings.json dosyası.")
        XCTAssertEqual(plain("`Sources/Uykusuz/UI` klasörü."), "UI klasörü.")
        XCTAssertEqual(plain("![çizim](docs/a.svg)"), "çizim")
    }

    func testWhatOnlyLooksLikeAPathStays() {
        XCTAssertEqual(plain("ve/veya, 1/2 ve 31/10/2026 kalır."), "ve/veya, 1/2 ve 31/10/2026 kalır.")
        XCTAssertEqual(plain("Sürüm 0.7.5 ve saat 12.30:45."), "Sürüm 0.7.5 ve saat 12.30:45.")
    }

    func testATableIsReadRowByRow() {
        XCTAssertEqual(plain("| Ad | Değer |\n| --- | :-: |\n| `a` | 1 |"), "Ad, Değer.\na, 1.")
    }

    func testNothingToSay() {
        XCTAssertEqual(plain(""), "")
        XCTAssertEqual(plain("---\n\n***"), "")
    }
}

@MainActor
final class ClaudeReplyReaderTests: XCTestCase {
    final class Found: @unchecked Sendable {
        var reply: ClaudeReply?
        var isSideChat = false
        var mainChat: ClaudeReply?
    }

    private var root: URL!
    private var config = Config()
    private let found = Found()
    private var shown: [String] = []
    private var finishers: [@MainActor () -> Void] = []
    private var closers: [@MainActor () -> Void] = []
    private var dismissals = 0
    private var resumes = 0
    private var windowReading = false
    private var shortcutCalls: [Bool] = []
    private var shortcutFree = true
    private var screenSays: Bool?
    private var looked: [String] = []
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    /// The summary button of each window, nil where it had none.
    private var buttons: [ReplySummaryButton?] = []
    private var shownReplies: [ClaudeReply] = []

    override func setUp() async throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("uykusuz-reader-\(UUID().uuidString)", isDirectory: true)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func reader(
        linger: TimeInterval = 60,
        keyStore: (any AnthropicKeyStoring)? = nil,
        summarize: @escaping ClaudeReplyReader.Summarize = { _, _, _, _ in throw SummaryError.empty }
    ) -> ClaudeReplyReader {
        let found = found
        return ClaudeReplyReader(
            config: { [unowned self] in self.config },
            find: { ClaudeFront(reply: found.reply, isSideChat: found.isSideChat, mainChat: found.mainChat) },
            onScreen: { [unowned self] reply in
                self.looked.append(reply.text)
                return self.screenSays
            },
            present: { [unowned self] reply, summary, onFinish, onClose in
                // As the window does: a new one closes the one before.
                self.closers.last?()
                self.shown.append(reply.text)
                self.shownReplies.append(reply)
                self.buttons.append(summary)
                self.finishers.append(onFinish)
                self.closers.append(onClose)
            },
            dismiss: { [unowned self] in
                self.dismissals += 1
                self.closers.last?()
            },
            resume: { [unowned self] in self.resumes += 1 },
            windowIsReading: { [unowned self] in self.windowReading },
            setShortcut: { [unowned self] on in
                self.shortcutCalls.append(on)
                return !on || self.shortcutFree
            },
            paths: Paths(root: root),
            clock: { [unowned self] in self.t0 },
            linger: linger,
            keyStore: keyStore,
            summarize: summarize
        )
    }

    private func reply(_ text: String, session: String = "s1") -> ClaudeReply {
        ClaudeReply(session: session, title: "t", text: text, at: t0)
    }

    /// `present` runs in a task the reader starts.
    private func settle() async {
        for _ in 0..<5 { await Task.yield() }
    }

    private func press(_ r: ClaudeReplyReader) async {
        await r.listen()
        await settle()
    }

    func testNothingIsReadUntilAsked() async {
        found.reply = reply("Bitti.")
        let r = reader()
        r.start()
        await settle()
        XCTAssertEqual(shown, [])
    }

    func testAPressReadsTheChatInFront() async {
        found.reply = reply("Bitti.")
        let r = reader()
        await press(r)
        XCTAssertEqual(shown, ["Bitti."])
    }

    func testPressingAgainInTheSameChatEndsTheReading() async {
        found.reply = reply("Bitti.")
        let r = reader()
        await press(r)
        windowReading = true
        await press(r)
        XCTAssertEqual(shown, ["Bitti."])
        XCTAssertEqual(dismissals, 1)
        windowReading = false
        await press(r)
        XCTAssertEqual(shown, ["Bitti.", "Bitti."], "closed: the next press reads it from the start")
    }

    func testPressingOnAPausedOrFinishedWindowGoesOn() async {
        found.reply = reply("Bitti.")
        let r = reader()
        await press(r)
        windowReading = false
        await press(r)
        XCTAssertEqual(resumes, 1)
        XCTAssertEqual(dismissals, 0)
        XCTAssertEqual(shown, ["Bitti."])
    }

    func testAPressInAnotherChatReadsThatInstead() async {
        found.reply = reply("Birinci.", session: "a")
        let r = reader()
        await press(r)
        windowReading = true
        found.reply = reply("İkinci.", session: "b")
        await press(r)
        XCTAssertEqual(shown, ["Birinci.", "İkinci."])
        XCTAssertEqual(dismissals, 0)
    }

    func testAPressAfterClaudeSaidSomethingNewReadsThat() async {
        found.reply = reply("Birinci.")
        let r = reader()
        await press(r)
        windowReading = true
        found.reply = reply("Yeni yanıt.")
        await press(r)
        XCTAssertEqual(shown, ["Birinci.", "Yeni yanıt."])
    }

    func testReplacingTheWindowDoesNotCountAsTheUserClosingIt() async {
        found.reply = reply("Birinci.", session: "a")
        let r = reader()
        await press(r)
        found.reply = reply("İkinci.", session: "b")
        await press(r)
        windowReading = true
        await press(r)
        XCTAssertEqual(dismissals, 1, "the second window is still known as up")
        XCTAssertEqual(shown, ["Birinci.", "İkinci."])
    }

    func testAPlanSaysSoInTheWindowsTitle() async {
        var plan = reply("# Plan")
        XCTAssertEqual(ClaudeReplyReader.title(of: plan), "t")
        plan.isPlan = true
        XCTAssertEqual(ClaudeReplyReader.title(of: plan), "Plan · t")
    }

    func testAQuestionSaysSoInTheWindowsTitle() async {
        var question = reply("Başlatayım mı?")
        question.isQuestion = true
        XCTAssertEqual(ClaudeReplyReader.title(of: question), "Soru · t")
    }

    func testOnceThePlanIsApprovedAPressReadsTheNewReply() async {
        var plan = reply("# Plan")
        plan.isPlan = true
        found.reply = plan
        let r = reader()
        await press(r)
        windowReading = true
        found.reply = reply("Başlıyorum.")
        await press(r)
        XCTAssertEqual(shown, ["# Plan", "Başlıyorum."])
        XCTAssertEqual(dismissals, 0)
    }

    func testASideChatIsReadOnlyWhileItIsOnTheScreen() async {
        found.reply = reply("Yan sohbet.", session: "yan")
        found.isSideChat = true
        found.mainChat = reply("Ana sohbet.", session: "ana")
        let r = reader()
        screenSays = true
        await press(r)
        screenSays = false
        await press(r)
        screenSays = nil
        await press(r)
        XCTAssertEqual(shown, ["Yan sohbet.", "Ana sohbet."], "unseen or not to be seen: the chat it came from")
        XCTAssertEqual(looked, ["Yan sohbet.", "Yan sohbet.", "Yan sohbet."])
    }

    func testTheScreenIsNotLookedAtForAnOrdinaryChat() async {
        found.reply = reply("Bitti.")
        found.mainChat = reply("Kullanılmaz.")
        let r = reader()
        await press(r)
        XCTAssertEqual(shown, ["Bitti."])
        XCTAssertEqual(looked, [])
    }

    func testASideChatWithoutTheChatItCameFromIsReadAsItIs() async {
        found.reply = reply("Yan sohbet.")
        found.isSideChat = true
        let r = reader()
        screenSays = false
        await press(r)
        XCTAssertEqual(shown, ["Yan sohbet."])
        XCTAssertEqual(looked, [])
    }

    func testAReplyIsOnTheScreenWhenAStretchOfItIs() {
        let said = reply("Testler geçti. **Sürüm** yayımlandı ve etiket gönderildi.")
        let screen = "Dosya Düzen sürüm yayımlandı ve etiket gönderildi Gönder".split(separator: " ").map { WordAligner.fold(String($0)) }
        XCTAssertTrue(ClaudeReplyReader.shows(said, onScreen: screen))
        let scattered = "ve bir etiket başka bu ve sürüm da".split(separator: " ").map { WordAligner.fold(String($0)) }
        XCTAssertFalse(ClaudeReplyReader.shows(said, onScreen: scattered))
        XCTAssertFalse(ClaudeReplyReader.shows(said, onScreen: []))
    }

    func testWithNoReplyItSaysSo() async {
        found.reply = nil
        let r = reader()
        await press(r)
        XCTAssertEqual(shown, [ClaudeReplyReader.nothingToRead])
    }

    func testAReplyWithNothingToSayCountsAsNone() async {
        found.reply = reply("---")
        let r = reader()
        await press(r)
        XCTAssertEqual(shown, [ClaudeReplyReader.nothingToRead])
    }

    func testTheWindowGoesAfterTheReading() async throws {
        found.reply = reply("A")
        let r = reader(linger: 0)
        await press(r)
        finishers[0]()
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(dismissals, 1)
    }

    func testTheWindowStaysWhileTheUserListensAgainInIt() async throws {
        found.reply = reply("A")
        let r = reader(linger: 0)
        await press(r)
        windowReading = true
        finishers[0]()
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(dismissals, 0)
    }

    func testAFinishFromAWindowAlreadyGoneChangesNothing() async throws {
        found.reply = reply("A", session: "a")
        let r = reader(linger: 0)
        await press(r)
        found.reply = reply("B", session: "b")
        await press(r)
        finishers[0]()
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(dismissals, 0)
    }

    func testTheSettingTakesAndGivesUpTheShortcut() {
        let r = reader()
        r.start()
        XCTAssertEqual(shortcutCalls, [true])
        XCTAssertFalse(r.shortcutTaken)
        config.listenShortcut = false
        r.settingChanged()
        XCTAssertEqual(shortcutCalls, [true, false])
    }

    func testAShortcutAnotherAppHoldsIsReported() {
        shortcutFree = false
        let r = reader()
        r.start()
        XCTAssertTrue(r.shortcutTaken)
        config.listenShortcut = false
        r.settingChanged()
        XCTAssertFalse(r.shortcutTaken, "off: nothing to report")
    }

    func testStartRemovesWhatEarlierBuildsLeft() throws {
        let leftover = Paths(root: root).appSupport.appendingPathComponent("claude-replies", isDirectory: true)
        try FileManager.default.createDirectory(at: leftover, withIntermediateDirectories: true)
        try "{}".write(to: leftover.appendingPathComponent("eski.json"), atomically: true, encoding: .utf8)
        reader().start()
        XCTAssertFalse(FileManager.default.fileExists(atPath: leftover.path))
    }
}

final class ClaudeReplySettingTests: XCTestCase {
    func testOnByDefaultAndInAConfigWithoutTheKey() throws {
        XCTAssertTrue(Config().listenShortcut)
        XCTAssertTrue(try JSONDecoder().decode(Config.self, from: Data("{}".utf8)).listenShortcut)
    }

    func testTheSettingSurvivesSavingAndLoading() throws {
        var config = Config()
        config.listenShortcut = false
        XCTAssertFalse(try JSONDecoder().decode(Config.self, from: JSONEncoder().encode(config)).listenShortcut)
    }

    private func items(listenShortcut: Bool? = nil) -> [StatusMenu.Item] {
        StatusMenu.items(sessionActive: false, sleepHeld: false, listenShortcut: listenShortcut, machine: nil, actions: nil, throttledBrowsers: [], error: nil)
    }

    func testTheMenuOffersTheLastReplyAndSaysWhetherTheShortcutIsOn() {
        XCTAssertTrue(items(listenShortcut: true).contains { $0.kind == .listenToReply(shortcut: true) && $0.title == StatusMenu.listenToReplyTitle })
        XCTAssertTrue(items(listenShortcut: false).contains { $0.kind == .listenToReply(shortcut: false) })
        XCTAssertFalse(items().contains { $0.title == StatusMenu.listenToReplyTitle })
    }

    @MainActor
    func testAShortcutCanBeTakenTwiceAndGivenUp() {
        // F20 with three modifiers, so it never meets the running app's.
        let hotKey = GlobalHotKey(keyCode: kVK_F20, modifiers: controlKey | optionKey | shiftKey)
        XCTAssertTrue(hotKey.set(true))
        XCTAssertTrue(hotKey.set(true))
        XCTAssertTrue(hotKey.set(false))
        XCTAssertTrue(hotKey.set(false))
    }

    @MainActor
    func testAShortcutHeldExclusivelyIsNotHadTwice() {
        _ = NSApplication.shared
        let make = { GlobalHotKey(keyCode: kVK_F20, modifiers: controlKey | optionKey | shiftKey) }
        let first = make(), second = make()
        XCTAssertTrue(first.set(true))
        XCTAssertFalse(second.set(true), "this is what Settings reports")
        XCTAssertTrue(first.set(false))
        XCTAssertTrue(second.set(true))
        XCTAssertTrue(second.set(false))
    }
}

@MainActor
final class SummaryPlayerParagraphTests: XCTestCase {
    func testParagraphsAreTheLinesThatHaveText() {
        let text = "Bir iki.\n\nÜç dört.\nBeş"
        let ranges = SummaryPlayer.paragraphs(in: text).map { (text as NSString).substring(with: $0) }
        XCTAssertEqual(ranges, ["Bir iki.", "Üç dört.", "Beş"])
    }

    func testTheWordIsMarkedInItsOwnParagraph() {
        let player = SummaryPlayer(text: "Bir iki üç.\nDört beş altı yedi.", voiceIdentifier: nil)
        XCTAssertNil(player.currentParagraph)
        player.forward()
        XCTAssertEqual(player.currentWord, 5)
        XCTAssertEqual(player.currentParagraph, 1)
        func marked(_ paragraph: Int) -> [String] {
            let text = player.highlighted(paragraph: paragraph)
            return text.runs.filter { $0.backgroundColor != nil }.map { String(text[$0.range].characters) }
        }
        XCTAssertEqual(marked(0), [])
        XCTAssertEqual(marked(1), ["altı"])
    }

    func testOnlyALongTextScrolls() {
        XCTAssertFalse(SummaryPlayerView.needsScrolling("Kısa bir özet.", paragraphs: 1))
        let long = Array(repeating: "Claude uzun bir yanıt yazdı ve bu yanıt pencereye sığmayacak kadar uzun oldu.", count: 40).joined(separator: "\n")
        XCTAssertTrue(SummaryPlayerView.needsScrolling(long, paragraphs: 40))
    }
}

/// The summary button in the reply window.
extension ClaudeReplyReaderTests {
    final class Asked: @unchecked Sendable {
        var calls: [(key: String, model: String, effort: ClaudeEffort, reply: ClaudeReply)] = []
        var result: Result<ReplyDigest, Error> = .success(ReplyDigest(summary: "Testler geçti.", needsAnswer: ["Push'layayım mı?"], ownDecisions: []))
    }

    /// A summary comes through a few hops (the key, the request, logging a
    /// failure): waits for them instead of counting yields.
    private func until(_ done: @MainActor () -> Bool) async {
        for _ in 0..<500 where !done() {
            try? await Task.sleep(for: .milliseconds(2))
        }
        XCTAssertTrue(done(), "timed out")
    }

    private func summarizer(_ asked: Asked) -> ClaudeReplyReader.Summarize {
        { key, model, effort, reply in
            asked.calls.append((key, model, effort, reply))
            return try asked.result.get()
        }
    }

    func testWithoutAKeyTheButtonCannotBePressed() async {
        found.reply = reply("Bitti.")
        let asked = Asked()
        let r = reader(keyStore: InMemoryAnthropicKeyStore(.none), summarize: summarizer(asked))
        await press(r)
        let button = try? XCTUnwrap(buttons.last ?? nil)
        await until { button?.state != .checking }
        XCTAssertEqual(button?.state, .noKey(ReplySummaryButton.noKey))
        XCTAssertEqual(button?.isEnabled, false)
        button?.tap()
        await settle()
        XCTAssertTrue(asked.calls.isEmpty)
        XCTAssertEqual(shown, ["Bitti."])
    }

    func testAKeyThisBuildCannotReadAlsoKeepsItShut() async {
        found.reply = reply("Bitti.")
        let r = reader(keyStore: InMemoryAnthropicKeyStore(.unreadable))
        await press(r)
        await until { (self.buttons.last ?? nil)?.state != .checking }
        XCTAssertEqual((buttons.last ?? nil)?.state, .noKey(ReplySummaryButton.unreadableKey))
    }

    func testWithoutAKeyStoreThereIsNoButton() async {
        found.reply = reply("Bitti.")
        let r = reader()
        await press(r)
        XCTAssertEqual(buttons.count, 1)
        XCTAssertNil(buttons[0])
    }

    func testNothingToReadHasNoButton() async {
        found.reply = nil
        let r = reader(keyStore: InMemoryAnthropicKeyStore(.key("sk-ant-test")))
        await press(r)
        XCTAssertEqual(shown, [ClaudeReplyReader.nothingToRead])
        XCTAssertNil(buttons.last ?? nil)
    }

    func testTheSummaryReplacesTheReplyAndGoesBack() async throws {
        let original = reply("Uzun bir yanıt.")
        found.reply = original
        let asked = Asked()
        let r = reader(keyStore: InMemoryAnthropicKeyStore(.key("sk-ant-test")), summarize: summarizer(asked))
        await press(r)
        let button = try XCTUnwrap(buttons.last ?? nil)
        await until { button.state == .ready }
        button.tap()
        await until { self.shown.count == 2 }
        XCTAssertEqual(asked.calls.count, 1)
        XCTAssertEqual(asked.calls.first?.key, "sk-ant-test")
        XCTAssertEqual(asked.calls.first?.reply, original)
        XCTAssertEqual(shown.count, 2)
        let summary = try XCTUnwrap(shownReplies.last)
        XCTAssertTrue(summary.isSummary)
        XCTAssertEqual(summary.title, "\(ClaudeReplyReader.summaryTitle) · t")
        XCTAssertEqual(summary.text, "Testler geçti.\n\n\(ReplyDigest.needsAnswerTitle)\n1. Push'layayım mı?")
        let back = try XCTUnwrap(buttons.last ?? nil)
        XCTAssertEqual(back.state, .showingSummary)
        back.tap()
        await until { self.shown.count == 3 }
        XCTAssertEqual(shown.last, "Uzun bir yanıt.")
        // Asking again is free: the summary was kept.
        let again = try XCTUnwrap(buttons.last ?? nil)
        XCTAssertEqual(again.state, .ready)
        again.tap()
        await until { self.shown.count == 4 }
        XCTAssertEqual(asked.calls.count, 1)
        XCTAssertEqual(shownReplies.last?.isSummary, true)
    }

    func testTheShortcutInTheSameChatStillEndsTheSummarysReading() async throws {
        found.reply = reply("Uzun bir yanıt.")
        let r = reader(keyStore: InMemoryAnthropicKeyStore(.key("sk-ant-test")), summarize: summarizer(Asked()))
        await press(r)
        let button = try XCTUnwrap(buttons.last ?? nil)
        await until { button.state == .ready }
        button.tap()
        await until { self.shown.count == 2 }
        windowReading = true
        await press(r)
        XCTAssertEqual(dismissals, 1)
        XCTAssertEqual(shown.count, 2)
    }

    func testAFailureIsToldAndCanBeTriedAgain() async throws {
        found.reply = reply("Bitti.")
        let asked = Asked()
        asked.result = .failure(SummaryError.http(401, ""))
        let r = reader(keyStore: InMemoryAnthropicKeyStore(.key("sk-ant-test")), summarize: summarizer(asked))
        await press(r)
        let button = try XCTUnwrap(buttons.last ?? nil)
        await until { button.state == .ready }
        button.tap()
        await until { button.title == ReplySummaryButton.retryLabel }
        XCTAssertEqual(button.state, .failed(SummaryError.http(401, "").localizedDescription))
        XCTAssertEqual(button.title, ReplySummaryButton.retryLabel)
        XCTAssertNotNil(button.failure)
        XCTAssertEqual(shown, ["Bitti."])
        asked.result = .success(ReplyDigest(summary: "Oldu.", needsAnswer: [], ownDecisions: ["Varsayılanı seçti."]))
        button.tap()
        await until { self.shown.count == 2 }
        XCTAssertEqual(shown.last, "Oldu.\n\n\(ReplyDigest.nothingToAnswer)\n\n\(ReplyDigest.ownDecisionsTitle)\n1. Varsayılanı seçti.")
    }

    func testASummaryThatComesAfterTheWindowClosedIsNotShown() async throws {
        found.reply = reply("Bitti.")
        let gate = AsyncGate()
        let r = reader(keyStore: InMemoryAnthropicKeyStore(.key("sk-ant-test"))) { _, _, _, _ in
            await gate.wait()
            return ReplyDigest(summary: "Geç kaldı.", needsAnswer: [], ownDecisions: [])
        }
        await press(r)
        let button = try XCTUnwrap(buttons.last ?? nil)
        await until { button.state == .ready }
        button.tap()
        await gate.waitUntilStarted()
        XCTAssertEqual(button.state, .working)
        closers.last?()
        await gate.open()
        try? await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(shown, ["Bitti."])
    }

    func testTheModelAndEffortComeFromSettingsAndAnotherIsAskedAnew() async throws {
        config.replySummaryModel = "claude-haiku-5-5"
        config.replySummaryEffort = "medium"
        found.reply = reply("Uzun bir yanıt.")
        let asked = Asked()
        let r = reader(keyStore: InMemoryAnthropicKeyStore(.key("sk-ant-test")), summarize: summarizer(asked))
        await press(r)
        let button = try XCTUnwrap(buttons.last ?? nil)
        await until { button.state == .ready }
        button.tap()
        await until { self.shown.count == 2 }
        XCTAssertEqual(asked.calls.first?.model, "claude-haiku-5-5")
        XCTAssertEqual(asked.calls.first?.effort, .medium)
        try XCTUnwrap(buttons.last ?? nil).tap()
        await until { self.shown.count == 3 }
        config.replySummaryEffort = "max"
        let again = try XCTUnwrap(buttons.last ?? nil)
        again.tap()
        await until { self.shown.count == 4 }
        XCTAssertEqual(asked.calls.count, 2, "a summary kept for another effort is not reused")
        XCTAssertEqual(asked.calls.last?.effort, .max)
    }
}

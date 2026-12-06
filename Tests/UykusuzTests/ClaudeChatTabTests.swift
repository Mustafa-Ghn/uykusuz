import XCTest
@testable import Uykusuz

/// The Chat tab as Claude's desktop app gives it to the Accessibility API
/// (shapes copied from the real tree, the words made up).
final class ClaudeChatTabTests: XCTestCase {
    private func text(_ value: String) -> AXNode { AXNode(role: "AXStaticText", value: value) }
    private func group(_ children: [AXNode], classes: [String] = []) -> AXNode { AXNode(role: "AXGroup", classes: classes, children: children) }

    private func heading(_ said: String) -> AXNode {
        AXNode(role: "AXHeading", title: said, classes: ["sr-only", "select-none"], children: [text(said)])
    }

    private var status: AXNode {
        group([group([AXNode(role: "AXButton", title: "Used Claude in Chrome (5 actions)")])], classes: ["group/status", "flex"])
    }

    private var card: AXNode {
        group([group([text("ornek.com")]), AXNode(role: "AXButton", label: "Open Chrome")], classes: ["group/card", "relative"])
    }

    private func reply(_ blocks: [AXNode], first: String = "Önerim A.") -> AXNode {
        let actions = AXNode(role: "AXToolbar", title: "Message actions", children: [
            AXNode(role: "AXButton", label: "Copy"),
            AXNode(role: "AXCheckBox", label: "Good response"),
            group([text("3 days ago")]),
        ])
        return group([heading("Claude responded: \(first)"), status, card] + blocks + [actions, AXNode(role: "AXButton", title: "Show message actions")], classes: ["group/message-row"])
    }

    private func asked(_ said: String) -> AXNode {
        group([heading("You said: \(said)"), group([text(said)])])
    }

    private func window(title: String, messages: [AXNode]?) -> AXNode {
        let mode = AXNode(role: "AXRadioGroup", title: "Mode", children: [
            AXNode(role: "AXRadioButton", title: "Claude"),
            AXNode(role: "AXRadioButton", title: "Code"),
        ])
        var page = [group([mode])]
        if let messages {
            page.append(AXNode(role: "AXGroup", title: "Chat messages", children: [text("Use the up and down arrow keys to move between messages.")] + messages))
        }
        page.append(AXNode(role: "AXTextArea", title: "Write your prompt to Claude"))
        return AXNode(role: "AXWindow", title: "Claude", children: [
            group([AXNode(role: "AXScrollArea", children: [AXNode(role: "AXWebArea", title: title, children: page)])]),
        ])
    }

    private var paragraph: AXNode {
        group([
            text("Önerim "),
            group([text("Örnek Havlu 12'li")]),
            text(". Fiyatı "),
            group([text("299 TL")]),
            text("."),
            group([AXNode(role: "AXLink", title: "ornek", classes: ["group/tag"], children: [text("ornek")])]),
            AXNode(role: "AXLink", title: "https://ornek.com/a", children: [text("https://ornek.com/a")]),
        ])
    }

    private var list: AXNode {
        AXNode(role: "AXList", children: [
            group([AXNode(role: "AXListMarker", value: "• "), text("Birinci seçenek pahalı.")]),
            group([AXNode(role: "AXListMarker", value: "• "), group([text("İkinci")]), text(" stokta yok.")]),
        ])
    }

    func testTheLastReplyOfTheChatTabIsReadWithoutItsStepsAndButtons() {
        let page = window(title: "Örnek sohbet - Claude", messages: [
            asked("ilk soru"),
            reply([group([text("Eski yanıt.")])], first: "Eski yanıt."),
            asked("havlu hangisi"),
            reply([paragraph, group([text("Bunları alma:")]), list]),
        ])
        XCTAssertEqual(ChatPage.read(page), .chat(
            title: "Örnek sohbet",
            text: "Önerim Örnek Havlu 12'li. Fiyatı 299 TL. https://ornek.com/a\n\nBunları alma:\n\n- Birinci seçenek pahalı.\n- İkinci stokta yok."
        ))
    }

    func testAReplyInAGroupOfParagraphsIsReadParagraphByParagraph() {
        let page = window(title: "Örnek - Claude", messages: [
            reply([group([group([text("Birinci paragraf.")]), group([text("İkinci paragraf.")]), AXNode(role: "AXHeading", title: "Başlık", children: [text("Başlık")])])]),
        ])
        XCTAssertEqual(ChatPage.read(page), .chat(title: "Örnek", text: "Birinci paragraf.\n\nİkinci paragraf.\n\n## Başlık"))
    }

    func testTheCodeTabIsLeftToTheTranscripts() {
        XCTAssertEqual(ChatPage.read(window(title: "Bir oturum - Claude Code", messages: nil)), .code)
        XCTAssertEqual(ChatPage.read(window(title: "Claude Code", messages: nil)), .code)
    }

    func testAChatWhereClaudeSaidNothingHasNoReply() {
        XCTAssertEqual(ChatPage.read(window(title: "Claude", messages: nil)), .chat(title: "Claude", text: nil))
        XCTAssertEqual(ChatPage.read(window(title: "Yeni - Claude", messages: [asked("merhaba")])), .chat(title: "Yeni", text: nil))
    }

    func testAPageThatIsNotBuiltYetOrNotClaudesIsNotThere() {
        XCTAssertEqual(ChatPage.read(AXNode(role: "AXWindow", title: "Claude")), .notThere)
        var noTitle = window(title: "", messages: nil)
        XCTAssertEqual(ChatPage.read(noTitle), .notThere)
        noTitle = window(title: "Başka bir sayfa", messages: nil)
        XCTAssertEqual(ChatPage.read(noTitle), .notThere)
    }

    func testWhatTheVoiceSaysOfAChatReply() throws {
        guard case let .chat(_, text) = ChatPage.read(window(title: "Örnek - Claude", messages: [reply([paragraph])])) else { return XCTFail() }
        XCTAssertEqual(ClaudeReplySpeech.plain(try XCTUnwrap(text)), "Önerim Örnek Havlu 12'li. Fiyatı 299 TL. bağlantı")
    }
}

import AppKit
import ApplicationServices

/// The Chat tab of Claude's desktop app (fork addition). A chat there is not
/// written to any transcript on this Mac, so it is read from the app's window
/// through the Accessibility API, which Chromium exposes once it is asked to.
/// Only Claude's own main window is read, and only when the user presses the
/// shortcut: which tab is in front, the chat's title and the
/// last message under "Claude responded". Without the Accessibility grant
/// nothing is read and the shortcut reads Claude Code as before.
enum ClaudeChatTab {
    static let bundleID = "com.anthropic.claudefordesktop"
    /// How long Chromium gets to build its tree once asked.
    static let treeWait: TimeInterval = 2
    /// The heading Claude's app gives each of its messages, for screen readers.
    static let replyHeading = "Claude responded:"
    /// The app's title after the chat's, in the window's web area.
    static let titleSuffix = " - Claude"
    static let codeTitle = "Claude Code"

    /// The reply in the Chat tab, when that tab is the one in front.
    static func front() -> ClaudeFront? {
        guard AXIsProcessTrusted(),
              let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first else { return nil }
        let root = AXUIElementCreateApplication(app.processIdentifier)
        // Chromium builds its tree only for assistive apps, and keeping it
        // costs Claude's app work on every change, so it is asked for here
        // and let go once read.
        AXUIElementSetAttributeValue(root, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        defer { AXUIElementSetAttributeValue(root, "AXManualAccessibility" as CFString, kCFBooleanFalse) }
        let deadline = Date().addingTimeInterval(treeWait)
        repeat {
            if let window = AXTree.attribute(root, "AXMainWindow").map({ $0 as! AXUIElement }),
               let page = AXTree.snapshot(of: window) {
                switch ChatPage.read(page) {
                case .notThere: break
                case .code: return nil
                case let .chat(title, text):
                    guard let text else { return ClaudeFront() }
                    return ClaudeFront(reply: ClaudeReply(session: "chat:\(title)", title: title, text: text, at: seen(title: title, text: text)))
                }
            }
            Thread.sleep(forTimeInterval: 0.1)
        } while Date() < deadline
        return nil
    }

    /// When the reply was first read, so a press again finds the same reply.
    private static func seen(title: String, text: String) -> Date {
        lastSeen.withLock { last in
            if let last = last, last.title == title, last.text == text { return last.at }
            let now = Date()
            last = (title, text, now)
            return now
        }
    }

    private static let lastSeen = Mutex<(title: String, text: String, at: Date)?>(nil)
}

/// A lock around one value.
final class Mutex<Value>: @unchecked Sendable {
    private var value: Value
    private let lock = NSLock()

    init(_ value: Value) { self.value = value }

    func withLock<T>(_ body: (inout Value) -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body(&value)
    }
}

/// A piece of a window as the Accessibility API gives it, copied so it can
/// be read without asking the app again.
struct AXNode: Equatable, Sendable {
    var role: String
    var title = ""
    var label = ""
    var value = ""
    var classes: [String] = []
    var children: [AXNode] = []

    /// What a reply shows but does not say: its buttons, the toolbar with
    /// its time, list bullets and pictures.
    static let unread: Set<String> = ["AXButton", "AXCheckBox", "AXToolbar", "AXListMarker", "AXImage", "AXPopUpButton"]

    func hasClass(prefix: String) -> Bool { classes.contains { $0.hasPrefix(prefix) } }

    /// Text in reading order, without what screen readers alone get.
    var text: String {
        if role == "AXStaticText" { return value }
        // A source's tag is not read, nor what screen readers alone get.
        if Self.unread.contains(role) || hasClass(prefix: "sr-only") || hasClass(prefix: "group/tag") { return "" }
        // A link is its own word, whatever runs into it.
        if role == "AXLink" { return " " + children.map(\.text).joined() + " " }
        return children.map(\.text).joined()
    }
}

enum AXTree {
    /// Deep enough for a long reply; a page is never this big.
    static let maxNodes = 20_000

    static func attribute(_ element: AXUIElement, _ name: String) -> AnyObject? {
        var value: AnyObject?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value
    }

    /// The window's web page, or nil before Chromium has built it.
    static func snapshot(of window: AXUIElement) -> AXNode? {
        var count = 0
        func copy(_ element: AXUIElement, depth: Int) -> AXNode {
            count += 1
            var node = AXNode(role: attribute(element, "AXRole") as? String ?? "")
            node.title = attribute(element, "AXTitle") as? String ?? ""
            node.label = attribute(element, "AXDescription") as? String ?? ""
            let value = attribute(element, "AXValue")
            node.value = value as? String ?? ""
            node.classes = attribute(element, "AXDOMClassList") as? [String] ?? []
            guard depth < 80, count < maxNodes else { return node }
            node.children = ((attribute(element, "AXChildren") as? [AXUIElement]) ?? []).map { copy($0, depth: depth + 1) }
            return node
        }
        let tree = copy(window, depth: 0)
        return tree.children.isEmpty ? nil : tree
    }
}

/// What Claude's main window shows, read from its tree.
enum ChatPage {
    enum Look: Equatable {
        /// The tree is not built yet, or this is not Claude's main page.
        case notThere
        /// Claude Code is the tab in front.
        case code
        /// The Chat tab: the chat's title and its last reply, nil when
        /// Claude has said nothing there yet.
        case chat(title: String, text: String?)
    }

    static func read(_ window: AXNode) -> Look {
        // The page's title ends in the tab's name: "<chat> - Claude Code" or
        // "<chat> - Claude". The Mode switch's buttons do not reliably say
        // which one is chosen.
        guard first(in: window, where: { $0.role == "AXRadioGroup" && ($0.title == "Mode" || $0.label == "Mode") }) != nil,
              let page = first(in: window, where: { $0.role == "AXWebArea" && !$0.title.isEmpty }) else { return .notThere }
        var title = page.title
        if title == ClaudeChatTab.codeTitle || title.hasSuffix(" - " + ClaudeChatTab.codeTitle) { return .code }
        if title.hasSuffix(ClaudeChatTab.titleSuffix) {
            title = String(title.dropLast(ClaudeChatTab.titleSuffix.count))
        } else if title != "Claude" {
            return .notThere
        }
        guard let messages = first(in: window, where: { $0.title == "Chat messages" || $0.label == "Chat messages" }),
              let reply = lastReply(in: messages) else { return .chat(title: title, text: nil) }
        return .chat(title: title, text: markdown(of: reply))
    }

    /// The last message whose heading says Claude wrote it.
    static func lastReply(in messages: AXNode) -> AXNode? {
        var found: AXNode?
        func walk(_ node: AXNode) {
            if node.children.contains(where: { $0.role == "AXHeading" && $0.title.hasPrefix(ClaudeChatTab.replyHeading) }) {
                found = node
                return
            }
            node.children.forEach(walk)
        }
        walk(messages)
        return found
    }

    /// A reply as markdown, for `ClaudeReplySpeech`: its paragraphs, list
    /// items and headings, not the steps it ran (status lines, tool cards)
    /// nor its buttons.
    static func markdown(of reply: AXNode) -> String? {
        var blocks: [String] = []
        func add(_ node: AXNode) {
            if node.hasClass(prefix: "sr-only") || node.hasClass(prefix: "group/status") || node.hasClass(prefix: "group/card") { return }
            switch node.role {
            case "AXHeading":
                line("## " + node.text)
            case "AXList":
                let items = node.children.map { "- " + tidy($0.text) }.filter { $0 != "- " }
                if !items.isEmpty { blocks.append(items.joined(separator: "\n")) }
            case _ where AXNode.unread.contains(node.role):
                return
            case "AXStaticText", "AXLink":
                line(node.text)
            default:
                // A paragraph holds only text, with its bold or code spans
                // in groups of their own; any other group holds blocks.
                if node.children.allSatisfy(\.isInline) {
                    line(node.text)
                } else {
                    node.children.forEach(add)
                }
            }
        }
        func line(_ text: String) {
            let text = tidy(text)
            if !text.isEmpty, text != "##" { blocks.append(text) }
        }
        reply.children.forEach(add)
        return blocks.isEmpty ? nil : blocks.joined(separator: "\n\n")
    }

    /// One space between words, none around the text.
    static func tidy(_ text: String) -> String {
        text.split(whereSeparator: { $0 == " " || $0 == "\t" }).joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func first(in node: AXNode, where match: (AXNode) -> Bool) -> AXNode? {
        if match(node) { return node }
        for child in node.children {
            if let found = first(in: child, where: match) { return found }
        }
        return nil
    }
}

private extension AXNode {
    /// Text within a line: a text, a link, or a span of either.
    var isInline: Bool {
        switch role {
        case "AXStaticText", "AXLink": true
        case "AXGroup": !children.isEmpty && children.allSatisfy(\.isInline)
        default: false
        }
    }
}

/// The grant `ClaudeChatTab` needs. macOS shows its own dialog the first time
/// it is asked for; Settings takes the user to System Settings after that.
@MainActor
final class AccessibilityPermission {
    var isGranted: Bool { AXIsProcessTrusted() }

    func ask() {
        let prompt = "AXTrustedCheckOptionPrompt" as CFString
        if AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary) { return }
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else { return }
        NSWorkspace.shared.open(url)
    }
}

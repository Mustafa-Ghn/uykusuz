import AppKit

/// The right-click menu on the status item: a read-only status block, then
/// Settings and Quit, which live here and nowhere else.
///
/// The item list is pure so the ordering and the omission rules can be
/// tested without a menu bar; `menu(_:target:settings:quit:)` is the only
/// part that touches AppKit.
enum StatusMenu {
    struct Item: Equatable {
        enum Kind: Equatable {
            case info
            case warning
            case separator
            case settings
            case quit
            /// Relaunch this browser with the occlusion flags. Carries the
            /// bundle id and name, so the item still names the same browser
            /// after a scan replaces the list.
            case relaunchBrowser(ThrottledBrowser)
            /// Drop the saved volume of this output device: it is not
            /// connected, and Uykusuz stops waiting for it. Carries the
            /// save the item was built for, its save ID included, so a
            /// later one is not dropped.
            case stopWaitingForOutput(SavedAudioOutput)
            /// A submenu of `PauseChoice.menuChoices` (fork addition).
            case pauseAuto
            /// End the automatic session pause.
            case resumeAuto
            /// Put the last away summary up again.
            case showSummary
            /// Read aloud what Claude last said in the chat in focus.
            /// `shortcut`: the system-wide shortcut is on, and the item says so.
            case listenToReply(shortcut: Bool)
            /// Draw an area of the screen and hear what is written in it.
            /// `shortcut`: the system-wide shortcut is on, and the item says so.
            case listenToArea(shortcut: Bool)
            /// Open the notebook (`MacAdvisor`).
            case showNotebook
        }

        let title: String
        let kind: Kind
    }

    static let settingsTitle = "Ayarlar\u{2026}"
    /// The line under the sleep line while the automatic session runs (fork
    /// addition), in place of the deadline the status item does not show.
    static func autoSessionLine(agent: String = AgentActivity.claudeName, idleGrace: TimeInterval = AutoSessionPolicy.idleGrace) -> String {
        "\(agent) çalıştıkça açık; \(agent) durunca \(Int(idleGrace / 60)) dk sonra biter"
    }
    static let showSummaryTitle = "Son özeti göster"
    static let listenToReplyTitle = "Son yanıtı dinle"
    static let listenToAreaTitle = "Alan seçip dinle"
    /// The notebook's item, with how many entries the user has not seen.
    static func notebookTitle(unread: Int) -> String {
        unread > 0 ? "Defter (\(unread) yeni)" : "Defter"
    }
    static let pauseTitle = "Otomatik oturumu duraklat"
    static let resumeTitle = "Otomatik oturumu sürdür"

    /// What the automatic session can be paused for (fork addition): offered
    /// when the user ends it with the hold control, and from this menu.
    enum PauseChoice: Equatable, Sendable {
        case duration(TimeInterval)
        /// Until a time of day the user picks.
        case untilTime
        /// No pause: only the hand-off until Claude stops once.
        case none

        static let menuChoices: [PauseChoice] = [.duration(15 * 60), .duration(3600), .duration(3 * 3600), .untilTime]

        var title: String {
            switch self {
            case let .duration(d) where d < 3600: "\(Int(d / 60)) dakika"
            case let .duration(d): "\(Int(d / 3600)) saat"
            case .untilTime: "Saat seç\u{2026}"
            case .none: "Duraklatma"
            }
        }

        /// The menu item's tag: seconds for a duration.
        var tag: Int {
            switch self {
            case let .duration(d): Int(d)
            case .untilTime: -1
            case .none: 0
            }
        }

        init(tag: Int) {
            switch tag {
            case -1: self = .untilTime
            case let s where s > 0: self = .duration(TimeInterval(s))
            default: self = .none
            }
        }
    }

    /// The menu line while automatic sessions are paused. A fixed Turkish
    /// 24-hour clock, and no case suffix after it, which would depend on how
    /// the number is read.
    static func pauseLine(until: Date, now: Date, calendar: Calendar = .current) -> String {
        let clock = DateFormatter()
        clock.locale = Locale(identifier: "tr_TR")
        clock.calendar = calendar
        clock.timeZone = calendar.timeZone
        clock.dateFormat = "HH:mm"
        let when: String
        if calendar.isDate(until, inSameDayAs: now) {
            when = "saat \(clock.string(from: until))"
        } else if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now), calendar.isDate(until, inSameDayAs: tomorrow) {
            when = "yarın \(clock.string(from: until))"
        } else {
            clock.dateFormat = "d MMMM HH:mm"
            when = clock.string(from: until)
        }
        return "Otomatik oturum duraklatıldı; \(when) itibarıyla yeniden açılır"
    }
    static let quitTitle = "Uykusuz'dan Çık"

    /// Disabled status lines, a separator, then Settings… and Quit. Empty
    /// lines are dropped, and the separator only appears when something
    /// precedes it, so the menu never opens with a stray rule at the top.
    /// `hotspotWarning` is the line about a hotspot password the failover
    /// could not use (`HotspotPasswordProblem.menuLine`).
    /// `lidSimulationBuild` adds the line that marks a build with the
    /// scripts/simulate-lid.sh watcher compiled in (`LidSimulationBuild`),
    /// so such a build is never mistaken for a normal one.
    /// `relaunchProblems` say why browser relaunches did not happen, one
    /// line per browser; they follow the browser lines, since the browsers
    /// they name may no longer be in them.
    /// `outputsWaiting` are output devices still muted from a lid close
    /// because they were not connected to get their volume back; each gets
    /// a line and an item to stop waiting for it.
    static func items(
        sessionActive: Bool,
        sleepHeld: Bool,
        autoSession: Bool = false,
        autoSessionAgent: String = AgentActivity.claudeName,
        autoSessionOn: Bool = false,
        autoIdleGrace: TimeInterval = AutoSessionPolicy.idleGrace,
        autoPausedUntil: Date? = nil,
        now: Date = Date(),
        hasSummary: Bool = false,
        listenShortcut: Bool? = nil,
        listenAreaShortcut: Bool? = nil,
        notebookTitle: String? = nil,
        deepSeekBalance: DeepSeekBalanceDisplay? = nil,
        chatGPTQuota: ChatGPTQuotaDisplay? = nil,
        machine: String?,
        actions: String?,
        throttledBrowsers: [ThrottledBrowser],
        relaunchProblems: [String] = [],
        hotspotWarning: String? = nil,
        error: String?,
        commandRunning: String? = nil,
        foreignSleep: String? = nil,
        outputsWaiting: [SavedAudioOutput] = [],
        lidSimulationBuild: Bool = false
    ) -> [Item] {
        var out: [Item] = []
        if let held = SleepHeldLine.line(sessionActive: sessionActive, sleepHeld: sleepHeld) {
            out.append(Item(title: held.text, kind: held.isWarning ? .warning : .info))
        }
        if sessionActive, autoSession {
            out.append(Item(title: autoSessionLine(agent: autoSessionAgent, idleGrace: autoIdleGrace), kind: .info))
        }
        if autoSessionOn {
            if let until = autoPausedUntil, now < until {
                out.append(Item(title: pauseLine(until: until, now: now), kind: .info))
                out.append(Item(title: resumeTitle, kind: .resumeAuto))
            } else {
                out.append(Item(title: pauseTitle, kind: .pauseAuto))
            }
        }
        if hasSummary {
            out.append(Item(title: showSummaryTitle, kind: .showSummary))
        }
        if let listenShortcut {
            out.append(Item(title: listenToReplyTitle, kind: .listenToReply(shortcut: listenShortcut)))
        }
        if let listenAreaShortcut {
            out.append(Item(title: listenToAreaTitle, kind: .listenToArea(shortcut: listenAreaShortcut)))
        }
        if let notebookTitle {
            out.append(Item(title: notebookTitle, kind: .showNotebook))
        }
        if let quota = chatGPTQuota {
            out.append(Item(title: quota.menuLine, kind: quota.level == .normal ? .info : .warning))
        }
        if let balance = deepSeekBalance {
            out.append(Item(title: balance.menuLine, kind: balance.level == .normal ? .info : .warning))
        }
        if let machine = present(machine) {
            out.append(Item(title: machine, kind: .info))
        }
        if let actions = present(actions) {
            out.append(Item(title: actions, kind: .info))
        }
        if lidSimulationBuild {
            out.append(Item(title: LidSimulationBuild.marker, kind: .warning))
        }
        if let throttle = present(StatusLines.throttleWarning(throttledBrowsers.map(\.name))) {
            out.append(Item(title: throttle, kind: .warning))
            // The warning alone is a dead end; each throttled browser gets a
            // live item so the relaunch is still one click away, as it was
            // from the popover this menu replaced.
            for browser in throttledBrowsers {
                out.append(Item(title: "Kısıtlamasız yeniden başlat: \(browser.name)", kind: .relaunchBrowser(browser)))
            }
        }
        for problem in relaunchProblems.compactMap(present) {
            out.append(Item(title: "\u{26A0} \(problem)", kind: .warning))
        }
        if let hotspot = present(hotspotWarning) {
            out.append(Item(title: hotspot, kind: .warning))
        }
        // The sudo pmset left running comes before the session error: it
        // holds every change and quit until it exits, and the line goes
        // away then.
        if let command = present(commandRunning) {
            out.append(Item(title: "\u{26A0} \(command)", kind: .warning))
        }
        if let error = present(error) {
            out.append(Item(title: "\u{26A0} \(error)", kind: .warning))
        }
        // Its own line, after the error: a restore that failed and a bit
        // someone else set can both be true of the same reconcile.
        if let foreignSleep = present(foreignSleep) {
            out.append(Item(title: "\u{26A0} \(foreignSleep)", kind: .warning))
        }
        for waiting in outputsWaiting {
            out.append(Item(title: "\u{26A0} \(SessionManager.stillMutedLine(waiting))", kind: .warning))
            out.append(Item(title: "Beklemeyi bırak: \(waiting.label)", kind: .stopWaitingForOutput(waiting)))
        }
        if !out.isEmpty {
            out.append(Item(title: "", kind: .separator))
        }
        out.append(Item(title: settingsTitle, kind: .settings))
        out.append(Item(title: quitTitle, kind: .quit))
        return out
    }

    private static func present(_ text: String?) -> String? {
        guard let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return text
    }

    /// Build the AppKit menu. Status lines are disabled small text; warnings
    /// are orange. `autoenablesItems` is off so the disabled lines stay
    /// disabled and the two actions stay live without validation.
    @MainActor
    static func menu(
        _ items: [Item],
        target: AnyObject?,
        settings: Selector,
        quit: Selector,
        relaunchBrowser: Selector,
        stopWaitingForOutput: Selector,
        pauseChoice: Selector? = nil,
        resumeAuto: Selector? = nil,
        showSummary: Selector? = nil,
        listenToReply: Selector? = nil,
        listenToArea: Selector? = nil,
        showNotebook: Selector? = nil
    ) -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        let lineFont = NSFont.menuFont(ofSize: NSFont.smallSystemFontSize)
        for item in items {
            switch item.kind {
            case .separator:
                menu.addItem(.separator())
            case .info, .warning:
                let entry = NSMenuItem(title: item.title, action: nil, keyEquivalent: "")
                entry.isEnabled = false
                // NSMenuItem has no font of its own; the attributed title is
                // the only way to make one line smaller or orange.
                var attributes: [NSAttributedString.Key: Any] = [.font: lineFont]
                if item.kind == .warning {
                    attributes[.foregroundColor] = NSColor.systemOrange
                }
                entry.attributedTitle = NSAttributedString(string: item.title, attributes: attributes)
                menu.addItem(entry)
            case .settings:
                menu.addItem(action(title: item.title, selector: settings, key: ",", target: target))
            case .quit:
                menu.addItem(action(title: item.title, selector: quit, key: "q", target: target))
            case let .relaunchBrowser(browser):
                let entry = action(title: item.title, selector: relaunchBrowser, key: "", target: target)
                entry.representedObject = browser
                menu.addItem(entry)
            case let .stopWaitingForOutput(waiting):
                let entry = action(title: item.title, selector: stopWaitingForOutput, key: "", target: target)
                entry.representedObject = waiting
                menu.addItem(entry)
            case .pauseAuto:
                guard let pauseChoice else { continue }
                let entry = NSMenuItem(title: item.title, action: nil, keyEquivalent: "")
                entry.submenu = pauseMenu(target: target, choose: pauseChoice, offeredAfterEnd: false)
                menu.addItem(entry)
            case .resumeAuto:
                guard let resumeAuto else { continue }
                menu.addItem(action(title: item.title, selector: resumeAuto, key: "", target: target))
            case .showSummary:
                guard let showSummary else { continue }
                menu.addItem(action(title: item.title, selector: showSummary, key: "", target: target))
            case let .listenToReply(shortcut):
                guard let listenToReply else { continue }
                let entry = action(title: item.title, selector: listenToReply, key: shortcut ? "d" : "", target: target)
                if shortcut { entry.keyEquivalentModifierMask = [.control, .option] }
                menu.addItem(entry)
            case let .listenToArea(shortcut):
                guard let listenToArea else { continue }
                let entry = action(title: item.title, selector: listenToArea, key: shortcut ? "s" : "", target: target)
                if shortcut { entry.keyEquivalentModifierMask = [.control, .option] }
                menu.addItem(entry)
            case .showNotebook:
                guard let showNotebook else { continue }
                menu.addItem(action(title: item.title, selector: showNotebook, key: "", target: target))
            }
        }
        return menu
    }

    /// The pause choices. `offeredAfterEnd`: the menu that comes up once
    /// the user has ended the automatic session with the hold control,
    /// with a heading and "no pause" as well.
    @MainActor
    static func pauseMenu(target: AnyObject?, choose: Selector, offeredAfterEnd: Bool) -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        if offeredAfterEnd {
            let heading = NSMenuItem(title: pauseTitle, action: nil, keyEquivalent: "")
            heading.isEnabled = false
            menu.addItem(heading)
        }
        var choices = PauseChoice.menuChoices
        if offeredAfterEnd { choices.append(.none) }
        for choice in choices {
            if choice == .none { menu.addItem(.separator()) }
            let entry = NSMenuItem(title: choice.title, action: choose, keyEquivalent: "")
            entry.target = target
            entry.tag = choice.tag
            entry.isEnabled = true
            menu.addItem(entry)
        }
        return menu
    }

    @MainActor
    private static func action(title: String, selector: Selector, key: String, target: AnyObject?) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: selector, keyEquivalent: key)
        item.keyEquivalentModifierMask = .command
        item.target = target
        item.isEnabled = true
        return item
    }
}

/// What the menu asks before "Kısıtlamasız yeniden başlat: <browser>"
/// quits anything. Pure so the copy is testable; the controller shows it
/// as an NSAlert.
struct RelaunchPrompt: Equatable {
    static let confirmTitle = "Kapat ve yeniden aç"
    static let cancelTitle = "Vazgeç"

    let title: String
    let message: String

    init(browser name: String) {
        title = "\(name) kapatılıp yeniden açılsın mı?"
        message = "Uykusuz, \(name) uygulamasını kapatır ve gizli pencerelerini yavaşlatmasını engelleyen iki bayrakla yeniden açar. Pencereleriniz ve sekmeleriniz yalnızca \(name) açılışta bunları yeniden açacak şekilde ayarlıysa geri gelir. \(name) \(Int(BrowserThrottle.quitTimeout)) sn içinde kapanmazsa hiçbir şey yeniden başlatılmaz."
    }
}

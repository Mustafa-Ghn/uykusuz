import Foundation

/// User settings, persisted as `config.json` (spec section 10).
/// Decoding tolerates missing keys so configs written by older builds load
/// with defaults filled in.
struct Config: Codable, Equatable, Sendable {
    // Session
    /// Preset durations in seconds, shown as chips.
    var presets: [TimeInterval] = Config.defaultPresets
    var defaultPreset: TimeInterval = 4 * 3600
    /// The pill that is focused when the pills open, for a start and for an
    /// extend.
    var defaultFocusField: DurationInput.Field = .hours
    /// Hard ceiling on a session, including extensions. 30 days.
    var maxDuration: TimeInterval = 30 * 24 * 3600

    // Lid-close actions
    /// Bundle ids to SIGSTOP while the lid is closed.
    var freezeList: [String] = Config.defaultFreezeList
    /// Also SIGSTOP every other Dock app that is not an agent app, an Apple
    /// app, Docker Desktop or built-in protected (`FreezePlanner.builtInProtected`).
    /// Off by default (and for a config.json without the key): a fresh
    /// install freezes only the freeze list until the user opts in. A
    /// config.json an earlier build saved with it on gets it turned off
    /// once (`applyLidCloseDefaults`).
    var freezeAllApps: Bool = true
    /// SIGSTOP Docker Desktop on lid close when `docker ps` finds no running
    /// container and no docker command is at work (`DockerRule`), checked
    /// once more right before the signal. Off by default (and for a
    /// config.json without the key): a container or a command that starts
    /// between the last check and the signal is frozen with Desktop.
    var dockerRule: Bool = false
    /// Mute the output on lid close and restore the volume on open. On by
    /// default: with sleep disabled, sound otherwise keeps playing from the
    /// closed laptop. A config.json an earlier build saved with it off gets
    /// it turned on once (`applyLidCloseDefaults`).
    var muteOnLidClose: Bool = true
    /// Save the display brightness and keyboard backlight, set both to zero
    /// on lid close and restore them on lid open. With sleep disabled macOS
    /// no longer turns the panel off itself.
    var darkenDisplayOnLidClose: Bool = true
    /// Switch Low Power Mode on while the lid is closed (heat and battery:
    /// with sleep disabled the machine otherwise runs at full speed).
    var lowPowerOnLidClose: Bool = true

    // Agent apps that must never be throttled or frozen.
    var agentList: [String] = Config.defaultAgentList
    /// Write `NSAppSleepDisabled = YES` into each agent app's preferences at
    /// session start so App Nap never throttles it, and put the previous
    /// value back at session end. Off: Uykusuz never writes another app's
    /// preferences.
    var disableAppNapForAgents: Bool = false

    // Battery / thermal floors
    /// Battery percentage below which Low Power Mode is switched on.
    var lowPowerFloor: Int = 30
    /// Battery percentage below which the session is ended. 0 turns the
    /// battery end off. Otherwise kept below `lowPowerFloor`, which gives Low
    /// Power Mode a chance to come on before the session ends; a reading
    /// already below both floors still ends it. See `setEndFloor`,
    /// `setLowPowerFloor` and `normalizeFloors`.
    var endFloor: Int = 20
    var thermalRules: Bool = true

    // Network failover
    var hotspotSSID: String = ""
    /// Seconds of outage after which tmux panes are nudged.
    var nudgeThreshold: TimeInterval = 90
    /// tmux targets as `session:window.pane`. Only a pane carrying the
    /// `@uykusuz-nudge` pane option is nudged (TmuxNudge).
    var tmuxTargets: [String] = []
    /// Press Enter after typing `continue`. Off: the word is typed and left
    /// for the user or the program; on: Enter also submits anything already
    /// typed in that pane.
    var tmuxNudgePressesEnter: Bool = false

    // Fork additions: voice alerts, the agent's automatic session, code mode
    /// Speak short Turkish alerts (battery, heat, session end) while the lid
    /// is closed, where a notification is never seen (`VoiceAnnouncer`).
    var voiceAlerts: Bool = true
    /// Start a session on its own while an app in `autoSessionAgents` holds
    /// a sleep assertion, keep it extended while it does, and end it once it
    /// has let go for `AutoSessionPolicy.idleGrace` (`AgentAutoSession`).
    var autoSession: Bool = true
    /// Bundle ids whose sleep assertion means an agent is at work.
    var autoSessionAgents: [String] = Config.defaultAutoSessionAgents
    /// Code mode: with the lid open during a session and an agent at work,
    /// Low Power Mode is on (`FloorRules.LowPowerCause.codeMode`).
    var codeMode: Bool = true
    /// The idle black screen: during a session with the lid open, no screen
    /// saver and no display sleep; after `idleBlackoutAfter` seconds without
    /// input the display goes to brightness 0 (no light), and the keyboard
    /// backlight goes off after `keyboardOffAfter` (`IdleBlackout`).
    var idleBlackout: Bool = true
    var idleBlackoutAfter: TimeInterval = 60
    var keyboardOffAfter: TimeInterval = 30
    /// Lock the session when the screen has been black this long with no
    /// input (`IdleBlackout`); 0 never does.
    var lockAfterBlackout: TimeInterval = 15 * 60
    /// While Claude is stopped for the user (a permission prompt, a question,
    /// a plan to approve) it counts as not at work, so the automatic session
    /// ends once it has waited `approvalWaitGrace`; off, a wait counts as
    /// work (`AgentAutoSession`).
    var endWhileWaiting: Bool = true
    var approvalWaitGrace: TimeInterval = 5 * 60
    /// Approve Claude Code's permission requests for the user, except a
    /// question or a plan to approve: the `PermissionRequest` hook prints
    /// the approval (`ClaudeHookCommand.decision`).
    var autoApprovePermissions: Bool = false
    /// Go on with a Claude Code session a network outage stopped once the
    /// network is back: the `StopFailure` hook waits and wakes the session
    /// (`ClaudeOutageResume`). A session stopped by anything else, a usage
    /// or spend limit among them, is left for the user.
    var resumeAfterOutage: Bool = true
    /// While a DeepSeek Harness agent runs in the background, a ring beside
    /// the mark shows the DeepSeek balance, with a warning when it runs low
    /// and when it is gone (`DeepSeekBalanceMonitor`). Read with the
    /// harness's own key, only when its key file exists.
    var deepSeekBalance: Bool = true
    /// While a ChatGPT agent works, a ring left of its name shows what is
    /// left of its usage limit, with a warning when it runs low and when it
    /// is used up (`ChatGPTQuotaMonitor`). Read from its own session files.
    var chatGPTQuota: Bool = true
    /// "While you were away": when the lid opens after a while, what Claude
    /// did is told in a small window that reads it aloud on request
    /// (`AwaySummary`, `SummaryPanel`). Claude writes it with `summaryModel`
    /// when a Claude API key is saved; otherwise it is made here from counts.
    var awaySummary: Bool = true
    var summaryModel: String = AnthropicSummaryClient.defaultModel
    /// `ClaudeEffort` for the summary, and the iMessage text and the notebook
    /// that write with its model.
    var summaryEffort: String = AnthropicSummaryClient.defaultEffort.rawValue
    /// The notebook (`MacAdvisor`): with an API key saved, look at the Mac
    /// every two hours while the user is at it and write down what is worth
    /// saying. On by default, like the away summary: nothing is sent without
    /// a key.
    var macAdvisor: Bool = true
    /// A system-wide shortcut reads aloud what Claude last said in the chat
    /// the user is looking at (`ClaudeReplyReader`).
    var listenShortcut: Bool = true
    /// The model and `ClaudeEffort` the reply window's summary button asks
    /// with (`ReplySummaryClient`).
    var replySummaryModel: String = ReplySummaryClient.defaultModel
    var replySummaryEffort: String = ReplySummaryClient.defaultEffort.rawValue
    /// A system-wide shortcut lets the user draw an area of the screen and
    /// hear what is written in it (`AreaReader`).
    var listenAreaShortcut: Bool = true
    /// While Claude's reply or a drawn area is read, the word is marked on the
    /// screen itself when it can be found there (`ScreenFollower`).
    var followOnScreen: Bool = true
    /// Alerts, the summary, Claude's reply and a drawn area are read by the
    /// voice that ships with the app (`NaturalVoice`); off, by the Mac's Turkish voice.
    var naturalVoice: Bool = true
    /// How loud the natural voice plays (`VoiceLevel`).
    var voiceLevel: VoiceLevel = .normal
    /// While Uykusuz reads aloud, pause the sound another app is playing (a
    /// video in the browser, music) and play it again when the window
    /// closes (`ReadingMediaPause`).
    var pauseMediaWhileReading: Bool = true
    /// While the user is away, tell their iPhone when a Claude session
    /// starts to wait on them or finishes (`WaitingAlerts`). The key keeps
    /// its old name so saved settings carry over; it is the switch for
    /// either route.
    var imessageAlerts: Bool = false
    /// How the phone is told (`PhoneAlertRoute`).
    var phoneAlertRoute: PhoneAlertRoute = .reminders
    /// The iMessage recipient (a phone number or an Apple ID e-mail).
    var imessageHandle: String = ""
    /// With `imessageAlerts` on, also tell when Docker Desktop starts being
    /// used while the user is away, and when that work ends (`DockerAlerts`).
    var dockerAlerts: Bool = true
    /// Replies from the phone, through Claude's Remote Control: Claude's
    /// own phone pushes come only while the user is away (`ClaudePushGate`),
    /// and the automatic session stays on `phoneReplyWindow` after Claude
    /// stops or starts to wait (`autoIdleGrace`, `autoWaitGrace`), so a reply
    /// sent from the phone finds the Mac awake.
    var phoneReplies: Bool = false
    var phoneReplyWindow: TimeInterval = 30 * 60
    /// During a session on the hotspot, leave it for a known Wi-Fi network
    /// that needs a password (`WiFiReturn`).
    var returnToKnownWiFi: Bool = true
    /// Before a join, ask the iPhone or iPad named `hotspotSSID` to turn
    /// its hotspot on (`SharingHotspotWaker`): one that serves no one does
    /// not broadcast it. Its answer carries the password, so none is saved.
    var wakeHotspot: Bool = true
    /// Automatic sessions are paused until this moment: the user chose a
    /// pause after ending one, or from the menu, and none starts before it
    /// (`AutoSessionPolicy`). nil: not paused. Saved, so a relaunch keeps it.
    var autoPausedUntil: Date?

    // App
    var launchAtLogin: Bool = false
    /// The install (code directory hash, bundle path and the executable's
    /// file identity: `LoginItem.install`) whose login item macOS last
    /// had on file, written when a registration is accepted.
    /// At launch it tells a reinstall, which the app heals by registering
    /// again, from the user removing the item in System Settings, which
    /// the app respects. nil in a config written before this field; the
    /// first launch with the flag on registers once and records it.
    var launchAtLoginInstall: String?
    /// The install (`LoginItem.install`) the screen recording grant was last
    /// dropped for. A different one at launch is a new signature, whose old
    /// grant no longer counts (`ScreenPermission.dropStaleGrant`).
    var screenPermissionInstall: String?

    // One-time updates
    /// Whether this config has had the lid-close update
    /// (`applyLidCloseDefaults`). True for a config this build creates;
    /// false for a config.json without the key, which an earlier build
    /// saved. Once true it stays true, so a user who turns either setting
    /// back is never overridden again.
    var lidCloseDefaultsApplied: Bool = true
    /// What that update changed, shown in Settings until the user dismisses
    /// it. nil on a fresh install, when the update changed nothing, and
    /// after dismissal.
    var lidCloseDefaultsNotice: LidCloseDefaultsChange?

    static let defaultPresets: [TimeInterval] = [
        30 * 60,
        1 * 3600,
        2 * 3600,
        4 * 3600,
        8 * 3600,
        12 * 3600,
        24 * 3600,
        3 * 24 * 3600,
    ]

    /// Claude's desktop app: it holds a "prevent idle sleep" assertion while
    /// it runs Claude Code sessions.
    static let defaultAutoSessionAgents: [String] = [
        "com.anthropic.claudefordesktop", // Claude
    ]

    /// Default freeze list for this fork's Macs: apps a coding agent does
    /// not use that burn battery in the background. Every other Dock app
    /// is frozen too (`freezeAllApps`), except agents, Apple apps and
    /// `FreezePlanner.builtInProtected`.
    static let defaultFreezeList: [String] = [
        "net.whatsapp.WhatsApp",          // WhatsApp
        "com.microsoft.Word",             // Microsoft Word
        "com.microsoft.Excel",            // Microsoft Excel
        "org.paraview.ParaView",          // ParaView
    ]

    /// Default agent list (spec section 5). Bundle ids confirmed against
    /// installed apps where possible; see README for how to edit.
    static let defaultAgentList: [String] = [
        "com.t3tools.t3code",             // T3 Code (Nightly)
        "com.t3tools.t3code.reasoning",   // T3 Code (Reasoning)
        "com.conductor.app",              // Conductor
        "com.apple.Terminal",             // Terminal
        "com.googlecode.iterm2",          // iTerm2
        "com.mitchellh.ghostty",          // Ghostty
        "dev.warp.Warp-Stable",           // Warp
        "com.google.Chrome",              // Google Chrome
        "org.chromium.Chromium",          // Chromium
        "company.thebrowser.Browser",     // Arc
        "com.docker.docker",              // Docker Desktop
        "com.microsoft.VSCode",           // Visual Studio Code
        "com.todesktop.230313mzl4w4u92",  // Cursor
        "dev.zed.Zed",                    // Zed
        "com.google.antigravity",         // Antigravity
        "com.anthropic.claudefordesktop", // Claude
        "com.openai.codex",               // ChatGPT (hosts Codex and computer use)
        "io.tailscale.ipn.macsys",        // Tailscale
        "ai.elementlabs.lmstudio",        // LM Studio
        "com.electron.ollama",            // Ollama
    ]

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Config()
        presets = try c.decodeIfPresent([TimeInterval].self, forKey: .presets) ?? d.presets
        defaultPreset = try c.decodeIfPresent(TimeInterval.self, forKey: .defaultPreset) ?? d.defaultPreset
        // A value this build does not know falls back to hours; it must not
        // cost the user the rest of the config.
        defaultFocusField = (try? c.decodeIfPresent(DurationInput.Field.self, forKey: .defaultFocusField)) ?? d.defaultFocusField
        maxDuration = try c.decodeIfPresent(TimeInterval.self, forKey: .maxDuration) ?? d.maxDuration
        freezeList = try c.decodeIfPresent([String].self, forKey: .freezeList) ?? d.freezeList
        freezeAllApps = try c.decodeIfPresent(Bool.self, forKey: .freezeAllApps) ?? false
        dockerRule = try c.decodeIfPresent(Bool.self, forKey: .dockerRule) ?? d.dockerRule
        lidCloseDefaultsApplied = try c.decodeIfPresent(Bool.self, forKey: .lidCloseDefaultsApplied) ?? false
        lidCloseDefaultsNotice = try c.decodeIfPresent(LidCloseDefaultsChange.self, forKey: .lidCloseDefaultsNotice)
        // Earlier builds read a missing key as off, so the update below
        // sees what such a config.json actually did.
        muteOnLidClose = try c.decodeIfPresent(Bool.self, forKey: .muteOnLidClose) ?? (lidCloseDefaultsApplied && d.muteOnLidClose)
        darkenDisplayOnLidClose = try c.decodeIfPresent(Bool.self, forKey: .darkenDisplayOnLidClose) ?? d.darkenDisplayOnLidClose
        lowPowerOnLidClose = try c.decodeIfPresent(Bool.self, forKey: .lowPowerOnLidClose) ?? d.lowPowerOnLidClose
        agentList = try c.decodeIfPresent([String].self, forKey: .agentList) ?? d.agentList
        disableAppNapForAgents = try c.decodeIfPresent(Bool.self, forKey: .disableAppNapForAgents) ?? d.disableAppNapForAgents
        lowPowerFloor = try c.decodeIfPresent(Int.self, forKey: .lowPowerFloor) ?? d.lowPowerFloor
        endFloor = try c.decodeIfPresent(Int.self, forKey: .endFloor) ?? d.endFloor
        thermalRules = try c.decodeIfPresent(Bool.self, forKey: .thermalRules) ?? d.thermalRules
        hotspotSSID = try c.decodeIfPresent(String.self, forKey: .hotspotSSID) ?? d.hotspotSSID
        nudgeThreshold = try c.decodeIfPresent(TimeInterval.self, forKey: .nudgeThreshold) ?? d.nudgeThreshold
        tmuxTargets = try c.decodeIfPresent([String].self, forKey: .tmuxTargets) ?? d.tmuxTargets
        tmuxNudgePressesEnter = try c.decodeIfPresent(Bool.self, forKey: .tmuxNudgePressesEnter) ?? d.tmuxNudgePressesEnter
        voiceAlerts = try c.decodeIfPresent(Bool.self, forKey: .voiceAlerts) ?? d.voiceAlerts
        autoSession = try c.decodeIfPresent(Bool.self, forKey: .autoSession) ?? d.autoSession
        autoSessionAgents = try c.decodeIfPresent([String].self, forKey: .autoSessionAgents) ?? d.autoSessionAgents
        codeMode = try c.decodeIfPresent(Bool.self, forKey: .codeMode) ?? d.codeMode
        idleBlackout = try c.decodeIfPresent(Bool.self, forKey: .idleBlackout) ?? d.idleBlackout
        idleBlackoutAfter = try c.decodeIfPresent(TimeInterval.self, forKey: .idleBlackoutAfter) ?? d.idleBlackoutAfter
        keyboardOffAfter = try c.decodeIfPresent(TimeInterval.self, forKey: .keyboardOffAfter) ?? d.keyboardOffAfter
        lockAfterBlackout = try c.decodeIfPresent(TimeInterval.self, forKey: .lockAfterBlackout) ?? d.lockAfterBlackout
        autoPausedUntil = try c.decodeIfPresent(Date.self, forKey: .autoPausedUntil)
        returnToKnownWiFi = try c.decodeIfPresent(Bool.self, forKey: .returnToKnownWiFi) ?? d.returnToKnownWiFi
        wakeHotspot = try c.decodeIfPresent(Bool.self, forKey: .wakeHotspot) ?? d.wakeHotspot
        imessageAlerts = try c.decodeIfPresent(Bool.self, forKey: .imessageAlerts) ?? d.imessageAlerts
        phoneAlertRoute = (try? c.decodeIfPresent(PhoneAlertRoute.self, forKey: .phoneAlertRoute)) ?? d.phoneAlertRoute
        imessageHandle = try c.decodeIfPresent(String.self, forKey: .imessageHandle) ?? d.imessageHandle
        dockerAlerts = try c.decodeIfPresent(Bool.self, forKey: .dockerAlerts) ?? d.dockerAlerts
        phoneReplies = try c.decodeIfPresent(Bool.self, forKey: .phoneReplies) ?? d.phoneReplies
        phoneReplyWindow = try c.decodeIfPresent(TimeInterval.self, forKey: .phoneReplyWindow) ?? d.phoneReplyWindow
        awaySummary = try c.decodeIfPresent(Bool.self, forKey: .awaySummary) ?? d.awaySummary
        summaryModel = try c.decodeIfPresent(String.self, forKey: .summaryModel) ?? d.summaryModel
        summaryEffort = try c.decodeIfPresent(String.self, forKey: .summaryEffort) ?? d.summaryEffort
        replySummaryModel = try c.decodeIfPresent(String.self, forKey: .replySummaryModel) ?? d.replySummaryModel
        replySummaryEffort = try c.decodeIfPresent(String.self, forKey: .replySummaryEffort) ?? d.replySummaryEffort
        listenShortcut = try c.decodeIfPresent(Bool.self, forKey: .listenShortcut) ?? d.listenShortcut
        listenAreaShortcut = try c.decodeIfPresent(Bool.self, forKey: .listenAreaShortcut) ?? d.listenAreaShortcut
        followOnScreen = try c.decodeIfPresent(Bool.self, forKey: .followOnScreen) ?? d.followOnScreen
        naturalVoice = try c.decodeIfPresent(Bool.self, forKey: .naturalVoice) ?? d.naturalVoice
        voiceLevel = (try? c.decodeIfPresent(VoiceLevel.self, forKey: .voiceLevel)) ?? d.voiceLevel
        pauseMediaWhileReading = try c.decodeIfPresent(Bool.self, forKey: .pauseMediaWhileReading) ?? d.pauseMediaWhileReading
        endWhileWaiting = try c.decodeIfPresent(Bool.self, forKey: .endWhileWaiting) ?? d.endWhileWaiting
        approvalWaitGrace = try c.decodeIfPresent(TimeInterval.self, forKey: .approvalWaitGrace) ?? d.approvalWaitGrace
        autoApprovePermissions = try c.decodeIfPresent(Bool.self, forKey: .autoApprovePermissions) ?? d.autoApprovePermissions
        resumeAfterOutage = try c.decodeIfPresent(Bool.self, forKey: .resumeAfterOutage) ?? d.resumeAfterOutage
        deepSeekBalance = try c.decodeIfPresent(Bool.self, forKey: .deepSeekBalance) ?? d.deepSeekBalance
        chatGPTQuota = try c.decodeIfPresent(Bool.self, forKey: .chatGPTQuota) ?? d.chatGPTQuota
        launchAtLogin = try c.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? d.launchAtLogin
        launchAtLoginInstall = try c.decodeIfPresent(String.self, forKey: .launchAtLoginInstall)
        macAdvisor = try c.decodeIfPresent(Bool.self, forKey: .macAdvisor) ?? d.macAdvisor
        screenPermissionInstall = try c.decodeIfPresent(String.self, forKey: .screenPermissionInstall)
    }
}

// MARK: Lid-close update

extension Config {
    /// The one-time lid-close update for a config.json an earlier build
    /// saved: freeze-all off and mute on lid close on, the defaults since
    /// freeze-all stopped a meeting notetaker and sound kept playing with
    /// the lid closed. Marks the config either way, so it runs once.
    /// Returns what it changed and records that for Settings; nil when the
    /// config already had the update or both settings already matched.
    mutating func applyLidCloseDefaults() -> LidCloseDefaultsChange? {
        guard !lidCloseDefaultsApplied else { return nil }
        lidCloseDefaultsApplied = true
        let change = LidCloseDefaultsChange(turnedOffFreezeAll: freezeAllApps, turnedOnMute: !muteOnLidClose)
        freezeAllApps = false
        muteOnLidClose = true
        guard change.turnedOffFreezeAll || change.turnedOnMute else { return nil }
        lidCloseDefaultsNotice = change
        return change
    }
}

/// What `Config.applyLidCloseDefaults` changed. The notification and the
/// line in Settings name each change and where to change it back.
struct LidCloseDefaultsChange: Codable, Equatable, Sendable {
    var turnedOffFreezeAll: Bool
    var turnedOnMute: Bool

    static let title = "Kapak kapanma ayarları değişti"

    /// The changes as one clause, for example: "Kapak kapanınca sesi
    /// kapat" artık açık. The quoted names are the Settings toggles'.
    var changes: String {
        var parts: [String] = []
        if turnedOffFreezeAll { parts.append("\"Kapak kapalıyken diğer tüm uygulamaları dondur\" artık kapalı") }
        if turnedOnMute { parts.append("\"Kapak kapanınca sesi kapat\" artık açık") }
        return parts.joined(separator: " ve ")
    }

    private var both: Bool { turnedOffFreezeAll && turnedOnMute }

    var notificationBody: String {
        "Bu güncelleme \(both ? "iki kapak kapanma ayarını" : "bir kapak kapanma ayarını") değiştirdi: \(changes). "
            + "\(both ? "Bunları" : "Bunu") geri almak için Uykusuz menü çubuğu simgesinden Ayarlar\u{2026} öğesini seçin ve Kapak kapanınca yapılacaklar bölümüne bakın."
    }

    var settingsLine: String {
        "Bu güncelleme \(both ? "iki kapak kapanma ayarını" : "bir kapak kapanma ayarını") değiştirdi: \(changes). "
            + "\(both ? "İki anahtar da" : "Anahtar") aşağıda."
    }
}

// MARK: Battery floors

extension Config {
    /// Settings step for both floors; the floors are kept at least one step
    /// apart.
    static let floorStep = 5
    /// Highest end floor Settings offers: one step below a 100% Low Power
    /// Mode floor.
    static let maxEndFloor = 100 - floorStep

    /// A non-zero end floor sits below the Low Power Mode floor, so the mode
    /// gets its chance before the end.
    var floorsAreOrdered: Bool { endFloor == 0 || endFloor < lowPowerFloor }

    /// Sets the end floor (0...`maxEndFloor`) and raises the Low Power Mode
    /// floor one step above it when it would otherwise not be above it.
    mutating func setEndFloor(_ value: Int) {
        endFloor = min(max(value, 0), Config.maxEndFloor)
        if endFloor > 0, lowPowerFloor <= endFloor {
            lowPowerFloor = min(endFloor + Config.floorStep, 100)
        }
    }

    /// Sets the Low Power Mode floor (0...100) and lowers the end floor one
    /// step below it when it would otherwise not be below it. An end floor
    /// pushed to 0 is off.
    mutating func setLowPowerFloor(_ value: Int) {
        lowPowerFloor = min(max(value, 0), 100)
        if endFloor > 0, endFloor >= lowPowerFloor {
            endFloor = max(lowPowerFloor - Config.floorStep, 0)
        }
    }

    /// Clamps both floors to their ranges and restores the order by raising
    /// the Low Power Mode floor, never by lowering the end the user asked
    /// for. Returns a description of the change for the log, or nil when
    /// nothing changed. Run on a config.json that Settings did not write.
    mutating func normalizeFloors() -> String? {
        let before = (lowPowerFloor, endFloor)
        lowPowerFloor = min(max(lowPowerFloor, 0), 100)
        endFloor = min(max(endFloor, 0), Config.maxEndFloor)
        if !floorsAreOrdered {
            lowPowerFloor = min(endFloor + Config.floorStep, 100)
        }
        guard (lowPowerFloor, endFloor) != before else { return nil }
        return "battery floors corrected: lowPowerFloor \(before.0) -> \(lowPowerFloor), endFloor \(before.1) -> \(endFloor)"
    }
}

/// How a message reaches the user's iPhone. iMessage to the user's own
/// number lands in the chat with themselves and the phone shows no
/// notification for it, so Reminders is the default: a reminder in the
/// iCloud list "Uykusuz" whose alert the iPhone shows.
enum PhoneAlertRoute: String, Codable, CaseIterable, Sendable {
    case reminders
    case imessage

    var title: String {
        switch self {
        case .reminders: "Anımsatıcılar"
        case .imessage: "iMessage"
        }
    }
}

/// How loud the natural voice plays. `SpeechLevel` raises it to about what
/// music and video play at, which is right in a noisy room but jumps out
/// after a video watched at a moderate volume; `normal` is 5 dB under that,
/// a little above the Mac's own Turkish voice.
enum VoiceLevel: String, Codable, CaseIterable, Sendable {
    case quiet
    case normal
    case loud

    /// What the output is multiplied by.
    var gain: Float {
        switch self {
        case .quiet: 0.316 // -10 dB
        case .normal: 0.562 // -5 dB
        case .loud: 1
        }
    }

    var title: String {
        switch self {
        case .quiet: "Kısık"
        case .normal: "Normal"
        case .loud: "Yüksek (gürültülü yerler için)"
        }
    }
}


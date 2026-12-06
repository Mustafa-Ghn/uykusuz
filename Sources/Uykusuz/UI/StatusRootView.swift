import SwiftUI

/// Everything drawn inside the status item: the mark, the three pill slots
/// while entering, or the countdown while a session runs or starts.
///
/// The layout here changes only on state the controller sets outside any
/// animation transaction (`slotsPresent`, `phase` and `startError`), and
/// reports its width once per such change; the controller writes the
/// status item's length to it once (`StatusWidthWriter`), decoupled from
/// this layout. Everything that animates inside (the pills staggering in and out,
/// the focus ring, the countdown and the ring coming and going) is scale,
/// offset and opacity, anchored at the leading edge so the bar reads as
/// growing out of the mark; the bar narrows only once the content on its
/// way out has gone.
struct StatusRootView: View {
    let model: MenuBarModel
    let manager: SessionManager
    let onTapIcon: () -> Void
    let onTapPill: (DurationInput.Field) -> Void
    let onTapCountdown: () -> Void
    let onHoldEnd: () -> Void
    let onWidthChange: (CGFloat) -> Void
    /// The DeepSeek balance ring, while a background DeepSeek agent runs.
    var deepSeekBalance: DeepSeekBalanceMonitor = .shared
    /// The ChatGPT quota ring, while a ChatGPT agent works.
    var chatGPTQuota: ChatGPTQuotaMonitor = .shared

    @Environment(\.accessibilityReduceMotion) private var reduceMotionEnv

    /// Scale of a pill slot's content while hidden; the same shape as
    /// `Motion.pillTransition`, driven by `visiblePills` instead of by
    /// inserting and removing the pill (which would move the layout).
    private static let hiddenPillScale: CGFloat = 0.55
    /// Gap between the mark and the slots, and between the slots.
    private static let slotSpacing: CGFloat = 7
    /// Each slot's laid-out width, for the distance a collapsing pill
    /// travels; a fixed slot's width never changes once measured.
    @State private var pillWidths: [DurationInput.Field: CGFloat] = [:]

    private var reduceMotion: Bool { reduceMotionEnv || Motion.reduceMotion }
    /// Sleep is held right now (journal-backed), independent of the UI phase.
    private var isRunning: Bool { manager.isActive }
    /// Both, not either: the phase can lag the manager by a hop when a
    /// session ends, and that window must not offer an end ring and a
    /// countdown for a session that is already gone.
    private var showsRunningControls: Bool { model.phase.showsRunningControls && isRunning }
    /// A pending start shows its projected countdown; a confirmed session its
    /// live one.
    private var showsCountdown: Bool { model.phase == .starting || showsRunningControls }
    /// The eye opens the moment Enter starts a session, not when the manager
    /// confirms it: the blink is the first thing that answers the keystroke.
    /// A refused start closes it again with the pills coming back.
    private var eyeOpen: Bool { isRunning || model.phase == .starting }

    private var countdownText: String {
        Self.countdownText(pending: model.pendingCountdown, live: liveText, phase: model.phase)
    }

    /// The automatic session reads what keeps the Mac awake instead of a
    /// countdown. Its countdown text is not read at all then, so it does
    /// not redraw the item every second.
    private var liveText: String {
        Self.liveText(isAutoSession: manager.isAutoSession, agent: manager.autoSessionAgentName, countdown: { manager.countdownText })
    }

    static func liveText(isAutoSession: Bool, agent: String = MenuBarModel.autoSessionText, countdown: () -> String) -> String {
        isAutoSession ? agent : countdown()
    }

    /// Automatic sessions are paused: a mark beside the closed eye, so the
    /// pause is not forgotten. Read when the config changes; the pause's
    /// end clears it there (`AgentAutoSession`).
    private var showsPauseMark: Bool {
        Self.showsPauseMark(
            phase: model.phase,
            isRunning: isRunning,
            autoSessionOn: manager.config.autoSession,
            paused: manager.autoSessionsPaused(at: Date())
        )
    }

    static func showsPauseMark(phase: MenuBarModel.Phase, isRunning: Bool, autoSessionOn: Bool, paused: Bool) -> Bool {
        phase == .idle && !isRunning && autoSessionOn && paused
    }

    private var pauseMark: some View {
        Image(systemName: "pause.circle")
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.secondary)
            .padding(.trailing, 1)
            .transition(Motion.countdownTransition(reduceMotion: reduceMotion))
            .accessibilityLabel("Otomatik oturum duraklatıldı")
    }

    /// What the countdown reads. A projection, when there is one, wins over
    /// the live text: an extension typed over a running session shows its
    /// new end at Enter, not when the manager confirms it. Static so the
    /// precedence can be pinned without a manager.
    static func countdownText(pending: String?, live: String, phase: MenuBarModel.Phase) -> String {
        if let pending { return pending }
        if !live.isEmpty { return live }
        // A start with no projection; should not happen but keeps the view total.
        return phase == .starting ? MenuBarModel.startingText : ""
    }

    var body: some View {
        HStack(spacing: Self.slotSpacing) {
            icon
            // What comes and goes with the layout carries its own animation
            // on its transition (`Motion.countdownTransition` and friends):
            // the branch switches outside any animation, and an
            // `.animation(_:value:)` on this container did not reach it.
            if model.slotsPresent {
                pills
                if let error = model.startError {
                    startError(error)
                        .opacity(model.startErrorShown ? 1 : 0)
                        .animation(Motion.base(reduceMotion: reduceMotion), value: model.startErrorShown)
                }
            } else if showsCountdown {
                countdown
                if showsRunningControls {
                    HoldToEndButton(reduceMotion: reduceMotion, action: onHoldEnd)
                        .transition(Motion.ringTransition(reduceMotion: reduceMotion))
                }
            } else if showsPauseMark {
                pauseMark
            }
            // Not beside the pills: the bar is for typing a time then. A
            // ring whose agent is named in the countdown sits left of the
            // name instead (`agentLabel`).
            if !model.slotsPresent {
                ForEach(standaloneRings) { ring in
                    QuotaRing(ring: ring)
                        .transition(Motion.ringTransition(reduceMotion: reduceMotion))
                }
            }
        }
        .padding(.leading, 6)
        // Never animated: `slotsPresent` can land in the same transaction as
        // a `withAnimation` (a refused start reopens the pills in one turn),
        // and an interpolated inset would report a width per frame.
        .animation(nil) { $0.padding(.trailing, model.slotsPresent ? 8 : 6) }
        .frame(height: NSStatusBar.system.thickness)
        .fixedSize()
        .contentShape(Rectangle())
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { width in
            onWidthChange(width)
        }
        // The host is kept as wide as the widest content it has held, so the
        // content must sit at its leading edge rather than centred in it.
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// A closed eye while idle; it opens while sleep is held, so the app
    /// visibly does something even when Low Power Mode is not showing.
    private var icon: some View {
        EyeMarkView(isRunning: eyeOpen, reduceMotion: reduceMotion)
            .frame(width: 20, height: 20)
            .contentShape(Rectangle())
            .phaseAnimator([CGFloat(1), reduceMotion ? 1 : 0.86, 1], trigger: model.iconBounce) { content, scale in
                content.scaleEffect(scale)
            } animation: { _ in
                Motion.snappy(reduceMotion: reduceMotion)
            }
            .onTapGesture(perform: onTapIcon)
            .accessibilityLabel("Uykusuz")
    }

    /// All three slots are in the layout whenever they are present;
    /// `visiblePills` only scales, moves and fades each slot's content, so
    /// the stagger never moves the layout. A hidden pill has two shapes:
    /// retracted in place (the open stagger's starting point, scaled down
    /// from its leading edge), and while `pillsCollapsing` (a close)
    /// folded towards the eye: shifted left by its own distance from the
    /// first slot, so all three converge on the mark, and shrunk to
    /// `Motion.collapseScale`. The farthest pill leaves first (the stagger
    /// steps `visiblePills` down), so the pills still up always run
    /// unbroken from the eye and each one slides under its neighbour
    /// (`zIndex`) as the bar folds shut. Reduce Motion: opacity only.
    private var pills: some View {
        ForEach(Array(DurationInput.Field.allCases.enumerated()), id: \.element) { index, field in
            let shown = index < model.visiblePills
            let collapsing = !shown && model.pillsCollapsing && !reduceMotion
            let fullSize = shown || reduceMotion
            let scale: CGFloat = collapsing ? Motion.collapseScale : (fullSize ? 1 : Self.hiddenPillScale)
            let travel: CGFloat = collapsing ? collapseTravel(index: index) : 0
            PillView(
                field: field,
                text: model.input.text(for: field),
                focused: model.focused == field,
                valid: model.input.isValid(field),
                glowVisible: model.focusVisible,
                focusBounce: model.focusBounce,
                rejectBounce: model.rejectBounce,
                reduceMotion: reduceMotion,
                onTap: { onTapPill(field) }
            )
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.size.width
            } action: { width in
                pillWidths[field] = width
            }
            .scaleEffect(scale, anchor: .leading)
            .offset(x: -travel)
            .opacity(shown ? 1 : 0)
            .accessibilityHidden(!shown)
            // A slot born already shown (the first pill when its stagger step
            // lands in the same transaction as the slots, every pill when a
            // refused start puts them straight back) has no hidden frame to
            // spring from, so it springs in through the same shape as a
            // transition. One born hidden must not: its stagger step would
            // then compound with a transition still in flight. Removal is
            // instant either way, so a leaving slot never holds the layout.
            .transition(.asymmetric(insertion: shown ? Motion.pillTransition(reduceMotion: reduceMotion) : .identity, removal: .identity))
            .zIndex(Double(10 - index))
        }
    }

    /// How far the pill in slot `index` travels to put its leading edge on
    /// the first slot's: the slots before it and the gaps between. Zero for
    /// the first slot, which shrinks and fades where it is (its leading
    /// edge already abuts the mark). A slot not yet measured contributes
    /// nothing, so the pill still shrinks and fades in place.
    private func collapseTravel(index: Int) -> CGFloat {
        let before = DurationInput.Field.allCases.prefix(index).reduce(CGFloat(0)) { $0 + (pillWidths[$1] ?? 0) }
        return before + Self.slotSpacing * CGFloat(index)
    }

    /// Each quota ring shown now, in the order agents are named.
    private var rings: [QuotaRing.Spec] {
        var out: [QuotaRing.Spec] = []
        if let quota = chatGPTQuota.display {
            out.append(QuotaRing.Spec(agent: CodexActivity.name, fraction: quota.fraction, level: quota.level, help: quota.menuLine, accessibilityText: quota.accessibilityText))
        }
        if let balance = deepSeekBalance.display {
            out.append(QuotaRing.Spec(agent: DeepSeekActivity.name, fraction: balance.fraction, level: balance.level, help: balance.menuLine, accessibilityText: balance.accessibilityText))
        }
        return out
    }

    /// The countdown reads the names of the agents at work.
    private var showsAgentNames: Bool {
        showsCountdown && model.pendingCountdown == nil && manager.isAutoSession && countdownText == manager.autoSessionAgentName
    }

    /// The rings not drawn beside their agent's name.
    private var standaloneRings: [QuotaRing.Spec] {
        let all = rings
        guard showsAgentNames else { return all }
        let inline = Set(Self.labelRuns(countdownText, ringed: all.map(\.agent)).compactMap { run -> String? in
            if case let .ring(agent) = run { return agent }
            return nil
        })
        return all.filter { !inline.contains($0.agent) }
    }

    enum LabelRun: Equatable {
        case text(String)
        case ring(String)
    }

    /// The agent names cut where a ringed name starts, each such piece led
    /// by its ring: "Claude ve DeepSeek" with DeepSeek ringed reads
    /// "Claude ve", the ring, "DeepSeek". Only a whole word is a name.
    static func labelRuns(_ text: String, ringed: [String]) -> [LabelRun] {
        var starts: [(String.Index, String)] = []
        for name in ringed where !name.isEmpty {
            var from = text.startIndex
            while let range = text.range(of: name, range: from..<text.endIndex) {
                let before = range.lowerBound == text.startIndex || !text[text.index(before: range.lowerBound)].isLetter
                let after = range.upperBound == text.endIndex || !text[range.upperBound].isLetter
                if before, after { starts.append((range.lowerBound, name)) }
                from = range.upperBound
            }
        }
        starts.sort { $0.0 < $1.0 }
        var runs: [LabelRun] = []
        var cursor = text.startIndex
        func piece(_ end: String.Index) {
            let part = text[cursor..<end].trimmingCharacters(in: .whitespaces)
            if !part.isEmpty { runs.append(.text(part)) }
        }
        // The name itself opens the next piece.
        for (start, name) in starts where runs.isEmpty || start > cursor {
            piece(start)
            runs.append(.ring(name))
            cursor = start
        }
        piece(text.endIndex)
        return runs
    }

    /// The countdown's text, with each ringed agent's ring left of its name.
    @ViewBuilder private var countdownLabel: some View {
        let specs = rings
        if showsAgentNames, !specs.isEmpty {
            HStack(spacing: 4) {
                ForEach(Array(Self.labelRuns(countdownText, ringed: specs.map(\.agent)).enumerated()), id: \.offset) { _, run in
                    switch run {
                    case let .text(part):
                        Text(part)
                    case let .ring(agent):
                        if let spec = specs.first(where: { $0.agent == agent }) {
                            QuotaRing(ring: spec)
                        }
                    }
                }
            }
        } else {
            Text(countdownText)
        }
    }

    /// The live countdown while running, or the projected one while a start
    /// is pending: the manager has to arm the recovery agent and disable
    /// sleep first, and either can take seconds. The projection is what the
    /// session will read once confirmed, so the live text replaces it
    /// without a jump; the hold-to-end ring waits for the confirmation.
    private var countdown: some View {
        countdownLabel
            .font(.system(size: 13, weight: .medium, design: .rounded))
            .monospacedDigit()
            // No content transition and no animation: a per-frame one is a
            // per-frame status item re-render, about 23 ms each. See
            // `Motion.countdownTick`.
            .animation(Motion.countdownTick, value: countdownText)
            .padding(.trailing, 1)
            .transition(Motion.countdownTransition(reduceMotion: reduceMotion))
            .contentShape(Rectangle())
            .onTapGesture(perform: onTapCountdown)
            .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        if model.phase == .starting { return "Oturum başlatılıyor" }
        if manager.isAutoSession, countdownText == manager.autoSessionAgentName {
            return MenuBarModel.autoSessionAccessibilityText(agent: manager.autoSessionAgentName)
        }
        return countdownText
    }

    /// The manager refused the start: say so next to the pills the value is
    /// still in. The full reason lives in the right-click menu.
    private func startError(_ text: String) -> some View {
        Label(text, systemImage: "exclamationmark.triangle.fill")
            .font(.system(size: 11, weight: .medium, design: .rounded))
            .labelStyle(.titleAndIcon)
            .foregroundStyle(Color(brand: BrandPalette.violet))
            .lineLimit(1)
            .fixedSize()
            .transition(Motion.errorTransition(reduceMotion: reduceMotion))
            .accessibilityLabel("Başlatma başarısız")
    }
}

/// A quota as a ring left of its agent's name: monochrome like the mark
/// while there is enough, orange once low, an empty red ring once gone.
/// The DeepSeek balance is full at the highest balance seen since the last
/// top-up; ChatGPT's quota at an unused window.
struct QuotaRing: View {
    struct Spec: Equatable, Identifiable {
        var agent: String
        var fraction: Double
        var level: QuotaLevel
        var help: String
        var accessibilityText: String
        var id: String { agent }
    }

    let ring: Spec
    static let diameter: CGFloat = 12
    static let lineWidth: CGFloat = 2

    private var tint: Color {
        switch ring.level {
        case .normal: .primary
        case .low: .orange
        case .out: .red
        }
    }

    var body: some View {
        ZStack {
            Circle()
                .stroke(ring.level == .out ? Color.red : Color.primary.opacity(0.25), lineWidth: Self.lineWidth)
            Circle()
                .trim(from: 0, to: ring.fraction)
                .stroke(tint, style: StrokeStyle(lineWidth: Self.lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: Self.diameter, height: Self.diameter)
        .help(ring.help)
        .accessibilityElement()
        .accessibilityLabel(ring.accessibilityText)
    }
}

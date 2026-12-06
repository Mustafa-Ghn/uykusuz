import Foundation
import Observation

/// The "Özet" button in the reply window (`SummaryPlayerView`): whether it can
/// be pressed and what pressing it does. `ClaudeReplyReader` makes one for
/// each reply it shows and moves it through these states.
@MainActor
@Observable
final class ReplySummaryButton {
    enum State: Equatable {
        /// The key is being looked up.
        case checking
        /// No Claude API key to ask with: the button cannot be pressed.
        case noKey(String)
        case ready
        /// Claude is writing the summary.
        case working
        /// The last try failed; the button tries again.
        case failed(String)
        /// The window shows the summary; the button goes back to the reply.
        case showingSummary
    }

    static let label = "Özet"
    static let workingLabel = "Özetleniyor\u{2026}"
    static let retryLabel = "Yeniden dene"
    static let backLabel = "Yanıtın tamamı"
    static let readyHelp = "Claude bu turu Ayarlar'da seçtiğiniz model ve eforla özetler; yanıtlamanız gerekenleri ve size sormadan verdiği kararları sıralar. Yüksek eforda bir iki dakika sürebilir."
    static let backHelp = "Claude'un yanıtının tamamını dinle"
    static let noKey = "Özet için Ayarlar > Sen yokken özeti bölümüne Claude API anahtarı kaydedin."
    static let unreadableKey = "Kayıtlı Claude API anahtarını bu sürüm okuyamıyor; Ayarlar'da yeniden kaydedin."

    private(set) var state: State
    @ObservationIgnored private let onTap: @MainActor () -> Void

    init(state: State = .checking, onTap: @escaping @MainActor () -> Void) {
        self.state = state
        self.onTap = onTap
    }

    func set(_ state: State) {
        if self.state != state { self.state = state }
    }

    var isEnabled: Bool {
        switch state {
        case .ready, .failed, .showingSummary: true
        case .checking, .noKey, .working: false
        }
    }

    var title: String {
        switch state {
        case .checking, .noKey, .ready: Self.label
        case .working: Self.workingLabel
        case .failed: Self.retryLabel
        case .showingSummary: Self.backLabel
        }
    }

    var help: String {
        switch state {
        case .checking, .ready, .working: Self.readyHelp
        case let .noKey(reason): reason
        case let .failed(reason): reason
        case .showingSummary: Self.backHelp
        }
    }

    /// Shown under the title: why the last try failed.
    var failure: String? {
        if case let .failed(reason) = state { return "Özet alınamadı: \(reason)" }
        return nil
    }

    func tap() {
        guard isEnabled else { return }
        onTap()
    }

    /// The button's state for what reading the key found.
    static func state(for key: AnthropicKeyRead) -> State {
        switch key {
        case .key: .ready
        case .none: .noKey(noKey)
        case .unreadable: .noKey(unreadableKey)
        case let .error(message): .noKey("Claude API anahtarı okunamadı: \(message)")
        }
    }
}

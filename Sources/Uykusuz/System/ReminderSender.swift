import EventKit
import Foundation

/// Tells the phone through Reminders (fork addition): each message becomes a
/// reminder in the list "Uykusuz" with an alert `alertDelay` from now. The
/// list is made in the same account as the default list, so with iCloud
/// Reminders it reaches the iPhone, which shows the alert as a notification.
/// The delay gives iCloud time to bring the reminder over before the alert
/// is due. Reminders Uykusuz made (marked by `marker`) that are older than
/// `keep` are deleted as new ones come, so the list does not fill up; the
/// user's own reminders are never touched. The first send makes macOS ask
/// once for access to Reminders.
struct ReminderSender: MessageSending {
    static let listName = "Uykusuz"
    static let marker = URL(string: "uykusuz://alert")!
    static let alertDelay: TimeInterval = 60
    static let keep: TimeInterval = 24 * 60 * 60

    func send(_ text: String, to _: String) async throws {
        let store = EKEventStore()
        try await Self.authorize(store)
        let list = try Self.list(in: store)
        let now = Date()
        await Self.prune(list, in: store, now: now)
        let reminder = EKReminder(eventStore: store)
        reminder.calendar = list
        reminder.title = text
        reminder.url = Self.marker
        let due = now.addingTimeInterval(Self.alertDelay)
        reminder.dueDateComponents = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: due)
        reminder.addAlarm(EKAlarm(absoluteDate: due))
        do {
            try store.save(reminder, commit: true)
        } catch {
            throw MessageSendError(message: "Anımsatıcı kaydedilemedi: \(error.localizedDescription)")
        }
    }

    static let deniedText = "Uykusuz'un Anımsatıcılar izni yok: Sistem Ayarları > Gizlilik ve Güvenlik > Anımsatıcılar'da Uykusuz'u açın"

    private static func authorize(_ store: EKEventStore) async throws {
        switch EKEventStore.authorizationStatus(for: .reminder) {
        case .fullAccess:
            return
        case .notDetermined:
            let granted = (try? await store.requestFullAccessToReminders()) ?? false
            if !granted { throw MessageSendError(message: deniedText) }
        default:
            throw MessageSendError(message: deniedText)
        }
    }

    /// The list "Uykusuz", made next to the default list when missing.
    private static func list(in store: EKEventStore) throws -> EKCalendar {
        if let found = store.calendars(for: .reminder).first(where: { $0.title == listName && $0.allowsContentModifications }) {
            return found
        }
        guard let source = store.defaultCalendarForNewReminders()?.source ?? store.sources.first(where: { $0.sourceType == .local }) else {
            throw MessageSendError(message: "Anımsatıcılar'da liste açılacak bir hesap bulunamadı")
        }
        if source.sourceType == .local {
            Log.info("reminders: no iCloud account; the list stays on this Mac")
        }
        let list = EKCalendar(for: .reminder, eventStore: store)
        list.title = listName
        list.source = source
        do {
            try store.saveCalendar(list, commit: true)
        } catch {
            throw MessageSendError(message: "Anımsatıcılar'da \"\(listName)\" listesi açılamadı: \(error.localizedDescription)")
        }
        return list
    }

    /// Whether a reminder is one of Uykusuz's own that has served its turn.
    static func isStale(url: URL?, created: Date?, now: Date) -> Bool {
        guard url == marker, let created else { return false }
        return now.timeIntervalSince(created) > keep
    }

    private final class Box<T>: @unchecked Sendable {
        let value: T
        init(_ value: T) { self.value = value }
    }

    private static func prune(_ list: EKCalendar, in store: EKEventStore, now: Date) async {
        let box = Box(store)
        let predicate = store.predicateForReminders(in: [list])
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            box.value.fetchReminders(matching: predicate) { found in
                var removed = 0
                for reminder in found ?? [] where isStale(url: reminder.url, created: reminder.creationDate, now: now) {
                    if (try? box.value.remove(reminder, commit: false)) != nil { removed += 1 }
                }
                if removed > 0 {
                    try? box.value.commit()
                    Log.info("reminders: removed \(removed) old alert(s)")
                }
                done.resume()
            }
        }
    }
}

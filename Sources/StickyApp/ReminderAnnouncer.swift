import AppKit
import StickyCore
@preconcurrency import UserNotifications

/// The system's notifications, for reminders that come while the app is not running.
///
/// Nobody should be told twice. The note itself is the better reminder, so it goes first: the notification is handed to
/// the system for a few seconds after the time, and the app takes it back when it brings the note forward. When the app
/// is not there to do that, the notification appears. The sound of a note that comes forward follows the user's
/// choice for our notifications.
@MainActor
struct ReminderAnnouncer {
    /// What the system says at a time: the time itself, or the early notice of it, which names it in `body` (ADR 0016).
    struct Announcement: Equatable {
        var date: Date
        var title: String
        var body = ""
        var isNotice: Bool { !body.isEmpty }
    }

    /// Replaces what was scheduled for the note.
    var schedule: (UUID, [Announcement]) -> Void
    var withdraw: (UUID) -> Void
    /// Asks the user, at most once ever. Calls back when we may.
    var askPermission: (@escaping @MainActor () -> Void) -> Void
    /// The user said no.
    var isDenied: (@escaping @MainActor (Bool) -> Void) -> Void
    var playSound: () -> Void

    static let none = ReminderAnnouncer(
        schedule: { _, _ in }, withdraw: { _ in }, askPermission: { _ in }, isDenied: { $0(false) }, playSound: {})

    /// How long the system waits for the app to bring the note forward itself: more than the tolerance of its timer.
    nonisolated static let delay: TimeInterval = 5

    /// `open` is called with the note of a notification the user clicked.
    static func system(open: @escaping @MainActor (UUID) -> Void) -> ReminderAnnouncer {
        // Outside an app bundle, UNUserNotificationCenter stops the process. A copy with a folder of its own has the
        // bundle id of the installed app, and would mix its notifications with the user's.
        guard Bundle.main.bundleURL.pathExtension == "app", Bundle.main.bundleIdentifier != nil,
              ProcessInfo.processInfo.environment["STICKY_NOTE_HOME"] == nil else { return .none }
        let center = UNUserNotificationCenter.current()
        let clicks = NotificationClicks(open: open)
        center.delegate = clicks
        return ReminderAnnouncer(
            schedule: { id, all in
                let requests = all.map { request(id, $0) }, names = Set(requests.map(\.identifier))
                center.removePendingNotificationRequests(withIdentifiers: identifiers(id).filter { !names.contains($0) })
                // `clicks` lives as long as this closure; the centre does not keep its delegate.
                withExtendedLifetime(clicks) { requests.forEach { center.add($0) } }
            },
            withdraw: { id in
                center.removePendingNotificationRequests(withIdentifiers: identifiers(id))
                center.removeDeliveredNotifications(withIdentifiers: identifiers(id))
            },
            askPermission: { granted in
                center.requestAuthorization(options: [.alert, .sound]) { @Sendable isGranted, _ in
                    if isGranted { Task { @MainActor in granted() } }
                }
            },
            isDenied: { answer in
                center.getNotificationSettings { @Sendable settings in
                    let isDenied = settings.authorizationStatus == .denied
                    Task { @MainActor in answer(isDenied) }
                }
            },
            playSound: {
                center.getNotificationSettings { @Sendable settings in
                    guard settings.authorizationStatus == .authorized, settings.soundSetting == .enabled else { return }
                    Task { @MainActor in NSSound(named: "Glass")?.play() }
                }
            })
    }

    /// Of the time itself, and of its early notice.
    nonisolated static func identifiers(_ id: UUID) -> [String] { ["reminder." + id.uuidString, "reminder." + id.uuidString + ".early"] }
    nonisolated static func note(of identifier: String) -> UUID? { UUID(uuidString: String(identifier.dropFirst("reminder.".count).prefix(36))) }

    // shortcut: only the next time of a repeating reminder. If the app stays closed for days, one notification comes, not
    // one per day. Schedule several when somebody misses them.
    static func request(_ id: UUID, _ new: Announcement) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = new.title.isEmpty ? L("Reminder") : new.title
        content.body = new.body
        content.sound = .default
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        // With its time zone: the moment stays the same when the Mac travels.
        let parts = calendar.dateComponents(
            [.calendar, .timeZone, .year, .month, .day, .hour, .minute, .second], from: new.date.addingTimeInterval(delay))
        return UNNotificationRequest(identifier: identifiers(id)[new.isNotice ? 1 : 0], content: content,
                                     trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false))
    }

    static func openSystemSettings() {
        let id = Bundle.main.bundleIdentifier ?? ""
        guard let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=\(id)") else { return }
        NSWorkspace.shared.open(url)
    }
}

/// The notification centre calls its delegate on any thread.
private final class NotificationClicks: NSObject, UNUserNotificationCenterDelegate, Sendable {
    private let open: @MainActor (UUID) -> Void
    init(open: @escaping @MainActor (UUID) -> Void) { self.open = open }

    /// While one of our windows is active. The note is on the screen already.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) { completionHandler([]) }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        if response.actionIdentifier == UNNotificationDefaultActionIdentifier,
           let id = ReminderAnnouncer.note(of: response.notification.request.identifier) {
            Task { @MainActor [open] in open(id) }
        }
        completionHandler()
    }
}

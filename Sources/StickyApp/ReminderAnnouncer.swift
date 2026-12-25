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
    /// Replaces what was scheduled for the note.
    var schedule: (UUID, Date, _ title: String) -> Void
    var withdraw: (UUID) -> Void
    /// Asks the user, at most once ever. Calls back when we may.
    var askPermission: (@escaping @MainActor () -> Void) -> Void
    /// The user said no.
    var isDenied: (@escaping @MainActor (Bool) -> Void) -> Void
    var playSound: () -> Void

    static let none = ReminderAnnouncer(
        schedule: { _, _, _ in }, withdraw: { _ in }, askPermission: { _ in }, isDenied: { $0(false) }, playSound: {})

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
            schedule: { id, date, title in
                // `clicks` lives as long as this closure; the centre does not keep its delegate.
                withExtendedLifetime(clicks) { center.add(request(id, date, title)) }
            },
            withdraw: { id in
                center.removePendingNotificationRequests(withIdentifiers: [identifier(id)])
                center.removeDeliveredNotifications(withIdentifiers: [identifier(id)])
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

    nonisolated static func identifier(_ id: UUID) -> String { "reminder." + id.uuidString }

    // shortcut: only the next time of a repeating reminder. If the app stays closed for days, one notification comes, not
    // one per day. Schedule several when somebody misses them.
    static func request(_ id: UUID, _ date: Date, _ title: String) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = title.isEmpty ? L("Reminder") : title
        content.sound = .default
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        // With its time zone: the moment stays the same when the Mac travels.
        let parts = calendar.dateComponents(
            [.calendar, .timeZone, .year, .month, .day, .hour, .minute, .second], from: date.addingTimeInterval(delay))
        return UNNotificationRequest(identifier: identifier(id), content: content,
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
        let name = response.notification.request.identifier
        if response.actionIdentifier == UNNotificationDefaultActionIdentifier,
           let id = UUID(uuidString: String(name.dropFirst("reminder.".count))) {
            Task { @MainActor [open] in open(id) }
        }
        completionHandler()
    }
}

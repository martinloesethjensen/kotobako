import Foundation
import UserNotifications
import VerbKit

/// Schedules the opt-in verb-of-the-day notifications and routes a tap on one to the verb page.
enum ReminderScheduler {
    static let enabledKey = "reminderEnabled"
    static let minutesKey = "reminderMinutes"
    static let defaultMinutes = 9 * 60
    static let reviewEnabledKey = "reviewReminderEnabled"
    static let reviewMinutesKey = "reviewReminderMinutes"
    static let streakEnabledKey = "streakReminderEnabled"
    static let streakMinutesKey = "streakReminderMinutes"
    static let kanjiEnabledKey = "kanjiReminderEnabled"
    static let kanjiMinutesKey = "kanjiReminderMinutes"
    /// Every request this app schedules; a refresh replaces them all.
    private static let identifierPrefixes = ["verb-of-the-day-", "review-", "streak-", "kanji-"]

    /// True when the user allowed notifications.
    static func requestAuthorization() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    /// The Review, Streak keeper and Kanji reviews settings, with their defaults.
    static var studySettings: StudyReminderSettings {
        let defaults = UserDefaults.appGroup
        return StudyReminderSettings(
            reviewEnabled: defaults.bool(forKey: reviewEnabledKey),
            reviewMinutes: defaults.object(forKey: reviewMinutesKey) as? Int ?? StudyReminderSettings.reviewDefaultMinutes,
            streakEnabled: defaults.bool(forKey: streakEnabledKey),
            streakMinutes: defaults.object(forKey: streakMinutesKey) as? Int ?? StudyReminderSettings.streakDefaultMinutes,
            kanjiEnabled: defaults.bool(forKey: kanjiEnabledKey),
            kanjiMinutes: defaults.object(forKey: kanjiMinutesKey) as? Int ?? StudyReminderSettings.kanjiDefaultMinutes
        )
    }

    /// Replaces our pending notifications: Verb of the day for the next few days (the verb widget's
    /// pool, the verbs at the visible levels), then Review and Streak keeper from the quiz history and
    /// `reviewsDue` (when each quiz review at those levels is due) and Kanji reviews from `kanjiDue`,
    /// when each practised kanji is due.
    /// Only removes them when the switches are off or notifications aren't allowed.
    static func refresh(verbs: [Verb], attempts: [QuizAttempt], reviewsDue: [Date], kanjiDue: [Date]) async {
        let center = UNUserNotificationCenter.current()
        let defaults = UserDefaults.appGroup
        let pending = await center.pendingNotificationRequests()
        center.removePendingNotificationRequests(
            withIdentifiers: pending.map(\.identifier).filter { id in identifierPrefixes.contains { id.hasPrefix($0) } }
        )
        if Task.isCancelled { return }
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }

        let visible = verbs.visible(in: LevelSettings.load())
        let pool = visible.isEmpty ? verbs : visible
        // Weak spots count over the visible verbs only, as the Weak spots quiz the link opens does.
        await scheduleStudyReminders(pool: visible, attempts: attempts, reviewsDue: reviewsDue, kanjiDue: kanjiDue, center: center)
        // A newer refresh (a quiz answer, a setting) replaced this one: its adds must not land
        // after that refresh removed what was pending.
        guard defaults.bool(forKey: enabledKey), !Task.isCancelled else { return }
        let minutes = defaults.object(forKey: minutesKey) as? Int ?? defaultMinutes
        for item in DailyReminder.items(verbs: pool, now: .now, minutesAfterMidnight: minutes) {
            if Task.isCancelled { return }
            let content = UNMutableNotificationContent()
            content.title = item.title
            content.body = item.body
            content.sound = .default
            content.userInfo = ["url": item.url.absoluteString]
            let trigger = UNCalendarNotificationTrigger(dateMatching: item.fireDate, repeats: false)
            try? await center.add(UNNotificationRequest(identifier: item.identifier, content: content, trigger: trigger))
        }
    }
}

extension ReminderScheduler {
    /// Review ("8 forms to review"), Streak keeper and Kanji reviews, per `StudyReminderPlan`.
    fileprivate static func scheduleStudyReminders(
        pool: [Verb], attempts: [QuizAttempt], reviewsDue: [Date], kanjiDue: [Date], center: UNUserNotificationCenter
    ) async {
        let settings = studySettings
        guard settings.reviewEnabled || settings.streakEnabled || settings.kanjiEnabled else { return }
        let forms = Set(QuizForm.all.map(\.id))
        let weakCount = QuizProgress(attempts: attempts)
            .weakPairs(among: Set(pool.map(\.id)))
            .filter { forms.contains($0.formID) }
            .count
        let items = StudyReminderPlan.items(
            attempts: attempts, weakCount: weakCount, reviewsDue: reviewsDue, kanjiDue: kanjiDue,
            settings: settings, now: .now
        )
        for item in items {
            if Task.isCancelled { return }
            let content = UNMutableNotificationContent()
            content.title = StudyReminderText.title(item.kind)
            content.body = StudyReminderText.body(item.kind)
            content.sound = .default
            content.userInfo = ["url": item.url.absoluteString]
            let trigger = UNCalendarNotificationTrigger(dateMatching: item.fireDate, repeats: false)
            try? await center.add(UNNotificationRequest(identifier: item.identifier, content: content, trigger: trigger))
        }
    }
}

/// The study reminders' wording (spec "Wording").
enum StudyReminderText {
    static func title(_ kind: StudyReminderKind) -> String {
        switch kind {
        case .review, .reviewsDue: "Time to review"
        case let .streak(days): days == 1 ? "Keep your streak going" : "Keep your \(days)-day streak"
        case let .kanji(count): count == 1 ? "1 kanji to review" : "\(count) kanji to review"
        }
    }

    static func body(_ kind: StudyReminderKind) -> String {
        switch kind {
        case let .reviewsDue(count): (count == 1 ? "1 review is" : "\(count) reviews are") + " ready. Tap to start."
        case let .review(count): (count == 1 ? "1 form" : "\(count) forms") + " to review. Tap for a Weak spots quiz."
        case .streak: "One quick quiz keeps it going."
        case .kanji: "Type a meaning and a reading for each."
        }
    }
}

/// Receives taps on a reminder. `RootView` watches `pendingURL` and opens it like a widget link.
@MainActor
@Observable
final class ReminderRouter: NSObject, UNUserNotificationCenterDelegate {
    static let shared = ReminderRouter()
    var pendingURL: URL?

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        guard let string = response.notification.request.content.userInfo["url"] as? String,
              let url = URL(string: string) else { return }
        await MainActor.run { pendingURL = url }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}

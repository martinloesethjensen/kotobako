import Foundation

/// Which item a widget shows. Pure so it can be tested without WidgetKit.
public enum DailyPick {
    /// The same element all day and on every device. The day number is Gregorian-day based and
    /// independent of the device calendar: the local year/month/day are read with a Gregorian
    /// calendar that only borrows the caller's time zone, converted to days since 1970-01-01
    /// arithmetically, then taken modulo the item count over the stored item order.
    /// (`calendar.ordinality(of: .day, in: .era)` was observed to differ between 01:00 and
    /// 23:00 of the same local day in Europe/Copenhagen, so it is not used.)
    /// `slotsPerDay` above 1 moves on that many times a day, at even hours after midnight.
    public static func element<T>(
        of items: [T], on date: Date, slotsPerDay: Int = 1, calendar: Calendar = .current
    ) -> T? {
        guard !items.isEmpty else { return nil }
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        let parts = gregorian.dateComponents([.year, .month, .day, .hour], from: date)
        let day = daysSinceEpoch(year: parts.year ?? 1970, month: parts.month ?? 1, day: parts.day ?? 1)
        let slot = day * slotsPerDay + (parts.hour ?? 0) * slotsPerDay / 24
        return items[((slot % items.count) + items.count) % items.count]
    }

    /// The next `count` moments `element` moves on, for a widget's timeline.
    public static func slotStarts(
        after date: Date, slotsPerDay: Int = 1, count: Int, calendar: Calendar = .current
    ) -> [Date] {
        var starts: [Date] = []
        var day = calendar.startOfDay(for: date)
        while starts.count < count {
            for slot in 0..<slotsPerDay where starts.count < count {
                // Not hours added up, which drift on the day the clocks change.
                let start = slot == 0 ? day : calendar.date(
                    bySettingHour: slot * 24 / slotsPerDay, minute: 0, second: 0, of: day
                )
                if let start, start > date { starts.append(start) }
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = calendar.startOfDay(for: next)
        }
        return starts
    }

    public static func random<T>(of items: [T], using generator: inout some RandomNumberGenerator) -> T? {
        items.randomElement(using: &generator)
    }

    /// Days from 1970-01-01 to the proleptic Gregorian date (Hinnant's days_from_civil).
    private static func daysSinceEpoch(year: Int, month: Int, day: Int) -> Int {
        let y = month <= 2 ? year - 1 : year
        let era = (y >= 0 ? y : y - 399) / 400
        let yoe = y - era * 400
        let doy = (153 * (month + (month > 2 ? -3 : 9)) + 2) / 5 + day - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return era * 146_097 + doe - 719_468
    }
}

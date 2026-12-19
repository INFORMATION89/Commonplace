import CommonplaceCore
import Foundation

extension NoteGroup {
    /// Which group a heading is for: what the core grouped by (the core decides the groups; this only words them).
    var listID: String { "\(kind)-\(year)-\(month)" }

    /// The heading shown above the group. Months are worded in the person's language, with the year only when it is
    /// not this year's.
    func title(now: Date, calendar: Calendar) -> String {
        switch kind {
        case .pinned: "Pinned"
        case .today: "Today"
        case .yesterday: "Yesterday"
        case .previous7Days: "Previous 7 Days"
        case .previous30Days: "Previous 30 Days"
        case .results: "\(notes.count) found"
        case .month:
            Self.monthName(year: Int(year), month: Int(month), now: now, calendar: calendar)
        }
    }

    private static func monthName(year: Int, month: Int, now: Date, calendar: Calendar) -> String {
        let names = DateFormatter()
        names.calendar = calendar
        names.timeZone = calendar.timeZone
        names.locale = calendar.locale ?? .current
        names.setLocalizedDateFormatFromTemplate("LLLL")
        let first = calendar.date(from: DateComponents(year: year, month: month, day: 1)) ?? now
        let name = names.string(from: first)
        return year == calendar.component(.year, from: now) ? name : "\(name) \(year)"
    }
}

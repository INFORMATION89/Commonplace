import CommonplaceCore
import Foundation

/// The sidebar's headings: Today, Yesterday, Previous 7 Days, Previous 30 Days, then one per month.
struct NoteGroup: Equatable, Identifiable {
    let title: String
    let notes: [NoteHit]
    var id: String { title }
}

enum DateGroups {
    /// `notes` come newest first and keep that order inside each group.
    static func group(_ notes: [NoteHit], now: Date, calendar: Calendar) -> [NoteGroup] {
        let today = calendar.startOfDay(for: now)
        let year = calendar.component(.year, from: now)
        var groups: [NoteGroup] = []
        for note in notes {
            let title = heading(
                for: Date(timeIntervalSince1970: Double(note.meta.modifiedMs) / 1000), today: today,
                year: year, calendar: calendar)
            if let last = groups.last, last.title == title {
                groups[groups.count - 1] = NoteGroup(title: title, notes: last.notes + [note])
            } else if let index = groups.firstIndex(where: { $0.title == title }) {
                // Not newest first (an outside change moved a date): keep the group together.
                groups[index] = NoteGroup(title: title, notes: groups[index].notes + [note])
            } else {
                groups.append(NoteGroup(title: title, notes: [note]))
            }
        }
        return groups
    }

    static func heading(for date: Date, today: Date, year: Int, calendar: Calendar) -> String {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: today).day ?? 0
        switch days {
        case ...0: return "Today"
        case 1: return "Yesterday"
        case 2...AppConfig.recentDays.week: return "Previous 7 Days"
        case ...AppConfig.recentDays.month: return "Previous 30 Days"
        default:
            let names = DateFormatter()
            names.calendar = calendar
            names.timeZone = calendar.timeZone
            names.locale = calendar.locale ?? .current
            names.setLocalizedDateFormatFromTemplate("LLLL")
            let month = names.string(from: date)
            let thatYear = calendar.component(.year, from: date)
            return thatYear == year ? month : "\(month) \(thatYear)"
        }
    }
}

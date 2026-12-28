import Foundation

/// The headings under which the Library shows what is coming (F-53), in their order.
public enum UpcomingPart: Int, CaseIterable, Sendable {
    /// Due, and nobody has answered.
    case due
    case today, tomorrow
    /// The six days after tomorrow: until then the name of a weekday says which day is meant.
    case week
    case later

    public init(of date: Date, now: Date, calendar: Calendar) {
        let clock = WallClock(calendar)
        switch clock.day(of: date) - clock.day(of: now) {
        case _ where date <= now: self = .due
        case ...0: self = .today
        case 1: self = .tomorrow
        case ...7: self = .week
        default: self = .later
        }
    }
}

extension NoteStore {
    /// The notes with a reminder, the next one first.
    public func upcoming(_ query: String = "", paper: Paper? = nil) -> [Note] {
        search(query, paper: paper).filter { $0.remindsAt != nil }.sorted { $0.remindsAt! < $1.remindsAt! }
    }
}

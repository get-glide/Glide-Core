import Foundation

public enum RecurrenceEngineError: Error, Equatable {
    case missingAnchor
}

public func recurrenceAnchor(for task: TaskLine, fallback: Date) -> Date? {
    let calendar = Calendar.current
    if let dueDate = task.dueDate,
       task.hasDueDate {
        return calendar.startOfDay(for: dueDate)
    }
    if let createdDate = task.createdDate {
        return calendar.startOfDay(for: createdDate)
    }
    return calendar.startOfDay(for: fallback)
}

public func recurringDates(
    recurrence: Recurrence,
    anchor: Date,
    from start: Date,
    to end: Date,
    calendar: Calendar = .current
) -> [Date] {
    let startDay = calendar.startOfDay(for: start)
    let endDay = calendar.startOfDay(for: end)
    let anchorDay = calendar.startOfDay(for: anchor)

    guard startDay <= endDay, anchorDay <= endDay else { return [] }

    var dates: [Date] = []
    var candidate = startDay

    while candidate <= endDay {
        if candidate >= anchorDay && recurrenceMatches(recurrence, candidate: candidate, anchor: anchorDay, calendar: calendar) {
            dates.append(candidate)
        }
        guard let next = calendar.date(byAdding: .day, value: 1, to: candidate) else { break }
        candidate = calendar.startOfDay(for: next)
    }

    return dates
}

private func recurrenceMatches(
    _ recurrence: Recurrence,
    candidate: Date,
    anchor: Date,
    calendar: Calendar
) -> Bool {
    switch recurrence {
    case .daily:
        return true

    case .weekday:
        let weekday = calendar.component(.weekday, from: candidate)
        return weekday >= 2 && weekday <= 6

    case .specificDay(let glideWeekday):
        let weekday = calendar.component(.weekday, from: candidate)
        return weekday == calendarWeekday(glideWeekday)

    case .specificDays(let weekdays):
        let weekday = calendar.component(.weekday, from: candidate)
        return weekdays.contains { calendarWeekday($0) == weekday }

    case .weekly:
        let anchorStart = calendar.startOfDay(for: anchor)
        let candidateStart = calendar.startOfDay(for: candidate)
        guard let days = calendar.dateComponents([.day], from: anchorStart, to: candidateStart).day else { return false }
        return days >= 0 && days % 7 == 0

    case .monthly:
        let candidateComponents = calendar.dateComponents([.year, .month, .day], from: candidate)
        let anchorComponents = calendar.dateComponents([.day], from: anchor)
        guard let anchorDay = anchorComponents.day,
              let candidateDay = candidateComponents.day,
              let candidateMonth = candidateComponents.month,
              let candidateYear = candidateComponents.year,
              let monthRange = calendar.range(of: .day, in: .month, for: candidate) else { return false }
        let monthLastDay = monthRange.count
        let targetDay = min(anchorDay, monthLastDay)
        guard candidateDay == targetDay else { return false }
        return candidateMonth > 0 && candidateYear > 0

    case .none, .carried:
        return false
    }
}

private func calendarWeekday(_ weekday: Weekday) -> Int {
    switch weekday {
    case .sunday: return 1
    case .monday: return 2
    case .tuesday: return 3
    case .wednesday: return 4
    case .thursday: return 5
    case .friday: return 6
    case .saturday: return 7
    }
}

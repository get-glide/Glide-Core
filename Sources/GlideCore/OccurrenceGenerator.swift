import Foundation

public func generateOccurrences(
    lines: [String],
    noteName: String,
    from start: Date,
    to end: Date,
    fallbackAnchor: Date,
    calendar: Calendar = .current
) -> [TaskOccurrence] {
    let startDay = calendar.startOfDay(for: start)
    let endDay = calendar.startOfDay(for: end)
    guard startDay <= endDay else { return [] }

    var occurrences: [TaskOccurrence] = []

    for (lineIndex, line) in lines.enumerated() {
        guard case .task(let task) = parseLine(line) else { continue }

        if task.recurrence == .none {
            guard let dueDate = task.dueDate else {
                guard let anchor = recurrenceAnchor(for: task, fallback: fallbackAnchor) else { continue }
                let occurrenceDay = calendar.startOfDay(for: anchor)
                guard occurrenceDay >= startDay, occurrenceDay <= endDay else { continue }

                occurrences.append(TaskOccurrence(
                    sourceLine: line,
                    sourceNoteName: noteName,
                    sourceLineIndex: lineIndex,
                    occurrenceDate: occurrenceDay,
                    task: task
                ))
                continue
            }
            let occurrenceDay = calendar.startOfDay(for: dueDate)
            guard occurrenceDay >= startDay, occurrenceDay <= endDay else { continue }

            occurrences.append(TaskOccurrence(
                sourceLine: line,
                sourceNoteName: noteName,
                sourceLineIndex: lineIndex,
                occurrenceDate: occurrenceDay,
                task: task
            ))
            continue
        }

        guard let anchor = recurrenceAnchor(for: task, fallback: fallbackAnchor) else { continue }
        let dates = recurringDates(
            recurrence: task.recurrence,
            anchor: anchor,
            from: startDay,
            to: endDay,
            calendar: calendar
        )

        for date in dates {
            occurrences.append(TaskOccurrence(
                sourceLine: line,
                sourceNoteName: noteName,
                sourceLineIndex: lineIndex,
                occurrenceDate: date,
                task: task
            ))
        }
    }

    return sortOccurrencesChronologically(occurrences, calendar: calendar)
}

public func sortOccurrencesChronologically(
    _ occurrences: [TaskOccurrence],
    calendar: Calendar = .current
) -> [TaskOccurrence] {
    occurrences.sorted { lhs, rhs in
        let lhsDay = calendar.startOfDay(for: lhs.occurrenceDate)
        let rhsDay = calendar.startOfDay(for: rhs.occurrenceDate)
        if lhsDay != rhsDay { return lhsDay < rhsDay }

        let lhsMinutes = lhs.task.time.map { $0.hour * 60 + $0.minute }
        let rhsMinutes = rhs.task.time.map { $0.hour * 60 + $0.minute }

        switch (lhsMinutes, rhsMinutes) {
        case let (left?, right?) where left != right:
            return left < right
        case (_?, nil):
            return true
        case (nil, _?):
            return false
        default:
            break
        }

        if lhs.sourceNoteName != rhs.sourceNoteName { return lhs.sourceNoteName < rhs.sourceNoteName }
        if lhs.sourceLineIndex != rhs.sourceLineIndex { return lhs.sourceLineIndex < rhs.sourceLineIndex }
        return lhs.sourceLine < rhs.sourceLine
    }
}

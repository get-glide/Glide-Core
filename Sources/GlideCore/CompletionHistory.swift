import Foundation

public func normalizedCompletionDate(_ date: Date, calendar: Calendar = .current) -> Date {
    calendar.startOfDay(for: date)
}

public func addingCompletionDate(_ line: String, date: Date, calendar: Calendar = .current) -> String {
    guard case .task(let task) = parseLine(line), task.recurrence != .none else { return line }

    let normalized = calendar.startOfDay(for: date)
    var completionDates = task.completionDates
    if !completionDates.contains(where: { calendar.startOfDay(for: $0) == normalized }) {
        completionDates.append(normalized)
    }

    return replacingCompletionHistory(in: line, completionDates: completionDates, calendar: calendar)
}

public func removingCompletionDate(_ line: String, date: Date, calendar: Calendar = .current) -> String {
    guard case .task(let task) = parseLine(line), task.recurrence != .none else { return line }

    let normalized = calendar.startOfDay(for: date)
    let completionDates = task.completionDates.filter {
        calendar.startOfDay(for: $0) != normalized
    }

    return replacingCompletionHistory(in: line, completionDates: completionDates, calendar: calendar)
}

public func replacingCompletionHistory(
    in line: String,
    completionDates: [Date],
    calendar: Calendar = .current
) -> String {
    let doneRegex = /@done\((\d{4}-\d{2}-\d{2})\)/.ignoresCase()
    var result = line

    while let match = result.firstMatch(of: doneRegex) {
        result.replaceSubrange(match.range, with: "")
    }

    var unique: [Date] = []
    for date in completionDates {
        let normalized = calendar.startOfDay(for: date)
        if !unique.contains(normalized) {
            unique.append(normalized)
        }
    }

    let formatter = makeTagDateFormatter()
    let suffix = unique.sorted().map {
        "@done(\(formatter.string(from: $0)))"
    }.joined(separator: " ")

    while result.last == " " || result.last == "\t" {
        result.removeLast()
    }

    if !suffix.isEmpty {
        result += " " + suffix
    }

    return result
}

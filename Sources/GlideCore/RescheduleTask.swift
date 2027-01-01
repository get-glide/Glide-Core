//
//  RescheduleTask.swift
//  GlideCore
//

import Foundation

public func settingDueDate(
    in line: String,
    date: Date?,
    calendar: Calendar = .current
) -> String {
    let formatter = makeTagDateFormatter()
    let replacement = date.map { "@due(\(formatter.string(from: $0)))" } ?? "@due(nil)"
    let dueRegex = /@due\((?:\d{4}-\d{2}-\d{2}|nil)\)/.ignoresCase()

    var result = line
    if let match = result.firstMatch(of: dueRegex) {
        result.replaceSubrange(match.range, with: replacement)
        return result
    }

    while result.last == " " || result.last == "\t" {
        result.removeLast()
    }
    result += " " + replacement
    return result
}

public func addingExcludedDate(
    _ line: String,
    date: Date,
    calendar: Calendar = .current
) -> String {
    guard case .task(let task) = parseLine(line) else { return line }
    var dates = task.excludedDates
    let normalized = calendar.startOfDay(for: date)
    if !dates.contains(normalized) {
        dates.append(normalized)
    }
    return replacingExcludedDates(in: line, dates: dates, calendar: calendar)
}

public func removingExcludedDate(
    _ line: String,
    date: Date,
    calendar: Calendar = .current
) -> String {
    guard case .task(let task) = parseLine(line) else { return line }
    let normalized = calendar.startOfDay(for: date)
    let dates = task.excludedDates.filter { calendar.startOfDay(for: $0) != normalized }
    return replacingExcludedDates(in: line, dates: dates, calendar: calendar)
}

public func addingExtraDate(
    _ line: String,
    date: Date,
    calendar: Calendar = .current
) -> String {
    guard case .task(let task) = parseLine(line) else { return line }
    var dates = task.extraDates
    let normalized = calendar.startOfDay(for: date)
    if !dates.contains(normalized) {
        dates.append(normalized)
    }
    return replacingExtraDates(in: line, dates: dates, calendar: calendar)
}

public func removingExtraDate(
    _ line: String,
    date: Date,
    calendar: Calendar = .current
) -> String {
    guard case .task(let task) = parseLine(line) else { return line }
    let normalized = calendar.startOfDay(for: date)
    let dates = task.extraDates.filter { calendar.startOfDay(for: $0) != normalized }
    return replacingExtraDates(in: line, dates: dates, calendar: calendar)
}

private func replacingExcludedDates(
    in line: String,
    dates: [Date],
    calendar: Calendar
) -> String {
    let regex = /@skip\((\d{4}-\d{2}-\d{2})\)/.ignoresCase()
    var result = line
    while let match = result.firstMatch(of: regex) {
        result.replaceSubrange(match.range, with: "")
    }
    appendDateTags(named: "skip", dates: dates, to: &result, calendar: calendar)
    return result
}

private func replacingExtraDates(
    in line: String,
    dates: [Date],
    calendar: Calendar
) -> String {
    let regex = /@extra\((\d{4}-\d{2}-\d{2})\)/.ignoresCase()
    var result = line
    while let match = result.firstMatch(of: regex) {
        result.replaceSubrange(match.range, with: "")
    }
    appendDateTags(named: "extra", dates: dates, to: &result, calendar: calendar)
    return result
}

private func appendDateTags(
    named name: String,
    dates: [Date],
    to line: inout String,
    calendar: Calendar
) {
    var uniqueDates: [Date] = []
    for date in dates {
        let normalized = calendar.startOfDay(for: date)
        if !uniqueDates.contains(normalized) {
            uniqueDates.append(normalized)
        }
    }

    while line.last == " " || line.last == "\t" {
        line.removeLast()
    }

    let formatter = makeTagDateFormatter()
    let suffix = uniqueDates.sorted().map {
        "@\(name)(\(formatter.string(from: $0)))"
    }.joined(separator: " ")

    if !suffix.isEmpty {
        line += " " + suffix
    }
}

public func settingTime(in line: String, to time: TaskTime) -> String {
    let leading = /^\s*(?:#{1,4}\s+)?/
    guard let lead = line.prefixMatch(of: leading) else { return line }

    return replacingTime(
        in: line,
        at: lead.range.upperBound,
        with: time
    )
}

private func replacingTime(in line: String, at start: String.Index, with time: TaskTime) -> String {
    let timeRegex = /^(\d{1,2}):(\d{2})(\s*(?:am|pm)\b)?/.ignoresCase()
    let checkboxRegex = /^\[([xX ]?)\]\s*/

    var result = line
    let remainder = result[start...]

    if let match = remainder.firstMatch(of: timeRegex) {
        let existing = String(remainder[match.range])
        let replacement = formattedTime(time, existing: existing)
        result.replaceSubrange(match.range, with: replacement)
        return result
    }

    if let box = remainder.firstMatch(of: checkboxRegex) {
        let afterBox = box.range.upperBound
        let afterBoxRemainder = result[afterBox...]

        if let match = afterBoxRemainder.firstMatch(of: timeRegex) {
            let existing = String(afterBoxRemainder[match.range])
            let replacement = formattedTime(time, existing: existing)
            result.replaceSubrange(match.range, with: replacement)
            return result
        }

        let insertion = formattedTime(time, existing: "") + (afterBoxRemainder.isEmpty ? "" : " ")
        result.insert(contentsOf: insertion, at: afterBox)
        return result
    }

    let suffix = result[start...]
    result.insert(contentsOf: formattedTime(time, existing: "") + (suffix.isEmpty ? "" : " "), at: start)
    return result
}

private func skippingSpaces(in string: String, from index: String.Index) -> String.Index {
    var result = index
    while result < string.endIndex, string[result] == " " || string[result] == "\t" {
        result = string.index(after: result)
    }
    return result
}

private func formattedTime(_ time: TaskTime, existing: String) -> String {
    let lowercased = existing.lowercased()

    if lowercased.contains("am") || lowercased.contains("pm") {
        let hour12 = time.hour % 12 == 0 ? 12 : time.hour % 12
        let suffix = time.hour < 12 ? "am" : "pm"
        let separator = lowercased.contains(" am") || lowercased.contains(" pm") ? " " : ""
        return "\(hour12):\(String(format: "%02d", time.minute))\(separator)\(suffix)"
    }

    if existing.contains(":") && !existing.isEmpty {
        return String(format: "%d:%02d", time.hour, time.minute)
    }

    let hour12 = time.hour % 12 == 0 ? 12 : time.hour % 12
    let suffix = time.hour < 12 ? "am" : "pm"
    return "\(hour12):\(String(format: "%02d", time.minute))\(suffix)"
}

public func rescheduledLine(
    _ line: String,
    occurrenceDate: Date,
    to date: Date?,
    time: TaskTime? = nil,
    calendar: Calendar = .current
) -> String? {
    guard case .task(let task) = parseLine(line) else { return nil }

    var result = line

    if task.recurrence == .none {
        result = settingDueDate(in: result, date: date, calendar: calendar)
    } else {
        let oldDate = calendar.startOfDay(for: occurrenceDate)
        let wasCompleted = task.isCompleted(on: oldDate, calendar: calendar)
        let wasExtra = task.extraDates.contains(calendar.startOfDay(for: oldDate))

        if let date {
            let newDate = calendar.startOfDay(for: date)
            if newDate != oldDate {
                if wasExtra {
                    result = removingExtraDate(result, date: oldDate, calendar: calendar)
                } else {
                    result = addingExcludedDate(result, date: oldDate, calendar: calendar)
                }
                result = addingExtraDate(result, date: newDate, calendar: calendar)
                result = removingExcludedDate(result, date: newDate, calendar: calendar)

                if wasCompleted {
                    result = removingCompletionDate(result, date: oldDate, calendar: calendar)
                    result = addingCompletionDate(result, date: newDate, calendar: calendar)
                }
            }
        } else {
            if wasExtra {
                result = removingExtraDate(result, date: oldDate, calendar: calendar)
            } else {
                result = addingExcludedDate(result, date: oldDate, calendar: calendar)
            }
            if wasCompleted {
                result = removingCompletionDate(result, date: oldDate, calendar: calendar)
            }
        }
    }

    if let time {
        result = settingTime(in: result, to: time)
    }

    return result
}

@discardableResult
public func rescheduleTask(
    sourceNoteName: String,
    sourceLineIndex: Int,
    sourceLine: String,
    occurrenceDate: Date,
    to date: Date?,
    time: TaskTime? = nil,
    in store: NoteStore,
    calendar: Calendar = .current
) throws -> Bool {
    let contents = try store.read(sourceNoteName)
    var lines = contents.components(separatedBy: "\n")

    guard lines.indices.contains(sourceLineIndex),
          lines[sourceLineIndex] == sourceLine,
          let updated = rescheduledLine(
              sourceLine,
              occurrenceDate: occurrenceDate,
              to: date,
              time: time,
              calendar: calendar
          ) else { return false }

    lines[sourceLineIndex] = updated
    try store.write(lines.joined(separator: "\n"), to: sourceNoteName)
    return true
}

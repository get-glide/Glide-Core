import Foundation

private func parseTime(line: String) -> (time: TaskTime, remainder: String)? {
    let timeRegex = /^(\d{1,2}):(\d{2})\s*(?:(am|pm)\b)?/.ignoresCase()
    
    guard let match = line.firstMatch(of: timeRegex) else {return nil}
    guard var hour = Int(match.1), let minute = Int(match.2) else {return nil}
    let ampm = match.3
    
    if let period = ampm?.lowercased() {
        if (period == "pm" && hour != 12) {
            hour += 12
        } else if (period == "am" && hour == 12) {
            hour = 0
        }
    }
    
    let remaining = String(line[match.range.upperBound...])
    let remainder = remaining.trimmingCharacters(in: .whitespaces)
    
    return (TaskTime(hour: hour, minute: minute), remainder)
}

private func parseCheckbox(line: String) -> (checked: Bool, remainder: String)? {
    let checkedRegex = /^\[x\]/.ignoresCase()
    let uncheckedRegex = /^\[ ?\]/
    
    if let checkedMatch = line.firstMatch(of: checkedRegex) {
        let remaining = String(line[checkedMatch.range.upperBound...])
        let remainder = remaining.trimmingCharacters(in: .whitespaces)
        
        return (true, remainder)
    }
    
    if let uncheckedMatch = line.firstMatch(of: uncheckedRegex) {
        let remaining = String(line[uncheckedMatch.range.upperBound...])
        let remainder = remaining.trimmingCharacters(in: .whitespaces)
        
        return (false, remainder)
    }
    
    return nil
}

private func weekdayTag(_ tag: String) -> Weekday? {
    switch tag {
    case "mon": .monday
    case "tue": .tuesday
    case "wed": .wednesday
    case "thu": .thursday
    case "fri": .friday
    case "sat": .saturday
    case "sun": .sunday
    default: nil
    }
}

private func weekdays(from start: Weekday, through end: Weekday) -> [Weekday] {
    let order: [Weekday] = [.monday, .tuesday, .wednesday, .thursday, .friday, .saturday, .sunday]
    guard let startIndex = order.firstIndex(of: start),
          let endIndex = order.firstIndex(of: end) else { return [] }

    var result: [Weekday] = []
    var index = startIndex
    while true {
        result.append(order[index])
        if index == endIndex { return result }
        index = (index + 1) % order.count
    }
}

private func parseRecurrence(line: String) -> (recurrence: Recurrence, isCarried: Bool, createdDate: Date?, dueDate: Date?, hasDueDate: Bool, completionDates: [Date], excludedDates: [Date], extraDates: [Date], remainder: String) {
    let weekdayRangeRegex = /@(mon|tue|wed|thu|fri|sat|sun)\s*-\s*@(mon|tue|wed|thu|fri|sat|sun)\b/.ignoresCase()
    let recurrenceRegex = /\s*@(daily|weekly|weekday|monthly|mon|tue|wed|thu|fri|sat|sun)\b/.ignoresCase()
    let carriedRegex = /\s*@carried\b/.ignoresCase()
    let dueDateNilRegex = /\s*@due\(nil\)/.ignoresCase()
    let dueDateRegex = /\s*@due\((\d{4}-\d{2}-\d{2})\)/.ignoresCase()
    let createdDateRegex = /\s*@created\((\d{4}-\d{2}-\d{2})\)/.ignoresCase()
    
    var remainder = line
    var recurrence: Recurrence = .none
    var isCarried = false
    var createdDate: Date? = nil
    var dueDate: Date? = nil
    var hasDueDate: Bool = false
    var completionDates: [Date] = []
    var excludedDates: [Date] = []
    var extraDates: [Date] = []
    
    if let match = remainder.firstMatch(of: carriedRegex) {
        isCarried = true
        remainder = remainder.replacingCharacters(in: match.range, with: "").trimmingCharacters(in: .whitespaces)
    }
    
    var selectedWeekdays: [Weekday] = []
    while let match = remainder.firstMatch(of: weekdayRangeRegex) {
        let firstDay = weekdayTag(String(match.1).lowercased())
        let lastDay = weekdayTag(String(match.2).lowercased())
        if let firstDay, let lastDay {
            selectedWeekdays.append(contentsOf: weekdays(from: firstDay, through: lastDay))
        }
        remainder.replaceSubrange(match.range, with: "")
    }

    var recurrenceTags: [String] = []
    while let match = remainder.firstMatch(of: recurrenceRegex) {
        recurrenceTags.append(String(match.1).lowercased())
        remainder.replaceSubrange(match.range, with: "")
    }
    remainder = remainder.trimmingCharacters(in: .whitespaces)
    selectedWeekdays.append(contentsOf: recurrenceTags.compactMap(weekdayTag))

    let hasNonWeekdayTag = recurrenceTags.contains { weekdayTag($0) == nil }
    if !hasNonWeekdayTag, !selectedWeekdays.isEmpty {
        let weekdays = Set(selectedWeekdays)
        if weekdays.count == 1, let weekday = weekdays.first {
            recurrence = .specificDay(weekday)
        } else {
            recurrence = .specificDays(weekdays)
        }
    } else if let tag = recurrenceTags.first(where: { weekdayTag($0) == nil }) {
        switch tag {
        case "daily": recurrence = .daily
        case "weekly": recurrence = .weekly
        case "weekday": recurrence = .weekday
        case "monthly": recurrence = .monthly
        default: break
        }
    } else if let weekday = selectedWeekdays.first {
        recurrence = .specificDay(weekday)
    }
    
    
    if let match = remainder.firstMatch(of: createdDateRegex) {
        let dateString = String(match.1)
        let formatter = makeTagDateFormatter()
        createdDate = formatter.date(from: dateString)
        remainder = remainder.replacingCharacters(in: match.range, with: "").trimmingCharacters(in: .whitespaces)
    }
    
    if let match = remainder.firstMatch(of: dueDateNilRegex) {
        dueDate = nil
        remainder = remainder.replacingCharacters(in: match.range, with: "").trimmingCharacters(in: .whitespaces)
        hasDueDate = true
    }
    
    if let match = remainder.firstMatch(of: dueDateRegex) {
        let dateString = String(match.1)
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.timeZone = TimeZone.current
        formatter.locale = Locale.current
        dueDate = formatter.date(from: dateString)
        remainder = remainder.replacingCharacters(in: match.range, with: "").trimmingCharacters(in: .whitespaces)
        hasDueDate = true
    }

    let excludedRegex = /@skip\((\d{4}-\d{2}-\d{2})\)/.ignoresCase()
    var excludedSearchText = remainder

    while let match = excludedSearchText.firstMatch(of: excludedRegex) {
        let dateString = String(match.1)
        let formatter = makeTagDateFormatter()
        if let date = formatter.date(from: dateString),
           formatter.string(from: date) == dateString {
            let normalized = Calendar.current.startOfDay(for: date)
            if !excludedDates.contains(normalized) {
                excludedDates.append(normalized)
            }
        }
        excludedSearchText.replaceSubrange(match.range, with: "")
    }
    remainder = excludedSearchText

    let extraRegex = /@extra\((\d{4}-\d{2}-\d{2})\)/.ignoresCase()
    var extraSearchText = remainder

    while let match = extraSearchText.firstMatch(of: extraRegex) {
        let dateString = String(match.1)
        let formatter = makeTagDateFormatter()
        if let date = formatter.date(from: dateString),
           formatter.string(from: date) == dateString {
            let normalized = Calendar.current.startOfDay(for: date)
            if !extraDates.contains(normalized) {
                extraDates.append(normalized)
            }
        }
        extraSearchText.replaceSubrange(match.range, with: "")
    }
    remainder = extraSearchText

    let completionRegex = /@done\((\d{4}-\d{2}-\d{2})\)/.ignoresCase()
    var completionSearchText = remainder

    while let match = completionSearchText.firstMatch(of: completionRegex) {
        let dateString = String(match.1)
        let formatter = makeTagDateFormatter()
        if let date = formatter.date(from: dateString),
           formatter.string(from: date) == dateString {
            let normalized = Calendar.current.startOfDay(for: date)
            if !completionDates.contains(normalized) {
                completionDates.append(normalized)
            }
        }

        completionSearchText.replaceSubrange(match.range, with: "")
    }

    remainder = completionSearchText

    completionDates.sort()
    excludedDates.sort()
    extraDates.sort()
    remainder = remainder.trimmingCharacters(in: .whitespaces)

    return (recurrence, isCarried, createdDate, dueDate, hasDueDate, completionDates, excludedDates, extraDates, remainder)
}

public func parseLine(_ line: String) -> ParsedLine {
    let trimmedLine = line.trimmingCharacters(in: .whitespaces)
    
    guard !trimmedLine.isEmpty else { return .note(text: "", headingLevel: nil) }
    
    var headingLevel: Int? = nil
    var remainder = trimmedLine
    
    let headingRegex = /^(#{1,4})\s+/
    if let match = trimmedLine.firstMatch(of: headingRegex) {
        headingLevel = match.1.count
        remainder = String(trimmedLine[match.range.upperBound...]).trimmingCharacters(in: .whitespaces)
    }
    
    if let (taskTime, timeRemainder) = parseTime(line: remainder) {
        if let (checked, checkboxRemainder) = parseCheckbox(line: timeRemainder) {
            let (recurrence, isCarried, createdDate, dueDate, hasDueDate, completionDates, excludedDates, extraDates, taskText) = parseRecurrence(line: checkboxRemainder)
            return .task(TaskLine(text: taskText, time: taskTime, checked: checked, recurrence: recurrence, isCarried: isCarried, createdDate: createdDate, dueDate: dueDate, hasDueDate: hasDueDate, completionDates: completionDates, excludedDates: excludedDates, extraDates: extraDates, headingLevel: headingLevel))
        } else {
            let (recurrence, isCarried, createdDate, dueDate, hasDueDate, completionDates, excludedDates, extraDates, taskText) = parseRecurrence(line: timeRemainder)
            return .task(TaskLine(text: taskText, time: taskTime, checked: false, recurrence: recurrence, isCarried: isCarried, createdDate: createdDate, dueDate: dueDate, hasDueDate: hasDueDate, completionDates: completionDates, excludedDates: excludedDates, extraDates: extraDates, headingLevel: headingLevel, hasCheckbox: false))
        }
    }
    
    if let (checked, checkboxRemainder) = parseCheckbox(line: remainder) {
        if let (taskTime, timeRemainder) = parseTime(line: checkboxRemainder) {
            let (recurrence, isCarried, createdDate, dueDate, hasDueDate, completionDates, excludedDates, extraDates, taskText) = parseRecurrence(line: timeRemainder)
            return .task(TaskLine(text: taskText, time: taskTime, checked: checked, recurrence: recurrence, isCarried: isCarried, createdDate: createdDate, dueDate: dueDate, hasDueDate: hasDueDate, completionDates: completionDates, excludedDates: excludedDates, extraDates: extraDates, headingLevel: headingLevel))
        } else {
            let (recurrence, isCarried, createdDate, dueDate, hasDueDate, completionDates, excludedDates, extraDates, taskText) = parseRecurrence(line: checkboxRemainder)
            return .task(TaskLine(text: taskText, time: nil, checked: checked, recurrence: recurrence, isCarried: isCarried, createdDate: createdDate, dueDate: dueDate, hasDueDate: hasDueDate, completionDates: completionDates, excludedDates: excludedDates, extraDates: extraDates, headingLevel: headingLevel))
        }
    }
    
    return .note(text: remainder, headingLevel: headingLevel)
}

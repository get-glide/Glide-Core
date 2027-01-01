//
//  TaskFilter.swift
//  GlideCore
//
//  Created by Pranay Venkat Aluri on 9/7/26.
//

import Foundation

public func fetchTasks(lines: [String], noteName: String) -> [NoteTask] {
    var result: [NoteTask] = []
    for (index, line) in lines.enumerated() {
        if case .task(let task) = parseLine(line) {
            result.append(NoteTask(line: line, task: task, noteName: noteName, lineIndex: index))
        }
    }
    return result
}

public enum TaskScope {
    case today
    case thisWeek
    case thisMonth
    case month(Date)
    case anyDate
}

public enum TaskSource: Equatable {
    case currentNote(name: String)
    case allNotes
}

public struct TaskGroup {
    public var title: String
    public var tasks: [NoteTask]
    
    public init(title: String, tasks: [NoteTask]) {
        self.title = title
        self.tasks = tasks
    }
}

public func filterByScope(_ tasks: [NoteTask], scope: TaskScope) -> [NoteTask] {
    switch scope {
    case .today:
        return tasks.filter { task in
            guard let due = task.task.dueDate else { return false }
            return Calendar.current.isDateInToday(due)
        }
    case .thisWeek:
        return tasks.filter { task in
            guard let due = task.task.dueDate else { return false }
            return Calendar.current.isDate(due, equalTo: Date(), toGranularity: .weekOfYear)
        }
    case .thisMonth:
        return tasks.filter { task in
            guard let due = task.task.dueDate else { return false }
            return Calendar.current.isDate(due, equalTo: Date(), toGranularity: .month)
        }
    case .month(let month):
        return tasks.filter { task in
            guard let due = task.task.dueDate else { return false }
            return Calendar.current.isDate(due, equalTo: month, toGranularity: .month)
        }
    case .anyDate:
        return tasks.filter { $0.task.dueDate != nil }
    }
}

public func filterBySource(_ tasks: [NoteTask], source: TaskSource) -> [NoteTask] {
    switch source {
    case .currentNote(let name):
        return tasks.filter { $0.noteName == name }
    case .allNotes:
        return tasks
    }
}

public func sortTasksChronologically(_ tasks: [NoteTask]) -> [NoteTask] {
    let calendar = Calendar.current
    return tasks.sorted { line1, line2 in
        switch (line1.task.dueDate, line2.task.dueDate) {
        case let (day1?, day2?):
            let day1 = calendar.startOfDay(for: day1)
            let day2 = calendar.startOfDay(for: day2)
            if day1 != day2 { return day1 < day2 }
        case (_?, nil):
            return true
        case (nil, _?):
            return false
        default:
            break
        }

        let line1Minutes = line1.task.time.map { $0.hour * 60 + $0.minute }
        let line2Minutes = line2.task.time.map { $0.hour * 60 + $0.minute }
        switch (line1Minutes, line2Minutes) {
        case let (left?, right?) where left != right:
            return left < right
        case (_?, nil):
            return true
        case (nil, _?):
            return false
        default:
            break
        }

        if line1.noteName != line2.noteName { return line1.noteName < line2.noteName }
        if line1.lineIndex != line2.lineIndex { return line1.lineIndex < line2.lineIndex }
        return line1.line < line2.line
    }
}

public func sortAndGroup(_ tasks: [NoteTask]) -> [TaskGroup] {
    let sorted = sortTasksChronologically(tasks)
    let timed = sorted.filter { $0.task.time != nil }
    let untimed = sorted.filter { $0.task.time == nil }
    
    var groups: [TaskGroup] = []
    if !timed.isEmpty { groups.append(TaskGroup(title: "scheduled", tasks: timed)) }
    if !untimed.isEmpty { groups.append(TaskGroup(title: "anytime", tasks: untimed)) }
    return groups
}

public func currentTask(from tasks: [NoteTask], at date: Date = Date()) -> NoteTask? {
    let calendar = Calendar.current
    
    let dueToday = tasks.filter { task in
        guard let due = task.task.dueDate else { return false }
        return calendar.isDate(due, inSameDayAs: date)
    }
    
    let now = calendar.component(.hour, from: date) * 60 + calendar.component(.minute, from: date)
    let upcoming = sortTasksChronologically(dueToday.filter { task in
        guard !task.task.checked, let time = task.task.time else { return false }
        return time.hour * 60 + time.minute > now
    }).first

    return upcoming
}

public func fetchAllTasks(from store: NoteStore) throws -> [NoteTask] {
    let noteNames = try store.listNotes()
    var result: [NoteTask] = []
    for name in noteNames {
        let contents = try store.read(name)
        let lines = contents.components(separatedBy: "\n")
        let tasks = fetchTasks(lines: lines, noteName: name)
        result.append(contentsOf: tasks)
    }
    return result
}

public func getTaskPanel(
    currentLines: [String],
    currentNoteName: String,
    scope: TaskScope,
    source: TaskSource,
    store: NoteStore,
    calendar: Calendar = .current
) throws -> (groups: [TaskGroup], current: NoteTask?, all: [NoteTask]) {
    var documents: [String: [String]] = [:]
    for name in try store.listNotes() {
        documents[name] = try store.read(name).components(separatedBy: "\n")
    }
    documents[currentNoteName] = currentLines

    return getTaskPanel(
        documents: documents,
        currentNoteName: currentNoteName,
        scope: scope,
        source: source,
        calendar: calendar
    )
}

public func getTaskPanel(
    documents: [String: [String]],
    currentNoteName: String,
    scope: TaskScope,
    source: TaskSource,
    calendar: Calendar = .current
) -> (groups: [TaskGroup], current: NoteTask?, all: [NoteTask]) {
    let currentLines = documents[currentNoteName] ?? []
    let now = Date()
    let start: Date
    let end: Date

    switch scope {
    case .today:
        start = calendar.startOfDay(for: now)
        end = calendar.date(byAdding: .day, value: 1, to: start)!.addingTimeInterval(-1)
    case .thisWeek:
        let interval = calendar.dateInterval(of: .weekOfYear, for: now)!
        start = interval.start
        end = interval.end.addingTimeInterval(-1)
    case .thisMonth:
        let interval = calendar.dateInterval(of: .month, for: now)!
        start = interval.start
        end = interval.end.addingTimeInterval(-1)
    case .month(let month):
        let interval = calendar.dateInterval(of: .month, for: month)!
        start = interval.start
        end = interval.end.addingTimeInterval(-1)
    case .anyDate:
        start = calendar.startOfDay(for: now)
        end = calendar.date(byAdding: .month, value: 12, to: start)!.addingTimeInterval(-1)
    }

    let all: [NoteTask]

    switch source {
    case .currentNote:
        all = expandTasksAsNoteTasks(
            lines: currentLines,
            noteName: currentNoteName,
            from: start,
            to: end,
            fallbackAnchor: calendar.startOfDay(for: now),
            calendar: calendar
        )
    case .allNotes:
        var expanded: [NoteTask] = []
        for (name, lines) in documents {
            expanded.append(contentsOf: expandTasksAsNoteTasks(
                lines: lines,
                noteName: name,
                from: start,
                to: end,
                fallbackAnchor: calendar.startOfDay(for: now),
                calendar: calendar
            ))
        }
        all = expanded
    }

    let bySource = filterBySource(all, source: source)
    let byScope = filterByScope(bySource, scope: scope)
    let groups = sortAndGroup(byScope)
    let current = currentTask(from: byScope)

    let undatedSourceTasks: [NoteTask]
    switch source {
    case .currentNote:
        undatedSourceTasks = fetchTasks(lines: currentLines, noteName: currentNoteName)
    case .allNotes:
        undatedSourceTasks = documents.flatMap { name, lines in
            fetchTasks(lines: lines, noteName: name)
        }
    }
    let explicitlyUndated = undatedSourceTasks.filter {
        $0.task.hasDueDate && $0.task.dueDate == nil && $0.task.recurrence == .none
    }

    return (groups, current, all + explicitlyUndated)
}

public func overdueTasks(_ tasks: [NoteTask], now: Date = Date()) -> [NoteTask] {
    let calendar = Calendar.current
    let startOfToday = calendar.startOfDay(for: now)
    
    func sortKey(_ task: NoteTask) -> (Date, Int, String, Int) {
        let day = calendar.startOfDay(for: task.task.dueDate ?? startOfToday)
        let minutes = task.task.time.map { $0.hour * 60 + $0.minute } ?? Int.max
        return (day, minutes, task.noteName, task.lineIndex)
    }
    
    return tasks
        .filter { task in
            guard !task.task.checked, task.task.hasCheckbox, let due = task.task.dueDate else { return false }
            return due < startOfToday
        }
        .sorted { sortKey($0) < sortKey($1) }
}

//
//  TaskLine.swift
//  GlideCore
//
//  Created by Pranay Venkat Aluri on 8/2/26.
//

import Foundation

public struct TaskLine {
    public var text: String
    public var time: TaskTime?
    public var checked: Bool
    public var recurrence: Recurrence
    public var isCarried: Bool
    public var createdDate: Date?
    public var dueDate: Date?
    public var hasDueDate: Bool
    public var completionDates: [Date]
    public var excludedDates: [Date]
    public var extraDates: [Date]
    public var headingLevel: Int?
    public var hasCheckbox: Bool
    
    public init(
        text: String,
        time: TaskTime? = nil,
        checked: Bool = false,
        recurrence: Recurrence = .none,
        isCarried: Bool = false,
        createdDate: Date? = nil,
        dueDate: Date? = nil,
        hasDueDate: Bool = false,
        completionDates: [Date] = [],
        excludedDates: [Date] = [],
        extraDates: [Date] = [],
        headingLevel: Int? = nil,
        hasCheckbox: Bool = true
    ) {
        self.text = text
        self.time = time
        self.checked = checked
        self.recurrence = recurrence
        self.isCarried = isCarried
        self.createdDate = createdDate
        self.dueDate = dueDate
        self.hasDueDate = hasDueDate
        let calendar = Calendar.current
        var uniqueDates: [Date] = []
        for date in completionDates {
            let normalized = calendar.startOfDay(for: date)
            if !uniqueDates.contains(normalized) {
                uniqueDates.append(normalized)
            }
        }
        self.completionDates = uniqueDates.sorted()
        self.excludedDates = Self.normalizedDates(excludedDates, calendar: calendar)
        self.extraDates = Self.normalizedDates(extraDates, calendar: calendar)
        self.headingLevel = headingLevel
        self.hasCheckbox = hasCheckbox
    }

    private static func normalizedDates(_ dates: [Date], calendar: Calendar) -> [Date] {
        var uniqueDates: [Date] = []
        for date in dates {
            let normalized = calendar.startOfDay(for: date)
            if !uniqueDates.contains(normalized) {
                uniqueDates.append(normalized)
            }
        }
        return uniqueDates.sorted()
    }

    public var latestCompletionDate: Date? {
        completionDates.last
    }

    public func isCompleted(on date: Date, calendar: Calendar = .current) -> Bool {
        let target = calendar.startOfDay(for: date)
        return completionDates.contains { completionDate in
            calendar.startOfDay(for: completionDate) == target
        }
    }
}

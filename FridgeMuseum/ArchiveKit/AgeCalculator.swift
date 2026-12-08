import Foundation

struct ChildAge: Hashable, Comparable, Sendable {
    var years: Int
    var months: Int

    var totalMonths: Int { years * 12 + months }

    /// "3歲2個月" / "3歲" / "8個月" / "未滿1個月" (same wording as the prototype).
    var label: String {
        if years > 0 { return months > 0 ? "\(years)歲\(months)個月" : "\(years)歲" }
        return months > 0 ? "\(months)個月" : "未滿1個月"
    }

    /// Section title for grouping by age: "3 歲", or "未滿 1 歲".
    var yearLabel: String { years > 0 ? "\(years) 歲" : "未滿 1 歲" }

    static func < (a: ChildAge, b: ChildAge) -> Bool { a.totalMonths < b.totalMonths }
}

enum AgeCalculator {
    /// Whole years + months between birthday and date (calendar days, time of day ignored).
    /// Returns nil when the date is before the birthday.
    static func age(birthday: Date, at date: Date, calendar: Calendar = .current) -> ChildAge? {
        let b = calendar.startOfDay(for: birthday)
        let d = calendar.startOfDay(for: date)
        guard d >= b else { return nil }
        let c = calendar.dateComponents([.year, .month], from: b, to: d)
        return ChildAge(years: max(0, c.year ?? 0), months: max(0, c.month ?? 0))
    }
}

/// A school term under one 學期制度 (`SchoolCalendar`, 1.5.0; months, labels and grades in SchoolCalendar.swift).
/// Every date falls in exactly one term, and terms sort chronologically.
/// Taiwan (the only calendar before 1.5.0, still the default for existing museums): 上學期 = August–January,
/// 下學期 = February–July; the academic year (學年) is numbered in the ROC calendar by the year it starts in (AD − 1911).
struct SchoolTerm: Hashable, Comparable, Sendable {
    /// Taiwan's two halves (`init(academicYear:half:)`, `half`).
    enum Half: Int, Sendable { case first = 0, second = 1 }

    var system: SchoolCalendar
    /// AD year in which the school year starts (Taiwan 114學年 → 2025, Japan 2025年度 → 2025, Australia 2026 → 2026).
    var startYear: Int
    /// Term within the school year, from 0 (Taiwan: 0 上學期, 1 下學期).
    var index: Int

    init(system: SchoolCalendar, startYear: Int, index: Int) {
        self.system = system
        self.startYear = startYear
        self.index = index
    }

    /// A Taiwan term by its ROC academic year: (114, .first) = 114學年 上學期 (August 2025 – January 2026).
    init(academicYear: Int, half: Half) {
        self.init(system: .taiwan, startYear: academicYear + 1911, index: half.rawValue)
    }

    /// The term `date` falls in. The school year starts in `system.startMonth`; months before it belong to the
    /// school year that started the calendar year before. Counted on the Gregorian calendar in `calendar`'s time zone
    /// (`schoolYearCalendar`), whatever calendar the device shows.
    static func of(_ date: Date, system: SchoolCalendar = .current, calendar: Calendar = .current) -> SchoolTerm {
        let gregorian = calendar.schoolYearCalendar
        let y = gregorian.component(.year, from: date)
        let m = gregorian.component(.month, from: date)
        let start = system.startMonth
        let monthsIn = (m - start + 12) % 12
        var index = 0
        for (i, first) in system.termStartMonths.enumerated() where (first - start + 12) % 12 <= monthsIn {
            index = i
        }
        return SchoolTerm(system: system, startYear: m >= start ? y : y - 1, index: index)
    }

    /// ROC academic year (Taiwan's 學年): school year 2025 → 114.
    var academicYear: Int { startYear - 1911 }
    /// Taiwan's halves: the first term is .first, any later one .second.
    var half: Half { index == 0 ? .first : .second }
    /// AD year in which this school year starts.
    var startYearAD: Int { startYear }
    /// zh-Hant label (the source text): "114學年 上學期".
    var label: String { text(.zh) }
    var sortKey: Int { startYear * 4 + index }

    static func < (a: SchoolTerm, b: SchoolTerm) -> Bool { a.sortKey < b.sortKey }

    /// Grade (zh-Hant names) for a child with this birthday during this school year; nil when the calendar names no
    /// grades or the child is outside the named years. Taiwan: age on Sept 1 of the start year, 幼幼班 (2) … 國三 (14).
    func gradeLabel(birthday: Date, calendar: Calendar = .current) -> String? {
        gradeText(birthday: birthday, calendar: calendar, language: .zh)
    }
}

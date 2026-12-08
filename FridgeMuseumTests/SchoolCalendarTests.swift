import Foundation
import SwiftData
import Testing
@testable import FridgeMuseum

/// 學期制度 (1.5.0): every preset × every month, school-year boundaries, labels and grades in zh-Hant / en / ja, the first
/// choice (existing museums keep Taiwan, new ones follow the region), and Taiwan exactly as before 1.5.0.
struct SchoolCalendarTests {
    /// Hand-written: for months 1…12, the term index and whether the month belongs to the school year that started the
    /// calendar year before (true) or this calendar year (false).
    static var expected: [SchoolCalendar: (index: [Int], previousYear: [Bool])] { [
        .taiwan: (index: [0, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0],
                  previousYear: [true, true, true, true, true, true, true, false, false, false, false, false]),
        .hongKong: (index: [0, 1, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0],
                    previousYear: [true, true, true, true, true, true, true, true, false, false, false, false]),
        .japan: (index: [2, 2, 2, 0, 0, 0, 0, 0, 1, 1, 1, 1],
                 previousYear: [true, true, true, false, false, false, false, false, false, false, false, false]),
        .usCanada: (index: [1, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0],
                    previousYear: [true, true, true, true, true, true, true, false, false, false, false, false]),
        .uk: (index: [1, 1, 1, 2, 2, 2, 2, 2, 0, 0, 0, 0],
              previousYear: [true, true, true, true, true, true, true, true, false, false, false, false]),
        .calendarYear: (index: [0, 0, 0, 1, 1, 1, 2, 2, 2, 3, 3, 3],
                        previousYear: [false, false, false, false, false, false, false, false, false, false, false, false]),
    ] }

    private func lastDay(_ y: Int, _ m: Int) -> Int {
        utc.range(of: .day, in: .month, for: day(y, m, 1))!.count
    }

    @Test(arguments: SchoolCalendar.allCases)
    func everyMonthOfTheYear(system: SchoolCalendar) {
        let table = Self.expected[system]!
        for y in [2024, 2025, 2026] {
            for m in 1...12 {
                for d in [1, 15, lastDay(y, m)] {
                    let t = SchoolTerm.of(day(y, m, d), system: system, calendar: utc)
                    #expect(t.system == system)
                    #expect(t.index == table.index[m - 1], "\(system) \(y)-\(m)-\(d)")
                    #expect(t.startYear == (table.previousYear[m - 1] ? y - 1 : y), "\(system) \(y)-\(m)-\(d)")
                }
            }
        }
    }

    @Test func schoolYearAndTermBoundaries() {
        let cases: [(SchoolCalendar, Date, Int, Int)] = [
            // Taiwan: 上學期 runs over New Year to the end of January.
            (.taiwan, day(2025, 12, 31), 2025, 0), (.taiwan, day(2026, 1, 1), 2025, 0),
            (.taiwan, day(2026, 1, 31), 2025, 0), (.taiwan, day(2026, 2, 1), 2025, 1),
            (.taiwan, day(2026, 7, 31), 2025, 1), (.taiwan, day(2026, 8, 1), 2026, 0),
            // Hong Kong & Macau: September start; August stays in 下學期.
            (.hongKong, day(2025, 8, 31), 2024, 1), (.hongKong, day(2025, 9, 1), 2025, 0),
            (.hongKong, day(2026, 1, 31), 2025, 0), (.hongKong, day(2026, 2, 1), 2025, 1),
            // Japan: 年度 April–March; summer holidays stay in 1学期.
            (.japan, day(2025, 3, 31), 2024, 2), (.japan, day(2025, 4, 1), 2025, 0),
            (.japan, day(2025, 8, 31), 2025, 0), (.japan, day(2025, 9, 1), 2025, 1),
            (.japan, day(2025, 12, 31), 2025, 1), (.japan, day(2026, 1, 1), 2025, 2),
            // US & Canada: Spring starts at New Year.
            (.usCanada, day(2025, 7, 31), 2024, 1), (.usCanada, day(2025, 8, 1), 2025, 0),
            (.usCanada, day(2025, 12, 31), 2025, 0), (.usCanada, day(2026, 1, 1), 2025, 1),
            // UK: September start; August stays in the Summer term.
            (.uk, day(2025, 8, 31), 2024, 2), (.uk, day(2025, 9, 1), 2025, 0),
            (.uk, day(2025, 12, 31), 2025, 0), (.uk, day(2026, 1, 1), 2025, 1),
            (.uk, day(2026, 3, 31), 2025, 1), (.uk, day(2026, 4, 1), 2025, 2),
            // Calendar year: a new school year every January.
            (.calendarYear, day(2025, 12, 31), 2025, 3), (.calendarYear, day(2026, 1, 1), 2026, 0),
            (.calendarYear, day(2026, 3, 31), 2026, 0), (.calendarYear, day(2026, 4, 1), 2026, 1),
        ]
        for (system, date, startYear, index) in cases {
            let t = SchoolTerm.of(date, system: system, calendar: utc)
            #expect(t.startYear == startYear, "\(system) \(date)")
            #expect(t.index == index, "\(system) \(date)")
        }
    }

    /// Month by month over eight years: terms only move forward, one step at a time, and every term shows up.
    @Test(arguments: SchoolCalendar.allCases)
    func termsAreChronologicalAndContinuous(system: SchoolCalendar) {
        var previous: SchoolTerm?
        var seen = Set<SchoolTerm>()
        for y in 2020...2027 {
            for m in 1...12 {
                let t = SchoolTerm.of(day(y, m, 15), system: system, calendar: utc)
                #expect((0..<system.termCount).contains(t.index))
                seen.insert(t)
                if let p = previous, p != t {
                    #expect(p < t)
                    let next = p.index + 1 < system.termCount
                        ? SchoolTerm(system: system, startYear: p.startYear, index: p.index + 1)
                        : SchoolTerm(system: system, startYear: p.startYear + 1, index: 0)
                    #expect(t == next, "\(system) \(y)-\(m)")
                }
                previous = t
            }
        }
        // 2020 … 2026 school years are complete in that window for every preset.
        for start in 2020...2026 {
            for i in 0..<system.termCount {
                #expect(seen.contains(SchoolTerm(system: system, startYear: start, index: i)))
            }
        }
    }

    @Test(arguments: SchoolCalendar.allCases)
    func termMonthsCoverTheYearOnce(system: SchoolCalendar) {
        var owner = [Int: Int]()
        for i in 0..<system.termCount {
            let (first, last) = system.months(ofTerm: i)
            #expect(first == system.termStartMonths[i])
            var m = first
            while true {
                #expect(owner[m] == nil, "\(system): month \(m) in two terms")
                owner[m] = i
                // The month table and SchoolTerm.of agree.
                #expect(SchoolTerm.of(day(2025, m, 15), system: system, calendar: utc).index == i)
                if m == last { break }
                m = m % 12 + 1
            }
        }
        #expect(owner.count == 12)
        #expect(system.startMonth == system.termStartMonths[0])
    }

    // MARK: Taiwan, unchanged

    /// The 1.4 rule, copied from the old SchoolTerm.of.
    private func legacyTaiwan(_ date: Date) -> (year: Int, first: Bool) {
        let y = utc.component(.year, from: date)
        switch utc.component(.month, from: date) {
        case 8...12: return (y - 1911, true)
        case 1: return (y - 1 - 1911, true)
        default: return (y - 1 - 1911, false)
        }
    }

    @Test func taiwanTermsAreTheSameAsBefore() {
        var date = day(2015, 1, 1)
        let end = day(2031, 1, 1)
        while date < end {
            let old = legacyTaiwan(date)
            let oldHalf: SchoolTerm.Half = old.first ? .first : .second
            let t = SchoolTerm.of(date, system: .taiwan, calendar: utc)
            #expect(t.academicYear == old.year)
            #expect(t.half == oldHalf)
            #expect(t == SchoolTerm(academicYear: old.year, half: oldHalf))
            date = utc.date(byAdding: .day, value: 1, to: date)!
        }
    }

    @Test func taiwanLabelsAreTheSameAsBefore() {
        for roc in 100...125 {
            for first in [true, false] {
                let t = SchoolTerm(academicYear: roc, half: first ? .first : .second)
                let ad = roc + 1911
                // zh (the 1.4 `label` / `localizedLabel`, section subtitle and year).
                #expect(t.label == "\(roc)學年 \(first ? "上學期" : "下學期")")
                #expect(t.text(.zh) == t.label)
                #expect(t.nameText(.zh) == (first ? "上學期" : "下學期"))
                #expect(t.yearText(.zh) == "\(roc)學年")
                #expect(t.monthsText(.zh) == (first ? "8 月 – 1 月" : "2 月 – 7 月"))
                // en (the 1.4 hard-coded wording).
                #expect(t.text(.en) == (first ? "Fall \(ad)" : "Spring \(ad + 1)"))
                #expect(t.nameText(.en) == (first ? "Fall" : "Spring"))
                #expect(t.yearText(.en) == "\(ad)–\(String(format: "%02d", (ad + 1) % 100)) school year")
            }
        }
    }

    @Test func taiwanOrderIsTheSameAsBefore() {
        let terms = (110...118).flatMap { y in [SchoolTerm(academicYear: y, half: .second), SchoolTerm(academicYear: y, half: .first)] }
        let legacyKey: (SchoolTerm) -> Int = { $0.academicYear * 2 + $0.half.rawValue }
        #expect(terms.sorted().map(legacyKey) == terms.map(legacyKey).sorted())
        #expect(terms.sorted(by: >).map(legacyKey) == terms.map(legacyKey).sorted(by: >))
    }

    @Test func taiwanGradesAreTheSameAsBefore() {
        let zh = [2: "幼幼班", 3: "小班", 4: "中班", 5: "大班", 6: "小一", 7: "小二", 8: "小三", 9: "小四", 10: "小五",
                  11: "小六", 12: "國一", 13: "國二", 14: "國三"]
        let en = ["幼幼班": "Toddler Class", "小班": "Preschool (3s)", "中班": "Preschool (4s)", "大班": "Kindergarten",
                  "小一": "1st Grade", "小二": "2nd Grade", "小三": "3rd Grade", "小四": "4th Grade", "小五": "5th Grade",
                  "小六": "6th Grade", "國一": "7th Grade", "國二": "8th Grade", "國三": "9th Grade"]
        for roc in [110, 114, 118] {
            for half in [SchoolTerm.Half.first, .second] {
                let t = SchoolTerm(academicYear: roc, half: half)
                var birthday = day(2005, 1, 1)
                while birthday < day(2030, 1, 1) {
                    let sep1 = utc.date(from: DateComponents(year: roc + 1911, month: 9, day: 1))!
                    let old = AgeCalculator.age(birthday: birthday, at: sep1, calendar: utc).flatMap { zh[$0.years] }
                    #expect(t.gradeLabel(birthday: birthday, calendar: utc) == old)
                    #expect(t.gradeText(birthday: birthday, calendar: utc, language: .en) == old.map { en[$0]! })
                    birthday = utc.date(byAdding: .day, value: 23, to: birthday)!
                }
            }
        }
    }

    // MARK: Labels

    @Test func hongKongLabels() {
        let first = SchoolTerm(system: .hongKong, startYear: 2025, index: 0)
        let second = SchoolTerm(system: .hongKong, startYear: 2025, index: 1)
        #expect([first.text(.zh), second.text(.zh)] == ["2025/26 學年 上學期", "2025/26 學年 下學期"])
        #expect([first.text(.en), second.text(.en)] == ["2025–26 Term 1", "2025–26 Term 2"])
        #expect([first.text(.ja), second.text(.ja)] == ["2025/26年度 前期", "2025/26年度 後期"])
        #expect(first.yearText(.zh) == "2025/26 學年")
        #expect(first.yearText(.en) == "2025–26 school year")
        #expect(first.yearText(.ja) == "2025/26年度")
        #expect([first.monthsText(.zh), second.monthsText(.zh)] == ["9 月 – 1 月", "2 月 – 8 月"])
        #expect(SchoolTerm(system: .hongKong, startYear: 2099, index: 0).text(.zh) == "2099/00 學年 上學期")
    }

    @Test func japanLabels() {
        let terms = (0..<3).map { SchoolTerm(system: .japan, startYear: 2025, index: $0) }
        #expect(terms.map { $0.text(.ja) } == ["2025年度 1学期", "2025年度 2学期", "2025年度 3学期"])
        #expect(terms.map { $0.text(.zh) } == ["2025學年 第一學期", "2025學年 第二學期", "2025學年 第三學期"])
        #expect(terms.map { $0.text(.en) } == ["2025–26 Term 1", "2025–26 Term 2", "2025–26 Term 3"])
        #expect(terms.map { $0.monthsText(.ja) } == ["4月〜8月", "9月〜12月", "1月〜3月"])
        #expect(terms[2].termStartYear == 2026)
        #expect(terms[0].yearText(.ja) == "2025年度")
        #expect(terms[0].yearText(.zh) == "2025學年")
        #expect(terms[0].yearText(.en) == "2025–26 school year")
    }

    @Test func usCanadaLabels() {
        let fall = SchoolTerm(system: .usCanada, startYear: 2025, index: 0)
        let spring = SchoolTerm(system: .usCanada, startYear: 2025, index: 1)
        #expect([fall.text(.en), spring.text(.en)] == ["Fall 2025", "Spring 2026"])
        #expect([fall.text(.zh), spring.text(.zh)] == ["2025 秋季學期", "2026 春季學期"])
        #expect([fall.text(.ja), spring.text(.ja)] == ["2025年 秋学期", "2026年 春学期"])
        #expect([fall.monthsText(.en), spring.monthsText(.en)] == ["Aug – Dec", "Jan – Jul"])
        #expect(fall.yearText(.zh) == "2025–26 學年")
        #expect(fall.yearText(.ja) == "2025–26年度")
    }

    @Test func ukLabels() {
        let terms = (0..<3).map { SchoolTerm(system: .uk, startYear: 2025, index: $0) }
        #expect(terms.map { $0.text(.en) } == ["Autumn 2025", "Spring 2026", "Summer 2026"])
        #expect(terms.map { $0.text(.zh) } == ["2025 秋季學期", "2026 春季學期", "2026 夏季學期"])
        #expect(terms.map { $0.text(.ja) } == ["2025年 秋学期", "2026年 春学期", "2026年 夏学期"])
        #expect(terms.map { $0.monthsText(.en) } == ["Sep – Dec", "Jan – Mar", "Apr – Aug"])
        #expect(terms[0].yearText(.en) == "2025–26 school year")
    }

    @Test func calendarYearLabels() {
        let terms = (0..<4).map { SchoolTerm(system: .calendarYear, startYear: 2026, index: $0) }
        #expect(terms.map { $0.text(.en) } == ["2026 Term 1", "2026 Term 2", "2026 Term 3", "2026 Term 4"])
        #expect(terms.map { $0.text(.zh) } == ["2026學年 第一學期", "2026學年 第二學期", "2026學年 第三學期", "2026學年 第四學期"])
        #expect(terms.map { $0.text(.ja) } == ["2026年度 1学期", "2026年度 2学期", "2026年度 3学期", "2026年度 4学期"])
        #expect(terms.map { $0.monthsText(.zh) } == ["1 月 – 3 月", "4 月 – 6 月", "7 月 – 9 月", "10 月 – 12 月"])
        #expect(terms[0].yearText(.en) == "2026 school year")
        #expect(terms[0].yearText(.zh) == "2026學年")
        #expect(terms[0].yearText(.ja) == "2026年度")
    }

    @Test func taiwanInJapanese() {
        let t = SchoolTerm(academicYear: 114, half: .second)
        #expect(t.text(.ja) == "2025年度 後期")
        #expect(t.yearText(.ja) == "2025年度")
        #expect(t.monthsText(.ja) == "2月〜7月")
        #expect(t.monthsText(.en) == "Feb – Jul")
    }

    @Test func settingsSummaries() {
        #expect(SchoolCalendar.taiwan.summary(.zh) == "上學期 8–1 月、下學期 2–7 月")
        #expect(SchoolCalendar.taiwan.summary(.en) == "Fall Aug–Jan, Spring Feb–Jul")
        #expect(SchoolCalendar.taiwan.summary(.ja) == "前期 8〜1月、後期 2〜7月")
        #expect(SchoolCalendar.hongKong.summary(.zh) == "上學期 9–1 月、下學期 2–8 月")
        #expect(SchoolCalendar.hongKong.summary(.en) == "Term 1 Sep–Jan, Term 2 Feb–Aug")
        #expect(SchoolCalendar.hongKong.summary(.ja) == "前期 9〜1月、後期 2〜8月")
        #expect(SchoolCalendar.japan.summary(.zh) == "第一學期 4–8 月、第二學期 9–12 月、第三學期 1–3 月")
        #expect(SchoolCalendar.japan.summary(.en) == "Term 1 Apr–Aug, Term 2 Sep–Dec, Term 3 Jan–Mar")
        #expect(SchoolCalendar.japan.summary(.ja) == "1学期 4〜8月、2学期 9〜12月、3学期 1〜3月")
        #expect(SchoolCalendar.usCanada.summary(.zh) == "秋季學期 8–12 月、春季學期 1–7 月")
        #expect(SchoolCalendar.usCanada.summary(.en) == "Fall Aug–Dec, Spring Jan–Jul")
        #expect(SchoolCalendar.uk.summary(.en) == "Autumn Sep–Dec, Spring Jan–Mar, Summer Apr–Aug")
        #expect(SchoolCalendar.uk.summary(.ja) == "秋学期 9〜12月、春学期 1〜3月、夏学期 4〜8月")
        #expect(SchoolCalendar.calendarYear.summary(.en) == "Term 1 Jan–Mar, Term 2 Apr–Jun, Term 3 Jul–Sep, Term 4 Oct–Dec")
    }

    // MARK: Grades

    @Test func japanGradesUseTheAprilFirstCutoff() {
        for i in 0..<3 {   // the same grade all school year, including 3学期 in January–March
            let t = SchoolTerm(system: .japan, startYear: 2025, index: i)
            #expect(t.gradeText(birthday: day(2019, 4, 1), calendar: utc, language: .ja) == "小1")
            #expect(t.gradeText(birthday: day(2019, 4, 2), calendar: utc, language: .ja) == "年長")
            #expect(t.gradeText(birthday: day(2019, 4, 1), calendar: utc, language: .zh) == "小一")
            #expect(t.gradeText(birthday: day(2019, 4, 2), calendar: utc, language: .en) == "Kindergarten")
            #expect(t.gradeText(birthday: day(2022, 4, 1), calendar: utc, language: .ja) == "年少")
            #expect(t.gradeText(birthday: day(2011, 4, 1), calendar: utc, language: .ja) == "中3")
            #expect(t.gradeText(birthday: day(2010, 4, 1), calendar: utc, language: .ja) == nil)
        }
    }

    /// P1 in 2025/26 = born on or before Dec 31, 2019 (EDB Primary One Admission 2025); K1 = born in 2022.
    @Test func hongKongGradesUseTheDecemberCutoff() {
        for i in 0..<2 {
            let t = SchoolTerm(system: .hongKong, startYear: 2025, index: i)
            #expect(t.gradeText(birthday: day(2019, 12, 31), calendar: utc, language: .zh) == "小一")
            #expect(t.gradeText(birthday: day(2019, 12, 31), calendar: utc, language: .en) == "P1")
            #expect(t.gradeText(birthday: day(2020, 1, 1), calendar: utc, language: .en) == "K3")
            #expect(t.gradeText(birthday: day(2022, 1, 1), calendar: utc, language: .zh) == "K1")
            #expect(t.gradeText(birthday: day(2022, 12, 31), calendar: utc, language: .ja) == "K1")
            #expect(t.gradeText(birthday: day(2023, 1, 1), calendar: utc, language: .zh) == nil)
            #expect(t.gradeText(birthday: day(2013, 6, 1), calendar: utc, language: .zh) == "中一")
            #expect(t.gradeText(birthday: day(2011, 6, 1), calendar: utc, language: .en) == "S3")
            #expect(t.gradeText(birthday: day(2010, 6, 1), calendar: utc, language: .en) == nil)
        }
    }

    @Test func ukGradesUseEnglandsYearGroups() {
        let t = SchoolTerm(system: .uk, startYear: 2025, index: 1)
        for language in [TermLanguage.en, .zh, .ja] {
            #expect(t.gradeText(birthday: day(2019, 9, 1), calendar: utc, language: language) == "Year 1")
            #expect(t.gradeText(birthday: day(2020, 8, 31), calendar: utc, language: language) == "Year 1")
            #expect(t.gradeText(birthday: day(2020, 9, 1), calendar: utc, language: language) == "Reception")
            #expect(t.gradeText(birthday: day(2021, 9, 1), calendar: utc, language: language) == "Nursery")
            #expect(t.gradeText(birthday: day(2011, 9, 1), calendar: utc, language: language) == "Year 9")
            #expect(t.gradeText(birthday: day(2009, 9, 1), calendar: utc, language: language) == nil)
        }
    }

    @Test func usCanadaGradesMatchTaiwansSeptemberCutoff() {
        let t = SchoolTerm(system: .usCanada, startYear: 2025, index: 1)
        #expect(t.gradeText(birthday: day(2019, 9, 1), calendar: utc, language: .en) == "1st Grade")
        #expect(t.gradeText(birthday: day(2019, 9, 2), calendar: utc, language: .en) == "Kindergarten")
        #expect(t.gradeText(birthday: day(2019, 9, 1), calendar: utc, language: .ja) == "小1")
    }

    @Test func calendarYearNamesNoGrades() {
        let t = SchoolTerm(system: .calendarYear, startYear: 2026, index: 0)
        #expect(t.gradeText(birthday: day(2020, 1, 1), calendar: utc, language: .en) == nil)
        #expect(t.gradeLabel(birthday: day(2020, 1, 1), calendar: utc) == nil)
    }

    // MARK: Device calendars other than Gregorian

    /// iPhone 設定 › 一般 › 語言與地區 › 曆法 can be 民國, 和暦 or Buddhist (`Calendar.current`): terms and grades are still
    /// the Gregorian ones in the same time zone — no 「-1797學年」, no 令和 years, and the order holds across 平成 → 令和.
    @Test(arguments: [Calendar.Identifier.republicOfChina, .japanese, .buddhist])
    func deviceCalendarDoesNotChangeTerms(identifier: Calendar.Identifier) {
        var device = Calendar(identifier: identifier)
        device.timeZone = utc.timeZone
        for system in SchoolCalendar.allCases {
            var date = day(2018, 1, 1)
            while date < day(2027, 1, 1) {
                #expect(SchoolTerm.of(date, system: system, calendar: device) == SchoolTerm.of(date, system: system, calendar: utc),
                        "\(identifier) \(system) \(date)")
                date = utc.date(byAdding: .day, value: 5, to: date)!
            }
            for i in 0..<system.termCount {
                let term = SchoolTerm(system: system, startYear: 2025, index: i)
                var birthday = day(2008, 1, 1)
                while birthday < day(2024, 1, 1) {
                    for language in [TermLanguage.zh, .en, .ja] {
                        #expect(term.gradeText(birthday: birthday, calendar: device, language: language)
                                    == term.gradeText(birthday: birthday, calendar: utc, language: language),
                                "\(identifier) \(system) \(i) \(birthday)")
                    }
                    birthday = utc.date(byAdding: .day, value: 37, to: birthday)!
                }
            }
        }
        #expect(SchoolTerm.of(day(2026, 3, 10), system: .taiwan, calendar: device).label == "114學年 下學期")
        #expect(SchoolTerm.of(day(2026, 3, 10), system: .japan, calendar: device).text(.ja) == "2025年度 3学期")
        #expect(SchoolTerm(academicYear: 114, half: .first).gradeLabel(birthday: day(2019, 9, 1), calendar: device) == "小一")
    }

    @Test func gregorianCalendarIsUsedAsIs() {
        #expect(utc.schoolYearCalendar == utc)
        var roc = Calendar(identifier: .republicOfChina)
        roc.timeZone = TimeZone(identifier: "Asia/Taipei")!
        #expect(roc.schoolYearCalendar.identifier == .gregorian)
        #expect(roc.schoolYearCalendar.timeZone == roc.timeZone)
    }

    // MARK: First choice

    @Test func regionDefaults() {
        let cases: [(String, SchoolCalendar)] = [
            ("TW", .taiwan), ("HK", .hongKong), ("MO", .hongKong), ("mo", .hongKong),
            ("JP", .japan), ("IN", .japan), ("PH", .japan),
            ("US", .usCanada), ("CA", .usCanada), ("GB", .uk),
            ("AU", .calendarYear), ("NZ", .calendarYear), ("SG", .calendarYear), ("MY", .calendarYear),
            ("ZA", .calendarYear), ("jp", .japan), ("FR", .usCanada), ("", .usCanada),
        ]
        for (region, system) in cases {
            #expect(SchoolCalendar.suggested(forRegion: region) == system, "\(region)")
        }
    }

    @Test func noRegionFallsBackToUSAndCanada() {
        #expect(SchoolCalendar.suggested(forRegion: nil) == .usCanada)
    }

    /// A private defaults suite per test, so the app's own setting is never touched.
    private func freshDefaults() -> UserDefaults {
        let name = "school-calendar-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func existingMuseumsKeepTaiwan() {
        let defaults = freshDefaults()
        #expect(SchoolCalendar.stored(in: defaults) == nil)
        #expect(SchoolCalendar.decideOnce(hasExistingArtworks: true, region: "JP", defaults: defaults) == .taiwan)
        #expect(SchoolCalendar.stored(in: defaults) == .taiwan)
        // Later launches (now with or without artworks) never change it.
        #expect(SchoolCalendar.decideOnce(hasExistingArtworks: false, region: "JP", defaults: defaults) == .taiwan)
    }

    /// Hong Kong and Macau museums from 1.4 keep the Taiwan terms they already had.
    @Test func existingHongKongMuseumsKeepTaiwan() {
        let defaults = freshDefaults()
        #expect(SchoolCalendar.decideOnce(hasExistingArtworks: true, region: "HK", defaults: defaults) == .taiwan)
        #expect(SchoolCalendar.initialChoice(hasExistingArtworks: false, region: "HK") == .hongKong)
        #expect(SchoolCalendar.initialChoice(hasExistingArtworks: true, region: "MO") == .taiwan)
    }

    @Test func newMuseumsFollowTheRegionOnce() {
        let defaults = freshDefaults()
        #expect(SchoolCalendar.decideOnce(hasExistingArtworks: false, region: "JP", defaults: defaults) == .japan)
        #expect(defaults.string(forKey: SchoolCalendar.storageKey) == "japan")
        #expect(SchoolCalendar.decideOnce(hasExistingArtworks: true, region: "US", defaults: defaults) == .japan)
    }

    @Test func aPickInSettingsIsKept() {
        let defaults = freshDefaults()
        defaults.set(SchoolCalendar.uk.rawValue, forKey: SchoolCalendar.storageKey)
        #expect(SchoolCalendar.decideOnce(hasExistingArtworks: false, region: "TW", defaults: defaults) == .uk)
        #expect(SchoolCalendar.stored(in: defaults) == .uk)
    }

    @Test func anUnknownSavedValueIsDecidedAgain() {
        let defaults = freshDefaults()
        defaults.set("mars", forKey: SchoolCalendar.storageKey)
        #expect(SchoolCalendar.stored(in: defaults) == nil)
        #expect(SchoolCalendar.decideOnce(hasExistingArtworks: true, region: "GB", defaults: defaults) == .taiwan)
        #expect(SchoolCalendar.stored(in: defaults) == .taiwan)
    }

    /// The stored contract (UserDefaults): renaming a case would silently reset everyone's choice.
    @Test func rawValuesAreStable() {
        #expect(SchoolCalendar.allCases.map(\.rawValue) == ["taiwan", "hongKong", "japan", "usCanada", "uk", "calendarYear"])
        #expect(SchoolCalendar.storageKey == "schoolCalendar")
    }

    @MainActor @Test func artworkTermUsesTheGivenCalendar() throws {
        let container = ArchiveStore.makeContainer(inMemory: true)
        let context = ModelContext(container)
        let a = Artwork(kind: .flat, child: nil, capturedAt: day(2026, 3, 10), originalImageData: Data([0, 1, 2]))
        context.insert(a)
        try context.save()
        #expect(a.term(in: .taiwan) == SchoolTerm(academicYear: 114, half: .second))
        #expect(a.term(in: .hongKong) == SchoolTerm(system: .hongKong, startYear: 2025, index: 1))
        #expect(a.term(in: .japan) == SchoolTerm(system: .japan, startYear: 2025, index: 2))
        #expect(a.term(in: .uk) == SchoolTerm(system: .uk, startYear: 2025, index: 1))
        #expect(a.term(in: .calendarYear) == SchoolTerm(system: .calendarYear, startYear: 2026, index: 0))
    }
}

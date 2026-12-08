import Foundation

/// 學期制度 (1.5.0): how the museum splits the year into school terms. Each preset gives every month exactly one
/// (school year, term), so grouping is total and stable. Picked in Settings › 學期制度 and stored per device in
/// UserDefaults — never in the synced data model — so changing it only regroups the museum; no artwork is rewritten.
///
///     preset         school year         terms
///     taiwan         Aug–Jul (ROC 學年)   上學期 Aug–Jan · 下學期 Feb–Jul (the only calendar before 1.5.0)
///     hongKong       Sep–Aug (2025/26)   上學期 Sep–Jan · 下學期 Feb–Aug (Hong Kong and Macau)
///     japan          Apr–Mar (年度)       1学期 Apr–Aug · 2学期 Sep–Dec · 3学期 Jan–Mar (also India, the Philippines)
///     usCanada       Aug–Jul             Fall Aug–Dec · Spring Jan–Jul
///     uk             Sep–Aug             Autumn Sep–Dec · Spring Jan–Mar · Summer Apr–Aug
///     calendarYear   Jan–Dec             Term 1 Jan–Mar · Term 2 Apr–Jun · Term 3 Jul–Sep · Term 4 Oct–Dec
///
/// Summer holidays belong to the term before them (Japan's August, the UK's August), so no month is left out.
/// The raw values are the stored contract (UserDefaults `schoolCalendar`): don't rename them.
enum SchoolCalendar: String, CaseIterable, Identifiable, Sendable {
    case taiwan, hongKong, japan, usCanada, uk, calendarYear

    var id: String { rawValue }

    /// UserDefaults key (@AppStorage in Settings and the museum). Demo screenshots can pin a preset with the launch
    /// arguments `-schoolCalendar japan`.
    static let storageKey = "schoolCalendar"

    /// First month (1–12) of each term, in school-year order; the first one starts the school year. A term runs
    /// until the month before the next term starts (the last one until the month before the school year starts).
    var termStartMonths: [Int] {
        switch self {
        case .taiwan: return [8, 2]
        case .hongKong: return [9, 2]
        case .japan: return [4, 9, 1]
        case .usCanada: return [8, 1]
        case .uk: return [9, 1, 4]
        case .calendarYear: return [1, 4, 7, 10]
        }
    }

    /// Month the school year starts.
    var startMonth: Int { termStartMonths[0] }
    var termCount: Int { termStartMonths.count }

    /// First and last month of term `index` (the last month can be in the next calendar year: Taiwan 上學期 = 8…1).
    func months(ofTerm index: Int) -> (first: Int, last: Int) {
        let starts = termStartMonths
        let i = min(max(index, 0), starts.count - 1)
        let next = starts[(i + 1) % starts.count]
        return (first: starts[i], last: (next + 10) % 12 + 1)
    }

    /// Name in Settings.
    var title: String {
        switch self {
        case .taiwan: return String(localized: "台灣")
        case .hongKong: return String(localized: "香港、澳門")
        case .japan: return String(localized: "日本、印度、菲律賓")
        case .usCanada: return String(localized: "美國、加拿大")
        case .uk: return String(localized: "英國")
        case .calendarYear: return String(localized: "澳洲、紐西蘭、新加坡等")
        }
    }

    /// The day whose age decides a child's grade for a school year that starts in `startYear`: Taiwan and the US
    /// September 1 (滿 6 歲 by Sept 1 → 小一 / 1st Grade), Japan April 1 (born by April 1 → 小1), England August 31
    /// (5 on Aug 31 → Year 1), Hong Kong and Macau December 31 (born by Dec 31, 2019 → P1 in 2025/26).
    /// nil = no grade names: Australia, New Zealand, Singapore… differ by state and school.
    var gradeCutoff: (month: Int, day: Int)? {
        switch self {
        case .taiwan, .usCanada: return (month: 9, day: 1)
        case .hongKong: return (month: 12, day: 31)
        case .japan: return (month: 4, day: 1)
        case .uk: return (month: 8, day: 31)
        case .calendarYear: return nil
        }
    }

    // MARK: Current choice

    /// The calendar in use: the saved choice, or Taiwan (the behaviour before 1.5.0) until `decideOnce` has run.
    static var current: SchoolCalendar { stored(in: .standard) ?? .taiwan }

    static func stored(in defaults: UserDefaults) -> SchoolCalendar? {
        defaults.string(forKey: storageKey).flatMap { SchoolCalendar(rawValue: $0) }
    }

    /// Closest preset for a device region (ISO 3166-1 code). Taiwan, and Hong Kong and Macau (September start, Western
    /// school years), split the year at the end of January; Japan, India and the Philippines start the school year
    /// between April and June; the US and Canada split Fall / Spring at New Year; the UK has three terms from
    /// September; Australia, New Zealand, Singapore, Malaysia and South Africa follow the calendar year.
    /// Anywhere else: US & Canada (the most common August / September start).
    static func suggested(forRegion region: String?) -> SchoolCalendar {
        switch (region ?? "").uppercased() {
        case "TW": return .taiwan
        case "HK", "MO": return .hongKong
        case "JP", "IN", "PH": return .japan
        case "US", "CA": return .usCanada
        case "GB": return .uk
        case "AU", "NZ", "SG", "MY", "ZA": return .calendarYear
        default: return .usCanada
        }
    }

    /// First choice: a museum that already has artworks keeps Taiwan's terms (its sections never move behind the
    /// parent's back, Hong Kong and Macau included); a new one starts with the device region's calendar.
    static func initialChoice(hasExistingArtworks: Bool, region: String?) -> SchoolCalendar {
        hasExistingArtworks ? .taiwan : suggested(forRegion: region)
    }

    /// Called at launch (OnboardingPresenter, once the store is open). Saves the first choice once; after that the
    /// saved value (or the parent's own pick in Settings) is never changed here.
    @discardableResult
    static func decideOnce(hasExistingArtworks: Bool, region: String? = Locale.current.region?.identifier,
                           defaults: UserDefaults = .standard) -> SchoolCalendar {
        if let saved = stored(in: defaults) { return saved }
        let choice = initialChoice(hasExistingArtworks: hasExistingArtworks, region: region)
        defaults.set(choice.rawValue, forKey: storageKey)
        return choice
    }

    // MARK: Text

    static let englishMonths = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

    static func englishMonth(_ month: Int) -> String { englishMonths[min(max(month, 1), 12) - 1] }

    /// The months of every term, for Settings: zh 「上學期 8–1 月、下學期 2–7 月」, en “Fall Aug–Jan, Spring Feb–Jul”,
    /// ja 「前期 8〜1月、後期 2〜7月」. Built from `termStartMonths`, so it always matches the grouping.
    func summary(_ language: TermLanguage) -> String {
        let parts = (0..<termCount).map { i -> String in
            let name = SchoolTerm(system: self, startYear: 2025, index: i).nameText(language)
            let (first, last) = months(ofTerm: i)
            switch language {
            case .zh: return "\(name) \(first)–\(last) 月"
            case .ja: return "\(name) \(first)〜\(last)月"
            case .en: return "\(name) \(Self.englishMonth(first))–\(Self.englishMonth(last))"
            }
        }
        return parts.joined(separator: language == .en ? ", " : "、")
    }

    var localizedSummary: String { summary(.current) }
}

/// The language term and grade labels are written in: the app's running language (zh-Hant, ja; English otherwise).
/// Taken as a parameter by the label functions so tests can check every language.
enum TermLanguage: Sendable {
    case zh, en, ja

    static var current: TermLanguage {
        let code = Bundle.main.preferredLocalizations.first ?? "zh-Hant"
        if code.hasPrefix("zh") { return .zh }
        if code.hasPrefix("ja") { return .ja }
        return .en
    }
}

// MARK: Term labels

extension SchoolTerm {
    private static let zhNumerals = ["一", "二", "三", "四"]

    private func pick(_ names: [String]) -> String { names[min(max(index, 0), names.count - 1)] }

    /// Calendar year the term starts in (114學年 下學期 → 2026; Japan 2025年度 3学期 → 2026).
    var termStartYear: Int {
        let first = system.months(ofTerm: index).first
        return first < system.startMonth ? startYear + 1 : startYear
    }

    /// “2025–26”, or “2026” when the school year is a calendar year.
    private var yearSpan: String {
        if system.startMonth == 1 { return "\(startYear)" }
        return "\(startYear)–\(String(format: "%02d", (startYear + 1) % 100))"
    }

    /// “2025/26”, the way Hong Kong and Macau write a school year.
    private var slashYear: String { "\(startYear)/\(String(format: "%02d", (startYear + 1) % 100))" }

    /// The term without its year: zh 上學期 / 第一學期 / 秋季學期, en Fall / Term 1 / Autumn, ja 前期 / 1学期 / 秋学期.
    func nameText(_ language: TermLanguage) -> String {
        switch (system, language) {
        case (.taiwan, .zh), (.hongKong, .zh): return pick(["上學期", "下學期"])
        case (.taiwan, .ja), (.hongKong, .ja): return pick(["前期", "後期"])
        case (.taiwan, .en), (.usCanada, .en): return pick(["Fall", "Spring"])
        case (.usCanada, .zh): return pick(["秋季學期", "春季學期"])
        case (.usCanada, .ja): return pick(["秋学期", "春学期"])
        case (.uk, .zh): return pick(["秋季學期", "春季學期", "夏季學期"])
        case (.uk, .ja): return pick(["秋学期", "春学期", "夏学期"])
        case (.uk, .en): return pick(["Autumn", "Spring", "Summer"])
        case (.japan, .zh), (.calendarYear, .zh): return "第\(pick(Self.zhNumerals))學期"
        case (.japan, .ja), (.calendarYear, .ja): return "\(index + 1)学期"
        case (.japan, .en), (.calendarYear, .en), (.hongKong, .en): return "Term \(index + 1)"
        }
    }

    /// Chip, section header and placard label. zh 「114學年 上學期」「2025/26 學年 上學期」「2025學年 第一學期」「2025 秋季學期」;
    /// en “Fall 2025” “2025–26 Term 1” “2026 Term 3”; ja 「2025年度 前期」「2025/26年度 前期」「2025年度 1学期」「2025年 秋学期」.
    /// Season names carry the calendar year the term starts in (Spring 2026); numbered terms carry the school year.
    func text(_ language: TermLanguage) -> String {
        let name = nameText(language)
        switch (system, language) {
        case (.taiwan, .zh): return "\(academicYear)學年 \(name)"
        case (.hongKong, .zh): return "\(slashYear) 學年 \(name)"
        case (.japan, .zh), (.calendarYear, .zh): return "\(startYear)學年 \(name)"
        case (.usCanada, .zh), (.uk, .zh): return "\(termStartYear) \(name)"
        case (.taiwan, .ja), (.japan, .ja), (.calendarYear, .ja): return "\(startYear)年度 \(name)"
        case (.hongKong, .ja): return "\(slashYear)年度 \(name)"
        case (.usCanada, .ja), (.uk, .ja): return "\(termStartYear)年 \(name)"
        case (.taiwan, .en), (.usCanada, .en), (.uk, .en): return "\(name) \(termStartYear)"
        case (.japan, .en), (.calendarYear, .en), (.hongKong, .en): return "\(yearSpan) \(name)"
        }
    }

    /// The school year: zh 「114學年」「2025/26 學年」「2025學年」「2025–26 學年」; en “2025–26 school year” / “2026 school
    /// year”; ja 「2025年度」「2025/26年度」「2025–26年度」.
    func yearText(_ language: TermLanguage) -> String {
        switch (system, language) {
        case (.taiwan, .zh): return "\(academicYear)學年"
        case (.hongKong, .zh): return "\(slashYear) 學年"
        case (.usCanada, .zh), (.uk, .zh): return "\(yearSpan) 學年"
        case (_, .zh): return "\(startYear)學年"
        case (.hongKong, .ja): return "\(slashYear)年度"
        case (.usCanada, .ja), (.uk, .ja): return "\(yearSpan)年度"
        case (_, .ja): return "\(startYear)年度"
        case (_, .en): return "\(yearSpan) school year"
        }
    }

    /// Months the term covers: zh 「8 月 – 1 月」, en “Aug – Jan”, ja 「8月〜1月」.
    func monthsText(_ language: TermLanguage) -> String {
        let (first, last) = system.months(ofTerm: index)
        switch language {
        case .zh: return "\(first) 月 – \(last) 月"
        case .ja: return "\(first)月〜\(last)月"
        case .en: return "\(SchoolCalendar.englishMonth(first)) – \(SchoolCalendar.englishMonth(last))"
        }
    }

    private static let zhGrades = [2: "幼幼班", 3: "小班", 4: "中班", 5: "大班",
                                   6: "小一", 7: "小二", 8: "小三", 9: "小四", 10: "小五", 11: "小六",
                                   12: "國一", 13: "國二", 14: "國三"]
    private static let enGrades = [2: "Toddler Class", 3: "Preschool (3s)", 4: "Preschool (4s)", 5: "Kindergarten",
                                   6: "1st Grade", 7: "2nd Grade", 8: "3rd Grade", 9: "4th Grade", 10: "5th Grade",
                                   11: "6th Grade", 12: "7th Grade", 13: "8th Grade", 14: "9th Grade"]
    private static let jaGrades = [2: "2歳児クラス", 3: "年少", 4: "年中", 5: "年長",
                                   6: "小1", 7: "小2", 8: "小3", 9: "小4", 10: "小5", 11: "小6",
                                   12: "中1", 13: "中2", 14: "中3"]
    /// Hong Kong / Macau: K1–K3, then 小一 / P1 … 中三 / S3 (age on December 31 of the start year: 3 → K1, 6 → P1).
    private static let hongKongZhGrades = [3: "K1", 4: "K2", 5: "K3",
                                           6: "小一", 7: "小二", 8: "小三", 9: "小四", 10: "小五", 11: "小六",
                                           12: "中一", 13: "中二", 14: "中三"]
    private static let hongKongEnGrades = [3: "K1", 4: "K2", 5: "K3",
                                           6: "P1", 7: "P2", 8: "P3", 9: "P4", 10: "P5", 11: "P6",
                                           12: "S1", 13: "S2", 14: "S3"]

    /// Grade during this school year for a child with this birthday, by the child's age on `system.gradeCutoff`.
    /// Taiwan, US & Canada and Japan name the same ages (2 幼幼班 / Toddler Class / 2歳児クラス … 14 國三 / 9th Grade / 中3);
    /// the UK uses England's year groups in every language (Nursery, Reception, Year 1 … Year 10); Hong Kong and Macau
    /// use K1–K3 and 小一 … 中三 in Chinese, P1 … S3 in English and Japanese; the calendar-year preset names none.
    /// nil outside the named ages. The cutoff is a Gregorian date in `calendar`'s time zone (`schoolYearCalendar`).
    func gradeText(birthday: Date, calendar: Calendar = .current, language: TermLanguage) -> String? {
        let gregorian = calendar.schoolYearCalendar
        guard let cutoff = system.gradeCutoff,
              let day = gregorian.date(from: DateComponents(year: startYear, month: cutoff.month, day: cutoff.day)),
              let age = AgeCalculator.age(birthday: birthday, at: day, calendar: gregorian) else { return nil }
        let years = age.years
        if system == .hongKong {
            return language == .zh ? Self.hongKongZhGrades[years] : Self.hongKongEnGrades[years]
        }
        if system == .uk {
            switch years {
            case 3: return "Nursery"
            case 4: return "Reception"
            case 5...14: return "Year \(years - 4)"
            default: return nil
            }
        }
        switch language {
        case .zh: return Self.zhGrades[years]
        case .en: return Self.enGrades[years]
        case .ja: return Self.jaGrades[years]
        }
    }
}

extension Calendar {
    /// School years, terms and grade cutoffs are Gregorian dates (`SchoolTerm.startYear` is an AD year), but the
    /// device's calendar can be another one — 民國 (year 114), 和暦 (令和7), Buddhist… — whose year numbers would
    /// give 「-1797學年」 or mis-sorted terms. This calendar itself when it is already Gregorian (so results stay exactly
    /// as before), else a Gregorian calendar in the same time zone.
    var schoolYearCalendar: Calendar {
        if identifier == .gregorian { return self }
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = timeZone
        return gregorian
    }
}

extension Artwork {
    /// The term this artwork falls in under `system` (`schoolTerm` uses the current setting).
    func term(in system: SchoolCalendar) -> SchoolTerm { SchoolTerm.of(capturedAt, system: system) }
}

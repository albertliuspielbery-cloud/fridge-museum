import SwiftUI

extension Text {
    /// Choices for a `ViewThatFits`: one text with its line breaks in different places, best first
    /// (`CJKType.clauseBreaks`, the paywall's sentences).
    ///
    /// Written out one by one, not a ForEach: while something animates, SwiftUI lays out on a background thread, and
    /// `ViewThatFits` builds a later choice there the first time the earlier ones don't fit. A ForEach's closure may only
    /// run on the main thread (Swift 6 checks), so the app stopped at that point. These are finished Texts: none of our
    /// code runs when the layout gets to them.
    @MainActor @ViewBuilder
    static func choices(_ texts: [String]) -> some View {
        choice(texts, 0)
        choice(texts, 1)
        choice(texts, 2)
        choice(texts, 3)
        choice(texts, 4)
        choice(texts, 5)
        choice(texts, 6)
        choice(texts, 7)
        choice(texts, 8)
        choice(texts, 9)
    }

    /// As many as `choices` draws; any more are left out. Three pauses in a text give seven ways to break it, and the
    /// paywall adds at most three of its own.
    static let choiceLimit = 10

    private static func choice(_ texts: [String], _ index: Int) -> Text? {
        index < texts.count ? Text(verbatim: texts[index]) : nil
    }
}

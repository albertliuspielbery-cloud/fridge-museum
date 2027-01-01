import Foundation

/// fix/kind-labels: what Vision's own image classifier says is in the photo (`VisionPaths.imageLabels`: part of iOS, on
/// the device — no model in the app, no network, nothing stored). The extra cue of the check without depth: by geometry
/// alone (outline, foreground mask) a thing in the middle of a table and a figure drawn in the middle of its sheet are the
/// same numbers; the classifier tells them apart. Only ever behind a question (`KindClassifier.imageCues`).
///
/// Names and thresholds were chosen on one half of the public photos of `tools/kind_eval` and checked on the other half
/// (numbers: API.md, HANDOFF 第 4 節). Labels come as a tree and a parent scores at least as high as its children, so
/// "toy" stands for blocks, stuffed_animals, figurine, doll, puppet, vehicle_toy and diorama too, and "document" for
/// handwriting, printed_page, book, chart, map and sticky_note. Pure: unit-tested with made-up scores.
struct KindLabels: Sendable, Equatable {
    struct Label: Codable, Sendable, Equatable {
        var name: String
        /// 0…1.
        var score: Double
    }

    /// Label → confidence (0…1); labels under `floor` are left out.
    let scores: [String: Double]
    /// How long Vision took (diagnostics: the scores card).
    let milliseconds: Double?

    init(_ scores: [String: Double], milliseconds: Double? = nil) {
        self.scores = scores.filter { $0.value >= Self.floor }
        self.milliseconds = milliseconds
    }

    static let floor = 0.01

    /// Things children make, model or build. "art" says nothing (it is the parent of origami and statue, but also of
    /// illustrations and painting); textile, wood_processed, structure and furniture are what lies under a drawing.
    static let craftNames = ["toy", "origami", "statue", "jack_o_lantern", "pumpkin", "easter_egg", "christmas_decoration",
                             "gingerbread", "snowman"]
    /// Pictures and papers.
    static let flatNames = ["illustrations", "painting", "graffiti", "document"]

    /// How much the photo looks like a made thing / like a picture or a paper: the best label of each kind.
    var craft: Double { best(Self.craftNames) }
    var flat: Double { best(Self.flatNames) }

    private func best(_ names: [String]) -> Double { names.compactMap { scores[$0] }.max() ?? 0 }

    /// A made thing: at least this, and more than a picture (a drawn teddy bear is an illustration, hardly ever a toy).
    static let objectScore = 0.2
    var showsObject: Bool { craft >= Self.objectScore && craft > flat }

    /// A picture or a paper: enough to drop a question the geometry would ask (made things hardly ever get this much) —
    /// unless it shows a made thing too: a toy car on a map, a clay figure on a newspaper (fix/round4-kind)…
    static let pictureScore = 0.1
    var showsPicture: Bool { flat >= Self.pictureScore && flat > craft && craft < Self.objectScore }

    /// …and enough to ask about a capture taken as 勞作 by itself.
    static let sureFlatScore = 0.5
    var clearlyPicture: Bool { flat >= Self.sureFlatScore && flat > 2 * craft }

    /// Not picture-like at all. Almost every drawing gives a picture label some score, also a faint or a dim one.
    static let noPictureScore = 0.05
    var showsNoPicture: Bool { flat < Self.noPictureScore }

    /// Best first (equal scores by name, so the order is always the same).
    var ranked: [Label] {
        scores.map { Label(name: $0.key, score: $0.value) }
            .sorted { $0.score != $1.score ? $0.score > $1.score : $0.name < $1.name }
    }

    /// For the diagnostics card and its JSON export: the best `exportCount`, and the labels the decision used when they
    /// are not among them.
    static let exportCount = 15
    var exported: [Label] {
        let all = ranked
        let used = Set(Self.craftNames + Self.flatNames)
        return Array(all.prefix(Self.exportCount)) + all.dropFirst(Self.exportCount).filter { used.contains($0.name) }
    }
}

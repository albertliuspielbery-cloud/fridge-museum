# ProcessingKit API (for the UI team)

Status: current for 1.5.0 (`fix/kind-realdata` on top of `fix/v1.5-b2`, incl. the 12/9 third round): describes what is implemented; first written for `feat/processing-sync`.

Brush strokes with turning: convert a touch at output-normalized `p` with `mapping.toStrokeSpace(p)` and the radius with
`mapping.strokeRadius(fromOutputRadius:)` (replaces the old `outputToSource` / warped-image math, which is wrong once turned).
Reference behaviour: web prototype `kidart.html` v0.9.0 (detectPaper, paperAspect, flatten/whiten, edgeFill,
removeSpecks, turning, craft parts / tap-to-keep, processNote).

Coordinates everywhere: **normalized 0…1, origin TOP-LEFT, y down**.
- "original" = the upright original photo (EXIF orientation applied), same space as `recipe.corners`.
- "output" = the rendered result image (`PreviewResult.output`), after rotation/straighten.
- "stroke space" = where `BrushStroke.points` live: flat → the perspective-corrected sheet *before* turning;
  craft → the original (upright source).

All pixel work runs inside `actor ImageProcessor` (never on the main actor). Every input/output type is `Sendable`.
Sources are decoded with ImageIO thumbnailing to ≤ 2400 px long edge, so 12–48 MP photos are safe.

## ProcessingRecipe (Codable; every new field has a default, old JSON decodes unchanged)

```swift
struct ProcessingRecipe: Codable, Sendable, Hashable {
    // existing: version, kind, corners, strength, protect, vivid, removeSpecks, sensitivity,
    //           background, shadow, strokes, caption
    var quarterTurns: Int = 0            // 0…3, clockwise (normalized mod 4 on decode)
    var straightenDegrees: Double = 0    // −15…15, positive = clockwise (clamped on decode)
    var removedPartSeeds: [CGPoint] = [] // craft: normalized ORIGINAL coords; a part containing a seed is removed
    var partsEdited: Bool = false        // craft: false = automatic edge-clutter drop still applies (see below)
    var autoTurns: Int? = nil            // 1.2.0: nil = upright check not run yet; else turns it applied (0 = none)

    func applyingAutoOrientation(_ e: AutoOrientation) -> ProcessingRecipe // once only; flat; never over a manual turn
    var isAutoTurned: Bool { get }       // auto turn applied and quarterTurns unchanged since (editor hint)

    var turnDegrees: Double { get }      // quarterTurns * 90 + straightenDegrees (clockwise)
    mutating func rotateClockwise()      // quarterTurns = (q + 1) % 4
    mutating func rotateCounterClockwise()
}
```
Turning applies to both kinds. Turning never invalidates strokes or seeds (they are stored unturned).

## Results

```swift
enum ProcessingNote: String, Codable, Sendable, CaseIterable {
    case paperNotFound, notWhitePaper, dotsKeptAsPattern, touchesEdge, autoDroppedEdgeParts, cutoutFallback
    var localizationKey: String { get }  // "processing.note.<rawValue>" – put these in Localizable.xcstrings
}

enum PaperMode: String, Codable, Sendable { case white, colored, paintCovered }   // flat only

struct CutoutPart: Identifiable, Sendable, Hashable {
    let id: Int               // stable within one PreviewResult (not across sensitivity changes – use seeds)
    let bounds: CGRect        // normalized in OUTPUT image (removed parts may extend outside 0…1)
    let seed: CGPoint         // normalized ORIGINAL coords (innermost point of the part)
    var isRemoved: Bool
    let originalBounds: CGRect // normalized ORIGINAL coords (for a "whole photo" pick view)
    let touchesEdge: Bool     // runs off the photo's edge
    let isMain: Bool          // the largest part
}

struct OutputMapping: Sendable, Hashable {
    let outputWidth: Int, outputHeight: Int
    static func identity(width: Int, height: Int) -> OutputMapping
    func toOriginal(_ p: CGPoint) -> CGPoint        // output-normalized → original-normalized (respects turn + warp)
    func fromOriginal(_ p: CGPoint) -> CGPoint?     // inverse (nil if it cannot be mapped)
    func toStrokeSpace(_ p: CGPoint) -> CGPoint     // output-normalized → BrushStroke point space
    func strokeRadius(fromOutputRadius r: Double) -> Double // r as fraction of output long edge → fraction of stroke-space long edge
}

struct PreviewResult: Sendable {
    var output: RenderedImage
    var before: RenderedImage?       // compare-slider "before", turned like the output, same pixel size
    var specksRemoved: Int
    var outputToSource: NormRect?    // DEPRECATED: craft crop rect, only meaningful when turnDegrees == 0. Use `mapping`.
    var parts: [CutoutPart]          // craft only; significant parts only; empty for flat / fallback
    var notes: [ProcessingNote]      // most important first; show `notes.first` on the hint line
    var paperMode: PaperMode?        // flat only (paintCovered = web "sparse": only light was evened out)
    var mapping: OutputMapping
    var partMap: PartMap?            // craft: coarse part labels used by the hit tests (no need to read it)
    var cornersUnsure: Bool          // fix/paper-hand, flat: the automatic corners are in use and may be off (not in `notes`)
    var canPickParts: Bool { get }   // parts.count >= 2 → show the "點一下選主體" chip

    func partID(atOutputPoint p: CGPoint, toleranceCells: Int = 1) -> Int?   // output-normalized → part id
    func partID(atOriginalPoint p: CGPoint, toleranceCells: Int = 1) -> Int? // original-normalized → part id
}

struct ExportResult: Sendable {      // + notes
    var imageData: Data, thumbnailData: Data, pixelWidth: Int, pixelHeight: Int, specksRemoved: Int
    var notes: [ProcessingNote]
}

struct PaperDetection: Sendable, Hashable {
    enum Method: String, Sendable { case vision, detector, none }
    var quad: Quad
    var isGuess: Bool        // true → nothing convincing found, quad == .full (shows .paperNotFound)
    var method: Method
    var suggestion: Quad?    // 1.2.2: isGuess only — best weak outline, the crop tool's starting corners (never rendered)
    var refittedSides: [Int] // fix/paper-hand: sides of Vision's outline that were refitted (0 top, 1 right, 2 bottom, 3 left)
    var beforeRefit: Quad?   // … and the outline before that (diagnostics)
    var isUnsure: Bool       // a side lies on no edge: the corners may need a drag (see PreviewResult.cornersUnsure)
}
```

## ImageProcessor (actor)

```swift
static let previewMaxEdge = 1600, exportMaxEdge = 2400, sourceMaxEdge = 2400, thumbnailMaxEdge = 480
func detectCorners(id: UUID, originalData: Data) async -> Quad                 // unchanged
func detectPaper(id: UUID, originalData: Data) async -> PaperDetection         // same, with guess flag
func sourcePreview(id: UUID, originalData: Data, maxEdge: Int = previewMaxEdge) throws -> RenderedImage
func preview(id: UUID, originalData: Data, recipe: ProcessingRecipe,
             maxEdge: Int = previewMaxEdge, includeBefore: Bool = true) throws -> PreviewResult
func export(id: UUID, originalData: Data, recipe: ProcessingRecipe) throws -> ExportResult
func evict(id: UUID)
func estimateOrientation(id: UUID, originalData: Data, corners: Quad?) -> AutoOrientation   // 1.2.0, see below

nonisolated func partID(atOutputPoint p: CGPoint, in result: PreviewResult) -> Int?
nonisolated func originalPoint(fromOutputPoint p: CGPoint, in result: PreviewResult) -> CGPoint
```
Automatic upright turn (1.2.0, `AutoOrientation.swift`, flat only): on a ≤ 720 px perspective-corrected copy,
Vision text recognition in all four turns where each read line votes by its own geometry (direction + wide-and-short),
fast first, two accurate passes on the winning axis only when fast is unclear (decisive when one turn clearly wins), plus weak cues — upright drawn
faces and a colour prior (sky blue / sun yellow along the top, grass green along the bottom). Weak cues only count when
≥ 2 agree including a non-colour one, or all 3 colour cues agree, and none disagrees. `AutoOrientation.shouldApply`
is the go signal. Text alone needs ≥ 2 lines or ≥ 6 characters behind it and no colour cue against it. Run once per
never-rendered flat capture (`AppModel.owesOrientationCheck`): `AppModel.settleOrientation` runs it inside
`rerender` and `finalJPEG` right before the recipe is read (so every stored render has it — bursts / imports pay it
one artwork at a time in the drain), and the editor runs it after its first preview has arrived (`EditModel.autoOrient`,
memoized once it has run on a flat — while the kind is craft nothing runs or is remembered, and `setKind(.flat)` runs it
after the flat preview, so a capture first shown as craft still matches what saving stores; keep / save await it;
re-renders only if it turned). `estimateOrientation` is cached per artwork + sheet
and runs the Vision passes in a detached task (only the small warp is on the actor), so Vision runs once and
previews don't wait. Text line / character support is counted per pass (best pass), not summed. Stored in `recipe.autoTurns`. Capture angle (`CaptureKit/CaptureOrientation.swift`): gravity only
when the phone is clearly tilted (≥ 0.5 g in-plane, ≈ 30° from flat; a switch must hold 0.3 s); when flatter, the angle
from the last clearly tilted moment of this camera session, else the RotationCoordinator (1.1.0), else portrait.
Batch fix: museum 選取 → 轉向 (`AppModel.rotateAll`).

`recipe.corners == nil` on a flat render → the processor detects the paper itself (and may add `.paperNotFound`).

Paper detection (1.2.2, `PaperCandidates.swift`, `PaperDecision.decide`): **the exact 1.2.1 decision runs first**
(`PaperDecision.legacy`: Vision document ≥ 0.5 and plausible on the 1600 px copy, refined with
`PaperDetector.refine`; raw contrast < 5, or < 8 while the detector is sure (> 0.6) → the detector if it is not a
guess; else the refined document; no document → the detector if not a guess). Anything 1.2.1 cropped is returned
unchanged. Only when 1.2.1 would keep the whole photo, `PaperCandidateScoring.rescue` scores all candidates (Vision
document ≥ 0.3, sheet rectangles, the detector's unsure outline): shape × evidence, agreeing sources combine, inner
outline on a tray (`PaperDetector.ringLooksLikeTray`) preferred. A rescue crops only a sheet-like outline ≤ 95 % of the
frame with edge ≥ 4, from a 1.2.1-grade document (≥ 0.5, area ≥ 0.12) or else with a faint edge (4…8); otherwise it
is `suggestion` only. `func cachedDetection(id:) -> PaperDetection?` (no detection run).
Side check (fix/paper-hand, `PaperSides.swift`, last step: `PaperDecision.checkSides`): with the sheet in one hand
Vision's outline is often right on three corners and wrong on one, and its confidence does not tell. Every side is
unrolled on the 360 px planes; its quality is the share of it with a straight, paper-inside edge under it, averaged
with the longest run. Sides with ≥ 80 % or quality ≥ 0.6 are never touched. Any other side of a `.vision` outline is
refitted when a clearly better line is found (votes of the edge pieces around it, lines through a good corner, the
other detectors' sides; or the frame's border when the sheet is bigger than the photo); `.detector` / `.foreground`
outlines keep their corners. A side that stays below 0.6 → `isUnsure`. The kind check reads the refitted outline too.
Reference, evaluation and how to change it: `tools/paper_port/` (`sides.py` and the Swift must give the same numbers:
`PaperSidesTests`, `cases.py --swift`).
Editor hint (not wired yet): in `EditView.hintMessage`, before the `isAutoTurned` branch —
`else if model.recipe.kind == .flat, model.result?.cornersUnsure == true { t = String(localized: "四個角可能不準，按「裁切」拖一下") }`
(+ en / ja in Localizable.xcstrings), and `&& model.result?.cornersUnsure != true` in `hopIsDue`. It turns false by itself
once the corners are dragged.
Live camera: `LivePaperPicker` (document ≥ 0.6 alone; a weaker document + an agreeing rectangle;
a rectangle alone only when the previous rectangle pass saw it too; rectangle passes only when the document is unsure,
≤ 1 per 0.3 s).

Cast shadows (1.0.1, flat only, no recipe field): when the sheet was found or the user set corners (quad ≠ full),
`IlluminationEstimator.model(_:shadows: true)` also runs `ShadowEstimator` on the cell grid. It finds shadowed paper
(smooth, darker, one level and tint per region, reaching the sheet's border or attached to a region that does, grown
over crayon / ink with each block's brightest 10 % of pixels)
and returns `FlattenModel.shadow` (light / high / low grids). `renderFlat` then divides with `fmFlattenDivideShadow`,
which at a shadow edge takes the light from the pixel itself (guide: a 4 px@1600 morphological closing, so thin ink
survives). No shadow found → `shadow == nil` and the output is exactly the v0.9 one. Not for paintCovered sheets; on coloured
paper the shadow gain is capped at 2.5× and the edge step is off (plain divide).

## Tap-to-keep (pure helpers, call on the main actor)

```swift
enum PartPicking {
    /// Toggle the part under a tap. Returns nil when it would remove the last kept part
    /// (show the "至少要留一個" toast). Sets `partsEdited = true` and rewrites `removedPartSeeds`
    /// from the result's current removed parts (so auto-dropped parts stay dropped unless tapped).
    static func toggle(partID: Int, in result: PreviewResult, recipe: ProcessingRecipe) -> ProcessingRecipe?
    /// "全部保留": clears seeds and disables the automatic drop.
    static func keepAll(_ recipe: ProcessingRecipe) -> ProcessingRecipe
}
```
Typical flow: tap at output point `p` → `if let id = result.partID(atOutputPoint: p), let r = PartPicking.toggle(partID: id, in: result, recipe: recipe) { recipe = r; render() }`.
Removed parts are cleared before brush strokes, so 補回作品 can still bring pixels back.

Automatic drop (web `autoPick`): when one part is ≥ 4× every other significant part, and every other part runs off the
photo edge and is not near the main part, those parts start removed and `.autoDroppedEdgeParts` is reported
(only while `partsEdited == false`).

## Notes (priority order) and suggested copy (from the web i18n table)

| case | when | zh-Hant | en |
|---|---|---|---|
| paperNotFound | flat, detector found nothing and the whole photo is used | 找不到紙的邊，可以拖四個角，或在白桌子上墊一張深色的紙 (1.2.2) | Couldn’t find the paper’s edges. Drag the four corners, or put a dark sheet under the paper on a white table. |
| notWhitePaper | flat, coloured / dark paper (paperMode == .colored) | 不是白紙，保留紙本來的顏色 | This isn’t white paper, so its original color is kept. |
| dotsKeptAsPattern | flat, removeSpecks on and > 14 inner dots | 小點很多像是圖案，沒有清掉 | Lots of little dots look like part of the design, so they were left alone. |
| cutoutFallback | craft, could not separate object (and no brush strokes) → original photo kept | 沒能分開作品和桌面，先保留原照片 | Couldn’t separate the craft from the table, so the original photo is kept. |
| autoDroppedEdgeParts | craft, automatic drop removed edge clutter | 已自動去掉邊緣的其他東西，點一下可以加回來 | Other things at the edge were removed. Use “Tap What to Keep” to bring them back. |
| touchesEdge | craft, a kept part touches the photo edge | 作品碰到照片邊緣，可能被切到 | The craft touches the edge of the photo and may be cut off. |

`paperMode == .paintCovered` has no contract note; the web text was 「顏料幾乎蓋滿紙，只輕調光線」 / “Paint covers most of
the paper, so only the lighting was adjusted.” — the UI may show it when `notes` is empty.

## 1.5 Depth: automatic 畫作／勞作 and depth-assisted cut-out

Depth travels inside the original photo, never in the data model: the camera embeds it (`CameraController`,
`embedsDepthDataInPhoto`) where the device can deliver it at the current lens; library Portrait photos may already have
it. `ingest` stores the original bytes unchanged, so ImageIO reads it back on every render (deterministic).

Camera (`CaptureKit/DepthCapture.swift`): iPhones whose camera is a dual-wide / triple virtual device and that deliver
depth at the first switch-over zoom (`DepthCapturePolicy.lensChoice`) show a 0.5× / 1× toggle (`CameraLens`). Since
`fix/v16-camera` (1.6) they open at **1×** (zoom 2.0 today, depth on) again — `fix/kind-realdata` had gone back to 0.5×
because at 1× with depth on iOS keeps the main lens up close, which can't focus. Now the camera watches the lens at 1×
(`CloseFocusDetector`: lensPosition ≤ 0.03 for 0.8 s, or focusing non-stop for 2.5 s; nothing counts in the first
second after a (re)start, and frames > 0.5 s apart — a pause — start it afresh) and moves to 0.5× by itself
(`CloseUpLensSwitch`: only when the lens sat at its nearest focus or hunted with an average lensPosition ≤ 0.2, and the
ultra-wide autofocuses closer than the main lens by `minimumFocusDistance`; once per 「太近了」, never during a photo /
switch / pause; it stays at 0.5× for the visit until the parent taps 1); Bibi says 「太近了，已切到 .5」 for 3 s, and
「太近了，退後一點或點 .5」 when no switch applies or the camera refused 0.5×. 0.5× (zoom 1.0: iOS moves to the ultra-wide for close-ups; depth usually not) turns depth
off first (with depth on, a virtual device throws on zoom factors outside fixed depth ranges). iPads, single-lens phones
and devices without depth at 1× keep zoom 1.0 and no toggle.

```swift
struct DepthMap: Sendable, Equatable        // disparity (bigger = closer), upright, row 0 = top; 0/NaN = hole
enum DepthReader { static func read(from: Data, maxEdge: Int = 1024) -> DepthMap? }   // aux disparity/depth → AVDepthData
enum TablePlane {                            // disparity of a plane is affine in image coords (tilt-proof)
    static func fit(_ map: DepthMap, points: [Int]) -> PlaneFit?   // fixed-seed RANSAC (MSAC) + Tukey IRLS
    static func relief(_ map: DepthMap, _ plane: DepthPlane) -> [Float]   // (d − d_plane) / d = height / distance
}
enum KindClassifier {
    static func classify(depth: DepthMap, paperQuad: Quad?, outlineTrusted: Bool = true,
                         photo: PhotoInfo? = nil) -> KindSuggestion                    // depth verdict (+ sanity gates)
    static func imageCues(current:paper:foreground:labels:scores:) -> KindSuggestion   // no depth: ≤ 0.6, asks only
    static func looksLikeObjectOnTable(paper:foreground:) -> Bool                      // flat, detector outline (below)
    static func looksLikeObjectAcrossOutline(paper:foreground:) -> Bool                // flat, outline half on an object
    static func needsImageCues(_:) -> Bool; static func combine(depth:cues:) -> KindSuggestion
    static func looksLikeAThing(paper:foreground:) -> Bool                             // geometry alone, for the render:
    static func flatRenderSkipsOutline(depth:thing:answer:) -> Bool                    // whole photo, not that outline
    static func outlineSize(…), levelSurface(…), findTable(…), isTable(_:)            // tables: see 1.6, fix/kind-tables
}
struct ForegroundCues { area, fill, touchedSides, instances, iouWithQuad, centralShare?, iouWithDocument?
                        func overlap(quadArea:) -> (outside, uncovered)? }   // from IoU + both areas
struct KindLabels { scores: [String: Double]; craft, flat (best label of each kind); showsObject, showsPicture,
                    clearlyPicture, showsNoPicture; exported: [Label] }   // fix/kind-labels, see below
struct PhotoInfo { read(from:) — EXIF lens / focal (35 mm), maker-note 0x000C pair (diagnostics only), aux depth;
                   focalOverLongSide }
// KindClassifier.linkedComponents(_:disparity:_:_:jump:) -> Components   // 4-connected, split at depth jumps
// DepthMap (fix/kind-realdata): storedType ("disparity16"…), focalOverLongSide (AVCameraCalibrationData)
// PaperDetection (1.5, kind check only): document: Quad? (Vision's ≥ 0.5 outline, also when its faint edge sent the
// decision to the detector), detectorScore: Double? (diagnostics). Neither changes the outline or the render.
struct KindSuggestion { var kind: ArtworkKind?; var confidence: Double; var basis: Basis; var reason: String
                        var scores: KindScores; func action(current: ArtworkKind) -> KindAction }
enum KindAction { case keep, switchTo(ArtworkKind), suggest(ArtworkKind) }   // switch: depth only, ≥ 0.75; ask: ≥ 0.55
enum DepthCutout { raisedRegion(_:), union(alpha:…region:), reliefAlpha(region:width:height:) }

// ImageProcessor
func depthMap(id: UUID, originalData: Data) -> DepthMap?     // cached per artwork
func hasDepth(id: UUID, originalData: Data) -> Bool
func suggestKind(id: UUID, originalData: Data, current: ArtworkKind, imageCues: Bool) -> KindSuggestion
func imageLabels(id: UUID, originalData: Data) -> KindLabels?   // Vision's labels, cached; nil = none to be had
func withAllCues(_ scores: KindScores, id: UUID, originalData: Data) -> KindScores   // test tools: every cue filled in
```

fix/kind-realdata (TestFlight 1.5.0, two takeaway cups "unsure", relief printed as 0.0 %): those zeros were never
measured — the brightness detector's outline sat on the cup, the ring around it was mostly the wall (the plane at
≈ 1 m: the card's "~1.01m"), < 45 % inliers, and the check returned before the percentiles. Now: `KindScores.measured`
(the card says "relief not measured"); readings farther than 2 × the subject's median distance stay out of the table
fit, and readings farther than 2 × the table under the subject or past the plane's horizon (its disparity ≤ 10 % of
that table's) are background (not subject, never high); an outline whose region ends noPlane / noisy / holes falls
back to the middle of the photo, capped at 0.7 (ask only; `scores.fallback`); a flat verdict on an outline is dropped
("outlineDisagrees") when the middle of the photo says craft ≥ 0.75 (Vision outline) / ≥ 0.7 (detector outline —
`outlineTrusted` false); gates: whole-map (p98 − p2) / median < 0.3 % → "flatMap"; depth focal / photo focal outside
1/1.25…1.25 → outline ignored, capped 0.7. Image cues run when depth has no opinion, < 0.55, or is a flat verdict
under 0.75 (`needsImageCues`).
`objectAcrossOutline` (flat, detector outline): one instance, no photo side, 3–50 % of the photo, fill < 0.8,
IoU 0.05…0.6, ≥ 12 % of the object outside the outline and ≥ 20 % of the outline off the object, not in its middle
(< 0.9), no ≥ 0.5 document match → ask craft. Cups: 23.2 % / 16.9 % / IoU 0.48 and 39.9 % / 13.3 % / IoU 0.10.

12/9 round 2 (the owner's cards A–E, this branch's build; regression scenes in `KindRealDataTests.KindCardTests`, old vs
new rules printed by `tools/kind_port/check.py`):
- The Apple maker note 0x000C pair (`PhotoInfo.focusNear/Far`) is no focus distance (1.0–2.4 against 0.20–0.22 m
  measured on every card) and gates nothing any more (it held card A at 0.70); the card prints it raw
  (`makernote 0x0C a–b (raw, unused)`), the lens line no longer does.
- High readings are grouped by `linkedComponents`: 4-neighbours join only when their disparities differ by ≤ 8 % of the
  larger (`linkJump`). Card B's tumbler and the laptop screen behind it (touching in the photo, the screen off the top
  edge) were one "edge object" (edgeObj 28.6 %, obj 0.0 %); now the tumbler is its own object → craft 0.92. A piece
  that was joined to an edge-touching component under plain 4-connectivity counts as its own only when ≥ 2 % of the
  subject (`splitMinShare`, `KindScores.largestSplit`); without an outline a verdict resting on such a piece is capped
  at 0.7. A hand stays one surface from the edge onto the sheet (no opinion, as before).
- `tallAtEdge`: on a detector outline (`outlineTrusted` false), edge objects ≥ 10 % of it whose highest point inside
  it is ≥ 35 % of the distance → craft 0.6 (ask). Vision outlines keep "edgeObject".
- Middle of the photo only: when the margin plane has < 45 % inliers, the table is refitted on the margin's lower half
  (rows ≥ 0.5, `planeSource` "lower") and used when that fit has ≥ 45 % inliers and noise ≤ 1 %, covers ≥ 35 % of the
  whole margin, ≥ 15 % of the subject's readings lie on it (`planeOnSubject`) and ≤ 20 % of the margin lies behind it
  (`planeBehind`); `weakPlane` verdicts are capped at 0.7. Card C (margin 42.9 %) → measured, craft, ask.
- `objectOnTable` also fires when the outline is only ≥ 1× the object (not 3×) if ≥ 85 % of the object lies outside
  it, it is one instance touching no photo side and the photo has no Vision document (card C: 22.4 % / 14.6 %,
  IoU 0.03, out 0.93).

12/9 third round (cards from ce2ee55; scenes in `KindRealDataTests.Round3Scene` / `KindRound3Tests`, `check.py`). The
automatic switch stays (depth ≥ 0.75): the white cup, the transparent amber cup (plane all, split from the plant behind)
and the iPad in its case switched correctly at craft 0.92.
- `liftedPaper` (flat 0.65): on a Vision outline (`outlineTrusted`) a would-be craft verdict (`tall`, `someRelief`) is
  paper when the TALLEST high object inside the photo (`KindScores.tallest`, card "top") < `paperPeak` 12 %, high and the
  largest object ≤ `paperHigh` 6 % of the sheet, raised ≥ `paperRaised` 15 %, the smooth sheet surface leaves its
  99.5th percentile (`sheetP995`, card "p99.5") under the high line, and `sheetP98` < `paperResidual` 3 % — or rim ≥
  `curlRim` 50 %, p90 < `curlP90` 5 % and `sheetP98` under the high line. (704b5db used the largest object's peak and
  p98 only: a 3 cm clay figure / 2.5 cm box / 10 cm post on a lifted sheet read as paper — review NO-GO; fixed, those
  scenes are back to their ce2ee55 verdicts in `KindRound3Tests.smallCraftsOnALiftedSheetAreNotHidden`.) Known limit:
  `method == .vision` also covers a confident Vision rectangle rescue (`PaperCandidates.decide`), not only documents. Cards: a contact book in a clear sleeve (peak 9.7 %, high 3.0 %, rim 79 %, sheet p98 1.6 %) and two layered
  collages (peak 7.0 / 9.0 %, high 3.0 / 4.6 %, sheet p98 1.7 / 2.5 %) were asked "craft"; now no question on a 畫作
  capture. Clay (high 16 %) still switches; a small clay ball on a flat sheet (raised 4 %) is still asked; detector
  outlines are not covered (the marker box on white marble, peak 6.1 %, keeps its verdict).
- Cut-out bleed (the iPad's pouch and tray, the cup's plant, standing further back and touching it in the photo, were
  pasted in): see the cut-out paragraph below.

12/9 fourth round (cards from 3c4fb75 / d69ad8d; `KindRealDataTests.Round4Scene` / `KindRound4Tests`, `check.py`):
- Object top: on an untrusted (detector) outline raised over ≥ `objectTopRaised` 80 % whose p50 × the table's distance
  under it is ≥ `objectTopHeight` 3.5 cm (`KindScores.outlineOnObject`, `objectTopHeight`, card "outline floats above
  the table ~4.5cm"), the sheet checks (`raisedSheet`, `bentSheet`, …) are skipped: judged as the object (`tall`). No
  metric distance: p50 ≥ `objectTopP50` 10 % instead, capped at `uncertainCap` (ask). A stuffed heart (p50 14 %, ~4.5 cm,
  raised 97 %, ring 87.7 %) was `raisedSheet` → `outlineDisagrees` → no question; now craft 0.92 (switch). (654c6d4 used
  10 % of the distance: at 1× a drawing on a 2.5–3 cm book reads 10–12 % — review.) Flat renders don't warp to such an
  outline when depth's verdict on it is a confident object top (654c6d4 review: `outlineIsObjectTop`: craft, "tall",
  flag, ≥ 0.75 — a hand-held drawing, flag set but no verdict, is still straightened; 12/10 round 5 widened it to
  `flatRenderSkipsOutline`, below): `ImageProcessor.renderDetection`
  (used by `detectPaper` / `detectCorners`, `estimateOrientation` and a flat render without corners, classified with the
  photo's `PhotoInfo`) returns a guess with the outline as `suggestion`, and `cachedCropSuggestion` starts the crop tool
  there; the kind check keeps the raw detection. The photo cues can't tell the heart (IoU 0.85, fill 0.57) from a tilted sheet: unchanged.
- Cut-out: `DepthCutout.trimBackground` (before `union`, Vision and colour masks, depth-assisted recipes) removes what
  stands behind the craft from the mask — see the cut-out paragraph.

12/10 fifth round (a6c4519 at a restaurant, 1×: a melamine bowl, a white bowl, a power bank; `KindRealDataTests.Round5Scene`
/ `KindRound5Tests`, `check.py`):
- Rejected outline (its ring is no table: `fallbackReasons`) → the middle of the photo, as before; that verdict keeps
  its confidence (may switch) only when the middle is clean (`KindClassifier.isStrongMiddle`: craft "tall" ≥ 0.75, an
  accepted, non-weak plane with ≥ `strongInliers` 70 % inliers, `highAtEdge` < 1 %, `largestHigh` ≥ `strongObject` 5 %,
  `KindScores.peakHeight` (peak × the table's distance) ≥ `strongHeight` 3.5 cm); otherwise capped at `uncertainCap`
  (`KindScores.fallbackCapped`, card "…→ middle of photo, ask only"). `fallback` now carries the ring's inliers ("noPlane ring 28.2%"). The
  melamine bowl (outline on the room behind, middle: ring ≥ 70 %, edgeObj 0, several cm) was only asked; now switched.
- Floating outline (`KindClassifier.floatBand`, untrusted outlines only): `.top` (`outlineOnObject`, ≥ 3.5 cm) — when
  the outline's own verdict isn't craft, the middle of the photo's is used (`judgedOnMiddle`; capped unless "tall");
  when that isn't craft either and the floating surface is curved over a large part (`sheetP995` ≥ `curvedTop` 3 % and
  `sheetRaised` ≥ `curvedTopArea` 8 %: the joined bowl 16 %) → craft 0.6 `floatingTop` (ask). (Review of 814b49b: a
  held sheet is flat only without a finger on it — a thumb, 1–2 % of the sheet and 1–1.5 cm, moves p99.5 to 3–6.5 %;
  p99.5 alone asked about 11 of 12 such drawings and dropped their outline.) `.band` (`objectTopHeight` ≥ `floatMinHeight` 2 cm, < 3.5 cm) — a craft
  verdict on the outline, or the middle's craft ≥ `suggestConfidence`, is capped at `uncertainCap` (ask, never silent,
  never a switch; card "outline floats ~3.2cm → middle of photo, ask only"). Below 2 cm: unchanged. The white bowl
  (outline on its inside, ~5.6 cm) switches when the bowl stands alone; joined by depth to plates running off the photo
  (edgeObj, as its card) the middle has no verdict (like a hand-held drawing) and `floatingTop` asks. The power bank
  (3.2 cm, nothing asked) now asks.
- `KindClassifier.flatRenderSkipsOutline` (replaces `outlineIsObjectTop`, used by `renderDetection`): craft ≥
  `suggestConfidence` (switch or question), not `tallAtEdge` (that question is about what reaches in from the photo's
  edge — a sheet held 10 cm up stays asked and straightened), and the outline was rejected or floats (`outlineOnObject` or
  `objectTopHeight` ≥ 2 cm) → the flat render uses the whole photo, the outline is the crop tool's start, so 保持畫作 / 改回畫作
  after depth's craft verdict never show a warped strip or a blank top. A hand-held drawing (no verdict) is still
  straightened. Trade-off: a drawing on a 2–3.5 cm box under a detector outline is now asked and, if kept, not
  straightened (crop corners preset).

12/10 sixth round (ten cards taken with the a6c4519 build — round 5 never reached the phone; each was first run through
the port with 2069f8d's rules; `KindRealDataTests.Round6Scene` / `KindRound6Tests`, `check.py`):
- Table top: an untrusted outline whose `objectTopHeight` ≥ `tableTopHeight` 15 cm and whose area ≥ `tableTopArea`
  40 % or whose raised part runs off the photo (`highAtEdge` ≥ `tableTopEdge` 50 %) is furniture, not an object's top:
  `evaluate` returns "tableTop" and `classify` judges the outline again with the plane fitted on its own readings
  (`onTop`, plane "top", `KindScores.tableTopHeight`, card "…furniture-sized → a table top: judged on its own plane").
  (1.6: "furniture-sized" is the outline's real size when known — see "1.6" below.) A drawing on a coffee table shot from standing height (the detector's 57 % outline = the table top, the ring = the
  floor, ~27 cm) was tallAtEdge (asked); now flat. `ImageProcessor.renderDetection` then looks for the sheet on it
  (`sheetOnTable`): the detection's other candidates (`candidateCache`) and `PaperDetector.detectInside` (the detector
  on the table top alone, everything outside painted with the colour of a band just inside it), filtered by
  `PaperCandidateScoring.sheetsOnTable` (inside, ≤ `nestedMaxShare` 85 % of it, ≥ `nestedMinArea` 3 % of the photo,
  aspect score ≥ 0.9, score ≥ `suggestionScore`, best first) and kept when depth says it lies flat on the table (no
  craft verdict, no float band, not rejected); none → the table top stays the outline.
- `tallest` counts an object only when ≥ `tallestInside` 50 % of its high pixels are inside the subject and they are
  ≥ `tallestMinShare` 0.1 % of it. A folder of school papers (Vision, liftedPaper otherwise) read "top 21.7 %" and was
  asked (someRelief): a glare speck or a sliver of something beside the outline. The round-3 review's 10 cm post (≈
  0.14 %) and 3 cm clay still count.
- No outline, `largestSplit`: no longer capped when the piece is ≥ `splitSureObject` 10 % and its peak ≥
  `splitSureHeight` 5 cm (`KindScores.splitSure`, card "split (sure)"): a tumbler between a cup and a jar running off
  the photo's edges was asked at 0.70; now switched.
- Render: `flatRenderSkipsOutline` takes the editor's answer with the photo's cues; for a cue verdict only a rejected
  outline (`outlineRejected`) counts. `renderDetection` asks for the cues (`suggestKind(…, current: .flat, imageCues:
  true)`) when the outline was rejected and depth needs them: a hairbrush and a globe (rejected outlines, cues asked)
  were warped strips; now the whole photo. `objectTopCache` became `renderCache` (the render detection itself).

12/11 seventh round (b2003df: a closed A5 brochure, orange/gold with a silver band, on an office desk; `PaperRound7Tests`,
`tools/kind_port/paper.py`, `check.py`):
- `PaperDetector.maskSheet(alpha, width:, height:, focalPixels:)`: the largest piece of a soft mask (> 128, holes
  filled), the largest quadrilateral on its hull (`hullQuad`, ordered by `orderQuad` like the detector's outlines), its
  fill (intersection / union: a sheet ≈ 0.95, a disc ≈ 0.64), the quad's real aspect (`PaperAspect`, the lens's focal
  length when given) and area. `PaperCandidateScoring.isSheet`: fill ≥ `maskSheetFit` 0.88, aspect score ≥ 0.9, area
  ≥ `maskSheetMinArea` 2 % and ≤ 95 %. New source `PaperCandidate.Source.foreground` and method
  `PaperDetection.Method.foreground` (untrusted like `.detector`: depth checks it, `renderDetection` may skip it; the
  flat capture's photo cues aren't run for it).
- `ImageProcessor.detectPaperSync`: after `PaperDecision.decide`, when the result is a guess or the brightness
  detector's outline is doubtful (`PaperDecision.detectorIsDoubtful`: score < `doubtfulDetectorScore` 0.5 or aspect
  score < 0.9), `PaperDecision.withSheets`: a guess → the foreground sheet (`foregroundSheet`: Vision's foreground
  mask on the 640 px copy, `foregroundMask`, shared with the photo cues; `maskSheet` with the EXIF focal; corners
  `refine`d); a doubtful outline → `sheetAroundDetector`: the smallest outline holding it (scaled 1.06), ≥
  `aroundMinShare` 0.9× it and ≤ `aroundSameSheet` 1.3× when the doubtful outline has a sheet's shape (only weak:
  re-boxed, never the A3 place mat under a correct A4 drawing — review of ac483f5) or ≤ `aroundMaxGrowth` 4× when it
  doesn't (a strip), either the foreground sheet or a Vision document / rectangle with a sheet's aspect scoring ≥
  `suggestionScore`. Paper detection always uses the 640 px Vision mask (`visionForeground`), not the craft preview's. Card A (0.5×, ~5 % of the photo: below every source's area term) had no outline and
  was asked (`objectNoSheet`); card B's detector outline (7.8 %, det 0.42) was the brochure's orange part, rendered as
  a 2.7 : 1 strip.
- `ForegroundCues.quadFit` / `quadAspect` (`measure` runs `maskSheet` on its ≤ 200 px grid, default lens; card "fg … quad 0.95 1.50:1") and
  `looksLikeASheet` (fit ≥ `sheetFit` 0.88, aspect ≤ `sheetMaxAspect` 2): `objectNoSheet` doesn't ask about it.

1.6 (fix/v16-kind; `KindV16Tests`, `tools/kind_port/check.py` "1.6"):
- `KindClassifier.outlineSize(_:quad:points:focal:) -> (long, short)?` (metres): the outline's corners on the plane
  fitted (`TablePlane.fit`) to the readings inside it, through a pinhole camera with `focal` = focal length / long side
  of the frame (principal point in the middle, the map has the photo's aspect); opposite sides averaged. nil when no
  plane fits or its distance at a corner isn't metric (`metricDistance`, 5 cm … 10 m). `classify` passes
  `photo?.focalOverLongSide ?? map.focalOverLongSide ?? assumedFocal` (`assumedFocal` = the 1× camera, 24 mm
  equivalent: 24 × 1.25 / 43.27).
- Table top: an untrusted outline floating ≥ `tableTopHeight` 15 cm is furniture when it runs off the photo (`highAtEdge`
  ≥ `tableTopEdge` 50 %: only part of it shows — as in round 6, whatever its visible size); else, with a real size: no
  table under `tableTopSpan` 40 cm (a cardboard-box craft ~30 cm; 50 before the re-review: a 55 × 40 cm children's table read 20 % short is ~42 cm), a table from 40 cm when it covers ≥ `tableTopArea`
  40 % (round 6), and under 40 % only from `tableTopBigSpan` 65 cm (75 since fix/kind-tables, which also tells tables by
  their height, below; `KindScores.tableTopBySize`; 55–60 cm box crafts
  measure 53–58 cm and stay crafts as in 1.5, a whole 70 × 45 cm coffee table ~68 cm); without a real size, round 6's
  area rule. `KindScores.outlineLong` / `outlineShort` (card: "outline floats ~27.7cm, ~95×74cm, furniture-sized → a
  table top…", "(by size)" for `tableTopBySize`, or "outline ~28×28cm under 40cm → no table" / "under 65cm"). A 16–20 cm
  box seen from straight above, its top ≥ 40 % of the photo, was a table top (no switch, no question); it is an object's
  top now (craft 0.92, switch; the flat render doesn't warp to it). A 70 × 45 cm coffee table all inside the photo from
  standing height (13 %): a table top, no depth verdict (the middle sees the table; round 6 had switched it to craft).
- The middle-of-photo cross-check (`outlineDisagrees`) stays on every table top, `tableTopBySize` ones included
  (coordinator's call: without it a whole coffee table with low clay on it or a craft beside it was a sure flat; with
  it depth has no verdict and the photo's cues decide). `tableTopBySize` is diagnostics ("(by size)" on the card).
- `KindSuggestion.action(current:)`: a depth flat verdict with `scores.tableTopHeight` never switches — at most
  `.suggest(.flat)` (a craft beside the table on the floor, or a low one on it, leaves the table's own plane flat;
  review of 1.6). Its confidence is unchanged, so `needsImageCues` stays false for a drawing on a coffee table.
- Offline: `tools/kind_port/run_real.py` runs the port on the owner's exported originals (HEIC + `-capture.json`,
  `heic_depth.py` reads the auxiliary depth image and its XMP float range), with the JSON's outline and foreground cues.

fix/kind-tables (`KindV17Tests`, `tools/kind_port/check.py` "fix/kind-tables", rooms with real legs and sides:
`synth.Room`): a whole 55–63 cm children's table in the photo was a 45 cm tall object, and the drawing on it was switched
to 勞作 — with the detector's outline on the table top, on the drawing (an A4 sheet is < 5 % of the photo from standing
height: the middle decides; an 八開 sheet's ring is mostly the floor), Vision's on the drawing, or none.
- `KindClassifier.levelSurface(_:points:floor:focal:fill:) -> LevelSurface?`: the plane most of the readings at `points` lie
  on, grown over every connected reading on it (a drawing on a table: the whole top). `long` / `short` (metres, the
  rectangle with the same second moments; readings weighted by z³), `height` — straight up from `floor` (relief / |n|,
  n = the floor's normal through the lens; `objectTopHeight` is along the ray: a 25 cm box seen at 45° reads 36 cm there) —,
  `on` (its readings), `over` (1: on it, or in the space straight above the smallest rectangle around it, strips as thin as
  a vertical thing's crossing of the plane left out), `solid` (`solidShare`). nil: no plane, > 20° off the floor
  (`surfaceLevel`), not metric, or filling < `surfaceFill` 40 % of its rectangle.
- `solidShare`: points 50 % and 70 % of the way from that top down to the floor, in the photo beside it (two cells clear of
  its edge): the share whose readings stand above the floor. Tables 0–0.39 (the floor shows, but for the legs), boxes
  0.97–1; nil under 40 readings (looking down by more than about 70°).
- `isTable`: shaped like a table (`LevelSurface.isTableShaped`) — ≥ `tallTableHeight` 32 cm high, ≥ `tallTableSpan` 38 cm long
  (table tops stand 42–52 cm off the floor, box crafts of that size 20–25 cm; both read up to 20 % off) and ≥ `tallTableShape`
  2/3 of its height long (tables 0.79 and up; the flat top of a cardboard castle that hides the children's table under it
  0.49–0.63, a 40 × 30 × 60 cm robot 0.67) —; ≥ `tableTopHeight` 15 cm and ≥ `tableTopBigSpan` 75 cm (was 65: a 60 × 45 cm box
  read 20 % long is 70–72 cm); or open underneath (`solid` ≤ `openSides` 0.5) and ≥ `tableTopOpenSpan` 65 cm, or ≥
  `lowTableHeight` 20 cm high and ≥ 38 cm long. `findTable`: the same, or the larger, lower table the found top stands on (a
  flat-topped 40 cm craft on a children's table).
- `classify`: `evaluate` reports such a table (`TableFinder`: the outline's readings when the outline floats ≥ 15 cm, else
  the largest high object of the region) without changing its verdict. Only when that verdict is a craft, the outline is
  judged again `on:` the table — its readings are the plane; only things ≥ 50 % above it count (`tallestInside`) —, never
  surer than before, never flat (`onTable`, no verdict). `middle(_:outline:…)` does the same where the middle of the photo
  is the answer (no outline, a rejected one, one < 5 %: that one is judged on the table too, and when it lies flat there
  something tall elsewhere on the table only asks). The `outlineDisagrees` cross-check keeps the plain `evaluate`.
  So the rule only takes crafts away: no switch and no flat verdict 1.6.0 didn't have (except by the 65 → 75 cm change).
- `boxOrTable` (craft 0.6, asks; not on a Vision outline): nothing stands on the top, but it may be a craft all the same —
  `solid` ≥ `solidSides` 0.85 (a big box, or a chest), an open top not shaped like a table (20–32 cm high: a folding table,
  or a box open to the front; or too narrow for its height: a high stool), or something big right beside it
  (`KindScores.besideTable` ≥ `besideShare` 0.5: a big craft hiding the corner it stands on, or a child).
- `KindScores.tableHeight` / `tableLong` / `tableShort` / `tableSolid` / `tableInMiddle` / `besideTable`; card: "table ~45cm
  high, ~60×41cm, sides 16% solid, under the outline → judged on it". `tableTopHeight` (the render looks for the sheet on
  the outline: `sheetOnTable`) is set when outline and top overlap ≥ `outlineIsTable` 0.6, not for a sheet lying on a table.

Classifier (fractions of the distance to the table; ≈ 3.5 mm per 1 % at 35 cm): subject = the paper outline when found,
else the photo minus a 12 % margin; table = robust plane on a ring around the subject (all readings when the ring is
thin). Raised > max(2 %, 4σ), high > max(4.5 %, 6σ). Level (p98 < max(1.2 %, 3σ), < 2 % raised) → flat 0.9. A high
object inside the photo (≥ 4 % of the subject with one piece ≥ 2 %, or a peak ≥ 10 % over ≥ 0.8 %) → craft 0.8/0.92,
unless (outline only) the sheet's own quadratic surface explains it (bent / on a book → flat 0.65/0.6), the raised
pixels sit on the outer band (curled edges → 0.65) or the object is a long crease (fold → 0.6); without an outline one
big flat-topped block → craft 0.7 (ask). High objects running off the photo edge (a hand) → no opinion (detector
outline and very tall: `tallAtEdge`, ask). Low relief only
(stickers, cotton) → flat 0.8 on an outline, 0.6 without. Noise > 1 % or a low-quality map caps at 0.7; > 2 % noise,
< 50 % readings or < 45 % plane inliers (35 % for a `weakPlane`) → no opinion. Without depth (`imageCues`; Vision's labels: below): flat capture, no sheet found, Vision
sees a compact non-rectangular object → ask craft; flat capture, the outline came from the brightness detector only and
Vision's foreground is one compact object (1–35 % of the photo, ≤ 3 instances, ≤ 1 photo side) that is not the outline
(IoU < 0.3, outline ≥ 3× its area — or ≥ 1× when the object lies ≥ 85 % beside it, see above), not in its middle (< 90 % inside the outline shrunk to 75 %) and not matched by a
≥ 0.5 Vision document outline (IoU < 0.5: white paper on a white table) → ask craft (`objectOnTable`: a box on a white
marble table taken for the sheet); craft capture, Vision found the sheet and the foreground is that sheet (IoU ≥ 0.8) →
ask flat. The diagnostics card prints `paper <method> area <outline share> det <detector score>` and
`fg … iou mid doc out unc`, the EXIF lens line, the camera's `CaptureRecord` (TestFlight `CaptureLog`: constituent camera
that took the photo, zoom, depth, lens position) and 「匯出原始照片（含深度）」 (`UI/DiagnosticsExport.swift`: the stored
bytes + a JSON, system share sheet).

fix/kind-labels (the check without depth; `KindLabelTests`, `tools/kind_port/check_labels.py`, numbers from
`tools/kind_eval`):
- `VisionPaths.imageLabels`: `VNClassifyImageRequest`, revision pinned to 2 (1 303 labels), on the same upright 640 px copy
  as the foreground mask; part of iOS, on the device, nothing stored or sent. nil in the Simulator (it makes labels up),
  when the request fails or a later iOS no longer has revision 2: `imageCues(labels: nil)` is exactly the check as it was.
- `KindLabels.craft` = the best of toy, origami, statue, jack_o_lantern, pumpkin, easter_egg, christmas_decoration,
  gingerbread, snowman; `.flat` = the best of illustrations, painting, graffiti, document. Labels are a tree (a parent
  scores at least as high as its children): toy covers blocks, stuffed_animals, figurine, doll, puppet, diorama…,
  document covers handwriting, printed_page, book, chart, map, sticky_note. "art" is the parent of both sides; textile,
  wood_processed, structure, furniture are what lies under a drawing: none of them count.
- Flat capture (Vision found no sheet: `labelsMayAsk`): geometry's question (`objectNoSheet`, `objectOnTable`,
  `objectAcrossOutline`) is dropped when `showsPicture` (flat ≥ 0.1 and > craft, craft < 0.2; reason `pictureLabels` — a toy
  car on a map shows both: asked); no question from geometry → ask when `showsObject` (craft ≥ 0.2 and > flat;
  `objectLabels`, needs no foreground mask) or when `showsNoPicture` (flat < 0.05) and the foreground is one plain thing
  (`looksLikeOneThing`: 2–70 % of the photo, ≤ 2 sides, ≤ 4 pieces, no sheet; `noPictureLabels`). A sheet Vision found is
  never asked about, labels aren't even computed: a page with a photo of a toy on it (catalogue, building instructions,
  sticker book) would be called a toy.
- Craft capture: `showsObject` → no question; else `sheetOnly` as before, or `clearlyPicture` (flat ≥ 0.5 and > 2 × craft)
  → ask flat (`pictureLabels`), with or without an outline.
- On an empty table (`KindScores.emptyTable`, fix/round4-kind) shapes don't ask: no geometry, no `noPictureLabels`, only
  `objectLabels` (else reason `emptyTable`). Depth knows a whole table in the photo and nothing tall on it — judged on all
  of the table, also when the outline is only the sheet on it (then the verdict is `outlineDisagrees`, and `middle` is asked
  once more) — so the thing Vision lifts out is the table itself, or the sheet. Without depth nothing tells.
- The flat render (`flatRenderSkipsOutline(depth:thing:answer:)`, fix/round4-kind): where depth rejected the outline and
  has no sure verdict, geometry alone (`looksLikeAThing`: no labels, no table) or the editor's answer saying 勞作 keeps the
  preview off it. A label that drops the question doesn't bring the rejected outline back.
- Confidence stays 0.6: always a question, never a switch. Depth goes first (`needsImageCues`, `combine`) as before.
- Cost: one classification per capture, on the processor actor, after the first preview — before it only where the flat
  render waits for the cues anyway (depth rejected the outline and has no verdict: `renderDetection`). 60 ms median (p95
  90–110) on a CI Mac without a Neural Engine (the foreground mask it runs beside: 215–235 ms); on a phone probably
  10–40 ms, the first one of a launch more (model load) — not measured on a device yet: the scores card prints it
  ("labels craft 0.88 flat 0.03 · 21 ms · …").
- Scores card and capture.json: `KindScores.labels` (the best 15, plus the ones the decision uses) and
  `labelMilliseconds`; with the test tools on, `withAllCues` fills in labels and foreground also where the answer didn't
  need them.
- Public photos (`tools/kind_eval`: 683 drawings and papers, 945 made things; rules and thresholds chosen on one half, the
  other half looked at once they were fixed). Without labels → with labels, on that other half: drawings captured as 畫作
  asked 66 → 5 of 341 (19.4 % → 1.5 %), made things captured as 畫作 asked 147 → 430 of 475 (30.9 % → 90.5 %); drawings
  captured as 勞作 asked 81 → 277 of 341, made things captured as 勞作 asked 8 → 4 of 475. (Before the review's `craft < 0.2`
  in `showsPicture`, added after that half had been seen: two more made things asked, no drawing.) 174 drawings laid on
  real table surfaces by `compose.py`: none asked, before or after — but Vision found the sheet in 155, so labels had a say
  in 19 only. Still missed: mostly things Vision draws an outline around (never asked), plain wooden planks, piles of
  bricks, rag dolls and figures it takes for cloth or a real animal.

Cut-out: `ProcessingRecipe.usesDepthAssist` (`version >= 2`, every recipe made by 1.5; older recipes render exactly as
before; JSON without `version`, and `Artwork.recipe` when nothing readable is stored, count as 1 — `legacy(for:)`). Raised regions (> max(2.5 %, 5σ) over a table fitted on the 12 % border, opened, small holes filled, specks
< 0.15 % dropped; readings farther than 2 × the table in the photo's middle or past the plane's horizon are never
raised) are split into pieces where neighbouring disparities differ by > `DepthCutout.linkJump` 5 %
(`KindClassifier.linkedComponents`, `DepthCutout.pieces`); only pieces no farther than the subject's far side (10th
percentile of the raised readings under the mask) by more than `depthMargin` 8 % (`farLimit`), with ≥ `minOverlapShare`
25 % of their pixels on the mask grown by `reach` 1 % of the long edge, are added (union only; small holes refilled;
refused when it would add more than 3× the mask or cover > 70 %; fewer than `minSubjectReadings` 16 raised readings
under the mask → nothing is added); Vision's instance labels grow into the added pixels so
a completed part stays one part. Before the 12/9 third round a whole plain 4-connected region within 3 % of the mask was
added, which pasted in things standing behind the craft. No Vision mask and the colour method failed: the same pieces,
the largest plus any ≥ 15 % of it that doesn't stand further back than it (`reliefAlpha`), when believable.
Before the union, `trimBackground` (12/9 round 4, a MagSafe puck whose Vision mask also held the wall socket, plug,
cable, a lamp and part of the wall): the subject is the nearest raised piece not touching the photo's edge with
≥ 25 % on the mask (≥ 0.3 % of the map, ≥ 10 % of the biggest such piece); raised pieces on the mask that touch the
edge (or are plain-joined to something that does) and stand ≥ 8 % (disparity) behind its far side (10th percentile;
654c6d4 compared with its median, which removed craft pieces cut by the frame — review), or stand ≥ 20 % behind it, and mask readings of the far background / past the horizon are removed; parts of the mask glued
to them keep only non-background raised cells and what joins those more than one cell thick (an erosion by one cell
cuts a cable). No subject inside the photo, a subject whose 2-cell surroundings are ≥ 50 % raised (it sits on the
craft), or < 0.5 % of the mask to remove → unchanged.
`RaisedRegion` carries the map's `disparity`.
Cache keys with depth are `<id>|d|<maxEdge>`.

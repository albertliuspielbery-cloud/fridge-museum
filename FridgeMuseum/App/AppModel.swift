import Foundation
import Observation
import SwiftData
import UIKit

struct ToastMessage: Identifiable, Equatable {
    enum Style: Equatable {
        case info
        /// 已掛上冰箱！ — Bibi cheers, crayon headline, light haptic.
        case hung(count: Int)
        case problem
    }

    let id = UUID()
    var text: String
    var style: Style = .info
    /// Crayon headline for celebratory toasts (已掛上冰箱！).
    var headline: String?
    /// 1.6 冰冰動畫: the editor's preview of the artwork just kept / saved — it shrinks into Bibi in the banner.
    var flyImage: UIImage?
    /// 1.6 冰冰動畫: the museum just reached its 10th / 50th / 100th artwork (first time on this device, MuseumMilestones):
    /// Bibi waves with confetti in the banner.
    var milestone: Int?

    var isCelebration: Bool {
        if case .hung = style { return true }
        return false
    }
}

/// Why the paywall is up, and what to do once the parent unlocks (or restores).
struct PaywallRequest: Identifiable, Equatable {
    enum Action: Equatable {
        case keep
        case save
        /// Opened from Settings — nothing pending.
        case browse
    }

    let id = UUID()
    var kind: ArtworkKind
    var artworkID: UUID?
    var action: Action
}

/// App-wide state and the capture → edit → keep/save workflow. Lives on the main actor;
/// pixel work is delegated to `ImageProcessor` (an actor) with Sendable inputs/outputs only.
@MainActor
@Observable
final class AppModel {
    var captureKind: ArtworkKind = .flat
    var currentChildID: UUID?
    /// Artworks hung on the fridge during this visit (這次收的作品), oldest first.
    var sessionArtworkIDs: [UUID] = []
    var processingIDs: Set<UUID> = []
    var toast: ToastMessage?
    /// Where the home wants 已掛上冰箱！, from the top of the safe area: on the phone's freezer door (HomeView.bannerSpot).
    /// nil: the banner's usual place (an iPad, a scrolled home).
    var homeBannerTop: CGFloat?
    /// The paywall RootView presents. Setting one also tells 1.6 評分提示 (no rating prompt for the rest of this
    /// launch) — here, so every way the paywall opens (keep / save gate, Settings, iCloud row) is covered once.
    var paywall: PaywallRequest? {
        get { paywallRequest }
        set {
            if newValue != nil { reviewPrompt.notePaywall() }
            paywallRequest = newValue
        }
    }
    private var paywallRequest: PaywallRequest? = nil
    /// Navigation requests from places that don't own the NavigationStack (camera cover, paywall, demo seeding).
    var pendingRoute: Route?
    /// 主畫面小工具 (1.3.0): an artwork tapped in the widget (fridgemuseum://artwork/<uuid>, FridgeMuseumApp.onOpenURL);
    /// RootView opens it on top of the home screen. The widget's data is written by App/WidgetSnapshot.swift.
    var widgetArtworkID: UUID?
    var popToRoot = 0
    /// Bumped to open the camera from elsewhere (重拍 in the editor).
    var cameraRequest = 0

    let processor = ImageProcessor.shared
    /// 1.6 評分提示 (App/ReviewPrompt.swift). A property so tests can give an AppModel its own.
    @ObservationIgnored var reviewPrompt: ReviewPrompt = .shared
    let photos = PhotoLibrarySaver()
    let store = StoreBridge()
    /// iCloud sync (Full Version): how this launch's store was opened, status for Settings (App/CloudSync.swift).
    let sync = CloudSync()
    /// 家庭美術館 (1.3.0): which museum this launch opened, sharing and its sync (App/FamilySync.swift). It notices
    /// every save itself (ModelContext.didSave), so the save points below need no family hooks.
    let family = FamilySync()

    @ObservationIgnored private var toastTask: Task<Void, Never>?
    /// Background processing per artwork, so deleting (重拍, a replaced sample) can cancel it first.
    @ObservationIgnored private var processTasks: [UUID: Task<Void, Never>] = [:]
    /// Artworks whose full-size export is running right now (any caller), so nobody starts a second one.
    @ObservationIgnored private var renderingIDs: Set<UUID> = []
    /// Artworks open in an editor. While any editor is open, background exports wait (the editor renders its own
    /// previews; two heavy renders at once make the phone warm).
    @ObservationIgnored private var editingIDs: Set<UUID> = []
    /// Fresh captures about to open in the editor (claimed at ingest, before the editor appears).
    @ObservationIgnored private var claimedIDs: Set<UUID> = []
    /// Background exports held back while an editor was open; they run when the last editor closes.
    @ObservationIgnored private var deferredIDs: Set<UUID> = []
    /// Photos access was refused and we already explained it once (Settings button); later refusals only toast.
    var photosDeniedAlert = false
    /// Short explanation shown right before the first full-access (album) request.
    var photosPrimer: PhotosPrimer?

    struct PhotosPrimer: Identifiable, Equatable {
        let id = UUID()
        let artworkID: UUID
    }

    /// 全部存到照片 / a museum batch save in progress (the backup card shows it).
    struct SaveAllProgress: Equatable {
        var done: Int
        var total: Int
    }

    var saveAllProgress: SaveAllProgress?
    /// A save-all that stopped at the album explanation: continueSave carries on with these once it is answered.
    @ObservationIgnored private var saveAllResume: (ids: [UUID], addsToSession: Bool)?
    /// The last saveToPhotos failed for lack of Photos access (saveAll stops instead of rendering the rest for nothing).
    @ObservationIgnored private var lastSaveDenied = false
    /// One final (4096 px) export at a time, first come first served (saveToPhotos).
    let exportGate = ExportGate()

    /// When this launch started (備份提醒 never nags about artworks kept during the very first visit).
    let launchedAt = Date()
    /// 之後再說 on the backup card: hidden until this date.
    var backupSnoozedUntil: Date?

    /// 連拍: the camera is taking shots in a row without opening the editor (CameraScreen).
    @ObservationIgnored private(set) var isBursting = false
    /// 繼續 on the sticky note with several pending: after each 收進這次 / 存到手機 / 不要這張 the next one opens.
    @ObservationIgnored private(set) var isWalkingPending = false

    /// The artwork still exists in a context (not deleted by 重拍 / a replaced sample / the trash button).
    static func isAlive(_ artwork: Artwork) -> Bool {
        !artwork.isDeleted && artwork.modelContext != nil
    }

    enum Keys {
        static let captureKind = "captureKind"
        static let currentChild = "currentChildID"
        /// Per-child Photos album on save (needs full Photos access; falls back to Recents).
        static let useAlbums = "useAlbums"
        static let photosDeniedExplained = "photosDeniedExplained"
        /// 備份提醒「之後再說」: the date the card may show again.
        static let backupSnoozedUntil = "backupSnoozedUntil"
    }

    /// 1.6 冰冰動畫: where the museum milestones already celebrated are remembered (tests pass their own suite).
    private let milestoneDefaults: UserDefaults

    init(milestoneDefaults: UserDefaults = .standard) {
        self.milestoneDefaults = milestoneDefaults
        let defaults = UserDefaults.standard
        captureKind = ArtworkKind(rawValue: defaults.string(forKey: Keys.captureKind) ?? "") ?? .flat
        currentChildID = defaults.string(forKey: Keys.currentChild).flatMap(UUID.init(uuidString:))
        defaults.register(defaults: [Keys.useAlbums: true])
        backupSnoozedUntil = defaults.object(forKey: Keys.backupSnoozedUntil) as? Date
        // 1.6 評分提示: decided at launch, before the tutorial can mark itself done (ReviewPrompt.start).
        reviewPrompt.start()
        reviewPrompt.isAppBusy = { [weak self] in self?.holdsReviewPrompt ?? false }
        reviewPrompt.onRequest = { [weak self] in self?.showReviewTestNotice() }
    }

    /// 1.6 評分提示 waits while the camera's 連拍, stepping through captures, an editor, an import or a batch save has
    /// the phone, or a toast is up (it never covers 已掛上冰箱！). Sheets, the camera cover and the share sheet are seen
    /// by ReviewPrompt itself.
    var holdsReviewPrompt: Bool { isEditorBusy || isWalkingPending || saveAllProgress != nil || toast != nil }

    /// 1.6 評分提示: museum artworks — kept, not samples, not in 最近刪除 — or, if larger, how many this device has put
    /// in the museum (`deviceCount`: people upgrading from 1.5 count what they already have).
    static func reviewKeptTotal(context: ModelContext, deviceCount: Int) -> Int {
        max(museumCount(context: context), deviceCount)   // museumCount: the same count 1.6 冰冰動畫's milestones use
    }

    /// 1.6 評分提示: a keep or save of `artwork` just succeeded (nil: several captures, never samples). 看範例's photo
    /// is no moment; ReviewPrompt decides the rest.
    private func reviewMoment(after artwork: Artwork?, context: ModelContext) {
        let total = Self.reviewKeptTotal(context: context, deviceCount: reviewPrompt.keptCount)
        guard let trigger = ReviewPromptPolicy.keptTrigger(isSample: artwork?.isSample ?? false, total: total) else { return }
        reviewPrompt.moment(trigger)
    }

    /// 測試工具 on (TestFlight / Debug): TestFlight never shows Apple's prompt, so Bibi says where it would have come.
    private func showReviewTestNotice() {
        guard Diagnostics.isEnabled, !DemoMode.isActive else { return }
        show(String(localized: "（測試）這裡會請求評分"), seconds: 4)
    }

    /// Remembers the camera mode and selected child across launches.
    func persistPreferences() {
        guard !DemoMode.isActive else { return }
        UserDefaults.standard.set(captureKind.rawValue, forKey: Keys.captureKind)
        UserDefaults.standard.set(currentChildID?.uuidString, forKey: Keys.currentChild)
    }

    // MARK: Toast

    func show(_ text: String, style: ToastMessage.Style = .info, headline: String? = nil, seconds: Double = 2.6,
              flyImage: UIImage? = nil, milestone: Int? = nil) {
        if style == .problem { reviewPrompt.noteProblem() }
        toast = ToastMessage(text: text, style: style, headline: headline, flyImage: flyImage, milestone: milestone)
        toastTask?.cancel()
        toastTask = Task {
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled { toast = nil }
        }
    }

    // MARK: Intake

    /// Creates the artwork right away (the original is never lost) as *pending* — it joins the museum once the parent
    /// taps 收進這次 or 存到手機 — then processes it in the background.
    /// `opensEditor`: the caller opens this artwork in the editor next. Its full-size export then waits for the editor
    /// to close (EditView.commit renders it once) instead of running alongside the editor's previews.
    @discardableResult
    func ingest(_ data: Data, kind: ArtworkKind, child: Child?, capturedAt: Date, context: ModelContext,
                isSample: Bool = false, opensEditor: Bool = false) -> Artwork {
        let artwork = Artwork(kind: kind, child: child, capturedAt: capturedAt, originalImageData: data)
        artwork.isKept = false
        artwork.isSample = isSample
        context.insert(artwork)
        try? context.save()
        if !isSample && !DemoMode.isActive { kindCheckOwed.insert(artwork.id) }
        if opensEditor { claimEditor(artwork.id, context: context) }
        startProcessing(artwork, context: context)
        return artwork
    }

    /// 1.5 自動判斷畫作／勞作: captures and imports of this launch that have not had their check yet. It runs once, when
    /// the artwork first opens in the editor (where the kind it picks is on screen, with 改回, before anything is kept);
    /// never for 全部收進 straight from the sticky note, so it can never spend a craft trial unseen.
    @ObservationIgnored private var kindCheckOwed: Set<UUID> = []

    /// The editor opened this artwork: true (once) when its automatic kind check is still owed.
    func claimKindCheck(_ id: UUID) -> Bool {
        kindCheckOwed.remove(id) != nil
    }

    /// The editor closed before its automatic switch was ever on screen, and put the kind back: check again (and show
    /// it) the next time this capture opens in the editor.
    func rearmKindCheck(_ id: UUID) {
        kindCheckOwed.insert(id)
    }

    private func startProcessing(_ artwork: Artwork, context: ModelContext) {
        let id = artwork.id
        processTasks[id] = Task { [weak self] in
            await self?.autoProcess(artwork, context: context)
            self?.processTasks[id] = nil
        }
    }

    // MARK: Editor bookkeeping (one heavy render at a time)

    /// True while an editor is open (or about to open on a fresh capture), a library import is loading, or the
    /// camera is in 連拍. Background exports wait meanwhile and then run one at a time (runDeferred).
    var isEditorBusy: Bool { !editingIDs.isEmpty || !claimedIDs.isEmpty || importHolds > 0 || isBursting }

    /// 連拍 started: shots are ingested without the editor. Each still gets its paper corners found right away
    /// (autoProcess), but its export is held like an import's until the burst ends.
    func beginBurst() {
        isBursting = true
    }

    /// 連拍 ended (完成, the toggle turned off, or the camera closed): held exports run, one at a time.
    func endBurst(context: ModelContext) {
        guard isBursting else { return }
        isBursting = false
        runDeferred(context: context)
    }

    /// A library import is loading its photos (its first one opens in the editor afterwards).
    @ObservationIgnored private var importHolds = 0

    /// Holds background exports while a library import loads (it can take longer than the editor claim lasts).
    func beginImport() {
        importHolds += 1
    }

    /// The import finished loading. `opening`: the artwork it opens in the editor next, claimed like a fresh capture
    /// so the hold carries over until the editor appears.
    func endImport(opening id: UUID?, context: ModelContext) {
        if let id { claimEditor(id, context: context) }
        importHolds = max(0, importHolds - 1)
        runDeferred(context: context)
    }

    /// Marks a fresh capture as "the editor is about to open it". Released by `beginEditing`, or after a few seconds
    /// if the editor never shows up, so background exports are never held back forever.
    private func claimEditor(_ id: UUID, context: ModelContext) {
        claimedIDs.insert(id)
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(6))
            guard let self, self.claimedIDs.remove(id) != nil else { return }
            self.runDeferred(context: context)
        }
    }

    /// The editor appeared for this artwork.
    func beginEditing(_ id: UUID) {
        claimedIDs.remove(id)
        editingIDs.insert(id)
    }

    /// The editor closed. Its own artwork is rendered by EditView.commit; other held-back exports run now.
    func endEditing(_ id: UUID, context: ModelContext) {
        editingIDs.remove(id)
        claimedIDs.remove(id)
        // A render owed from an earlier step (renderLater) stays queued: this editor only renders if it was edited.
        if !staleIDs.contains(id) { deferredIDs.remove(id) }
        runDeferred(context: context)
    }

    /// Edited while stepping through pending captures (or turned with 轉向); their full-size render waits in the
    /// queue (renderLater). Observed: the museum shows its spinner for these (isQueuedForRender).
    private var staleIDs: Set<UUID> = []

    /// A re-render is owed and waiting in the queue (the museum shows the tile's spinner, so 轉向 isn't tapped twice).
    func isQueuedForRender(_ id: UUID) -> Bool { staleIDs.contains(id) }

    /// Stepping through pending captures (繼續): the closed editor's full-size render waits in the queue — it runs
    /// once no editor is open — instead of alongside the next editor's previews. `stale`: the recipe was edited, so
    /// it renders even if an (outdated) render exists. Until then the fridge shows its spinner / old thumbnail.
    func renderLater(_ artwork: Artwork, context: ModelContext, stale: Bool) {
        guard Self.isAlive(artwork) else { return }
        if stale {
            staleIDs.insert(artwork.id)
            // Persisted too: if iOS closes the app before the queue gets to it, the next launch (processUnfinished)
            // sees an unfinished artwork that has a render — i.e. an outdated one — and re-renders it.
            artwork.processingState = .pending
            try? context.save()
        }
        guard stale || needsRender(artwork) else { return }
        deferredIDs.insert(artwork.id)
        runDeferred(context: context)
    }

    /// The artwork has no full-size render yet and nothing is producing one.
    func needsRender(_ artwork: Artwork) -> Bool {
        Self.isAlive(artwork) && artwork.renderedImageData == nil
            && !processingIDs.contains(artwork.id) && !renderingIDs.contains(artwork.id)
    }

    /// A drain of held-back exports is running (runDeferred).
    @ObservationIgnored private var isDrainingDeferred = false

    /// Runs the held-back exports one at a time, oldest capture first (a burst can leave dozens), and pauses again —
    /// the rest stay held — as soon as an editor opens or a burst / import starts.
    private func runDeferred(context: ModelContext) {
        guard !isEditorBusy, !deferredIDs.isEmpty, !isDrainingDeferred else { return }
        isDrainingDeferred = true
        Task { [weak self] in
            await self?.drainDeferred(context: context)
        }
    }

    private func drainDeferred(context: ModelContext) async {
        defer { isDrainingDeferred = false }
        while !isEditorBusy, let artwork = nextDeferred(context: context) {
            let id = artwork.id
            deferredIDs.remove(id)
            let due = staleIDs.contains(id)
                ? Self.isAlive(artwork) && !processingIDs.contains(id) && !renderingIDs.contains(id)
                : needsRender(artwork)
            guard processTasks[id] == nil, due else { continue }
            startProcessing(artwork, context: context)
            if let task = processTasks[id] { await task.value }
        }
    }

    /// The oldest held-back artwork that still exists (ids of deleted ones are dropped).
    private func nextDeferred(context: ModelContext) -> Artwork? {
        var alive: [Artwork] = []
        for id in deferredIDs {
            if let artwork = fetchArtwork(id, context: context), Self.isAlive(artwork) {
                alive.append(artwork)
            } else {
                deferredIDs.remove(id)
            }
        }
        return alive.min { $0.createdAt < $1.createdAt }
    }

    private func fetchArtwork(_ id: UUID, context: ModelContext) -> Artwork? {
        try? context.fetch(FetchDescriptor<Artwork>(predicate: #Predicate { $0.id == id })).first
    }

    /// At launch: artworks whose processing never finished (app closed mid-render, or while an editor was open).
    func processUnfinished(context: ModelContext) {
        guard !DemoMode.isActive else { return }
        purgeTrash(context: context)
        backfillAutoTags(context: context)
        queueUnfinished(context: context, syncedOnly: false)
        Task { [weak self] in await self?.backfillFingerprints(context: context) }
    }

    /// Queues unfinished artworks for rendering. `syncedOnly`: just the ones that came from another device (after an
    /// iCloud import, mid-session) — this device's own unfinished work is only picked up at launch.
    private func queueUnfinished(context: ModelContext, syncedOnly: Bool) {
        let done = ProcessingState.done.rawValue
        let failed = ProcessingState.failed.rawValue
        let descriptor = FetchDescriptor<Artwork>(predicate: #Predicate { $0.processingStateRaw != done && $0.processingStateRaw != failed })
        let device = DeviceIdentity.storedID
        let now = Date()
        // Through the same queue as held exports (oldest first, one at a time, paused while an editor is open): a
        // burst cut short by the app closing can leave dozens, and starting them all at once heats the phone.
        // Corners are found in the queue too, right before each export.
        // Unfinished but already rendered = the recipe changed after that render (edited while stepping through
        // pending captures — renderLater — or the app closed mid-render): re-render it from the current recipe.
        // Synced from another device (iCloud): rendered there, so it is only rendered here when it is still
        // unfinished well after its last edit; another device's capture still being edited there is left alone, and
        // one whose render already failed here this launch waits for the next launch (LaunchRender).
        for artwork in (try? context.fetch(descriptor)) ?? [] where processTasks[artwork.id] == nil && Self.isAlive(artwork) {
            let id = artwork.id
            guard !processingIDs.contains(id), !renderingIDs.contains(id) else { continue }
            let isLocal = SyncOrigin.isLocal(artwork.originDeviceID, device: device)
            if syncedOnly && isLocal { continue }
            if foreignRenderFailures.contains(id) { continue }
            let owns = SyncOrigin.ownsPending(origin: artwork.originDeviceID, createdAt: artwork.createdAt, device: device, now: now)
            switch LaunchRender.action(isLocal: isLocal, ownsPending: owns, isKept: artwork.isKept,
                                       hasRender: artwork.renderedImageData != nil,
                                       age: now.timeIntervalSince(artwork.modifiedAt ?? artwork.createdAt)) {
            case .skip:
                continue
            case .render:
                deferredIDs.insert(id)
            case .rerender:
                staleIDs.insert(id)
                deferredIDs.insert(id)
            }
        }
        runDeferred(context: context)
    }

    /// Another device's artworks whose render failed on this device during this launch (not retried until the next).
    @ObservationIgnored private var foreignRenderFailures: Set<UUID> = []

    /// Artworks being edited, processed or rendered right now (iCloud duplicate merging leaves them alone).
    private var busyArtworkIDs: Set<UUID> {
        editingIDs.union(claimedIDs).union(processingIDs).union(renderingIDs).union(processTasks.keys)
    }

    /// iCloud housekeeping, after the store opens and after each import: merges copies of the same artwork / child
    /// that arrived from several devices, and renders synced artworks that came without a working copy.
    /// Returns false when it should run later (an editor, burst, import or batch save has the phone).
    @discardableResult
    func runSyncMaintenance(context: ModelContext) -> Bool {
        guard sync.isActive, !DemoMode.isActive else { return true }
        guard !isEditorBusy, saveAllProgress == nil, !isWalkingPending else { return false }
        let report = SyncDedupe.run(context: context, skipping: busyArtworkIDs)
        if let current = currentChildID, let merged = report.childRemap[current] { setCaptureChild(merged) }
        // Merged copies whose render no longer matches their recipe: render here, whatever device they came from.
        let device = DeviceIdentity.storedID, now = Date()
        for id in report.needsRender {
            guard let artwork = fetchArtwork(id, context: context), Self.isAlive(artwork),
                  !processingIDs.contains(id), !renderingIDs.contains(id), processTasks[id] == nil,
                  !foreignRenderFailures.contains(id) else { continue }
            // Another device's artwork: the same grace as at launch (that device is probably rendering it); the
            // queue picks it up at a later run once the grace has passed.
            if !SyncOrigin.isLocal(artwork.originDeviceID, device: device), !artwork.isOwnPending,
               now.timeIntervalSince(artwork.modifiedAt ?? artwork.createdAt) <= LaunchRender.foreignGrace { continue }
            if artwork.renderedImageData != nil { staleIDs.insert(id) }
            deferredIDs.insert(id)
        }
        queueUnfinished(context: context, syncedOnly: true)   // also starts the queue
        return true
    }

    /// Opens one of the bundled sample photos (看範例) in the editor. Samples never count toward the quota.
    func openSample(_ kind: ArtworkKind, context: ModelContext) -> Artwork? {
        guard let url = Bundle.main.url(forResource: kind == .flat ? "sample-flat" : "sample-craft", withExtension: "jpg"),
              let data = try? Data(contentsOf: url) else { return nil }
        let existing = try? context.fetch(FetchDescriptor<Artwork>(predicate: #Predicate { $0.isSample && !$0.isKept }))
        // Only this device's own sample: another device's (synced through iCloud) may be open in its editor.
        let device = DeviceIdentity.storedID
        for old in existing ?? [] where old.kind == kind && SyncOrigin.isLocal(old.originDeviceID, device: device) {
            delete(old, context: context)
        }
        let a = ingest(data, kind: kind, child: nil, capturedAt: Date(), context: context, isSample: true, opensEditor: true)
        a.title = kind == .flat ? String(localized: "氣球派對") : String(localized: "國旗勞作")
        return a
    }

    /// Finds the paper corners (cheap), then exports the full-size render — unless an editor is open: then the export
    /// waits (the editor's own artwork is rendered once by EditView.commit when it closes; others run after that).
    func autoProcess(_ artwork: Artwork, context: ModelContext) async {
        guard Self.isAlive(artwork), let data = artwork.originalImageData else { return }
        let id = artwork.id
        let startVersion = artwork.renderVersion
        processingIDs.insert(id)
        defer { processingIDs.remove(id) }
        if artwork.recipe.kind == .flat && artwork.recipe.corners == nil {
            let corners = await processor.detectCorners(id: id, originalData: data)
            guard !Task.isCancelled, Self.isAlive(artwork) else { return }
            // Re-read: the editor may have written its recipe while the corners were being found.
            var recipe = artwork.recipe
            if recipe.kind == .flat && recipe.corners == nil {
                recipe.corners = corners
                artwork.recipe = recipe
            }
        }
        // The editor already rendered it (or is rendering it): nothing left to do.
        if renderingIDs.contains(id) || artwork.renderVersion != startVersion { return }
        if isEditorBusy {
            deferredIDs.insert(id)
            try? context.save()
            return
        }
        // The one-time upright check runs inside rerender, right before the export reads the recipe.
        artwork.processingState = .processing
        await rerender(artwork, context: context, yieldsToEditor: true)
    }

    /// The one-time upright check (ProcessingRecipe.autoTurns) is still owed: a flat capture that has never been
    /// rendered. Artworks from before 1.2.0 (all rendered) and samples are left as they are.
    /// iCloud: an artwork synced from another device is that device's to check (its recipe, with the turn, arrives
    /// with its render); only this device's own captures — or another device's capture abandoned here
    /// (`isOwnPending`) — are checked here.
    static func owesOrientationCheck(_ artwork: Artwork) -> Bool {
        artwork.recipe.kind == .flat && artwork.recipe.autoTurns == nil && artwork.renderedImageData == nil
            && !artwork.isSample && !DemoMode.isActive
            && (SyncOrigin.isLocal(artwork.originDeviceID, device: DeviceIdentity.storedID) || artwork.isOwnPending)
    }

    /// Pays the owed one-time upright check before a render reads the recipe — every path that stores a render
    /// (background export, editor commit, 收進 / 存到手機 before the editor's check landed, saves from the museum)
    /// goes through rerender or finalJPEG, so no artwork gets a render without it. The estimate is cached per
    /// artwork, so this is free when the editor already ran it.
    func settleOrientation(_ artwork: Artwork) async {
        guard Self.owesOrientationCheck(artwork), let data = artwork.originalImageData else { return }
        let estimate = await processor.estimateOrientation(id: artwork.id, originalData: data, corners: artwork.recipe.corners)
        guard Self.isAlive(artwork), Self.owesOrientationCheck(artwork) else { return }
        artwork.recipe = artwork.recipe.applyingAutoOrientation(estimate)
    }

    /// Full-resolution render from the original + recipe; stores rendered JPEG + thumbnail.
    /// `yieldsToEditor`: a background export (autoProcess) — if an editor opened while the upright check waited on
    /// Vision, go back to the queue instead of running the export under the editor's first preview (the check's
    /// result is cached, so the retry costs nothing extra).
    func rerender(_ artwork: Artwork, context: ModelContext, yieldsToEditor: Bool = false) async {
        guard Self.isAlive(artwork), let data = artwork.originalImageData else { return }
        let id = artwork.id
        renderingIDs.insert(id)
        // Declared before the removal below, so it runs after it: a renderLater(stale:) that arrived while this render
        // ran (e.g. 轉向 during an editor commit or a background export) was skipped by the drain as busy — queue it
        // again now that the artwork is free, instead of losing it until the next launch.
        defer {
            if staleIDs.contains(id), Self.isAlive(artwork) {
                deferredIDs.insert(id)
                runDeferred(context: context)
            }
        }
        defer { renderingIDs.remove(id) }
        await settleOrientation(artwork)
        guard Self.isAlive(artwork) else { return }
        if yieldsToEditor && isEditorBusy {
            artwork.processingState = .pending
            deferredIDs.insert(id)
            try? context.save()
            return
        }
        let recipe = artwork.recipe
        // This render uses the current recipe, so a render owed by renderLater is paid.
        staleIDs.remove(id)
        do {
            let out = try await processor.export(id: id, originalData: data, recipe: recipe)
            let thumbnail = out.thumbnailData
            let fingerprint = await Task.detached(priority: .utility) {
                ArtFingerprint.make(fromImageData: thumbnail)?.encoded
            }.value
            // The artwork may have been deleted (重拍, or on another device via iCloud) while the render ran: never
            // write to a deleted model.
            guard !Task.isCancelled, Self.isAlive(artwork), fetchArtwork(id, context: context) != nil else { return }
            artwork.renderedImageData = out.imageData
            artwork.thumbnailData = out.thumbnailData
            artwork.fingerprintData = fingerprint
            artwork.refreshAutoTags()  // 自動標籤 (colours) follow the fingerprint
            artwork.pixelWidth = out.pixelWidth
            artwork.pixelHeight = out.pixelHeight
            artwork.renderVersion += 1
            // Edited while this render ran: the result is already out of date, so keep it owed (.pending) in case
            // the app is closed before the queued re-render runs.
            artwork.processingState = artwork.recipe == recipe ? .done : .pending
        } catch {
            guard Self.isAlive(artwork) else { return }
            if SyncOrigin.isLocal(artwork.originDeviceID, device: DeviceIdentity.storedID) || artwork.isOwnPending {
                artwork.processingState = .failed
            } else {
                // Another device's artwork (iCloud): a failure here (memory pressure…) must not sync as .failed — that
                // would stop every device from ever re-rendering it. It stays unfinished; this device just doesn't
                // retry it again during this launch.
                foreignRenderFailures.insert(id)
                if artwork.processingState != .pending { artwork.processingState = .pending }
            }
        }
        try? context.save()
    }

    // MARK: Keep (收進這次) — quota-gated at keep/save time, never mid-edit.

    /// Hangs the artwork on the fridge. Returns false when the paywall was shown instead.
    /// `kind`: the kind on screen (the editor's switch, possibly set by the automatic check) when the editor has not
    /// written it back yet — the free quota counts that one. nil = the stored kind.
    /// `preview`: the editor's picture of it, which shrinks into Bibi in the banner (1.6 冰冰動畫; looks only).
    @discardableResult
    func keep(_ artwork: Artwork, kind: ArtworkKind? = nil, context: ModelContext, preview: UIImage? = nil) -> Bool {
        let kind = kind ?? artwork.kind
        guard admit(artwork, kind: kind, action: .keep) else { return false }
        let milestone = markKept(artwork, kind: kind, context: context)
        let count = sessionArtworkIDs.count
        let left = isWalkingPending ? pendingArtworks(context: context).count : 0
        let text = left > 0 ? String(localized: "還有 \(left) 張，接著看下一張。")
            : count > 1 ? String(localized: "這是第 \(count) 張，按快門拍下一張。") : String(localized: "按快門，再拍下一張。")
        show(text, style: .hung(count: count), headline: String(localized: "已掛上冰箱！"), seconds: 3.2,
             flyImage: preview, milestone: milestone)
        reviewMoment(after: artwork, context: context)
        return true
    }

    /// Quota check shared by keep + save. Already-kept artworks and samples pass freely (idempotent per artwork).
    /// `kind`: the kind that counts (default: the stored one).
    private func admit(_ artwork: Artwork, kind: ArtworkKind? = nil, action: PaywallRequest.Action) -> Bool {
        if artwork.isSample || artwork.isKept { return true }
        let kind = kind ?? artwork.kind
        if store.canKeep(kind: kind, artworkID: artwork.id, isSample: artwork.isSample) { return true }
        paywall = PaywallRequest(kind: kind, artworkID: artwork.id, action: action)
        return false
    }

    /// `addToSession: false` — 全部存到照片 on old museum artworks doesn't put them on 這次收的作品.
    /// `kind`: the kind the quota counts (default: the stored one).
    /// Returns the museum milestone (10 / 50 / 100) this keep reached for the first time on this device, if any
    /// (1.6 冰冰動畫, MuseumMilestones) — only for the banner; nothing else depends on it.
    @discardableResult
    private func markKept(_ artwork: Artwork, kind: ArtworkKind? = nil, context: ModelContext,
                          addToSession: Bool = true) -> Int? {
        var milestone: Int?
        if !artwork.isKept, !artwork.isSample {
            store.recordKeep(kind: kind ?? artwork.kind, artworkID: artwork.id)
            reviewPrompt.noteNewKeep()
            if artwork.deletedAt == nil {
                // Counted before this one joins (it isn't kept yet), so the museum grows by exactly one.
                let before = Self.museumCount(context: context)
                milestone = MuseumMilestones.record(before: before, after: before + 1, defaults: milestoneDefaults,
                                                    demo: DemoMode.isActive)
            }
        }
        if !artwork.isKept {
            artwork.isKept = true
            artwork.keptAt = Date()
            artwork.touch()
        }
        if addToSession, !sessionArtworkIDs.contains(artwork.id) { sessionArtworkIDs.append(artwork.id) }
        try? context.save()
        return milestone
    }

    /// Artworks in the museum: kept, not samples, not in 最近刪除 (what 美術館 shows and the milestones count).
    static func museumCount(context: ModelContext) -> Int {
        (try? context.fetchCount(FetchDescriptor<Artwork>(predicate: #Predicate {
            $0.isKept && !$0.isSample && $0.deletedAt == nil
        }))) ?? 0
    }

    /// Called by the paywall after a successful unlock/restore: finish what the parent was doing.
    func resumeAfterUnlock(_ request: PaywallRequest, context: ModelContext) {
        guard let id = request.artworkID,
              let artwork = try? context.fetch(FetchDescriptor<Artwork>(predicate: #Predicate { $0.id == id })).first else { return }
        switch request.action {
        case .keep:
            if keep(artwork, context: context) { popToRoot += 1 }
        case .save:
            Task {
                if await saveToPhotos(artwork, context: context) { popToRoot += 1 }
            }
        case .browse:
            break
        }
    }

    // MARK: Save / share

    /// The parent answered the album explanation: `albums` = 建立相簿 (ask iOS for full access) or 只存到照片.
    func continueSave(after primer: PhotosPrimer, albums: Bool, context: ModelContext) {
        photosPrimer = nil
        if !albums { UserDefaults.standard.set(false, forKey: Keys.useAlbums) }
        let id = primer.artworkID
        let resume = saveAllResume
        saveAllResume = nil
        // A 全部存到照片 was waiting on this answer: carry on with this artwork and the rest.
        if let resume, resume.ids.first == id {
            let rest = resume.ids.compactMap { fetchArtwork($0, context: context) }
            Task { await saveAll(rest, context: context, primed: true, addsToSession: resume.addsToSession) }
            return
        }
        guard let artwork = try? context.fetch(FetchDescriptor<Artwork>(predicate: #Predicate { $0.id == id })).first else { return }
        let wasPending = !artwork.isKept
        Task {
            if await saveToPhotos(artwork, context: context, primed: true), wasPending { popToRoot += 1 }
        }
    }

    /// The exported JPEG including the optional caption band.
    /// Rendered fresh at the final export size (up to 4096 px, see ImageProcessor.finalExportMaxEdge); falls back to
    /// the stored 2400 px render if that fails (e.g. memory pressure).
    func finalJPEG(for artwork: Artwork, context: ModelContext) async -> Data? {
        guard Self.isAlive(artwork) else { return nil }
        let id = artwork.id
        // A fresh capture saved straight from the editor has no working copy yet: keep a downscaled copy of this
        // export instead of running a second (2400 px) render. Marked as rendering so nobody starts one meanwhile.
        let storeCopy = needsRender(artwork)
        if storeCopy { renderingIDs.insert(id) }
        defer { if storeCopy { renderingIDs.remove(id) } }
        var jpeg: Data?
        await settleOrientation(artwork)
        if Self.isAlive(artwork), let data = artwork.originalImageData {
            let recipe = artwork.recipe
            jpeg = try? await processor.export(id: id, originalData: data, recipe: recipe,
                                               maxEdge: ImageProcessor.finalExportMaxEdge(for: recipe.kind)).imageData
            if storeCopy, let raw = jpeg {
                let copy = await Task.detached(priority: .userInitiated) {
                    StoredRenderCopy.make(fromFinalJPEG: raw)
                }.value
                // Only if nothing changed meanwhile (deleted, re-rendered, or the recipe edited).
                if let copy, Self.isAlive(artwork), artwork.renderedImageData == nil, artwork.recipe == recipe {
                    artwork.renderedImageData = copy.imageData
                    artwork.thumbnailData = copy.thumbnailData
                    artwork.fingerprintData = copy.fingerprintData
                    artwork.refreshAutoTags()  // 自動標籤 (colours) follow the fingerprint
                    artwork.pixelWidth = copy.pixelWidth
                    artwork.pixelHeight = copy.pixelHeight
                    artwork.renderVersion += 1
                    artwork.processingState = .done
                    try? context.save()
                }
            }
        }
        // The copy couldn't be stored (rare): render the working copy now rather than leave it until next launch.
        if storeCopy, jpeg != nil, Self.isAlive(artwork), artwork.renderedImageData == nil {
            renderingIDs.remove(id)
            await rerender(artwork, context: context)
        }
        if jpeg == nil {
            if artwork.renderedImageData == nil || artwork.processingState != .done {
                await rerender(artwork, context: context)
            }
            jpeg = artwork.renderedImageData
        }
        guard Self.isAlive(artwork), let jpeg else { return nil }
        guard artwork.recipe.caption else { return jpeg }
        let bg = captionBackground(artwork.recipe)
        return CaptionComposer.composeJPEG(jpeg, title: captionTitle(artwork), detail: captionDetail(artwork), background: bg) ?? jpeg
    }

    func captionBackground(_ r: ProcessingRecipe) -> RGBColor {
        r.kind == .craft && r.background != .gradient ? r.background.color : RGBColor(r: 1, g: 1, b: 1)
    }

    func captionTitle(_ a: Artwork) -> String {
        if !a.title.isEmpty { return a.title }
        return a.child?.name.isEmpty == false ? (a.child?.name ?? "") : String(localized: "我的作品")
    }

    func captionDetail(_ a: Artwork) -> String {
        var parts: [String] = []
        if !a.title.isEmpty, let n = a.child?.name, !n.isEmpty { parts.append(n) }
        if let age = a.ageAtCreation { parts.append(age.localizedLabel) }
        parts.append(AppLanguage.placardDate(a.capturedAt))
        return parts.joined(separator: " · ")
    }

    /// Saves to Photos (per-child album when full access is granted). Counts as keeping the artwork.
    /// The final export goes through `exportGate`, so two 4096 px exports never run at once; a single save that comes
    /// in during 全部存到照片 runs right after the batch's current item.
    /// `preview`: the editor's picture of a capture being saved (and so kept) — it shrinks into Bibi in the banner.
    func saveToPhotos(_ artwork: Artwork, context: ModelContext, quiet: Bool = false, primed: Bool = false,
                      addsToSession: Bool = true, preview: UIImage? = nil) async -> Bool {
        lastSaveDenied = false
        guard admit(artwork, action: .save) else { return false }
        // First album save: explain why full Photos access is useful before iOS asks (PhotosPrimerAlert).
        if !primed, UserDefaults.standard.bool(forKey: Keys.useAlbums), PhotoLibrarySaver.needsAlbumPrimer {
            photosPrimer = PhotosPrimer(artworkID: artwork.id)
            return false
        }
        await exportGate.enter()
        var rendered: Data?
        if Self.isAlive(artwork) { rendered = await finalJPEG(for: artwork, context: context) }
        exportGate.leave()
        guard Self.isAlive(artwork) else { return false }
        guard let jpeg = rendered else {
            if !quiet { show(String(localized: "處理失敗，請重試"), style: .problem) }
            return false
        }
        let useAlbums = UserDefaults.standard.bool(forKey: Keys.useAlbums)
        let album = useAlbums ? (artwork.child?.albumTitle ?? String(localized: "冰箱美術館")) : nil
        do {
            let outcome = try await photos.save(jpeg: jpeg, albumTitle: album, creationDate: artwork.capturedAt)
            artwork.lastSavedToPhotosAt = Date()
            let milestone = markKept(artwork, context: context, addToSession: addsToSession)
            if !quiet {
                let albumName = album ?? ""
                let detail = outcome.savedToAlbum && !albumName.isEmpty
                    ? String(localized: "已存到相簿「\(albumName)」，也掛上冰箱了。")
                    : String(localized: "已存到照片，也掛上冰箱了。")
                show(detail, style: .hung(count: sessionArtworkIDs.count), headline: String(localized: "已存到手機！"), seconds: 3.2,
                     flyImage: preview, milestone: milestone)
                reviewMoment(after: artwork, context: context)
            }
            return true
        } catch PhotoSaveError.denied {
            lastSaveDenied = true
            if UserDefaults.standard.bool(forKey: Keys.photosDeniedExplained) {
                show(String(localized: "沒有照片權限，請到「設定 › 冰箱美術館」開啟"), style: .problem, seconds: 4)
            } else {
                UserDefaults.standard.set(true, forKey: Keys.photosDeniedExplained)
                photosDeniedAlert = true
                reviewPrompt.noteProblem()
            }
            return false
        } catch {
            if !quiet { show(String(localized: "儲存失敗"), style: .problem) }
            return false
        }
    }

    /// Saves several artworks, one at a time; stops at the first one the free quota blocks (the paywall shows once)
    /// or when Photos access is missing. If the album explanation comes up, the rest continue once it's answered
    /// (continueSave). `primed`: the explanation was already answered. Progress is in `saveAllProgress`.
    func saveAll(_ artworks: [Artwork], context: ModelContext, primed: Bool = false, addsToSession: Bool = true) async {
        guard saveAllProgress == nil else { return }
        saveAllResume = nil
        let list = artworks.filter { Self.isAlive($0) }
        guard !list.isEmpty else { return }
        saveAllProgress = SaveAllProgress(done: 0, total: list.count)
        var ok = 0
        for (index, a) in list.enumerated() {
            // An open editor (or a burst / import) has the phone: the next 4096 px export waits until it's done.
            while isEditorBusy && !Task.isCancelled { try? await Task.sleep(for: .milliseconds(400)) }
            if Task.isCancelled { break }
            guard Self.isAlive(a) else { continue }
            if await saveToPhotos(a, context: context, quiet: true, primed: primed, addsToSession: addsToSession) {
                ok += 1
                saveAllProgress = SaveAllProgress(done: ok, total: list.count)
            } else if photosPrimer != nil {
                saveAllResume = (ids: list[index...].map(\.id), addsToSession: addsToSession)
                break
            } else if paywall != nil || photosDeniedAlert || lastSaveDenied {
                break
            }
        }
        saveAllProgress = nil
        if ok > 0 { show(String(localized: "已存 \(ok) 張到照片")) }
        // 1.6 評分提示: every one of them made it — a happy moment. One that didn't (an error, Photos access, the
        // paywall) is a problem; waiting on the album explanation isn't (continueSave carries on).
        if ok == list.count, let real = list.first(where: { !$0.isSample }) {
            reviewMoment(after: real, context: context)
        } else if ok < list.count && saveAllResume == nil {
            reviewPrompt.noteProblem()
        }
    }

    // MARK: 備份提醒 (artworks only in the app)

    /// Museum artworks never saved to Photos, oldest first.
    func unsavedMuseumArtworks(context: ModelContext) -> [Artwork] {
        let kept = (try? context.fetch(FetchDescriptor<Artwork>(predicate: #Predicate { $0.isKept && !$0.isSample && $0.deletedAt == nil }))) ?? []
        return kept.filter { Self.isAlive($0) && BackupReminder.needsBackup($0) }
            .sorted { ($0.keptAt ?? $0.createdAt) < ($1.keptAt ?? $1.createdAt) }
    }

    /// 全部存到照片 (home backup card, Settings): every museum artwork not yet in Photos, through the usual save path
    /// (album explanation, Photos access). They stay off 這次收的作品.
    func backUpAll(context: ModelContext) async {
        let list = unsavedMuseumArtworks(context: context)
        guard !list.isEmpty else { return }
        await saveAll(list, context: context, addsToSession: false)
    }

    /// 之後再說: hides the backup card for two weeks.
    func snoozeBackupReminder(now: Date = Date()) {
        let until = BackupReminder.snoozeEnd(from: now)
        backupSnoozedUntil = until
        guard !DemoMode.isActive else { return }
        UserDefaults.standard.set(until, forKey: Keys.backupSnoozedUntil)
    }

    // MARK: 繼續 — step through pending captures (e.g. after 連拍)

    /// The capture 繼續 opens: the oldest pending one (a burst is gone through in the order it was shot). With more
    /// than one pending, each 收進這次 / 存到手機 / 不要這張 in the editor moves on to the next (continuePendingWalk).
    func startPendingWalk(context: ModelContext) -> UUID? {
        let pending = pendingArtworks(context: context)
        let first = Self.nextPending(in: pending, excluding: nil)
        isWalkingPending = pending.count > 1
        return first?.id
    }

    /// The oldest pending capture other than `excluding`.
    static func nextPending(in pending: [Artwork], excluding id: UUID?) -> Artwork? {
        pending.filter { $0.id != id && !$0.isKept && !$0.isSample }.min { $0.createdAt < $1.createdAt }
    }

    /// The editor for `id` closed after keeping, saving or discarding it: open the next pending capture (claimed
    /// before the editor closes, so held exports don't start in between). Returns false when the walk is over.
    @discardableResult
    func continuePendingWalk(after id: UUID, context: ModelContext) -> Bool {
        guard isWalkingPending else { return false }
        guard let next = Self.nextPending(in: pendingArtworks(context: context), excluding: id) else {
            isWalkingPending = false
            return false
        }
        claimEditor(next.id, context: context)
        pendingRoute = .edit(next.id)
        return true
    }

    /// The editor closed some other way (back, 重拍, the paywall's pop): stop stepping.
    func endPendingWalk() {
        isWalkingPending = false
    }

    /// `save: false` lets a batch delete (美術館「選取」) save once at the end.
    /// 最近刪除 (1.4.0): a museum artwork goes to Recently Deleted for 30 days; a pending capture, a sample or an
    /// artwork already in Recently Deleted is deleted for good.
    func delete(_ artwork: Artwork, context: ModelContext, save: Bool = true) {
        // Already in 最近刪除 (e.g. a stale widget link, or trashed on another device while open): deleting it for
        // good only happens from 最近刪除 itself (deleteForever).
        if artwork.isTrashed { return }
        if artwork.isInMuseum {
            moveToTrash(artwork, context: context, save: save)
        } else {
            deleteForever(artwork, context: context, save: save)
        }
    }

    func moveToTrash(_ artwork: Artwork, context: ModelContext, save: Bool = true) {
        sessionArtworkIDs.removeAll { $0 == artwork.id }
        artwork.deletedAt = Date()
        artwork.touch()
        if save { try? context.save() }
    }

    /// 復原: back on the wall, where it was.
    func restore(_ artworks: [Artwork], context: ModelContext) {
        for artwork in artworks where Self.isAlive(artwork) && artwork.deletedAt != nil {
            artwork.deletedAt = nil
            artwork.touch()
        }
        try? context.save()
    }

    /// At launch: empties what has been in 最近刪除 for 30 days.
    func purgeTrash(context: ModelContext, now: Date = Date()) {
        let all = (try? context.fetch(FetchDescriptor<Artwork>(predicate: #Predicate { $0.deletedAt != nil }))) ?? []
        let expired = all.filter { TrashPolicy.isExpired(deletedAt: $0.deletedAt, now: now) }
        for artwork in expired { deleteForever(artwork, context: context, save: false) }
        if !expired.isEmpty { try? context.save() }
    }

    /// 自動標籤 (1.4.0): artworks fingerprinted by an older build get their colour tags (cheap: reads the < 1 KB
    /// fingerprint, writes only when the tags change).
    func backfillAutoTags(context: ModelContext) {
        let all = (try? context.fetch(FetchDescriptor<Artwork>(predicate: #Predicate { !$0.isSample && $0.fingerprintData != nil }))) ?? []
        var changed = false
        for artwork in all where artwork.autoTags.isEmpty {
            artwork.refreshAutoTags()
            if !artwork.autoTags.isEmpty { changed = true }
        }
        if changed { try? context.save() }
    }

    func deleteForever(_ artwork: Artwork, context: ModelContext, save: Bool = true) {
        let id = artwork.id
        kindCheckOwed.remove(id)
        processTasks.removeValue(forKey: id)?.cancel()
        deferredIDs.remove(id)
        staleIDs.remove(id)
        sessionArtworkIDs.removeAll { $0 == id }
        context.delete(artwork)
        if save { try? context.save() }
        Task { await processor.evict(id: id) }
    }

    /// Captures that were never kept (the home sticky note). Samples are left alone, and so are another device's
    /// captures arriving through iCloud (`Artwork.isOwnPending`): 全部不要 / 全部收進 / 繼續 only touch this device's.
    func pendingArtworks(context: ModelContext) -> [Artwork] {
        let all = (try? context.fetch(FetchDescriptor<Artwork>(predicate: #Predicate { !$0.isKept && !$0.isSample }))) ?? []
        return all.filter { Self.isAlive($0) && $0.isOwnPending }
    }

    // MARK: 這張好像收過了 (likely duplicates)

    /// A kept museum artwork (not a sample) of the same kind that looks like the same physical piece, or nil.
    /// A match by the same child wins over another child's. Only reads the stored fingerprints (< 1 KB each).
    func likelyDuplicate(of fingerprint: ArtFingerprint, kind: ArtworkKind, childID: UUID?, excluding id: UUID,
                         context: ModelContext) -> Artwork? {
        let kept = (try? context.fetch(FetchDescriptor<Artwork>(predicate: #Predicate { $0.isKept && !$0.isSample && $0.deletedAt == nil }))) ?? []
        let sameKind = kept.filter { $0.id != id && $0.kind == kind && Self.isAlive($0) }
        let candidates = sameKind.compactMap { a -> DuplicateFinder.Candidate? in
            guard let fp = ArtFingerprint(data: a.fingerprintData) else { return nil }
            return DuplicateFinder.Candidate(id: a.id, childID: a.child?.id, fingerprint: fp)
        }
        guard let match = DuplicateFinder.bestMatch(for: fingerprint, childID: childID, among: candidates) else { return nil }
        return sameKind.first { $0.id == match }
    }

    @ObservationIgnored private var isBackfillingFingerprints = false

    /// Artworks rendered before fingerprints existed get one from their stored thumbnail (decoded at ≤ 128 px, off
    /// the main actor), one at a time. Run at launch (processUnfinished). Pending captures are included: one rendered
    /// by an older build and kept later would otherwise wait for the next launch.
    /// `.utility`, not `.background`: background-priority jobs only run when the cooperative pool has nothing else
    /// queued, so during renders (or a busy test run) they could be starved for many seconds.
    func backfillFingerprints(context: ModelContext) async {
        guard !isBackfillingFingerprints else { return }
        let all = (try? context.fetch(FetchDescriptor<Artwork>(predicate: #Predicate { !$0.isSample }))) ?? []
        let missing = all.filter { ArtFingerprint(data: $0.fingerprintData) == nil }
        guard !missing.isEmpty else { return }
        isBackfillingFingerprints = true
        defer { isBackfillingFingerprints = false }
        var changed = 0
        for artwork in missing {
            guard Self.isAlive(artwork), let thumbnail = artwork.thumbnailData else { continue }
            let version = artwork.renderVersion
            let fingerprint = await Task.detached(priority: .utility) {
                ArtFingerprint.make(fromImageData: thumbnail)?.encoded
            }.value
            // Skip it if it was deleted or re-rendered meanwhile (the render stored a fresh fingerprint).
            guard let fingerprint, Self.isAlive(artwork), artwork.renderVersion == version else { continue }
            artwork.fingerprintData = fingerprint
            artwork.refreshAutoTags()  // 自動標籤 (colours) follow the fingerprint
            changed += 1
            if changed % 25 == 0 { try? context.save() }
        }
        if changed > 0 { try? context.save() }
    }

    /// 不要了 / 全部不要: deletes every pending (captured, never kept) artwork. Returns how many were deleted.
    @discardableResult
    func discardPending(context: ModelContext) -> Int {
        let pending = pendingArtworks(context: context)
        for artwork in pending { delete(artwork, context: context) }
        return pending.count
    }

    /// 全部收進: hangs every pending capture on the fridge, oldest first, through the same quota gate as 收進這次.
    /// Stops at the first one the free quota blocks (the paywall shows once and resumes that one after an unlock;
    /// the rest stay on the sticky note). Unassigned captures go to `child` (the current capture child).
    /// Returns how many were kept.
    @discardableResult
    func keepAllPending(child: Child?, context: ModelContext) -> Int {
        let pending = pendingArtworks(context: context).sorted { $0.createdAt < $1.createdAt }
        var kept = 0
        var milestone: Int?
        for artwork in pending {
            if artwork.child == nil, let child { artwork.child = child }
            guard admit(artwork, action: .keep) else { break }
            if let reached = markKept(artwork, context: context) { milestone = max(milestone ?? 0, reached) }
            kept += 1
        }
        try? context.save()
        if kept > 0 {
            show(String(localized: "已把 \(kept) 張掛上冰箱。"), style: .hung(count: sessionArtworkIDs.count),
                 headline: String(localized: "已掛上冰箱！"), seconds: 3.2, milestone: milestone)
            reviewMoment(after: nil, context: context)   // pending captures are never samples
        }
        return kept
    }

    /// The child new captures and imports go to (shown and changeable on the home screen and the camera).
    func setCaptureChild(_ id: UUID?) {
        currentChildID = id
        persistPreferences()
    }
}

/// The stored working copy (≤ 2400 px JPEG + 480 px thumbnail, same sizes and qualities as ImageProcessor.export)
/// made from a larger final export, so 存到手機 on a fresh capture doesn't render twice.
struct StoredRenderCopy: Sendable {
    var imageData: Data
    var thumbnailData: Data
    var pixelWidth: Int
    var pixelHeight: Int
    /// ArtFingerprint of the thumbnail (這張好像收過了).
    var fingerprintData: Data?

    static func make(fromFinalJPEG jpeg: Data) -> StoredRenderCopy? {
        guard let image = ImageMetadata.uprightThumbnail(of: jpeg, maxPixelSize: ImageProcessor.exportMaxEdge),
              let imageData = ImageEncoding.jpegData(image, quality: 0.92),
              let thumb = ImageMetadata.uprightThumbnail(of: jpeg, maxPixelSize: ImageProcessor.thumbnailMaxEdge),
              let thumbnailData = ImageEncoding.jpegData(thumb, quality: 0.8) else { return nil }
        return StoredRenderCopy(imageData: imageData, thumbnailData: thumbnailData,
                                pixelWidth: image.width, pixelHeight: image.height,
                                fingerprintData: ArtFingerprint.make(cgImage: thumb)?.encoded)
    }
}

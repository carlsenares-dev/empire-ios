import Foundation
import Observation
import UIKit

struct ImportBanner: Identifiable {
    let id = UUID()
    var notice: String = ""
    let success: Bool
    var noticeFiles: [String] = []
    var pdfNames: [String] = []
    var isPDFOnly: Bool { !pdfNames.isEmpty && results.isEmpty && notice.isEmpty }

    static func pdfNotice(language: AppLanguage) -> String {
        language.string("Aresium can’t read a PDF. Your bank also offers a file it can read.")
    }
    var message: String { message(language: .current) }
    var files: [String] { files(language: .current) }

    func message(language: AppLanguage) -> String {
        if isPDFOnly { return Self.pdfNotice(language: language) }
        return results.isEmpty ? notice : ImportWording.summary(results, language: language)
    }

    /// The bookings the files had but could not be read, as a warning line of its own; nil for none.
    func unread(language: AppLanguage) -> String? { ImportWording.unread(results, language: language) }

    /// What the files and the store have in different currencies or amounts, a line each; none where nothing differs.
    func differences(language: AppLanguage) -> [String] { ImportWording.differences(results, language: language) }

    func files(language: AppLanguage) -> [String] {
        noticeFiles + results.map { $0.displayMessage(language: language) }
    }
    /// After a file of an unknown bank was read with the layout the person confirmed: the quiet card that
    /// offers to send its format to us (`BankFormatCard`). While it shows, the result stays until it is answered.
    var share: BankFormatCard?
    /// What the new store adds up in, taken from a file that couldn't say and showed no window: the result offers to
    /// change it, as long as it shows.
    var home: HomeOffer?
    /// The import results `message` sums up (empty for other lines), so it can be counted again after the category
    /// picker sorted the payments (`ImportStore.categoriesClosed`).
    var results: [PhoneImportResult] = []
}

/// "Add up in GBP", with Change, in an import's result.
struct HomeOffer: Equatable {
    let among: [HomeCurrency]
    var chosen: HomeCurrency
    /// The choice could not be saved.
    var problem: String?

    init?(_ results: [PhoneImportResult]) {
        guard case let .ask(among, preset)? = results.lazy.compactMap(\.homeQuestion).first else { return nil }
        self.among = among
        chosen = preset
    }
}

/// A CSV whose layout the engine does not know. The person sees its first payments read the engine's ways
/// ("Does this look right?", `FileCheckModel`) and, if none fits, picks the columns; the file is read again with the
/// confirmed layout, which is saved with its payments.
struct LayoutRequest: Identifiable {
    let id = UUID()
    let file: ImportFile
    let guess: LayoutGuess
    /// The engine's readings, best first; empty: the column check at once.
    var readings: [FileReading] = []
    var attempt: ImportAttempt? = nil
}

/// A file that waits for Retry, with why: its own result, or what stopped the whole import.
private struct FailedFile {
    let attempt: ImportAttempt
    var result: PhoneImportResult?
    var message = ""

    var line: String { result?.displayMessage ?? "\(attempt.file.name): \(message)" }
}

@MainActor
protocol ImportBackgroundActivity {
    func begin(expiration: @escaping @MainActor () -> Void)
    func end()
}

@MainActor
final class ApplicationImportActivity: ImportBackgroundActivity {
    private var identifier: UIBackgroundTaskIdentifier = .invalid
    func begin(expiration: @escaping @MainActor () -> Void) {
        identifier = UIApplication.shared.beginBackgroundTask(withName: "Import bank files") { [weak self] in
            MainActor.assumeIsolated { expiration(); self?.end() }
        }
    }
    func end() {
        guard identifier != .invalid else { return }
        UIApplication.shared.endBackgroundTask(identifier)
        identifier = .invalid
    }
}

@MainActor @Observable
final class ImportStore {
    /// Tests control the banner's time independently of engine/dashboard work.
    typealias BannerScheduler = @MainActor (Duration, @escaping @MainActor () -> Void) -> Task<Void, Never>
    static func scheduleBanner(after delay: Duration, action: @escaping @MainActor () -> Void) -> Task<Void, Never> {
        Task {
            do { try await Task.sleep(for: delay) } catch { return }
            action()
        }
    }
    private let bannerScheduler: BannerScheduler
    private let batchSleep: @MainActor () async throws -> Void
    private(set) var banner: ImportBanner?
    private(set) var isImporting = false
    private var readingCount = 0
    private var readingGeneration = 0
    private var pending: [ImportAttempt] = []
    private var pendingPDFs: [String] = []
    /// Files received before the store opens wait unread, including shared copies in the Inbox.
    private var unread: [(urls: [URL], source: ImportFileSource)] = []
    /// The files being imported now.
    private var attempted: [ImportAttempt] = []
    /// Files that failed wait here for Retry, out of the way of the others.
    private var failed: [FailedFile] = []
    /// The file the others wait for: it asks something, and may decide what a new store adds up in.
    private var waitsFor: ImportAttempt.ID?
    /// What the store adds up in, as last heard; nil: nothing has decided it, or nothing was heard yet.
    private var decidedHome: HomeCurrency?
    /// The person chose it: no result offers to change it any more.
    private var homeIsChosen = false
    /// The result's line about what the store adds up in still has Change.
    var canChangeHome: Bool { banner?.home != nil && !homeIsChosen }
    private var batchScheduled = false
    @ObservationIgnored private var batchTask: Task<Void, Never>?
    @ObservationIgnored private var bannerTask: Task<Void, Never>?
    @ObservationIgnored private var uploadTask: Task<Void, Never>?
    /// Files that ask the person something first, one sheet at a time.
    private(set) var layoutQueue: [ImportQuestion] = []
    /// An import that added payments ended while no category is chosen, so the category picker shows over
    /// the app (ContentView), saying they are in; ticking sorts them at once. Decided here, at the import's end, for
    /// every way files come in (`finishIfDone`).
    private(set) var asksForCategories = false
    private(set) var offersQuickSort = false
    /// Payments the import under way has added so far: all its files, those confirmed in the file check window too.
    @ObservationIgnored private var addedSoFar = 0
    private var generation = 0
    private var uploadID: UUID?
    private let dashboard: DashboardStore
    private let background: any ImportBackgroundActivity
    /// Where a confirmed unknown bank's format goes when the person sends it ; nil: never offered.
    private let outbox: BankOutbox?

    private(set) var wantsPaymentReview = false
    var paymentsToCheck: Int { phone?.summary.paymentsToCheck ?? 0 }

    func reviewPayments() { wantsPaymentReview = paymentsToCheck > 0 }
    func closePaymentReview() { wantsPaymentReview = false }

    var isBusy: Bool { readingCount > 0 || isImporting || batchScheduled || !unread.isEmpty }
    var waitingCount: Int { pending.count + attempted.count + failed.count }
    var canRetry: Bool { !failed.isEmpty && !isImporting && (phone != nil || dashboard.isSample) }
    var closesBySwipe: Bool {
        guard let banner, !canRetry else { return false }
        return banner.share?.shown != .sending
    }

    init(dashboard: DashboardStore, background: any ImportBackgroundActivity = ApplicationImportActivity(),
         outbox: BankOutbox? = nil, bannerScheduler: @escaping BannerScheduler = ImportStore.scheduleBanner,
         batchSleep: @escaping @MainActor () async throws -> Void = { try await Task.sleep(for: .milliseconds(250)) }) {
        self.bannerScheduler = bannerScheduler
        self.batchSleep = batchSleep
        self.dashboard = dashboard
        self.background = background
        self.outbox = outbox
        dashboard.onHomeSettled = { [weak self] in self?.homeSettled(as: $0, chosen: $1) }
    }

    private var phone: PhoneBackend? { dashboard.phone }

    func showSampleUnavailable() { show("Not available with sample data", success: false) }

    func showReceiptResult(_ line: String) {
        show(line, success: true)
        UIAccessibility.post(notification: .announcement, argument: line)
    }

    func show(_ message: String, success: Bool, files: [String] = [], share: BankFormatCard? = nil,
              results: [PhoneImportResult] = [], pdfNames: [String] = []) {
        bannerTask?.cancel()
        let banner = ImportBanner(notice: message, success: success, noticeFiles: files, pdfNames: pdfNames,
                                  share: share, home: homeOffer(for: results), results: results)
        self.banner = banner
        // With the send card the result waits for an answer; once answered it goes after the same pause. (Only the id
        // is captured: the banner holds the card, so capturing it would keep both alive.)
        let id = banner.id
        share?.onAnswered = { [weak self] in self?.dismissLater(id) }
        guard success, share == nil, pdfNames.isEmpty else { return }
        dismissLater(id)
    }

    /// The offer a new result makes: the one still open in the result before it, else its own files'. It names what the
    /// store adds up in now. None once the person chose that, in a result or in Settings.
    private func homeOffer(for results: [PhoneImportResult]) -> HomeOffer? {
        guard !homeIsChosen, var offer = banner?.home ?? HomeOffer(results) else { return nil }
        if let decidedHome { offer.chosen = decidedHome }
        return offer
    }

    private func dismissLater(_ id: UUID) {
        // An offer to change what the store adds up in can't be made again: the result waits for Close.
        guard banner?.pdfNames.isEmpty == true, banner?.home == nil else { return }
        bannerTask?.cancel()
        bannerTask = bannerScheduler(.milliseconds(4500)) { [weak self] in
            if self?.banner?.id == id { self?.banner = nil }
        }
    }

    func dismiss() { bannerTask?.cancel(); banner = nil }

    /// Another currency for the new store to add up in, chosen in the result. Nothing is imported again.
    func changeHome(to home: HomeCurrency) async {
        guard canChangeHome, let shown = banner, let offer = shown.home, home != offer.chosen else { return }
        var changed = offer
        changed.problem = nil
        do {
            try await dashboard.changeHome(to: home)
            changed.chosen = home
        } catch {
            changed.problem = error.ledgerFailureMessage
        }
        if banner?.id == shown.id { banner?.home = changed }
    }

    /// The store adds up in this now: the person chose it here or in Settings, or a restore, a file, a cash entry or a
    /// receipt decided it. Only the results' offer hears of it: a file that waits compares for itself.
    private func homeSettled(as home: HomeCurrency?, chosen: Bool) {
        decidedHome = home
        guard let home else { return }
        banner?.home?.chosen = home
        if chosen {
            homeIsChosen = true
            banner?.home?.problem = nil
        }
    }

    /// The person closes the result: a send card not answered yet counts as "Not now" (never asked again for that
    /// layout).
    func close() {
        banner?.share?.notNow()
        dismiss()
    }

    func discard() {
        stopWork()
        readingGeneration += 1
        readingCount = 0
        pending.removeAll()
        pendingPDFs.removeAll()
        attempted.removeAll()
        failed.removeAll()
        unread.removeAll()
        layoutQueue.removeAll()
        waitsFor = nil
        dismiss()
        finishIfDone()
    }

    private func stopWork() {
        generation += 1
        uploadTask?.cancel()
        uploadTask = nil
        uploadID = nil
        background.end()
        isImporting = false
        batchTask?.cancel()
        batchTask = nil
        batchScheduled = false
    }

    func storeDeletionStarted() {
        if isImporting {
            // If deletion fails, a new backend reads these files again. Already saved rows deduplicate as usual.
            pending.insert(contentsOf: attempted, at: 0)
            attempted.removeAll()
        }
        stopWork()
    }

    func storeDeleted() {
        addedSoFar = 0
        asksForCategories = false
        offersQuickSort = false
        decidedHome = nil
        homeIsChosen = false
        discard()
    }

    func receive(_ urls: [URL], source: ImportFileSource = .picker) async {
        guard !urls.isEmpty else { return }
        guard !dashboard.isSample else { showSampleUnavailable(); return }
        guard phone != nil else {
            unread.append((urls, source))
            return
        }
        let generation = readingGeneration
        // Classify PDFs by URL before reading, even if a provider has not downloaded the document.
        let pdfs = urls.filter(\.isPDFImport)
        let bankURLs = urls.filter { !$0.isPDFImport }
        pendingPDFs.append(contentsOf: pdfs.map(\.lastPathComponent))
        readingCount += 1
        defer {
            if generation == readingGeneration {
                if source == .shared { ImportFileReader.removeSharedCopies(urls) }
                readingCount -= 1
                schedulePendingImport()
                finishIfDone()
            }
        }
        do {
            // Capture the bytes off main. Shared copies are removed only while this reading is current.
            guard !bankURLs.isEmpty else { return }
            let files = try await Task.detached { try ImportFileReader.read(bankURLs) }.value
            guard generation == readingGeneration else { return }
            pending.append(contentsOf: files.map { ImportAttempt(file: $0) })
        } catch {
            guard generation == readingGeneration, phone != nil else { return }
            show(error.localizedDescription, success: false, pdfNames: takePendingPDFs())
        }
    }

    func storeOpened() async {
        let generation = generation
        while generation == self.generation, phone != nil, !unread.isEmpty {
            let files = unread.removeFirst()
            await receive(files.urls, source: files.source)
        }
        guard generation == self.generation else { return }
        await importPendingFiles()
    }

    /// Imports what waits, the files that failed before first (Retry).
    func importPendingFiles() async { await importWaitingFiles(retrying: true) }

    private func importWaitingFiles(retrying: Bool) async {
        batchTask?.cancel()
        batchTask = nil
        batchScheduled = false
        guard !isImporting, readingCount == 0, waitsFor == nil, let phone else { return }
        if retrying {
            pending.insert(contentsOf: failed.map(\.attempt), at: 0)
            failed.removeAll()
        }
        guard !pending.isEmpty else { return }
        attempted = pending
        pending.removeAll()
        isImporting = true
        let id = UUID()
        uploadID = id
        let generation = generation
        let task = Task {
            await self.importBatch(using: phone, generation: generation)
            guard self.uploadID == id else { return }
            self.background.end()
            self.uploadTask = nil
            self.uploadID = nil
            self.isImporting = false
            self.schedulePendingImport()
            self.finishIfDone()
        }
        uploadTask = task
        background.begin { [weak self] in self?.uploadTask?.cancel() }
        await task.value
    }

    /// Waits for automatic batching and its upload/reload to finish without starting another import (tests).
    func pendingImportsFinished() async {
        while batchTask != nil || uploadTask != nil {
            await batchTask?.value
            await uploadTask?.value
        }
    }

    private func importBatch(using phone: PhoneBackend, generation: Int) async {
        let current = { generation == self.generation && phone === self.phone }
        do {
            try Task.checkCancellation()
            let results = try await phone.importFiles(attempts: attempted)
            await dashboard.homeSettled()
            guard current() else { return }
            try Task.checkCancellation()
            await dashboard.messages?.importFinished(results, ledger: phone.ledger)
            guard current() else { return }
            addedSoFar += results.reduce(0) { $0 + $1.added }
            if results.contains(where: { $0.marked > 0 }) { reviewPayments() }
            let earlier = failed
            putAway(results)
            show("", success: failed.isEmpty && !results.contains(where: \.failed),
                 files: earlier.filter { $0.result == nil }.map(\.line),
                 share: outbox?.card(for: results.compactMap(\.bankFormat)), results: earlier.compactMap(\.result) + results,
                 pdfNames: takePendingPDFs())
            await dashboard.reloadAfterImport()
        } catch {
            // A file may have been saved, and decided the home currency, before this.
            await dashboard.homeSettled()
            guard current() else { return }
            let message = error is CancellationError
                ? String(localized: "Import interrupted. Retry when you return to Aresium.") : error.localizedDescription
            failed += attempted.map { FailedFile(attempt: $0, message: message) }
            attempted.removeAll()
            show(message, success: false, files: failed.map(\.line), pdfNames: takePendingPDFs())
            if dashboard.awaitsRebuild { await dashboard.reload() }
        }
    }

    /// Puts every file of the batch where it belongs by what came of it: failed ones wait for Retry, others for an
    /// answer. The files after one that has to be answered first go back to the queue's front.
    private func putAway(_ results: [PhoneImportResult]) {
        let files = Dictionary(attempted.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for result in results {
            guard let id = result.attemptID, var attempt = files[id] else { continue }
            if result.failed, !result.deleted { failed.append(FailedFile(attempt: attempt, result: result)) }
            guard result.asks else { continue }
            attempt.choice = attempt.choice.adding(to: ImportChoice(account: result.askedAccount))
            (attempt.basis, attempt.changed) = (result.basis, result.changed)
            if let guess = result.layoutGuess {
                layoutQueue.append(.layout(LayoutRequest(file: attempt.file, guess: guess, readings: result.readings,
                                                         attempt: attempt)))
            } else if let question = result.currencyQuestion {
                layoutQueue.append(.currency(CurrencyRequest(attempt: attempt, question: question)))
            }
            if result.holdsLaterFiles { waitsFor = id }
        }
        let taken = Set(results.compactMap(\.attemptID))
        pending.insert(contentsOf: attempted.filter { !taken.contains($0.id) }, at: 0)
        attempted.removeAll()
    }

    /// The person answered a file's question: the same attempt is read again with the answer, before the files that
    /// wait. Nothing was saved so far.
    func confirmed(_ question: ImportQuestion, choice: ImportChoice) {
        guard var attempt = answered(question) else { return }
        attempt.choice = choice.adding(to: attempt.choice)
        attempt.changed = false
        readNext(attempt)
    }

    /// The store adds up in something else than this question was read with: its file is read again, before the files that
    /// wait, and asks afresh, or not at all.
    func readAgain(_ question: ImportQuestion) {
        guard var attempt = answered(question) else { return }
        attempt.startOver()
        readNext(attempt)
    }

    private func readNext(_ attempt: ImportAttempt) {
        // The bank file still belongs to the result that listed these PDFs.
        pendingPDFs.append(contentsOf: (banner?.pdfNames ?? []).filter { !pendingPDFs.contains($0) })
        pending.insert(attempt, at: 0)
        schedulePendingImport()
    }

    /// The person did not answer: the file is not imported. The ones that waited for it go on.
    func skipped(_ question: ImportQuestion) {
        guard answered(question) != nil else { return }
        schedulePendingImport()
        finishIfDone()
    }

    /// Takes a question off the queue and gives its file.
    private func answered(_ question: ImportQuestion) -> ImportAttempt? {
        guard let index = layoutQueue.firstIndex(where: { $0.id == question.id }) else { return nil }
        let attempt = Self.attempt(layoutQueue.remove(at: index))
        if waitsFor == attempt.id { waitsFor = nil }
        return attempt
    }

    private static func attempt(_ question: ImportQuestion) -> ImportAttempt {
        switch question {
        case let .layout(request): request.attempt ?? ImportAttempt(file: request.file)
        case let .currency(request): request.attempt
        }
    }

    private func takePendingPDFs() -> [String] {
        let names = pendingPDFs
        pendingPDFs.removeAll()
        return names
    }

    // MARK: the category picker after an import

    /// An import is done when nothing is read, waiting, imported or checked in the file check window any more (files
    /// that failed and wait for Retry do not hold it: Retry is an import of its own). When it added payments while no
    /// category is chosen , the category picker opens: once per import, whether the files came from the
    /// picker, the share sheet or the file check window. Not after a cancelled picker, a failed file, a file whose
    /// payments were all there already, or with categories chosen; a restore from an export and the tour do not import
    /// through here.
    private func finishIfDone() {
        guard !isBusy else { return }
        if !pendingPDFs.isEmpty {
            let names = takePendingPDFs()
            if canRetry, banner != nil {
                banner?.pdfNames.append(contentsOf: names)
            } else {
                show("", success: false, pdfNames: names)
            }
        }
        guard pending.isEmpty, layoutQueue.isEmpty else { return }
        let added = addedSoFar
        addedSoFar = 0
        guard added > 0 else { return }
        offersQuickSort = true
        guard phone?.waitsForCategories == true else { return }
        bannerTask?.cancel()            // the result waits under the picker; it is counted again when the picker closes
        asksForCategories = true
    }

    func quickSortOfferAnswered() { offersQuickSort = false }

    /// The category picker after an import closed (Done, or swiped away; closing with nothing ticked is allowed: the
    /// payments stay Not sorted and the next import asks again). The result line is counted again as the store holds
    /// it now, so it never claims numbers the picker changed, then goes after the usual pause.
    @discardableResult
    func categoriesClosed() -> Task<Void, Never>? {
        guard asksForCategories else { return nil }
        asksForCategories = false
        return Task { await recountBanner() }
    }

    private func recountBanner() async {
        guard let shown = banner, !shown.results.isEmpty, let phone else { return }
        do {
            let results = try await phone.recount(shown.results)
            guard banner?.id == shown.id else { return }        // a newer result is showing
            banner?.results = results
        } catch {
            // The numbers could not be read again: the line goes rather than claim old ones.
            if banner?.id == shown.id { dismiss() }
            return
        }
        if shown.success, shown.share == nil { dismissLater(shown.id) }
    }

    private func schedulePendingImport() {
        guard waitsFor == nil, !pending.isEmpty, readingCount == 0, !isImporting, phone != nil else { return }
        batchTask?.cancel()
        batchScheduled = true
        batchTask = Task { [weak self, batchSleep] in
            do { try await batchSleep() } catch { return }
            guard !Task.isCancelled else { return }
            guard let self else { return }
            self.batchTask = nil
            await self.importWaitingFiles(retrying: false)
        }
    }
    #if DEBUG
    /// `-sampleLayout`: imports made-up files as if they were picked, and `choice` confirmed for them.
    func debugImport(_ files: [ImportFile], choice: ImportChoice = ImportChoice()) {
        pending.append(contentsOf: files.map { ImportAttempt(file: $0, choice: choice) })
        schedulePendingImport()
    }
    /// `-sampleQuickSortOffer` in the phone sample: as after an import, the quick sort offers what is Not sorted.
    func debugOfferQuickSort() { offersQuickSort = true }
    /// `-sampleImportResult` in the phone sample: an import's result that stays (no timer), for screenshots.
    func debugShowResult(_ results: [PhoneImportResult]) {
        bannerTask?.cancel()
        banner = ImportBanner(success: true, home: HomeOffer(results), results: results)
    }
    func seedDebugImportFailure() {
        failed = [FailedFile(attempt: ImportAttempt(file: ImportFile(name: "bank.csv", data: Data("fictional".utf8))),
                             message: "Unknown format")]
        show("Import failed", success: false, files: ["bank.csv: Unknown format"])
    }
    #endif

}

private extension URL {
    nonisolated var isPDFImport: Bool { isFileURL && pathExtension.lowercased() == "pdf" }
}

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

    /// Earlier imports that may hold the same PayPal payments; nil for none.
    func untold(language: AppLanguage) -> String? { ImportWording.untold(results, language: language) }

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
    var paypalNotices: [PaypalNotice] = []
    /// Undo can restore a debit while this result is open. Only visible notices pass to the next result.
    var paypalBeforeCorrection: [PaypalNotice]?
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
    /// What the store adds up in, as last heard; nil: nothing has decided it, or nothing was heard yet.
    private var decidedHome: HomeCurrency?
    /// The person chose it: no result offers to change it any more.
    private var homeIsChosen = false
    /// The result's line about what the store adds up in still has Change.
    var canChangeHome: Bool { banner?.home != nil && !homeIsChosen }
    private var batchScheduled = false
    @ObservationIgnored private var batchTask: Task<Void, Never>?
    @ObservationIgnored private var bannerTask: Task<Void, Never>?
    /// Only a result that would otherwise time out can do so once its last listed debit stops counting.
    @ObservationIgnored private var dismissAfterPaypal: UUID?
    /// The result that the question about card purchases holds on screen. Answered in Month or Settings, it can go.
    @ObservationIgnored private var heldByPaypalCard: UUID?
    @ObservationIgnored private var uploadTask: Task<Void, Never>?
    /// The file that asks the person something, which every other one waits for: its answer can decide what the store adds
    /// up in, and what the next files are read with. It is answered, skipped, or read again.
    private(set) var question: ImportQuestion?
    /// The question's window. The same one each time it comes on screen, so nothing picked in it is lost when the app closes
    /// it.
    @ObservationIgnored private var window: FileCheckModel?
    /// An import that added payments ended while no category is chosen, so the category picker shows over
    /// the app (ContentView), saying they are in; ticking sorts them at once. Decided here, at the import's end, for
    /// every way files come in (`finishIfDone`).
    private(set) var asksForCategories = false
    private(set) var offersQuickSort = false
    /// What the import under way brought so far, those confirmed in the file check window too: the last result of each of its
    /// files, in the order they were first read.
    @ObservationIgnored private var resultsSoFar: [PhoneImportResult] = []
    @ObservationIgnored private var paypalComparison: PaypalComparison?
    var openPaypalNotice: PaypalNotice?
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

    private var deferredPaypalCardBanner: UUID?

    func paypalCardQuestion(in result: ImportBanner) -> PaypalCardQuestion? {
        guard showsPaypalCardQuestion(in: result), !isBusy, question == nil else { return nil }
        return dashboard.paypalCardQuestion
    }

    /// The result on screen asks it; Month's line for it waits then.
    var asksPaypalCard: Bool { banner.map { paypalCardQuestion(in: $0) != nil } ?? false }

    private func showsPaypalCardQuestion(in result: ImportBanner) -> Bool {
        deferredPaypalCardBanner != result.id && result.results.contains { $0.accountID != nil }
    }

    func answerPaypalCard(_ choice: PaypalCardQuestion.Choice, matching revision: LedgerRevision?,
                          in result: ImportBanner) async throws {
        guard banner?.id == result.id else { return }
        if choice == .later {
            deferPaypalCard(in: result)
        } else {
            try await dashboard.answerPaypalCard(choice, matching: revision)
            paypalCardSettled(in: result)
        }
    }

    /// Nothing is asked in it any more: a result that goes by itself goes after the usual pause.
    private func paypalCardSettled(in result: ImportBanner) {
        heldByPaypalCard = nil
        if result.success, result.share == nil { dismissLater(result.id) }
    }

    /// Later: the question leaves this result unanswered.
    func deferPaypalCard(in result: ImportBanner) {
        guard banner?.id == result.id else { return }
        deferredPaypalCardBanner = result.id
        paypalCardSettled(in: result)
    }

    /// A correction on the payment's page also takes it out of the notice behind the list.
    func visiblePaypalNotices(_ result: ImportBanner) -> [PaypalNotice] {
        guard !result.paypalNotices.isEmpty, !isBusy, let current = dashboard.dashboard else { return result.paypalNotices }
        return result.paypalNotices.compactMap { $0.remaining(in: current) }
    }

    /// The new result can arrive before its dashboard. Keep its IDs until that dashboard or a correction is published.
    private func refreshPaypalNotices(in current: Dashboard) {
        guard let shown = banner else { return }
        let original = shown.paypalBeforeCorrection ?? shown.paypalNotices
        guard !original.isEmpty else { return }
        let remaining = original.compactMap { $0.remaining(in: current) }
        guard remaining != shown.paypalNotices else { return }
        banner?.paypalBeforeCorrection = original
        banner?.paypalNotices = remaining
        let waited = shown.paypalNotices.contains(where: \.waits), waits = remaining.contains(where: \.waits)
        if !waits, dismissAfterPaypal == shown.id, !asksForCategories {
            dismissLater(shown.id)
        } else if !waited, waits {
            bannerTask?.cancel()
        }
    }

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
        dashboard.onDashboardPublished = { [weak self] in
            guard let self else { return }
            if let banner, showsPaypalCardQuestion(in: banner) {
                if self.dashboard.paypalCardQuestion != nil {
                    bannerTask?.cancel()
                    heldByPaypalCard = banner.id
                } else if heldByPaypalCard == banner.id { paypalCardSettled(in: banner) }
            }
            refreshPaypalNotices(in: $0)
        }
        dashboard.isImporting = { [weak self] in self?.isBusy ?? false }
    }

    var phone: PhoneBackend? { dashboard.phone }

    func showSampleUnavailable() { show(String(localized: "Not available with sample data"), success: false) }

    func showReceiptResult(_ line: String) {
        show(line, success: true)
        UIAccessibility.post(notification: .announcement, argument: line)
    }

    func show(_ message: String, success: Bool, files: [String] = [], share: BankFormatCard? = nil, home: HomeOffer? = nil,
              results: [PhoneImportResult] = [], pdfNames: [String] = [], paypalNotices: [PaypalNotice] = []) {
        bannerTask?.cancel()
        dismissAfterPaypal = nil
        let carried = self.banner.map { visiblePaypalNotices($0) } ?? []
        let notices = PaypalNotice.combined(carried + paypalNotices)
        let banner = ImportBanner(notice: message, success: success, noticeFiles: files, pdfNames: pdfNames,
                                  share: share, home: homeOffer(or: home), results: results, paypalNotices: notices)
        self.banner = banner
        // With the send card the result waits for an answer; once answered it goes after the same pause. (Only the id
        // is captured: the banner holds the card, so capturing it would keep both alive.)
        let id = banner.id
        share?.onAnswered = { [weak self] in self?.dismissLater(id) }
        guard success, share == nil, pdfNames.isEmpty else { return }
        dismissLater(id)
    }

    /// The card with every file of the import under way, and those of earlier ones that wait for Retry. `latest`: the results
    /// that came just now, whose offers it makes.
    private func showResults(latest: [PhoneImportResult] = []) {
        let own = Set(resultsSoFar.map(\.attemptID)), others = failed.filter { !own.contains($0.attempt.id) }
        let results = others.compactMap(\.result) + resultsSoFar
        show("", success: failed.isEmpty && !results.contains(where: \.failed), files: others.filter { $0.result == nil }.map(\.line),
             share: outbox?.card(for: latest.compactMap(\.bankFormat)), home: HomeOffer(latest), results: results,
             pdfNames: takePendingPDFs(), paypalNotices: paypalComparison?.notices ?? [])
    }

    /// The offer a new result makes: the one still open in the result before it, else its own files'. It names what the
    /// store adds up in now. None once the person chose that, in a result or in Settings.
    private func homeOffer(or own: HomeOffer?) -> HomeOffer? {
        guard !homeIsChosen, var offer = banner?.home ?? own else { return nil }
        if let decidedHome { offer.chosen = decidedHome }
        return offer
    }

    private func dismissLater(_ id: UUID) {
        // Keep one-time offers and the way to the PayPal payments on screen until Close.
        guard let banner, banner.id == id, banner.pdfNames.isEmpty, banner.home == nil else { return }
        guard !banner.paypalNotices.contains(where: \.waits) else { dismissAfterPaypal = id; return }
        guard !showsPaypalCardQuestion(in: banner) || dashboard.paypalCardQuestion == nil else { return }
        bannerTask?.cancel()
        bannerTask = bannerScheduler(.milliseconds(4500)) { [weak self] in
            guard let self, let current = self.banner, current.id == id,
                  !current.paypalNotices.contains(where: \.waits),
                  !showsPaypalCardQuestion(in: current) || dashboard.paypalCardQuestion == nil else { return }
            dismiss()
        }
    }

    func dismiss() {
        bannerTask?.cancel()
        dismissAfterPaypal = nil
        banner = nil
    }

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
        paypalComparison?.close()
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
        question = nil
        window = nil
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
        resultsSoFar.removeAll()
        openPaypalNotice = nil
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
        guard !isImporting, readingCount == 0, question == nil, let phone else { return }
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
            // Files that failed earlier can wait ahead of the interrupted ones.
            if paypalComparison == nil { paypalComparison = attempted.compactMap { $0.saved.interruptedComparison }.first }
            if paypalComparison == nil {
                let today = phone.today()
                let before = await phone.paypalPayments(today: today)
                guard current() else { return }
                paypalComparison = PaypalComparison(today: today, before: before)
            }
            try Task.checkCancellation()
            let results = try await phone.importFiles(attempts: attempted)
            await dashboard.homeSettled()
            guard current() else { return }
            try Task.checkCancellation()
            await dashboard.messages?.importFinished(results, ledger: phone.ledger)
            guard current() else { return }
            if !resultsSoFar.isEmpty {
                // These files can have sorted payments of the ones before.
                let recounted = try await phone.recount(resultsSoFar)
                guard current() else { return }
                resultsSoFar = recounted
            }
            if let comparison = paypalComparison, comparison.before != nil,
               results.contains(where: { $0.accountID != nil && !$0.failed && !$0.asks }) {
                let after = await phone.paypalPayments(today: comparison.today)
                guard current() else { return }
                paypalComparison?.finish(with: after)
            }
            keep(results)
            if results.contains(where: { $0.marked > 0 }) { reviewPayments() }
            putAway(results)
            showResults(latest: results)
            await dashboard.reloadAfterImport()
        } catch {
            // A file may have been saved, and decided the home currency, before this.
            await dashboard.homeSettled()
            guard current() else { return }
            let message = error is CancellationError
                ? String(localized: "Import interrupted. Retry when you return to Aresium.") : error.localizedDescription
            for attempt in attempted { attempt.saved.interruptedComparison = paypalComparison }
            let stopped = Set(attempted.map(\.id))
            resultsSoFar.removeAll { $0.attemptID.map(stopped.contains) ?? false }
            failed += attempted.map { FailedFile(attempt: $0, message: message) }
            attempted.removeAll()
            let done = resultsSoFar.filter { !$0.failed }.map(\.displayMessage)
            show(message, success: false, files: done + failed.map(\.line), pdfNames: takePendingPDFs())
            if dashboard.awaitsRebuild { await dashboard.reload() }
        }
    }

    /// Adds a batch's results to those of the import under way. A file that was read before keeps its place.
    private func keep(_ results: [PhoneImportResult]) {
        for result in results {
            if let index = resultsSoFar.firstIndex(where: { $0.attemptID == result.attemptID }) {
                resultsSoFar[index] = result
            } else {
                resultsSoFar.append(result)
            }
        }
    }

    /// Puts every file of the batch where it belongs by what came of it: failed ones wait for Retry, one that asks for its
    /// answer. The files after that one go back to the queue's front.
    private func putAway(_ results: [PhoneImportResult]) {
        let files = Dictionary(attempted.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for result in results {
            guard let id = result.attemptID, var attempt = files[id] else { continue }
            if result.failed, !result.deleted {
                // Retry reads it with what the store has by then; a Yes still holds only for what it was given to.
                attempt.basis = nil
                if result.refusal != nil { attempt.choice.withdrawYes() }
                failed.append(FailedFile(attempt: attempt, result: result))
            }
            guard result.asks else { continue }
            attempt.choice.withdrawYes()
            if attempt.choice.layout == nil { attempt.choice.account = result.askedAccount }
            (attempt.basis, attempt.change) = (result.basis, result.change ?? attempt.change)
            if let guess = result.layoutGuess {
                question = .layout(LayoutRequest(file: attempt.file, guess: guess, readings: result.readings, attempt: attempt))
            } else if !result.dateReadings.isEmpty {
                question = .dates(DatesRequest(attempt: attempt, readings: result.dateReadings))
            } else if let shown = result.question {
                question = .confirm(ConfirmRequest(attempt: attempt, question: shown))
            }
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
        attempt.change = nil
        readNext(attempt)
    }

    /// The store no longer has what this question was read with: its file is read again, before the files that wait, and asks
    /// afresh, or not at all. `picks`: what the person picked so far, which stays picked.
    func readAgain(_ question: ImportQuestion, keeping picks: ImportChoice = ImportChoice()) {
        guard var attempt = answered(question) else { return }
        attempt.choice = picks.adding(to: attempt.choice)
        attempt.choice.withdrawYes()
        attempt.basis = nil
        readNext(attempt)
    }

    private func readNext(_ attempt: ImportAttempt) {
        // The bank file still belongs to the result that listed these PDFs.
        pendingPDFs.append(contentsOf: (banner?.pdfNames ?? []).filter { !pendingPDFs.contains($0) })
        pending.insert(attempt, at: 0)
        schedulePendingImport()
    }

    /// The person did not answer: the file is not imported. The ones that waited for it go on. After the last one the card
    /// comes back for what the others brought, where its time ran out behind the window.
    func skipped(_ question: ImportQuestion) {
        guard answered(question) != nil else { return }
        if pending.isEmpty, banner == nil, resultsSoFar.contains(where: { !$0.asks }) { showResults() }
        schedulePendingImport()
        finishIfDone()
    }

    /// The window of the file that asks.
    func window(for asked: ImportQuestion, phone: PhoneBackend) -> FileCheckModel {
        if let window, window.asked.id == asked.id { return window }
        let made = FileCheckModel(asked: asked, phone: phone, imports: self)
        window = made
        return made
    }

    /// Ends the hold and gives the file that asked; nil once it was answered.
    private func answered(_ asked: ImportQuestion) -> ImportAttempt? {
        guard let question, question.id == asked.id else { return nil }
        self.question = nil
        window = nil
        return Self.attempt(question)
    }

    private static func attempt(_ question: ImportQuestion) -> ImportAttempt {
        switch question {
        case let .layout(request): request.attempt ?? ImportAttempt(file: request.file)
        case let .dates(request): request.attempt
        case let .confirm(request): request.attempt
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
        guard pending.isEmpty, question == nil else { return }
        let hasAdded = resultsSoFar.contains { $0.added > 0 }
        resultsSoFar.removeAll()
        paypalComparison = nil
        guard hasAdded else { return }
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
            // Drop the stale numbers, keeping the way to any outstanding bank payments.
            guard let current = banner, current.id == shown.id else { return }
            if visiblePaypalNotices(current).isEmpty { dismiss() }
            else { show(error.ledgerFailureMessage ?? error.localizedDescription, success: false) }
            return
        }
        if shown.success, shown.share == nil { dismissLater(shown.id) }
    }

    private func schedulePendingImport() {
        guard question == nil, !pending.isEmpty, readingCount == 0, !isImporting, phone != nil else { return }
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
    /// Imports made-up files as if they were picked.
    func debugImport(_ files: [ImportFile]) {
        pending.append(contentsOf: files.map { ImportAttempt(file: $0) })
        schedulePendingImport()
    }
    /// The same with the answers a window for this file would give.
    func debugImport(_ file: ImportFile, confirming choice: ImportChoice) async {
        var attempt = ImportAttempt(file: file)
        attempt.choice = choice
        if case let .question(question)? = try? await phone?.answer(for: attempt, with: choice) { attempt.choice.yes = question.content }
        pending.append(attempt)
        schedulePendingImport()
    }
    /// `-sampleQuickSortOffer` in the phone sample: as after an import, the quick sort offers what is Not sorted.
    func debugOfferQuickSort() { offersQuickSort = true }
    /// `-sampleImportResult` in the phone sample: an import's result that stays (no timer), for screenshots. As after a
    /// real import that added payments, the quick sort's offer waits behind it.
    func debugShowResult(_ results: [PhoneImportResult]) {
        bannerTask?.cancel()
        if results.contains(where: { $0.added > 0 }) { offersQuickSort = true }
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

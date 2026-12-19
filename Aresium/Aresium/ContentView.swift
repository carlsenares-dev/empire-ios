import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    /// The lock's window (one per launch, `AresiumApp`), and through it the lock.
    let lockWindow: LockWindow
    private var lock: AppLock { lockWindow.lock }
    @State private var store: DashboardStore
    @State private var imports: ImportStore
    /// Opens and holds the iPhone's data.
    @State private var holder: PhoneStoreHolder
    /// The export, restore and delete (Settings and the first screen).
    @State private var phoneData: PhoneDataModel
    /// Unknown banks' formats and the names of banks the guide does not know, on their way to us; what could not go at
    /// once is sent again at the start and on return (`BankOutbox`).
    @State private var outbox: BankOutbox
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.locale) private var locale
    /// Red mode's flag under this launch's key (`ThemeState.key(arguments:)`: a sample's own in a sample).
    @AppStorage private var rememberedRed: Bool
    /// Where the dashboard is, what lies over it, and the link that waits for its turn.
    @State private var cover: DashboardCover
    /// The place of the tab shown: what the header's back and Select, a root's pages and the windows act on.
    private var place: DashboardPlace {
        get { cover.place }
        nonmutating set { cover.place = newValue }
    }
    /// The layout today's screens use: the standard one in the new look, which offers no other (no chooser, no Dashboard
    /// section), whatever an earlier version saved.
    private var layout: DashboardLayout { redesign ? .standard : cover.layout.layout }
    @AppStorage(GraphMotionSetting.key) private var graphMoves = GraphMotionSetting.movesByDefault
    @AppStorage(SplitBarSetting.key) private var savedSplitBar = SplitBarSetting.shownByDefault
    @State private var sampleSplitBar = SplitBarSetting.shownByDefault
    private var splitBar: Binding<Bool> { sampleActive ? $sampleSplitBar : $savedSplitBar }

    /// Light or dark as Settings → Appearance (or the iPhone) says; red mode shows over it.
    @Environment(\.appearanceScheme) private var appearanceScheme
    /// The launch's choice of screens for Month, Settings and the first screen.
    @Environment(\.showsRedesign) private var redesign
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var theme: ThemeState
    private let pausedIntroProgress: Double?
    private let messagesActive: Bool
    /// Where a tapped message's link waits for the screen (`route`); the tests send theirs this way too.
    private let taps: MessageTapRouter
    /// The tour, while it runs in place of the dashboard (on a made-up store of its own, `TourModel`).
    @State private var tour: TourModel?
    @State private var showsGuide = false
    /// Files picked in the guide, imported once its sheet (or Settings) has closed, so the import's own sheets can show.
    @State private var pickedInGuide: [URL] = []
    @State private var sampleActive: Bool
    /// DEBUG `-samplePhone` / `-samplePhoneEmpty`: an isolated store on made-up data.
    @State private var samplePhone: Bool
    /// Files shared into Aresium (or dropped on it) while it was locked: imported once it is unlocked.
    @State private var heldFiles: [URL] = []
    @State private var heldFilesGeneration = 0
    /// Import data's file picker (the first screen). The category picker follows an import that added payments while
    /// none is chosen (`ImportStore.asksForCategories`).
    @State private var picksFiles = false
    /// Import's receipts : the document scanner, the photo picker and the sheet that reads, checks and keeps
    /// the receipt.
    @State private var receipts: ReceiptCaptureModel
    /// The window the app opened by itself, until it is answered (`takeTurn`).
    @State private var ownWindow: OwnWindow?
    /// How often it was asked for again (`askAgain`), part of its id: what UIKit refused SwiftUI never shows under the old one.
    @State private var asks = 0
    @State private var cashEntry: CashEntryModel?
    @State private var restoringExport = false
    /// Where the band was when it was tapped (from the screen's bottom edge to its word), so the intro's word lands
    /// there; nil when the header started the transition.
    @State private var bandLanding: CGFloat?
    private var base: AppTheme { appearanceScheme == .light ? .light : .dark }
    private var shownTheme: AppTheme { theme.theme(over: base) }
    private var palette: Palette { Palette(theme: shownTheme) }

    private enum OwnWindow: Identifiable {
        case fileCheck(LayoutRequest), categories, receipt(ReceiptQuestion), importReview

        var id: String {
            switch self {
            case let .fileCheck(request): request.id.uuidString
            case .categories: "categories"
            case .importReview: "importReview"
            case let .receipt(question): question.presentationID.uuidString
            }
        }
    }

    private struct AskedWindow: Identifiable {
        let window: OwnWindow
        let ask: Int
        var id: String { "\(window.id) \(ask)" }
    }

    /// These models also serve work started by the previous view tree after an in-app language change.
    struct StoreModels {
        let holder: PhoneStoreHolder
        let imports: ImportStore
        let outbox: BankOutbox
        let phoneData: PhoneDataModel
        let receipts: ReceiptCaptureModel

        init(dashboard: DashboardStore, outbox: BankOutbox) {
            self.outbox = outbox
            imports = ImportStore(dashboard: dashboard, outbox: outbox)
            holder = PhoneStoreHolder(dashboard: dashboard, imports: imports, outbox: outbox)
            phoneData = PhoneDataModel(holder: holder)
            receipts = ReceiptCaptureModel { [holder] in holder.phone }
            holder.onStoreDeletionStarted = { [weak receipts] in receipts?.storeDeletionStarted() }
            holder.onStoreDeleted = { [weak phoneData] in
                phoneData?.exportClosed()
                ImportFileReader.clearInbox()
            }
            // A kept receipt has a line in the import result and a fresh dashboard.
            receipts.saved = { [imports] line in
                imports.showReceiptResult(line)
                await dashboard.reloadAfterTransactionChange()
            }
        }
    }

    private static let liveModels = StoreModels(
        dashboard: DashboardStore(widgetPublisher: WidgetSnapshotPublisher(),
                                  sums: PaymentSums(defaults: .standard), clock: Date.init),
        outbox: BankOutbox(file: PhoneStorage.standard.bankOutboxURL)
    )

    private let testingOpenURL: ((@escaping (URL) -> Void, @escaping () -> TourModel?) -> Void)?

    /// - Parameter testing: the tests' own store, cover and way in for links.
    /// - Parameter testingOpenURL: gives the test host the open-URL handler and the current tour.
    /// - Parameter defaults: where red mode's flag is kept (the tests' own, so no other test sees it move).
    init(lockWindow: LockWindow, arguments: [String] = LaunchArguments.current,
         testing: (models: StoreModels, cover: DashboardCover, taps: MessageTapRouter)? = nil,
         defaults: UserDefaults = .standard,
         testingOpenURL: ((@escaping (URL) -> Void, @escaping () -> TourModel?) -> Void)? = nil) {
        self.lockWindow = lockWindow
        self.testingOpenURL = testingOpenURL
        taps = testing?.taps ?? .shared
        var sample = false
        var phoneSample = false
        #if DEBUG
        phoneSample = arguments.contains("-samplePhone") || arguments.contains("-samplePhoneEmpty")
        sample = arguments.contains("-sampleData") || phoneSample
        let debugLaunch = DebugLaunch.isTesting || sample
        #endif
        let redKey = ThemeState.key(arguments: arguments)
        _rememberedRed = AppStorage(wrappedValue: false, redKey, store: defaults)
        // A sample's flag starts as `-sampleRed` says (`ThemeState.startSample`). Light or dark in screenshots:
        // `-appearance light|dark`.
        var initialTheme = ThemeState(red: defaults.bool(forKey: redKey))
        var pausedProgress: Double?
        #if DEBUG
        if sample {
            if let index = arguments.firstIndex(of: "-sampleIntroProgress"), arguments.indices.contains(index + 1),
               let progress = Double(arguments[index + 1]), progress.isFinite {
                let clamped = min(1, max(0, progress))
                pausedProgress = clamped
                initialTheme.send(.band, reduceMotion: false)
                initialTheme.advance(to: clamped)
            }
        }
        if sample, arguments.contains("-sampleIntro"), pausedProgress == nil {
            initialTheme.send(.band, reduceMotion: false)
        }
        #endif
        _theme = State(initialValue: initialTheme)
        pausedIntroProgress = pausedProgress
        let models: StoreModels
        #if DEBUG
        messagesActive = !debugLaunch
        if debugLaunch {
            let fixture = sample && !phoneSample ? (try? Dashboard.sample()) : nil
            let sums = PaymentSums(choices: SumChoices(everywhere: LaunchArguments.value("-sampleSums") == "on"))
            let pinned = LaunchArguments.value("-openedOn").flatMap { ReceiptDay.date($0) }
            let clock: () -> Date = pinned.map { day in { day } } ?? Date.init
            let dashboard = DashboardStore(sample: fixture, widgetPublisher: .temporary(), sums: sums, clock: clock)
            models = testing?.models ?? StoreModels(dashboard: dashboard, outbox: .sample())
        } else {
            models = Self.liveModels
        }
        #else
        messagesActive = true
        models = Self.liveModels
        #endif
        _receipts = State(initialValue: models.receipts)
        let cover = testing?.cover ?? DashboardCover(layout: .forLaunch(arguments: arguments))
        _cover = State(initialValue: cover)
        _store = State(initialValue: models.holder.dashboard)
        _imports = State(initialValue: models.imports)
        _holder = State(initialValue: models.holder)
        _phoneData = State(initialValue: models.phoneData)
        _outbox = State(initialValue: models.outbox)
        _sampleActive = State(initialValue: sample)
        _samplePhone = State(initialValue: phoneSample)
        #if DEBUG
        if phoneSample, let index = arguments.firstIndex(of: "-openSheet"), arguments.indices.contains(index + 1) {
            cover.showsSettings = arguments[index + 1] == "settings"
        }
        if phoneSample {
            let side: DashboardSide = arguments.contains("-sampleIncome") ? .income : .expenses
            var place = DashboardPlace(current: !arguments.contains("-sampleOverview"), side: side)
            if let index = arguments.firstIndex(of: "-sampleCategory"), arguments.indices.contains(index + 1) {
                place.path = [.categoryPage(arguments[index + 1], side: side, month: nil, id: nil)]
                if let month = arguments.firstIndex(of: "-sampleMonth"), arguments.indices.contains(month + 1) {
                    var list = DashboardRoute(category: arguments[index + 1], side: side, month: arguments[month + 1])
                    list.notCounted = arguments.contains("-sampleNotCountedList")
                    place.path.append(list)
                }
            }
            if arguments.contains("-sampleForeignList"), let index = arguments.firstIndex(of: "-sampleMonth"),
               arguments.indices.contains(index + 1) {
                var list = DashboardRoute(category: "", side: side, month: arguments[index + 1])
                list.foreignCurrency = true
                place.path = [list]
            }
            if let month = LaunchArguments.value("-openMonthPage") {
                place.current = false
                place.path = [DashboardRoute(monthPage: month, side: .expenses)]
            }
            if let month = LaunchArguments.value("-openAllPayments") {
                place.current = false
                place.path = [.allPayments(month: month)]
            }
            if let month = LaunchArguments.value("-openAccounts") { place.path = [.accounts(month: month)] }
            // `-openMonthSide <YYYY-MM>`: that month's page on the side (`-sampleIncome`: Income); `-openCategory <name>`:
            // the category's page on that side, on `-sampleMonth <YYYY-MM>` where given, after the month's page if any;
            // `-categoryPeriod <YYYY|all>`: counting that period, as History opens it.
            if let month = LaunchArguments.value("-openMonthSide") { place.path = [.monthCategories(month: month, side: side)] }
            if let name = LaunchArguments.value("-openCategory") {
                let period: HistoryPeriod? = LaunchArguments.value("-categoryPeriod").flatMap { value in
                    value == "all" ? .all : Int(value).map(HistoryPeriod.year)
                }
                let page = DashboardRoute.categoryPage(name, side: side, month: LaunchArguments.value("-sampleMonth"), id: nil,
                                                       period: period)
                place.path = (LaunchArguments.value("-openMonthSide") == nil ? [] : place.path) + [page]
            }
            if let day = LaunchArguments.value("-openDay") {
                let side: DashboardSide = LaunchArguments.value("-daySide") == "income" ? .income : .expenses
                place.day = DayRoute(date: day, side: side)
            }
            if arguments.contains("-openSearch") { place.path = [.search] }
            if let opened = LaunchArguments.value("-openFixedCosts") {
                let side: DashboardSide = opened == "income" ? .income : .expenses
                place.current = false
                place.side = side
                place.path = [.fixedCosts(side)]
            }
            // `-openCash`: the Cash page (this month's; `-cashMonth <YYYY-MM>` another; with `-sampleOverview` its months).
            if arguments.contains("-openCash") {
                let month = LaunchArguments.value("-cashMonth") ?? String(LedgerExport.day(.now).prefix(7))
                place.path = [DashboardRoute(category: "", side: .expenses, month: place.current ? month : nil, cash: true)]
            }
            cover.showLaunched(place, arguments: arguments)
        }
        // Screenshots: `-openGuide list|<bank id>` (the guide), `-tour <step>` (the tour at that step, 1–25).
        if sample, LaunchArguments.value("-openGuide") != nil { _showsGuide = State(initialValue: true) }
        if sample { models.holder.holdForSample() }
        if sample && !phoneSample {
            if let index = arguments.firstIndex(of: "-openSheet"), arguments.indices.contains(index + 1) {
                cover.showsSettings = arguments[index + 1] == "settings"
            }
            if arguments.contains("-sampleImportFailed") { models.imports.seedDebugImportFailure() }
            if arguments.contains("-sampleImportResult") {
                models.imports.show("12 new transactions imported, 1 skipped", success: true)
            }
            let side: DashboardSide = arguments.contains("-sampleIncome") ? .income : .expenses
            var place = DashboardPlace(current: !arguments.contains("-sampleOverview"), side: side)
            if let index = arguments.firstIndex(of: "-sampleCategory"), arguments.indices.contains(index + 1) {
                let name = arguments[index + 1]
                var routes: [DashboardRoute] = [.categoryPage(name, side: side, month: nil, id: nil)]
                if let index = arguments.firstIndex(of: "-sampleMonth"), arguments.indices.contains(index + 1) {
                    routes.append(DashboardRoute(category: name, side: side, month: arguments[index + 1]))
                }
                place.path = routes
            }
            cover.showLaunched(place, arguments: arguments)
        }
        // `-tab month|history|search` on the person's own store too.
        if !sample, let tab = DashboardTab(launch: arguments) { cover.tab = tab }
        #endif
    }

    var body: some View {
        GeometryReader { geometry in
            Group {
                switch mainScreen {
                case .tour:
                    // The tour or Look around in place of the dashboard; the person's own stays as it was, untouched.
                    if let tour, tour.guided {
                        TourScreen(tour: tour, palette: palette, band: tourBand(in: geometry)) { route, openSettings in
                            header(route, in: tour.world?.dashboard, imports: route == nil ? tourImport(tour) : nil,
                                   search: route == nil ? tourSearch(tour) : nil, openSettings: openSettings)
                        }
                        .transition(.opacity)
                    } else if let tour {
                        LookAroundScreen(tour: tour, palette: palette, band: tourBand(in: geometry)) { route in
                            header(route, in: tour.world?.dashboard, openSettings: tour.openSettings)
                        }
                        .transition(.opacity)
                    }
                case .opening:
                    // The phone's store is opening, or did not open.
                    VStack(spacing: 0) {
                        header()
                        StoreStatusScreen(holder: holder, palette: palette)
                    }
                case .firstScreen where redesign:
                    FirstRunScreen(imports: imports, band: band(in: geometry), restoreProblem: phoneData.problem,
                                   importChoices: phoneImportChoices, openGuide: { showsGuide = true },
                                   lookAround: startLookAround, canRestore: phoneData.canRestore,
                                   dataBusy: phoneData.isWorking, restore: { restoringExport = true },
                                   openSettings: { cover.showsSettings = true })
                case .firstScreen, .dashboard:
                    dashboard(in: geometry)
                }
            }
            // Either first screen clears the previous tab, pages and chosen month before the next import.
            .onChange(of: mainScreen == .firstScreen, initial: true) { _, first in
                if first { cover.showStart(in: store) }
            }
            .foregroundStyle(AresiumColor.ink).background { Wall(palette: palette) }
            .holdsColorScheme(palette.red ? .dark : nil)      // red mode: dark status bar, sheets and keyboard
            .allowsHitTesting(!theme.isAnimating)
            .overlay {
                if let transition = theme.transition {
                    // Without a tapped band (the header, the DEBUG intro arguments): where the band sits at the end.
                    AresiumIntro(transition: transition, target: transition.entering ? .red : base,
                                 landing: bandLanding ?? geometry.safeAreaInsets.bottom + WordmarkEnd.below,
                                 pausedProgress: pausedIntroProgress)
                        .id(transition.id)
                }
            }
            .task(id: theme.transition?.id) { await runTransition() }
            .onChange(of: reduceMotion) { _, reduced in
                if reduced { theme.finishImmediately() }
            }
            .onChange(of: theme.red) { _, red in
                rememberedRed = red                         // a sample's own flag in a sample
                store.setWidgetRedMode(red)
            }
            // Red mode's flag set elsewhere (Wine on Settings → Appearance, offered by the redesign's look).
            .onChange(of: rememberedRed) { _, red in theme.follow(red: red) }
            .task(id: locale) {
                guard !sampleActive else { return }
                if holder.state == .open {
                    // A language restart keeps the store and builds its dashboard in the new language.
                    store.showReview(month: nil)
                    await store.reloadAfterTransactionChange(language: AppLanguage.preferred([locale.identifier]))
                } else {
                    await holder.start()
                }
            }
            .task { await outbox.sendWaiting() }
            #if DEBUG
            .task { await startPhoneSample() }
            .task(id: store.dashboard == nil) {
                // `-sampleIncome` without a page: the income side of the month shown, which only a page shows in Numbers
                // (the Month screen shows both sides).
                guard sampleActive, !redesign, layout.start == .numbers, cover.tab == .month, place.path.isEmpty,
                      let month = store.currentMonth, LaunchArguments.current.contains("-sampleIncome") else { return }
                place.path = [DashboardRoute(monthPage: month.key, side: .income)]
            }
            #endif
            .onChange(of: scenePhase) { _, phase in
                if phase == .background { cover.appLeft(store) }
                if phase == .active {
                    store.appReturned()
                    let generation = outbox.generation
                    Task {
                        await holder.retry()
                        await store.refreshOnForeground()
                        await outbox.sendWaiting(generation: generation)
                    }
                }
            }
            .task { store.setWidgetRedMode(theme.red) }
            .onChange(of: holder.state) { old, new in
                if old == .open, new != .open {
                    closeStoreScreens()
                }
                if new == .open { Task { await imports.storeOpened() } }
            }
            .onChange(of: lock.isOn) { _, on in
                if !on { store.republishWidget() }            // the lock kept no numbers for the widgets
            }
            .onChange(of: lock.isLocked) { _, locked in
                guard !locked, !heldFiles.isEmpty else { return }
                let files = heldFiles
                heldFiles = []
                receiveSharedFiles(files, generation: heldFilesGeneration)
            }
            .onOpenURL(perform: route)
            .onAppear { testingOpenURL?(route, { tour }) }
            .overlay(alignment: .bottom) {
                // The live tabs show these above their bar. Look around has its own feedback.
                if mainScreen != .dashboard, mainScreen != .tour || tour?.guided == true {
                    bottomNotices
                }
            }
            .fileDrops(enabled: takesDrops, palette: palette, dropped: receiveDropped)
            .sheet(isPresented: $cover.showsSettings, onDismiss: importPickedInGuide) {
                SettingsScreen(app: SettingsApp(name: "Aresium", accent: Palette.appAccent,
                                                licences: [.marcellus(), .shopList(), .localPlaces()] + BundledLicence.enginePackages()),
                               identity: .aresium, sample: sampleActive) {
                    // Look and Lists open their own pages; data, the lock and messages stay on the first page.
                    SettingsPagesSection(holder: holder, sums: holder.phone != nil ? store.sums : nil, redesign: redesign) {
                        DashboardSettingsSection(layout: layout, chooseLayout: { openChooser(from: .settings) },
                                                 splitBar: splitBar)
                    }
                    if holder.phone != nil { PhoneSettingsSection(holder: holder, data: phoneData, palette: palette) }
                    LockSettingsSection(lock: lock).makesWay()
                    if holder.phone != nil, let messages = store.messages {
                        MessagesSettingsSection(messages: messages, lock: lock)
                    }
                } help: {
                    NavigationLink {
                        BankGuideList(importing: guideImport { cover.showsSettings = false }, outbox: outbox)
                    } label: {
                        SettingsRow(symbol: "building.columns", title: String(localized: "File from your bank"))
                    }
                    .buttonStyle(SettingsRowStyle())
                    SettingsDivider()
                    if redesign {
                        Button {
                            cover.showsSettings = false
                            startLookAround()
                        } label: {
                            SettingsRow(symbol: "eye", title: String(localized: "Sample data"), trailing: .none)
                        }
                        .buttonStyle(SettingsRowStyle())
                        .accessibilityIdentifier("settingsLookAround")
                    } else {
                        Button {
                            cover.showsSettings = false
                            startTour()
                        } label: {
                            SettingsRow(title: String(localized: "Tour of Aresium"),
                                        subtitle: String(localized: "With made-up sample data"), trailing: .none)
                        }
                        .buttonStyle(SettingsRowStyle())
                    }
                }
                .offersWineOnlyWhileShown()
                .settingsRowsOnWall()
            }
            .background {
                LayoutChooserWindow(content: cover.chooser.map { layoutChooser($0, in: geometry) }, locked: lock.isLocked)
            }
            .sheet(isPresented: $showsGuide, onDismiss: importPickedInGuide) {
                BankGuideSheet(importing: guideImport { showsGuide = false }, outbox: outbox)
            }
            .sheet(item: Binding(get: { openOwnWindow.map { AskedWindow(window: $0, ask: asks) } },
                                 set: { if $0 == nil { ownWindowClosed() } })) { asked in
                if let phone = holder.phone {
                    switch asked.window {
                    case let .fileCheck(request):
                        FileCheckSheet(model: FileCheckModel(request: request, phone: phone, imports: imports), palette: palette)
                    case .categories:
                        NavigationStack {
                            CategoryPickerScreen(model: CategoryPickerModel(phone: phone) {
                                await store.reloadAfterTransactionChange()
                            }, afterImport: imports.asksForCategories, done: categoryListClosed)
                        }
                        .presentationBackground(AresiumColor.ground)
                    case .importReview:
                        NavigationStack {
                            ImportReviewScreen(model: ImportReviewModel(phone: phone)) {
                                await store.reloadAfterTransactionChange()
                            }
                        }
                        .presentationBackground(AresiumColor.ground)
                    case let .receipt(question):
                        ReceiptQuestionSheet(question: question, phone: phone, palette: palette) { result in
                            if case .refused(_, nil) = result { imports.showReceiptResult(result.line) }
                            if result.question == nil { await store.reloadAfterTransactionChange() }
                        }
                    }
                }
            }
            .background {
                // Import data's file picker, on a view of its own (one file picker per view; the restore's is below).
                Color.clear
                    .fileImporter(isPresented: $picksFiles, allowedContentTypes: importTypes,
                                  allowsMultipleSelection: true) { result in
                        switch result {
                        case let .success(urls): if !urls.isEmpty { Task { await imports.receive(urls) } }
                        case let .failure(error): imports.show(error.localizedDescription, success: false)
                        }
                    }
            }
            .receiptCapture(receipts, palette: palette)
            .cashEntry($cashEntry, saved: cashEntrySaved)
            .fileImporter(isPresented: $restoringExport, allowedContentTypes: [.json]) { result in
                if case let .success(url) = result { Task { await phoneData.restore(from: url) } }
            }
        }
        .onChange(of: taps.openedURL, initial: true) { _, _ in
            if let url = taps.take() { route(url) }
        }
        .onChange(of: tour != nil) { _, touring in store.messages?.setTour(touring) }
        .onChange(of: place.quickSort != nil) { _, open in if open { imports.quickSortOfferAnswered() } }
        .onChange(of: quickSortOfferExpired) { _, expired in if expired { imports.quickSortOfferAnswered() } }
        .task(id: somethingWaits) {
            guard somethingWaits else { return }
            while !Task.isCancelled {
                takeTurn()
                try? await Task.sleep(for: .milliseconds(50))
            }
        }
        .onChange(of: openOwnWindow == nil) { _, answered in if answered { ownWindow = nil } }
        .background { LockWindowReader(lockWindow: lockWindow) }
        .readsWindows(cover.windows)
        .asksForWindow({ askedWindows }, again: askAgain)
        .environment(\.dashboardCover, cover)
        .environment(\.showsSplitBar, splitBar.wrappedValue)
        .task { store.installMessages(lock: lock, active: messagesActive) }
        .task { handOverForgotCode() }
        // Clean up tour folders left by earlier launches.
        .task { if tour == nil { TourWorld.removeLeftovers() } }
        .onChange(of: tour?.phase == .ended) { _, ended in
            if ended { withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) { tour = nil } }
        }
        #if DEBUG
        .task { await startDebugTour() }
        .task(id: store.dashboard == nil) {
            // `-openLayouts start|settings`: the chooser, over the start screen or over Settings.
            guard sampleActive, store.dashboard != nil, let origin = LaunchArguments.value("-openLayouts") else { return }
            try? await Task.sleep(for: .seconds(1))
            openChooser(from: origin == "settings" ? .settings : .start)
        }
        #endif
    }

    /// The person's dashboard: the first screen on Month's stack, or the three tabs; over either, once, the windows its pages
    /// ask for, over the place of the tab shown.
    private func dashboard(in geometry: GeometryProxy) -> some View {
        ZStack {
            if mainScreen == .firstScreen {
                DashboardStack(store: store, palette: palette, place: $cover.places.month, layout: layout,
                               graphMoves: graphMoves, band: band(in: geometry),
                               openGuide: { showsGuide = true }) { route in
                    header(route, dropPoint: takesDrops)
                } root: {
                    PhoneFirstScreen(imports: imports, palette: palette, band: band(in: geometry),
                                     restoreProblem: phoneData.problem, importChoices: phoneImportChoices,
                                     startTour: startTour, openGuide: { showsGuide = true },
                                     restore: { restoringExport = true })
                }
            } else {
                DashboardShell(cover: cover, store: store, palette: palette, layout: layout, graphMoves: graphMoves,
                               band: band(in: geometry), showsSearch: store.offersSearch,
                               chooseLayout: offersChooser ? { openChooser(from: .start) } : nil,
                               openGuide: { showsGuide = true }, openSettings: { cover.showsSettings = true }) { route in
                    if route != nil || !redesign {
                        header(route, imports: route == nil ? dashboardImport : nil,
                               search: route == nil && store.offersSearch ? { cover.open(.search, in: cover.tab) } : nil,
                               dropPoint: takesDrops,
                               chooseLayout: route == nil && offersChooser ? { openChooser(from: .start) } : nil)
                    }
                } month: {
                    if redesign {
                        monthRoot
                    } else {
                        VStack(spacing: 0) {
                            if imports.paymentsToCheck > 0 {
                                ListCard(symbol: "doc.on.doc", title: ImportPresentation.openChecks(imports.paymentsToCheck),
                                         line: ImportPresentation.checkLine(), palette: palette, open: imports.reviewPayments)
                                    .fixedSize(horizontal: false, vertical: true)   // its words wrap, never cut
                                    .padding(.horizontal, 18).padding(.top, 4).padding(.bottom, 8)
                            }
                            StartScreen(store: store, palette: palette, current: .constant(true),
                                        side: $cover.places.month.side, layout: layout, graphMoves: graphMoves,
                                        band: band(in: geometry), picksRange: false, rest: .keeps(cover.startScroll),
                                        openGuide: { showsGuide = true }, openDay: { place.day = $0 },
                                        openCategories: { place.choosesCategories = true }, openImports: openImports) {
                                cover.open($0, in: .month)
                            }
                        }
                    }
                } history: {
                    StartScreen(store: store, palette: palette, current: .constant(false),
                                side: $cover.places.history.side, layout: layout, graphMoves: graphMoves,
                                band: band(in: geometry), picksRange: false,
                                openGuide: { showsGuide = true }, openDay: { place.day = $0 },
                                openCategories: { place.choosesCategories = true }, openImports: openImports) {
                        cover.open($0, in: .history)
                    }
                } bottom: {
                    bottomNotices
                }
            }
        }
        .dashboardWindows(store: store, palette: palette, shown: $cover.place, every: cover.everyPlace)
    }

    /// The import's result and offers, and a restore's problem, at the bottom of the screen (above the tab bar on the tabs).
    private var bottomNotices: some View {
        ZStack(alignment: .bottom) {
            ImportFeedback(store: imports, palette: palette, offer: reminderOffer, quickSort: quickSortOffer) {
                showsGuide = true
            }
            // A restore from the first screen shows its problem there.
            if let problem = phoneData.problem, !cover.showsSettings, mainScreen != .firstScreen {
                Text(problem).font(Font.system(.footnote, weight: .medium)).foregroundStyle(FormButtonStyle.dangerInk).padding(18)
            }
        }
    }

    /// Bank formats supported by the bundled engine.
    private var importTypes: [UTType] { PhoneImportTypes.all }

    /// The guide's Choose file: the file picker for this mode; the files are imported once the guide's sheet has closed
    /// (`close`, then `importPickedInGuide`), so the import's own windows can show.
    private func guideImport(close: @escaping () -> Void) -> GuideImport {
        GuideImport(types: importTypes) { result in
            switch result {
            case let .success(urls): pickedInGuide = urls
            case let .failure(error): imports.show(error.localizedDescription, success: false)
            }
            close()
        }
    }

    private func importPickedInGuide() {
        guard !pickedInGuide.isEmpty else { return }
        let urls = pickedInGuide
        pickedInGuide = []
        Task { await imports.receive(urls) }
    }

    /// Widget links, notification taps and shared files all end the tour before opening the person's own store.
    private func route(_ url: URL) {
        tour?.end()
        if url.isFileURL {
            receiveFromOutside([url])
        } else if let link = AresiumURL(url: url) {
            cover.receive(link, in: store)
            if link == .importData, picksFiles { cover.forgetLink() }             // its file picker is open already
        }
    }

    /// Also while the window the app opened by itself or the file picker is asked for: another may come in its place.
    private var somethingWaits: Bool { cover.link != nil || nextOwnWindow != nil || openOwnWindow != nil || picksFiles }

    /// What waits for the screen comes one at a time and once no window is left: iOS opens none over another or while one
    /// still closes. First where something from outside leads, then what was asked for and never came, then what the app asks
    /// by itself.
    private func takeTurn() {
        guard holder.state == .open, !lock.isLocked, tour == nil || tour?.phase == .ended, cover.chooser == nil,
              !cover.windows.areOpen else { return }
        // A month needs the first dashboard, and holds nothing back until there is one.
        if let link = cover.link, link == .importData || store.dashboard != nil {
            if cover.follow(in: store) == .importData { picksFiles = true }
        } else if !cover.windows.askAgain(), let next = nextOwnWindow {
            ownWindow = next
        }
    }

    /// What was asked for and never came, as another window did: the file picker over the slot, as it has to be taken back first,
    /// the window the app opened by itself as a new one.
    private func askAgain() {
        if picksFiles {
            picksFiles = false
            cover.receive(.importData, in: store)
        } else if openOwnWindow != nil {
            asks += 1
        }
    }

    /// The one way in for files from outside Aresium (the share sheet's and AirDrop's Inbox copies, a drop's copies):
    /// the import as for a shared file, which removes the copies once read; held while the lock is on, imported once it
    /// is unlocked.
    private func receiveFromOutside(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        let generation = holder.storeGeneration.current
        if lock.isLocked {
            if heldFilesGeneration != generation {
                ImportFileReader.removeSharedCopies(heldFiles)
                heldFiles.removeAll()
                heldFilesGeneration = generation
            }
            heldFiles.append(contentsOf: urls)
        } else {
            receiveSharedFiles(urls, generation: generation)
        }
    }

    private func receiveSharedFiles(_ urls: [URL], generation: Int) {
        cover.makeWay(in: store)
        Task {
            guard generation == holder.storeGeneration.current else {
                ImportFileReader.removeSharedCopies(urls)
                return
            }
            await imports.receive(urls, source: .shared)
        }
    }

    private func receiveDropped(_ copies: [URL], failed: Int) {
        if copies.isEmpty, failed > 0 {
            imports.show(String(localized: "The dropped file could not be read."), success: false)
        }
        receiveFromOutside(copies)
    }

    /// Whether the main screen takes dropped files now (`FileDrop.targetOn`).
    private var takesDrops: Bool {
        FileDrop.targetOn(screen: mainScreen, storeOpen: holder.phone != nil, locked: lock.isLocked)
    }

    /// The new look's Month screen at the Month tab's root: its "N payments to check" is its own notice, so the
    /// start screen's card above it does not show. A link to the newest month or to a month shows it from its top.
    private var monthRoot: some View {
        MonthRootScreen(store: store, paymentsToCheck: imports.paymentsToCheck,
                        imports: dashboardImport, dropPoint: takesDrops, wine: theme.red, toTop: cover.monthRootLinks,
                        actions: MonthRootActions(open: { cover.open($0, in: .month) },
                                                  chooseCategories: { cover.places.month.choosesCategories = true },
                                                  reviewPayments: imports.reviewPayments,
                                                  openImports: openImports,
                                                  openSettings: { cover.showsSettings = true },
                                                  openHistory: { cover.tab = .history },
                                                  band: {
            // Wine on or off at once: the window, its sheets and the cover follow red mode's flag.
            guard !theme.isAnimating else { return }
            theme.send(.band, reduceMotion: true)
        }))
    }

    private func openImports() {
        guard holder.phone != nil else { return }
        phoneData.opensImports = true
        cover.showsSettings = true
    }

    private func startTour() {
        guard tour == nil else { return }
        cover.forgetLink()
        let model = TourModel(layout: layout, newLook: redesign)
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) { tour = model }
        Task { await model.start() }
    }

    /// Look around with sample data (First run, Settings → Help): the tabs over a made-up store of its own, in the slot
    /// the tour uses, so everything that ends the tour or waits for it does the same for it.
    private func startLookAround() {
        guard tour == nil else { return }
        cover.forgetLink()
        let model = TourModel.lookAround()
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) { tour = model }
        Task { await model.start() }
    }

    /// The band in the tour: the word ends its screens as everywhere, but red mode is not part of the tour.
    private func tourBand(in geometry: GeometryProxy) -> AresiumBand {
        AresiumBand(palette: palette, width: geometry.size.width, hidden: theme.isAnimating) { _ in }
    }

    #if DEBUG
    /// Screenshots: `-tour <step>` starts the tour at that step (`TourStep`, 1–25; one its layout leaves out: at the next);
    /// `-tourSettings` opens its Settings; `-lookAround` starts Look around.
    private func startDebugTour() async {
        // `-lookAround`: Look around at launch.
        if sampleActive, tour == nil, LaunchArguments.current.contains("-lookAround") { return startLookAround() }
        guard sampleActive, tour == nil, let value = LaunchArguments.value("-tour"),
              let step = Int(value).flatMap(TourStep.init(rawValue:)) else { return }
        let model = TourModel(layout: layout, newLook: redesign)
        tour = model
        await model.start(at: step)
        if LaunchArguments.current.contains("-tourSettings") { model.openSettings() }
    }
    #endif

    /// What shows in place of the dashboard: the tour, the store's state, the first screen when the store is empty or
    /// the dashboard.
    private var mainScreen: MainScreen {
        MainScreen.choose(tour: tour?.phase, storeShown: showsDashboard,
                          phoneRecords: holder.phone.map { $0.summary.payments + $0.summary.receipts })
    }

    /// Import data (the first screen): the file picker, unless a window of the app's own is just coming up.
    private func importData() {
        if ownWindow == nil { picksFiles = true }
    }

    /// The Import (the first screen's Import data, the dashboard's import button): Choose file, Scan receipt,
    /// Choose receipt photo or Add cash.
    private var phoneImportChoices: ImportChoices {
        ImportChoices(chooseFile: importData, scanReceipt: receipts.scan, choosePhoto: receipts.choosePhoto,
                      addCash: addCash, paymentsToCheck: imports.paymentsToCheck, review: imports.reviewPayments)
    }

    /// Import → Add cash: the window for cash spent or received by hand.
    private func addCash() {
        guard let phone = holder.phone else { return }
        cashEntry = CashEntryModel(phone: phone)
    }

    /// Add cash saved: its line in the import's result banner, and the dashboard built again.
    private func cashEntrySaved(_ entry: LedgerReceipt) async {
        let line = entry.direction == .in ? String(localized: "Saved: cash received.") : String(localized: "Saved: cash spent.")
        imports.show(line, success: true)
        await store.reloadAfterTransactionChange()
    }

    /// What the app has to ask and wasn't answered yet, in this order.
    private var ownWindows: [OwnWindow] {
        guard let phone = holder.phone else { return [] }
        return [imports.layoutRequest.map(OwnWindow.fileCheck)].compactMap(\.self)
            + (imports.asksForCategories || cover.places.any(\.choosesCategories) ? [.categories] : [])
            + (imports.wantsPaymentReview ? [.importReview] : [])
            + phone.receiptQuestions.map(OwnWindow.receipt)
    }

    /// The one open. It stays until it is answered, whatever comes in meanwhile.
    private var openOwnWindow: OwnWindow? {
        ownWindow.flatMap { open in ownWindows.first { $0.id == open.id } }
    }

    /// The one that waits for its turn; a receipt's only once no import is under way.
    private var nextOwnWindow: OwnWindow? {
        guard openOwnWindow == nil, let next = ownWindows.first else { return nil }
        if imports.isBusy {
            if case .receipt = next { return nil }
            if case .importReview = next { return nil }
        }
        return next
    }

    /// Closed without an answer: the payments stay Not sorted, and that receipt waits (asked again only after the next import).
    private func ownWindowClosed() {
        switch ownWindow {
        case .categories: categoryListClosed()
        case let .receipt(question): holder.phone?.dismissQuestion(question)
        case .importReview: imports.closePaymentReview()
        case .fileCheck, nil: break
        }
    }

    /// The category list closed (Done, its question answered, or swiped away once something is ticked).
    private func categoryListClosed() {
        imports.categoriesClosed()
        cover.places.changeEach { $0.choosesCategories = false }
    }

    private var reminderOffer: ReminderOfferChoice? {
        guard let messages = store.messages else { return nil }
        let moment = ReminderOffer.Moment(messages: messages, imports: imports, tour: tour != nil, locked: lock.isLocked,
                                          window: windowOpen || nextOwnWindow != nil, quickSort: quickSortOffer != nil || place.quickSort != nil)
        guard ReminderOffer.shows(moment) else { return nil }
        return ReminderOfferChoice(interval: messages.preferences.interval,
                                   turnOn: { acceptReminderOffer(messages) },
                                   notNow: { messages.declineReminderOffer() })
    }

    /// A window of the app's is open or asked for (the dashboard's own windows aside, which `AppWindows` sees).
    private var windowOpen: Bool { askedWindows.contains { $0 != nil } || cover.chooser != nil }

    /// The app's windows that are open or asked for, each in its place (`asksForWindow`). The chooser has a window of its own.
    private var askedWindows: [AnyHashable?] {
        [cover.showsSettings, showsGuide, picksFiles, restoringExport, receipts.reading != nil, receipts.scanning,
         receipts.pickingPhoto, cashEntry != nil].map { $0 ? true : nil } + [openOwnWindow.map { AskedWindow(window: $0, ask: asks).id }]
    }

    private var quickSortOffer: QuickSortOfferChoice? {
        let moment = quickSortMoment
        guard holder.phone != nil, QuickSortOffer.shows(moment) else { return nil }
        return QuickSortOfferChoice(tally: moment.tally, goThrough: {
            imports.quickSortOfferAnswered()
            place.quickSort = QuickSortFlow(store: store)
        }, later: { imports.quickSortOfferAnswered() })
    }

    private var quickSortMoment: QuickSortOffer.Moment {
        QuickSortOffer.Moment(imports: imports, store: store, tour: tour != nil, locked: lock.isLocked,
                              window: windowOpen || nextOwnWindow != nil || place.quickSort != nil)
    }

    /// The import that set the offer left nothing Not sorted, or it was sorted since.
    private var quickSortOfferExpired: Bool {
        QuickSortOffer.expires(quickSortMoment, dashboardShown: store.dashboard != nil && holder.phone != nil)
    }

    /// The offer's Turn on: both messages on (iOS asks now, the first time); once iOS allowed them, a line in the
    /// result's place says where they are changed. Waiting for iOS's answer happens off the tap (`idle`).
    private func acceptReminderOffer(_ messages: AresiumMessages) {
        messages.acceptReminderOffer()
        Task {
            await messages.idle()
            // Never in place of a result that came meanwhile.
            if messages.authorization == .allowed, messages.preferences.enabled, imports.banner == nil, !imports.isBusy {
                imports.show(String(localized: "Messages are on. You can change them in Settings."), success: true)
            }
        }
    }

    private var showsDashboard: Bool { store.isSample || holder.state == .open }

    private func closeStoreScreens() {
        cashEntry = nil
        ownWindow = nil
        imports.closePaymentReview()
        pickedInGuide = []
        showsGuide = false
        cover.closeAll()
        picksFiles = false
        restoringExport = false
        tour?.end()
    }

    private func handOverForgotCode() {
        let holder = holder, lock = lock
        lockWindow.forgot = { try await holder.deleteLocalDataAndReset(lock) }
    }

    #if DEBUG
    /// `-samplePhone` / `-samplePhoneEmpty`: the made-up phone store, then the screens the arguments ask for.
    private func startPhoneSample() async {
        guard samplePhone, holder.phone == nil else { return }
        let arguments = LaunchArguments.current
        do {
            var (phone, storage) = try await PhoneSample.backend(empty: arguments.contains("-samplePhoneEmpty"))
            if arguments.contains("-sampleForeign") { _ = try await phone.importFiles([ForeignCurrencySample.file(now: .now)]) }
            if arguments.contains("-sampleImportChecks") {
                _ = try await phone.importFiles([
                    PhoneSample.importCheckOriginal(includeCounterparty: !arguments.contains("-sampleMergeCheck"))
                ])
            }
            if arguments.contains("-sampleEarlierImports") {
                var export = try await phone.export()
                if let biggest = export.imports.max(by: { $0.newCount < $1.newCount }) {
                    export.imports = export.imports.map { record in
                        guard record.id == biggest.id else { return record }
                        return LedgerImport(id: record.id, account: record.account, fileName: nil,
                                            importedAt: record.importedAt, earlier: true, newCount: 0, alreadyCount: 0,
                                            markedCount: 0)
                    }
                    (phone, storage) = try await PhoneSample.backend(empty: true)
                    try await phone.restore(export.encoded())
                }
            }
            if let leftOut = LaunchArguments.value("-sampleLeftOut") {
                for entry in try await phone.ledger.importList()
                where leftOut == "all" || (entry.record.fileName ?? "").localizedCaseInsensitiveContains(leftOut) {
                    try await phone.setImportLeftOut(entry.id, to: true)
                }
            }
            // Kept receipts before the store shows, so the first dashboard (and a page opened at launch) has them.
            if arguments.contains("-sampleReceipts") { try await PhoneSample.addReceipts(phone) }
            if arguments.contains("-sampleCash") { try await PhoneSample.addCash(phone) }
            if arguments.contains("-sampleShopReceipt") { try await PhoneSample.addShopReceipt(phone) }
            if arguments.contains("-sampleImportQuestion") { try await PhoneSample.addImportQuestions(phone) }
            if LaunchArguments.value("-sampleReceiptRefusal") == "list" {
                try await startReceiptRefusalSample(phone, inList: true)
            }
            await holder.showFixed(phone, storage: storage)
            store.installSampleMessages()
            SettingsTiming.startIfRequested()
            // `-importData`: the first screen's Import data at launch (the file picker).
            if arguments.contains("-importData") { importData() }
            // `-choosePhoto`: Import → Choose receipt photo at launch (the photo picker). Receipts (the simulator has no camera):
            // the made-up receipt read through the real Vision path and the engine, as a scanned one.
            if arguments.contains("-choosePhoto") { receipts.choosePhoto() }
            // `-addCash spent|received` without `-openCash`: Import → Add cash at launch (`-openPaidFrom`: its Paid from).
            if !arguments.contains("-openCash"), let direction = LaunchArguments.value("-addCash") {
                cashEntry = CashEntryModel(direction: direction == "received" ? .in : .out, phone: phone)
            }
            if arguments.contains("-sampleImportChecks") {
                imports.debugImport([PhoneSample.importCheckFile])
            }
            await startReceiptSample(phone, arguments: arguments)
            // `-sampleImport`: the made-up bank file imported as if picked; on `-samplePhoneEmpty` (no category chosen)
            // the category picker opens after it, as after a real import (`-sampleTick`, `-samplePickerDone` in it).
            if arguments.contains("-sampleImport") { imports.debugImport([TourData.bankFile(now: .now)]) }
            if arguments.contains("-sampleLayout"), let file = PhoneSample.unknownBankFile() {
                imports.debugImport([file])           // the window; `-sampleReading 2|columns` in it
            }
            if arguments.contains("-sampleFormat") { await showSampleFormat(phone) }
            await startQuickSortSample(arguments)
            if arguments.contains("-sampleImportResult") {
                let unread = LaunchArguments.value("-sampleUnread").flatMap(Int.init) ?? 0
                let result = PhoneImportResult(name: "Umsaetze-Girokonto.csv", added: 42, already: 3,
                                               skippedBookedCount: unread, sorted: 38, waiting: 4)
                imports.debugShowResult([result])
            }
        } catch {
            holder.debugShow(.failed(error.localizedDescription))
        }
    }

    private func startQuickSortSample(_ arguments: [String]) async {
        if arguments.contains("-sampleQuickSortOffer") { imports.debugOfferQuickSort() }
        guard arguments.contains("-openQuickSort") else { return }
        for _ in 0..<100 where store.dashboard == nil { try? await Task.sleep(for: .milliseconds(100)) }
        try? await Task.sleep(for: .milliseconds(400))
        let flow = QuickSortFlow(store: store)
        place.quickSort = flow
        try? await Task.sleep(for: .milliseconds(700))
        for _ in 0..<(LaunchArguments.value("-quickSortSkip").flatMap(Int.init) ?? 0) { flow.skip() }
        if let name = LaunchArguments.value("-quickSortSort") {
            try? await Task.sleep(for: .milliseconds(500))
            await flow.card?.sort(name)
        }
        if arguments.contains("-quickSortFinish") {
            while flow.card != nil { flow.skip() }
        }
    }

    private func startReceiptSample(_ phone: PhoneBackend, arguments: [String]) async {
        if let name = LaunchArguments.value("-sampleShopCorrection"),
           let change = ShopNames.change(read: ReceiptSample.shop, saved: name) {
            try? await phone.ledger.apply(change)
        }
        if LaunchArguments.value("-sampleReceiptRefusal") == "question" {
            try? await startReceiptRefusalSample(phone, inList: false)
        } else if arguments.contains("-sampleReceiptQuestion") {
            try? await PhoneSample.addQuestionPayments(phone)
            receipts.read([ReceiptPage(image: ReceiptSample.image())])
            await receipts.finished()
            if case let .checking(check)? = receipts.reading?.phase {
                check.method = .card
                await receipts.save(check)
            }
        } else if arguments.contains("-sampleReceipt") {
            receipts.read([ReceiptPage(image: ReceiptSample.image(shop: LaunchArguments.value("-sampleReceiptShop")))])
        } else if arguments.contains("-sampleReceiptUnsure") {
            receipts.read([ReceiptPage(image: ReceiptSample.unsureImage())])
        } else if arguments.contains("-sampleReceiptBlank") {
            receipts.read([ReceiptPage(image: ReceiptSample.blankImage())])
        }
    }

    /// `-sampleReceiptRefusal question|list`: another receipt takes the first of two matching payments.
    private func startReceiptRefusalSample(_ phone: PhoneBackend, inList: Bool) async throws {
        try await PhoneSample.addQuestionPayments(phone)
        let draft = ReceiptDraft(date: "2025-10-26", shop: "MUSTERMARKT LINDE", total: 27.65, currency: "EUR",
                                 method: .card, category: "groceries", categorySource: .starter, rows: [], from: "text")
        if inList {
            guard case .question(let question) = try await phone.saveReceipt(draft),
                  let first = question.options.first else { return }
            phone.beforeWork = { [weak phone] work in
                guard work == .joinReceipt, let phone else { return }
                phone.beforeWork = nil
                let other = draft.receipt()
                try await phone.ledger.addReceipt(other)
                _ = try await phone.ledger.applyReceiptChoice(other, paymentID: first.id)
            }
        } else {
            receipts.read([ReceiptPage(image: ReceiptSample.image())])
            await receipts.finished()
            guard case .checking(let check)? = receipts.reading?.phase else { return }
            check.method = .card
            await receipts.save(check)
            guard case .asking(let question)? = receipts.reading?.phase,
                  let first = question.options.first else { return }
            let other = draft.receipt()
            try await phone.ledger.addReceipt(other)
            try await phone.join(receipt: other, to: first.id)
            await receipts.answer(question, with: first.id)
        }
    }

    /// `-sampleFormat`: the made-up unknown bank's file, confirmed as the engine reads it first, imported for real: the
    /// result with the send card. `-formatBank <name>` types the name, `-formatPhase sending|sent|kept|refused|badName`
    /// shows a state (`-formatMessage <text>`: the server's refusal), `-openFormatDetails` opens "What is sent?",
    /// `-formatFocus` the keyboard on the name.
    private func showSampleFormat(_ phone: PhoneBackend) async {
        guard let file = PhoneSample.unknownBankFile(),
              let layout = try? await phone.engine.readings(file.data, layouts: []).first?.layout else { return }
        try? await phone.saveLayout(layout)
        imports.debugImport([file])
        for _ in 0..<50 where imports.banner?.share == nil { try? await Task.sleep(for: .milliseconds(100)) }
        guard let card = imports.banner?.share else { return }
        if let bank = LaunchArguments.value("-formatBank") { card.bank = bank }
        switch LaunchArguments.value("-formatPhase") {
        case "sending": card.debugPhase(.sending)
        case "sent": card.debugPhase(.sent)
        case "kept": card.debugPhase(.kept)
        case "refused": card.debugPhase(.refused(LaunchArguments.value("-formatMessage") ?? BankFormatCard.refusedLine()))
        case "badName": card.debugProblem(LaunchArguments.value("-formatMessage") ?? BankFormatCard.refusedLine())
        default: break
        }
    }
    #endif

    /// The band that ends each screen's scroll content; tapping it enters or leaves the special mode.
    private func band(in geometry: GeometryProxy) -> AresiumBand {
        let screenHeight = geometry.size.height + geometry.safeAreaInsets.top + geometry.safeAreaInsets.bottom
        return AresiumBand(palette: palette, width: geometry.size.width, hidden: theme.isAnimating) { wordFrame in
            guard !theme.isAnimating else { return }
            bandLanding = screenHeight - wordFrame.maxY
            theme.send(.band, reduceMotion: reduceMotion)
        }
    }

    @MainActor
    private func runTransition() async {
        guard let transition = theme.transition, pausedIntroProgress == nil else { return }
        let haptic = UIImpactFeedbackGenerator(style: .soft)
        haptic.prepare()
        let hero = transition.entering ? 0.26 : 0.30
        let clock = ContinuousClock()
        let start = clock.now
        do {
            try await clock.sleep(until: start.advanced(by: .seconds(IntroTimeline.duration * hero)))
            guard theme.transition?.id == transition.id else { return }
            haptic.impactOccurred()
            try await clock.sleep(until: start.advanced(by: .seconds(IntroTimeline.duration * IntroTimeline.swapAt)))
            theme.advance(to: IntroTimeline.swapAt)
            try await clock.sleep(until: start.advanced(by: .seconds(IntroTimeline.duration)))
            theme.advance(to: 1)
        } catch is CancellationError {
            // A changed Reduce Motion preference finishes the transition and cancels this clock.
        } catch {
            theme.finishImmediately()
        }
    }

    /// The start screen's Import menu. The bundled sample shows the unavailable action.
    private var dashboardImport: ScreenHeader.Import {
        ScreenHeader.Import(store: imports, choices: holder.phone == nil ? nil : phoneImportChoices)
    }

    /// The tour's import button: every item only answers its step (`ImportChoices.tour`).
    private func tourImport(_ tour: TourModel) -> ScreenHeader.Import? {
        guard let world = tour.world else { return nil }
        return ScreenHeader.Import(store: world.imports, choices: .tour { tour.importTapped() })
    }

    private func tourSearch(_ tour: TourModel) -> (() -> Void)? {
        guard tour.world?.dashboard.offersSearch == true else { return nil }
        return {
            var place = tour.place
            place.open(.search)
            tour.update(place)
        }
    }

    /// A screen's header; the tour's screens name its store (`in`) and open its own Settings. `imports`: the start
    /// screen's import button; `search`: its search .
    @ViewBuilder private func header(_ route: DashboardRoute? = nil, in dashboard: DashboardStore? = nil,
                        imports: ScreenHeader.Import? = nil, search: (() -> Void)? = nil, dropPoint: Bool = false,
                        chooseLayout: (() -> Void)? = nil, openSettings: (() -> Void)? = nil) -> some View {
        let store = dashboard ?? store
        let category = route.flatMap { route -> Category? in
            if route.foreignCurrency { return ForeignCurrencyRow.tile() }
            return route.cash || route.monthPage != nil || route.accountsMonth != nil || route.overview || route.fixedCosts ? nil
                : store.category(route.category, side: route.side)
        }
        let subtitle: String? = route.flatMap { route -> String? in
            if route.accountsMonth != nil { return nil }
            if route.search { return nil }
            if route.fixedCosts { return nil }
            if route.monthPage != nil || route.overview { return String(localized: "Expenses and income") }
            if route.name != nil && route.month == nil { return String(localized: "All payments") }
            // The Cash page: its month, or its months (Overview).
            if route.cash { return route.month.map { store.monthTitle($0) } ?? String(localized: "By month") }
            if let key = route.month {
                // The month alone: the page is a list of payments already.
                return store.dashboard?.months.first { $0.key == key }?.title() ?? key
            }
            return route.side == .income ? String(localized: "Monthly income") : String(localized: "Monthly spend")
        }
        let title = route.map { route in
            if route.search { return String(localized: "Search") }
            if route.fixedCosts { return FixedCostWords.title(route.side) }
            if route.accountsMonth != nil { return String(localized: "Accounts") }
            if let month = route.monthPage { return store.monthTitle(month) }
            if route.overview { return String(localized: "Overview") }
            if route.foreignCurrency { return ForeignCurrencyRow.title() }
            if let name = route.name { return name.shownTitle(newest: store.dashboard?.nameGroups?[name.key]?.newestPayment) }
            return route.cash ? String(localized: "Cash") : CategoryName.shown(route.category)
        } ?? "Aresium"
        let leaveRed: () -> Void = {
            guard !theme.isAnimating, theme.red else { return }
            bandLanding = nil
            theme.send(.header, reduceMotion: reduceMotion)           // the X: back to light or dark
        }
        if let route, redesign {
            // A pushed page: the chrome header, its buttons plain symbols (Select, Add up, Wine's X, Settings), no glass;
            // the name is VoiceOver's drop point for files, as in the old header.
            ChromeHeader(title: title, subtitle: subtitle, symbol: category.map { CategorySymbol.name(for: $0.icon) },
                         back: { back(route) }, dropPoint: dropPoint) {
                if let select = selectIcon(route, in: store) {
                    ChromeIconButton(symbol: "checkmark.circle", label: String(localized: "Select"), action: select)
                        .tourAnchor(.selectIcon)
                        .accessibilityIdentifier("selectPayments")
                }
                if let sums = sumsIcon(route, in: store) {
                    SumCategoryButton(on: sums.on, palette: palette,
                                      label: route.name != nil ? Text("Add up in every category") : Text("Add up same names"),
                                      action: sums.toggle)
                        .tourAnchor(.sumIcon)
                        .transition(.opacity)
                }
                if palette.red, tour == nil {
                    ChromeIconButton(symbol: "xmark", label: String(localized: "Exit Aresium mode"), action: leaveRed)
                }
                ChromeIconButton(symbol: "gearshape", label: String(localized: "Settings"),
                                 action: openSettings ?? { cover.showsSettings = true })
                    .tourAnchor(.settings)
            }
        } else {
        ScreenHeader(title: title, subtitle: subtitle,
                            category: category, palette: palette,
                            back: route == nil ? nil : { back(route) },
                            select: route.flatMap { selectIcon($0, in: store) },
                            sums: route.flatMap { sumsIcon($0, in: store) },
                            search: search,
                            imports: imports,
                            dropPoint: dropPoint,
                            chooseLayout: chooseLayout,
                            leaveRed: tour != nil ? nil : leaveRed,
                            openSettings: openSettings ?? { cover.showsSettings = true })
        }
    }

    /// Over the start screen while it shows the person's months and nothing else is going on there; never in the new
    /// look, which has one Month screen.
    private var offersChooser: Bool {
        !redesign && mainScreen == .dashboard && store.currentMonth != nil && !theme.isAnimating && !imports.isBusy
    }

    private func openChooser(from origin: LayoutChooser.Origin) {
        guard !redesign, cover.chooser == nil,
              origin == .settings || (offersChooser && !windowOpen && cover.tab == .month && place.path.isEmpty) else { return }
        // The answer to the hold, at once: the cards take a moment to be drawn before the screen shrinks.
        if origin == .start { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
        cover.openChooser(from: origin, hasStart: mainScreen == .dashboard)
    }

    private func layoutChooser(_ chooser: LayoutChooser, in geometry: GeometryProxy) -> some View {
        LayoutChooserScreen(chooser: chooser, palette: palette,
                            use: { cover.putInUse(from: chooser, in: store) },
                            close: { cover.ended(chooser) }) { shown in
            // Month's root as the tabs show it: as it stands in the layout in use, as it opens in the others.
            let inUse = shown == chooser.inUse
            VStack(spacing: 0) {
                header(imports: dashboardImport, search: store.offersSearch ? {} : nil)
                StartScreen(store: store, palette: palette, current: .constant(true),
                            side: .constant(inUse ? cover.places.month.side : .expenses), layout: shown, graphMoves: graphMoves,
                            band: band(in: geometry), asItOpens: !inUse, picksRange: false,
                            rest: .picture(inUse ? cover.startScroll : nil, in: chooser),
                            openGuide: {}, openDay: { _ in }, openCategories: {}) { _ in }
            }
            .background { Wall(palette: palette) }
        }
        // The chooser draws its copies of the dashboard in a separate window.
        .environment(\.showsSplitBar, splitBar.wrappedValue)
        .id(ObjectIdentifier(chooser))
    }

    private func sumsIcon(_ route: DashboardRoute, in store: DashboardStore) -> ScreenHeader.Sums? {
        // A name's page: the sum sign adds the name up in every category's list, one row per month.
        if let name = route.name, route.month == nil {
            guard store.offersSums else { return nil }
            return ScreenHeader.Sums(on: store.sums.choices.sumsName(name.key)) {
                let on = store.sums.choices.sumsName(name.key)
                withAnimation(SumMotion.animation(reduceMotion: reduceMotion)) { store.sums.setName(name.key, sums: !on) }
            }
        }
        guard store.offersSums, route.month != nil, !route.cash, route.name == nil else { return nil }
        let list = store.paymentList(route)
        guard list.canSum else { return nil }
        let category = store.sumCategoryKey(route.category)
        // On while the list shows every name with two or more payments as one row; the tap reads the list
        // again, in case the dashboard changed since the header was drawn.
        return ScreenHeader.Sums(on: list.allSummed) {
            let names = store.paymentList(route).sumKeys
            withAnimation(SumMotion.animation(reduceMotion: reduceMotion)) { store.sums.toggleCategory(category, names: names) }
        }
    }

    private func selectIcon(_ route: DashboardRoute, in store: DashboardStore) -> (() -> Void)? {
        guard store.offersSelection(on: route) else { return nil }
        return {
            withAnimation(SelectionMotion.animation(reduceMotion: reduceMotion)) {
                if let tour, tour.guided {
                    var place = tour.place
                    place.selection = PaymentSelection(route: route)
                    tour.update(place)
                } else if let tour {
                    tour.tabs.place.selection = PaymentSelection(route: route)
                } else {
                    place.selection = PaymentSelection(route: route)
                }
            }
        }
    }

    /// The header's back button: the tour's dashboard, Look around's tab shown or the person's, whichever shows.
    private func back(_ route: DashboardRoute?) {
        if let tour, tour.guided {
            var place = tour.place
            if !place.path.isEmpty { place.path.removeLast() }
            tour.update(place)
        } else if let tour {
            if !tour.tabs.place.path.isEmpty { tour.tabs.place.path.removeLast() }
        } else if !place.path.isEmpty {
            place.path.removeLast()
        }
    }
}

#if DEBUG
#Preview { ContentView(lockWindow: LockWindow(lock: .forLaunch(arguments: ["-sampleData"])), arguments: ["-sampleData"]) }
#endif

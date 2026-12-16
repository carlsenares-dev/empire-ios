import SwiftUI
import Testing
import UIKit
@testable import Aresium

/// The new look's rules the Month screen rests on: one red-mode flag per launch (a sample's own), light and dark from
/// the colour scheme with Wine the only look of its own, the pressed row, the panel's labels, Wine over a held scheme,
/// the band that turns Wine on and back off, the pages the Month screen opens, and the root that carries Wine to the
/// screens and the switcher's cover.
@MainActor
@Suite(.serialized)
struct MonthLookTests {
    // MARK: one flag per launch

    @Test func aSampleKeepsRedModeUnderItsOwnKey() {
        #expect(ThemeState.key(arguments: []) == ThemeState.preferenceKey)
        #expect(ThemeState.key(arguments: ["-redesignLook"]) == ThemeState.preferenceKey)
        for sample in ["-sampleData", "-samplePhone", "-samplePhoneEmpty"] {
            #expect(ThemeState.key(arguments: [sample]) == ThemeState.sampleKey)
            #expect(ThemeState.key(arguments: ["-redesignLook", sample, "-sampleRed"]) == ThemeState.sampleKey)
        }
        #expect(ThemeState.sampleKey != ThemeState.preferenceKey)
    }

    /// The band, Settings → Appearance (Wine) and the window read the same flag: the identity's extra appearance is
    /// kept under this launch's key.
    @Test func settingsAndTheWindowReadTheLaunchsFlag() {
        for launch in [[], ["-redesignLook"]] {
            let real = AresiumLaunchLook.identity(arguments: launch)
            #expect(real.look.extraAppearance?.key == ThemeState.preferenceKey)
            for sample in ["-sampleData", "-samplePhone", "-samplePhoneEmpty"] {
                let identity = AresiumLaunchLook.identity(arguments: launch + [sample])
                #expect(identity.look.extraAppearance?.key == ThemeState.sampleKey)
                #expect(identity.look.extraAppearance?.scheme == .dark)
                AppLanguage.$scoped.withValue(.english) { #expect(identity.look.extraAppearance?.name() == "Wine") }
            }
        }
        // Today's look, still in the code, offers no Wine.
        #expect(EmpireAppIdentity.aresium.look.extraAppearance == nil)
    }

    /// A sample starts as `-sampleRed` says, each launch, and never writes the real flag.
    @Test func aSampleStartsAsItsArgumentSays() throws {
        let name = "aresium-tests-" + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.set(true, forKey: ThemeState.preferenceKey)
        ThemeState.startSample(arguments: ["-samplePhone", "-sampleRed"], defaults: defaults)
        #expect(defaults.bool(forKey: ThemeState.sampleKey))
        ThemeState.startSample(arguments: ["-samplePhone"], defaults: defaults)
        #expect(defaults.object(forKey: ThemeState.sampleKey) as? Bool == false)
        ThemeState.startSample(arguments: ["-redesignLook", "-sampleRed"], defaults: defaults)
        #expect(defaults.object(forKey: ThemeState.sampleKey) as? Bool == false, "no sample, nothing written")
        #expect(defaults.bool(forKey: ThemeState.preferenceKey), "the real flag as it was")
    }

    // MARK: light and dark follow the colour scheme

    @Test func lightAndDarkFollowTheColourSchemeAndWineIsTheLooksOwn() {
        var environment = EnvironmentValues()
        environment.colorScheme = .light
        #expect(environment.windowLook == .light)
        environment.colorScheme = .dark
        #expect(environment.windowLook == .dark, "a part held in dark draws in dark")
        environment.showsExtraAppearance = true
        #expect(environment.windowLook == .extra)
        environment.colorScheme = .light
        #expect(environment.windowLook == .extra, "Wine whatever the scheme")
        // The tokens resolve from it.
        environment.showsExtraAppearance = false
        environment.colorScheme = .dark
        #expect(AresiumColor.ink.resolve(in: environment) == AresiumColor.ink.color(.dark).resolve(in: environment))
        environment.showsExtraAppearance = true
        #expect(AresiumColor.ground.resolve(in: environment) == AresiumColor.ground.color(.extra).resolve(in: environment))
    }

    // MARK: Wine over a held scheme

    /// Red mode holds the window in dark. Over light or dark the held scheme applies; Wine stays Wine.
    @Test func wineWinsOverAHeldScheme() {
        let wine = ShownAppearance(scheme: .dark, extra: true)
        #expect(wine.holding(.dark) == wine && wine.holding(.light) == wine && wine.holding(nil) == wine)
        let light = ShownAppearance(scheme: .light, extra: false)
        #expect(light.holding(.dark) == ShownAppearance(scheme: .dark, extra: false))
        #expect(light.holding(nil) == light)
        // Wine chosen with red mode's flag on: the window's look is Wine whichever scheme the window reports.
        let shown = AppearanceSetting(saved: .light, extraOn: true, offered: .wine).shown.holding(.dark)
        #expect(shown.extra && shown.windowLook(showing: .light) == .extra && shown.windowLook(showing: .dark) == .extra)
    }

    // MARK: the pressed row

    @Test func aPressedRowStandsOutFromItsPanel() {
        #expect(AppLook.aresium.colors.press == AresiumColor.press)
        for look in WindowLook.allCases {
            #expect(hex(AresiumColor.press, look) != hex(AresiumColor.fill, look))
            #expect(contrast(AresiumColor.press, AresiumColor.fill, look) >= 1.1, "the press shows on a panel")
            #expect(contrast(AresiumColor.ink, AresiumColor.press, look) >= 7, "words still read while pressed")
        }
        #expect([hex(AresiumColor.press, .light), hex(AresiumColor.press, .dark), hex(AresiumColor.press, .extra)]
                == [0xE0E0E0, 0x2F2F2F, 0x6F3645])
    }

    // MARK: the panel's labels

    /// The band's whole travel, from end to end in 48 steps, the still place among them.
    private nonisolated static var bandPositions: [Double] {
        let travel = SilverSheen.travel
        let span = travel.upperBound - travel.lowerBound
        return (0...48).map { travel.lowerBound + span * Double($0) / 48 } + [SilverSheen.still]
    }

    /// The statement's labels read at every point of the silver in light, dark and Wine, wherever the band lies in its
    /// travel: the gradient sampled along its diagonal, between its stops as it is drawn, and at each stop itself (the
    /// band's brightest line among them).
    @Test(arguments: bandPositions)
    func theStatementsLabelsReadOnEveryPointOfTheSheen(band: Double) {
        let sheen = SilverSheen(band: band)
        #expect(SilverSheen.travel.contains(band))
        #expect(WindowLook.allCases == [.light, .dark, .extra], "light, dark and Wine")
        for look in WindowLook.allCases {
            var lowest = Double.infinity, lowestInk = Double.infinity
            for t in (0...400).map({ Double($0) / 400 }) + sheen.stops.map(\.location) {
                let point = sampled(sheen, at: t, look)
                lowest = min(lowest, contrast(components(AresiumColor.ink2OnSilver, look), point))
                lowestInk = min(lowestInk, contrast(components(AresiumColor.ink, look), point))
            }
            #expect(lowest >= 4.5, "labels in \(look): \(lowest)")
            #expect(lowestInk >= 7, "figures in \(look): \(lowestInk)")
        }
        #expect([hex(AresiumColor.ink2OnSilver, .light), hex(AresiumColor.ink2OnSilver, .dark),
                 hex(AresiumColor.ink2OnSilver, .extra)] == [0x5D5D5D, 0xA7A7A8, 0xC6B2B8])
    }

    @Test func theSheensStopsRunFromStartToEnd() {
        let stops = SilverSheen().stops
        #expect(stops.map(\.location) == stops.map(\.location).sorted())
        #expect(stops.first?.location == 0 && stops.last?.location == 1)
        #expect(stops.map(\.color) == [AresiumColor.silver.start, AresiumColor.silver.shade, AresiumColor.silver.band,
                                       AresiumColor.silver.glow, AresiumColor.silver.end])
    }

    // MARK: the band

    /// The Month screen's band turns Wine on, and off back to the appearance chosen before. In a sample only the
    /// sample's flag moves; outside one the real flag does. The flags live in the test's own defaults, so no other
    /// test or app sees them move.
    @Test(arguments: [false, true])
    func theBandTurnsWineOnAndBackOff(sample: Bool) async throws {
        let name = "aresium-tests-" + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let key = sample ? ThemeState.sampleKey : ThemeState.preferenceKey
        defaults.set(sample, forKey: ThemeState.preferenceKey)          // in a sample, the real flag starts on
        defaults.set(false, forKey: key)
        let real = UserDefaults.standard.object(forKey: ThemeState.preferenceKey) as? Bool
        let app = try await ShownApp(arguments: ["-redesignLook"] + (sample ? ["-sampleData"] : []), defaults: defaults)
        defer { app.close() }
        try await app.wait("the Month screen") { app.control("Turn Wine on") != nil }
        try await app.tap("Turn Wine on")
        try await app.wait("Wine on") { defaults.bool(forKey: key) }
        try await app.tap("Turn Wine off")
        try await app.wait("Wine off") { !defaults.bool(forKey: key) }
        if sample { #expect(defaults.bool(forKey: ThemeState.preferenceKey), "the real flag untouched") }
        #expect(UserDefaults.standard.object(forKey: ThemeState.preferenceKey) as? Bool == real, "the app's defaults untouched")
    }

    /// The Month screen's links push its pages on the Month tab's place, and their arrow back returns to it.
    @Test func theMonthScreenOpensAllPaymentsAndADayAndComesBack() async throws {
        let app = try await ShownApp(arguments: ["-redesignLook"])
        defer { app.close() }
        try await app.wait("the Month screen") { app.control("Turn Wine on") != nil }
        let month = try #require(app.store.monthKey(.current))
        try await app.tap("All payments")
        try await app.wait("All payments' page") { app.cover.places.month.path == [.allPayments(month: month)] }
        let day = try #require(app.store.monthPayments(month).days.first)
        try await app.tap(DayPageWording.title(day.date))
        try await app.wait("the day's page") { app.cover.places.month.path.last == .dayPage(day.date) }
        try await app.tap("Back")
        try await app.wait("back on All payments") { app.cover.places.month.path == [.allPayments(month: month)] }
        try await app.tap("Back")
        try await app.wait("back on the Month screen") { app.cover.places.month.path.isEmpty }
    }

    /// All payments shows under each day the very rows that day's page shows, expenses and then income, as the two
    /// screens render them: a day with a payment on each side, and a day with one expense.
    @Test func allPaymentsShowsEachDaysPageRowsAsTheyRender() async throws {
        let app = try await ShownApp(arguments: ["-redesignLook"], payments: [
            ("05.10.2025", "Fiktiv Werke GmbH", "Gehalt", 200_000),
            ("05.10.2025", "NIMBO Supermarkt GmbH", "NIMBO", -7_000),
            ("06.10.2025", "Fiktiv Verein", "Beitrag", -1_000),
        ])
        defer { app.close() }
        try await app.wait("the Month screen") { app.control("Turn Wine on") != nil }
        try await app.tap("All payments")
        try await app.wait("All payments' rows") { app.rests && app.identifiers("payment-").count == 3 }
        // The page's days with the rows under each, in the order they show.
        var days: [(date: String, rows: [String])] = []
        for name in app.identifiers("day-", "payment-") {
            if name.hasPrefix("day-") {
                days.append((String(name.dropFirst("day-".count)), []))
            } else if !days.isEmpty {
                days[days.count - 1].rows.append(name)
            }
        }
        #expect(days.map(\.date) == ["2025-10-06", "2025-10-05"], "newest day first")
        #expect(days.map { $0.rows.map(Self.side) } == [["expenses"], ["expenses", "income"]])
        for (date, rows) in days {
            try await app.tap(DayPageWording.title(date))
            try await app.wait("\(date)'s page") {
                app.rests && app.cover.places.month.path.last == .dayPage(date) && app.identifiers("day-").isEmpty
            }
            #expect(app.identifiers("payment-") == rows, "\(date): the day's page lists what All payments shows")
            try await app.tap("Back")
            try await app.wait("back on All payments") { app.rests && !app.identifiers("day-").isEmpty }
        }
    }

    /// Each of the Month screen's routes reaches its own page through the dashboard's stack (`DashboardStack`'s
    /// destination), never a category's list.
    @Test func eachMonthPageRouteShowsItsOwnPage() async throws {
        let app = try await ShownApp(arguments: ["-redesignLook"])
        defer { app.close() }
        try await app.wait("the Month screen") { app.control("Turn Wine on") != nil }
        let month = "2025-10"
        #expect(app.store.accountsPage()?.accounts.months[month] != nil, "the made-up account has October")
        let pages: [(route: DashboardRoute, title: String, shows: String)] = [
            (.allPayments(month: month), MonthRootWording.allPayments(), "day-2025-10-06"),
            (.dayPage("2025-10-05"), MonthPagesWording.weekday("2025-10-05"), "payment-expenses-"),
            (.monthAccounts(month: month), String(localized: "Accounts"), "account-"),
        ]
        for page in pages {
            app.cover.places.month.open(page.route)
            try await app.wait("\(page.title)'s page") { app.rests && !app.identifiers("pageTitle").isEmpty }
            #expect(app.control(page.title) != nil && app.identifiers("pageTitle") == ["pageTitle"])
            #expect(!app.identifiers(page.shows).isEmpty, "\(page.title) shows its own rows")
            app.cover.places.month.path = []
            try await app.wait("back on the Month screen") { app.rests && app.identifiers("pageTitle").isEmpty }
        }
    }

    /// The accounts page of a month the accounts don't have says so, and never shows another month's accounts under
    /// the month's name.
    @Test func theAccountsPageOfAMonthWithoutAccountsSaysSo() async throws {
        let app = try await ShownApp(arguments: ["-redesignLook"])
        defer { app.close() }
        try await app.wait("the Month screen") { app.control("Turn Wine on") != nil }
        let page = try #require(app.store.accountsPage())
        #expect(page.accounts.months["2024-01"] == nil && !page.accounts.months.isEmpty)
        app.cover.places.month.open(.monthAccounts(month: "2024-01"))
        try await app.wait("the accounts page") { app.rests && !app.identifiers("noAccountsForMonth").isEmpty }
        #expect(app.identifiers("account-", "accountsCard", "typeBalance-").isEmpty)
        #expect(app.control(String(localized: "From result to accounts")) == nil)
    }

    // MARK: links to the Month screen

    /// Only a link that leads to Month's root (the newest month, a month's review) asks the Month screen for its top.
    @Test func onlyLinksToMonthsRootAskForItsTop() {
        let cover = DashboardCover(layout: LayoutChoice(.standard))
        let store = DashboardStore(widgetPublisher: .temporary())
        var asked = cover.monthRootLinks
        for (link, top) in [(AresiumURL.start, true), (.review("2025-08"), true), (.category("Groceries"), false),
                            (.importData, false)] {
            cover.receive(link, in: store)
            #expect(cover.follow(in: store) == link)
            #expect(cover.monthRootLinks == asked + (top ? 1 : 0), "\(link)")
            asked = cover.monthRootLinks
        }
    }

    /// The Month screen scrolled down, then a link to the newest month or to a month's review: it shows its top, where
    /// that month's figures are.
    @Test(arguments: [AresiumURL.start, .review("2025-08")])
    func aLinkShowsTheMonthScreenFromItsTop(link: AresiumURL) async throws {
        let app = try await ShownApp()
        defer { app.close() }
        try await app.wait("the Month screen") {
            app.rests && app.control("Turn Wine on") != nil && !app.store.isLoading
        }
        let scroll = try await app.screenScroll()
        // The top under the buttons, as high as they are now (the line "Loading dashboard…" comes and goes under them).
        var top: CGFloat { -scroll.adjustedContentInset.top }
        let end = scroll.contentSize.height + scroll.adjustedContentInset.bottom - scroll.bounds.height
        scroll.setContentOffset(CGPoint(x: 0, y: end), animated: false)              // at the band
        try await Task.sleep(for: .milliseconds(200))
        #expect(scroll.contentOffset.y > top + 100, "scrolled down: \(scroll.contentOffset.y), top \(top)")
        try await app.openLink(link)
        try await app.wait("the link followed") { app.cover.link == nil && app.rests }
        try? await app.wait("the top") { !app.store.isLoading && abs(scroll.contentOffset.y - top) < 2 }
        #expect(abs(scroll.contentOffset.y - top) < 2, "at \(scroll.contentOffset.y), its top \(top)")
        #expect(app.cover.tab == .month && app.cover.places.month.path.isEmpty)
    }

    // MARK: the root

    /// The extra appearance's flag reaches the screens through `AppRoot` and the app switcher's cover takes it: on, the
    /// screen draws Wine and the cover shows its Wine wall; off again, both go back to light or dark.
    @Test func theExtraAppearanceReachesTheScreenAndTheCover() async throws {
        let key = "aresium.tests.extra-" + UUID().uuidString        // a flag of the test's own
        defer { UserDefaults.standard.removeObject(forKey: key) }
        UserDefaults.standard.set(true, forKey: key)
        let look = AppLook.aresium.extraFlag(at: key)
        let word = "Fictional-" + UUID().uuidString
        let shown = try Rooted(identity: .aresium.styled(look), word: word)
        defer { shown.close() }
        try await shown.wait("Wine on the screen") { shown.seen.look == .extra && shown.seen.extra == true }
        let cover = try #require(shown.cover)
        #expect(cover.rootView.extra && cover.rootView.look.extraAppearance?.key == key)
        #expect(Self.same(cover.view.backgroundColor, PrivacyCoverView.ground(look, extra: true)))
        #expect(!Self.same(PrivacyCoverView.ground(look, extra: true), PrivacyCoverView.ground(look, extra: false)))

        UserDefaults.standard.set(false, forKey: key)
        try await shown.wait("Wine off on the screen") { shown.seen.extra == false && shown.seen.look != .extra }
        try await shown.wait("Wine off on the cover") { shown.cover?.rootView.extra == false }
        #expect(Self.same(shown.cover?.view.backgroundColor, PrivacyCoverView.ground(look, extra: false)))
    }

    /// Without the new look no app offers an extra appearance, so nothing reaches the screens or the cover: the Empire,
    /// Arestemis, and Aresium's identity in today's look.
    @Test func withoutTheNewLookNoAppShowsAnExtraAppearance() async throws {
        for identity in EmpireAppIdentity.all {
            #expect(identity.look.extraAppearance == nil, "\(identity.name)")
            let shown = try Rooted(identity: identity, word: "Fictional-" + UUID().uuidString)
            defer { shown.close() }
            try await shown.wait("\(identity.name) on screen") { shown.seen.look != nil && shown.cover != nil }
            #expect(shown.seen.extra == false && shown.seen.look != .extra, "\(identity.name)")
            #expect(shown.cover?.rootView.extra == false, "\(identity.name)")
        }
    }

    // MARK: helpers

    /// A payment row's side, from its test name ("payment-income-…").
    private static func side(_ name: String) -> String {
        String(name.dropFirst("payment-".count).prefix { $0 != "-" })
    }

    private static func same(_ a: UIColor?, _ b: UIColor?) -> Bool {
        guard let a, let b else { return a == nil && b == nil }
        let traits = UITraitCollection(userInterfaceStyle: .light)
        var (ar, ag, ab, aa): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        var (br, bg, bb, ba): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        a.resolvedColor(with: traits).getRed(&ar, green: &ag, blue: &ab, alpha: &aa)
        b.resolvedColor(with: traits).getRed(&br, green: &bg, blue: &bb, alpha: &ba)
        return [ar - br, ag - bg, ab - bb, aa - ba].allSatisfy { abs($0) < 0.002 }
    }

    private func sampled(_ sheen: SilverSheen, at t: Double, _ look: WindowLook) -> (Double, Double, Double) {
        let stops = sheen.stops
        guard let after = stops.firstIndex(where: { $0.location >= t }) else { return components(stops.last!.color, look) }
        guard after > 0 else { return components(stops[0].color, look) }
        let (a, b) = (stops[after - 1], stops[after])
        let f = b.location > a.location ? (t - a.location) / (b.location - a.location) : 0
        let (ca, cb) = (components(a.color, look), components(b.color, look))
        return (ca.0 + (cb.0 - ca.0) * f, ca.1 + (cb.1 - ca.1) * f, ca.2 + (cb.2 - ca.2) * f)
    }

    private func components(_ token: LookColor, _ look: WindowLook) -> (Double, Double, Double) {
        let ui = UIColor(token.color(look)).resolvedColor(with: UITraitCollection(userInterfaceStyle: look == .light ? .light : .dark))
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        ui.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return (Double(red), Double(green), Double(blue))
    }

    private func hex(_ token: LookColor, _ look: WindowLook) -> UInt32 {
        let (r, g, b) = components(token, look)
        func byte(_ value: Double) -> UInt32 { UInt32((value * 255).rounded()) }
        return byte(r) << 16 | byte(g) << 8 | byte(b)
    }

    private func luminance(_ c: (Double, Double, Double)) -> Double {
        func linear(_ c: Double) -> Double { c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(c.0) + 0.7152 * linear(c.1) + 0.0722 * linear(c.2)
    }

    private func contrast(_ a: (Double, Double, Double), _ b: (Double, Double, Double)) -> Double {
        let (la, lb) = (luminance(a), luminance(b))
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    private func contrast(_ a: LookColor, _ b: LookColor, _ look: WindowLook) -> Double {
        contrast(components(a, look), components(b, look))
    }
}

/// What the root gives a screen: the look the tokens resolve from and whether Wine shows.
@MainActor
private final class Seen {
    var look: WindowLook?
    var extra: Bool?
}

private struct Probe: View {
    let seen: Seen
    @Environment(\.windowLook) private var look
    @Environment(\.showsExtraAppearance) private var extra

    var body: some View {
        Color.clear
            .onChange(of: look, initial: true) { _, look in seen.look = look }
            .onChange(of: extra, initial: true) { _, extra in seen.extra = extra }
    }
}

/// `AppRoot` in a window of its own, as an app starts it, with a probe for a screen and the switcher's cover found on
/// the window's scene by its word.
@MainActor
private final class Rooted {
    let seen = Seen()
    let window: UIWindow
    private let word: String

    init(identity: EmpireAppIdentity, word: String) throws {
        self.word = word
        window = UIWindow(windowScene: try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first))
        let seen = seen
        window.rootViewController = UIHostingController(rootView: AppRoot(identity: identity, cover: PrivacyCover(word: word)) {
            Probe(seen: seen)
        })
        window.makeKeyAndVisible()
    }

    /// The cover's picture, which the root hands the look the window shows.
    var cover: UIHostingController<PrivacyCoverView>? {
        window.windowScene?.windows.lazy.compactMap { $0.rootViewController as? UIHostingController<PrivacyCoverView> }
            .first { $0.rootView.cover.word == self.word }
    }

    func wait(_ what: String, _ condition: () -> Bool) async throws {
        let start = ContinuousClock.now
        while !condition() {
            guard ContinuousClock.now - start < .seconds(10) else { throw ShownApp.TookTooLong(what: what) }
            try await Task.sleep(for: .milliseconds(4))
        }
    }

    func close() {
        window.isHidden = true
        window.rootViewController = nil
    }
}

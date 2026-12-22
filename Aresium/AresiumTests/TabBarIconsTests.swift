import SwiftUI
import Testing
import UIKit
@testable import Aresium

/// The tab bar's icons (`TabBarIcons`): their greys read on the bar, the chosen one is the same metal at every Chrome
/// setting, each is drawn once, and the bar's items carry them whatever changes (a tab, the accent, light and dark).
@MainActor
@Suite(.serialized)
struct TabBarIconsTests {
    private static let themes = [ChromeTheme.dark, .light, .wine]

    // MARK: colours

    /// The bar's glass as it shows over the wall in each look, also where a page behind it lights it up a little; under
    /// Increase Contrast the system draws it more solid (in Wine much darker).
    @Test(arguments: [(ChromeTheme.dark, [0x202020, 0x232323], 0x1C1C1C), (.light, [0xF8F9FC, 0xF6F7FA], 0xFCFCFD),
                      (.wine, [0x651E2D, 0x682130], 0x31181D)] as [(ChromeTheme, [UInt32], UInt32)])
    func theGreysReadOnTheBar(theme: ChromeTheme, bars: [UInt32], solid: UInt32) {
        for bar in bars {
            #expect(contrast(theme.tabGrey(increasedContrast: false), ChromeColor(bar)) >= 3, "\(theme)")
        }
        #expect(contrast(theme.tabGrey(increasedContrast: true), ChromeColor(solid)) >= 4.5, "\(theme), more contrast")
    }

    /// The chosen icon's metal follows the look and the finish; at no point is it the grey of the others.
    @Test func theChosenIconFollowsTheLookAndTheFinish() {
        for theme in Self.themes {
            let metals = ChromeFinish.allCases.map { ChromeStyle.chosenTabIcon(theme, $0) }
            #expect(Set(metals).count == ChromeFinish.allCases.count, "\(theme): a metal for each finish")
            for metal in metals {
                #expect(Set(metal.stops.map(\.color)).count > 1, "\(theme): metal, not flat steel")
                #expect(!metal.stops.map(\.color).contains(theme.tabGrey(increasedContrast: false)))
            }
        }
        #expect(ChromeStyle.chosenTabIcon(.light, .silver).stops.map(\.color.hex) == [0x1B1E23, 0x5B636E, 0x1B1E23, 0x3A414B])
        #expect(ChromeStyle.chosenTabIcon(.dark, .silver) == ChromeStyle(theme: .dark).icon)
        #expect(ChromeStyle.chosenTabIcon(.light, .gold) == ChromeStyle(theme: .light, finish: .gold).icon)
    }

    // MARK: images

    @Test func theSameRequestGivesTheSameImage() {
        for tab in DashboardTab.allCases {
            let icons = TabBarIcons(theme: .dark, finish: .gold, increasedContrast: false)
            let again = TabBarIcons(theme: .dark, finish: .gold, increasedContrast: false)
            #expect(icons.grey(tab) === again.grey(tab) && icons.chrome(tab) === again.chrome(tab))
            #expect(icons.grey(tab) !== icons.chrome(tab))
            let strong = TabBarIcons(theme: .dark, finish: .gold, increasedContrast: true)
            #expect(strong.grey(tab) !== icons.grey(tab) && strong.chrome(tab) === icons.chrome(tab))
            let blue = TabBarIcons(theme: .dark, finish: .blue, increasedContrast: false)
            #expect(blue.chrome(tab) !== icons.chrome(tab) && blue.grey(tab) === icons.grey(tab))
        }
    }

    /// Both icons of a tab sit alike, so nothing moves as it is chosen; both keep their own colours on the bar.
    @Test func bothIconsOfATabHaveOneSizeAndTheirOwnColours() {
        for theme in Self.themes {
            let icons = TabBarIcons(theme: theme, finish: .silver, increasedContrast: false)
            for tab in DashboardTab.allCases {
                let (grey, chrome) = (icons.grey(tab), icons.chrome(tab))
                #expect(grey.size.width > 10 && abs(grey.size.width - chrome.size.width) < 0.01
                            && abs(grey.size.height - chrome.size.height) < 0.01, "\(tab): \(grey.size), \(chrome.size)")
                #expect(grey.alignmentRectInsets == chrome.alignmentRectInsets, "\(tab)")
                #expect(grey.baselineOffsetFromBottom == chrome.baselineOffsetFromBottom, "\(tab)")
                #expect(grey.renderingMode == .alwaysOriginal && chrome.renderingMode == .alwaysOriginal)
                #expect(colours(in: grey) == 1 && colours(in: chrome) > 8, "\(tab): one grey, a metal's many shades")
            }
        }
    }

    // MARK: the bar

    /// Three tabs too (no Search). After each change the items carry the look's icons, and still do a moment later, when
    /// SwiftUI has written its own again.
    @Test(arguments: [true, false])
    func theBarCarriesTheIconsWhateverChanges(search: Bool) async throws {
        guard #available(iOS 27, *) else { return }
        let app = try await HostedTabs(search: search)
        defer { app.close() }
        let tabs = app.tabs
        #expect(tabs.count == (search ? 4 : 3))
        try await app.settles("at the start", .dark, .silver)
        for tab in tabs.reversed() + [.month] {
            app.cover.choose(tab)
            try await app.settles("\(tab) chosen", .dark, .silver)
            #expect(app.bar?.selectedItem === app.bar?.items?[tabs.firstIndex(of: tab) ?? 0])
        }
        for finish in [ChromeFinish.gold, .blue] {
            app.defaults.set(finish.rawValue, forKey: ChromeChoice.finishKey)
            try await app.settles("\(finish)", .dark, finish)
        }
        for level in ChromeLevel.allCases {
            app.defaults.set(level.rawValue, forKey: ChromeChoice.levelKey)
            try await app.settles("chrome at \(level)", .dark, .blue)
        }
        for scope in ChromeScope.allCases {
            app.defaults.set(scope.rawValue, forKey: ChromeChoice.scopeKey)
            try await app.settles("accent on \(scope)", .dark, .blue)
        }
        app.window.overrideUserInterfaceStyle = .light
        try await app.settles("light", .light, .blue)
        app.cover.choose(.history)
        try await app.settles("History in light", .light, .blue)
        app.window.overrideUserInterfaceStyle = .dark
        try await app.settles("dark again", .dark, .blue)
    }

    /// The bar steps aside while rows are selected; back, it has its icons.
    @Test func theIconsAreThereWhenTheBarComesBack() async throws {
        guard #available(iOS 27, *) else { return }
        let app = try await HostedTabs(search: true)
        defer { app.close() }
        try await app.settles("at the start", .dark, .silver)
        app.cover.places.month.selection = PaymentSelection(route: .allPayments(month: "2025-09"), ids: [])
        try await app.wait("the bar to step aside") { app.bar?.accessibilityElementsHidden == true }
        try await Task.sleep(for: .milliseconds(300))
        app.cover.places.month.selection = nil
        try await app.wait("the bar") { app.bar?.accessibilityElementsHidden == false }
        try await app.settles("back", .dark, .silver)
    }

    /// VoiceOver reads the bar as it reads one with the system's own icons: the same names, the same tab chosen.
    @Test func voiceOverReadsTheBarAsTheSystems() async throws {
        let app = try await HostedTabs(search: true)
        defer { app.close() }
        try await app.wait("the bar's names") { app.spoken.count >= 4 }
        app.cover.choose(.accounts)
        try await app.wait("Accounts chosen") { app.spoken.contains { $0.contains("Accounts") && $0.hasSuffix("chosen") } }
        let ours = app.spoken

        let window = try HostedTabs.window(TabView(selection: .constant(DashboardTab.accounts)) {
            Tab("Month", systemImage: "calendar", value: DashboardTab.month) { Color.clear }
            Tab("History", systemImage: "chart.bar.xaxis", value: DashboardTab.history) { Color.clear }
            Tab("Accounts", systemImage: "creditcard", value: DashboardTab.accounts) { Color.clear }
            Tab("Search", systemImage: "magnifyingglass", value: DashboardTab.search, role: .search) { Color.clear }
        })
        defer { HostedTabs.close(window) }
        try await app.wait("the system's names") { HostedTabs.spoken(in: window).count >= 4 }
        #expect(ours == HostedTabs.spoken(in: window))
        #expect(Set(ours.filter { $0.hasSuffix("chosen") }).count == 1, "one tab chosen (the bar holds its names twice)")
    }

    /// Items that are not there, or not as many as the tabs, are left alone.
    @Test func withoutTheItemsNothingHappens() throws {
        let icons = TabBarIcons(theme: .dark, finish: .silver, increasedContrast: false)
        let probe = TabBarChosenIcons.Probe()
        probe.show(icons, on: DashboardTab.allCases)                                    // in no tab bar

        let bar = UITabBarController()
        let screens = [UIViewController(), UIViewController()]
        for (index, screen) in screens.enumerated() {
            screen.tabBarItem = UITabBarItem(title: "\(index)", image: icons.grey(.month), tag: index)
        }
        bar.viewControllers = screens
        let before = bar.tabBar.items?.map(\.selectedImage)
        screens[0].addChild(probe)
        probe.didMove(toParent: screens[0])
        #expect(bar.tabBar.items?.count == 2 && bar.tabBar.items?.map(\.selectedImage) == before)
        #expect(bar.tabBar.items?.contains { $0.showsWhenChosen(icons.chrome(.month)) } == false)
    }

    // MARK: helpers

    private func contrast(_ a: ChromeColor, _ b: ChromeColor) -> Double {
        func luminance(_ color: ChromeColor) -> Double {
            func linear(_ channel: Int) -> Double {
                let value = Double(channel) / 255
                return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * linear(color.red) + 0.7152 * linear(color.green) + 0.0722 * linear(color.blue)
        }
        let (one, two) = (luminance(a), luminance(b))
        return (max(one, two) + 0.05) / (min(one, two) + 0.05)
    }

    /// How many colours the image's solid pixels have, to the nearest eighth of a channel's range.
    private func colours(in image: UIImage) -> Int {
        let (width, height) = (Int(image.size.width * 3), Int(image.size.height * 3))
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        pixels.withUnsafeMutableBytes { bytes in
            guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let context = CGContext(data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                          bytesPerRow: width * 4, space: space,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
            UIGraphicsPushContext(context)
            image.draw(in: CGRect(x: 0, y: 0, width: width, height: height))
            UIGraphicsPopContext()
        }
        let solid = stride(from: 0, to: pixels.count, by: 4).filter { pixels[$0 + 3] == 255 }
        return Set(solid.map { [pixels[$0] >> 3, pixels[$0 + 1] >> 3, pixels[$0 + 2] >> 3] }).count
    }
}

/// The dashboard's tabs (`DashboardShell`) in a window of their own, on made-up payments, with the chrome of the
/// window's look and of the choices in `defaults`.
@MainActor
private final class HostedTabs {
    let window: UIWindow
    let cover = DashboardCover(layout: LayoutChoice(.numbers))
    let defaults = PhoneTest.defaults()
    let tabs: [DashboardTab]

    init(search: Bool) async throws {
        Accessibility.turnOn
        tabs = search ? DashboardTab.allCases : [.month, .history, .accounts]
        let phone = try await PhoneTest.backend(chosen: ["groceries", "salary"])
        _ = try await phone.importFiles([PhoneTest.vrBank(ShownApp.payments)])
        let store = DashboardStore(phone: phone)
        await store.reload()
        let palette = Palette(theme: .dark)
        window = try Self.window(DashboardShell(cover: cover, store: store, palette: palette,
                                                band: AresiumBand(palette: palette, width: 402, hidden: false) { _ in },
                                                showsSearch: search, openSettings: {}) { _ in
            EmptyView()
        } month: {
            Text(verbatim: "Month's root")
        } bottom: {
            EmptyView()
        }
        .followsChromeChoices()
        .environment(\.appLook, AresiumLaunchLook.identity(arguments: []).look)
        .environment(\.showsRedesign, true)
        .defaultAppStorage(defaults))
        try await wait("the bar") { self.bar?.items?.count == self.tabs.count }
    }

    func close() { Self.close(window) }

    var bar: UITabBar? {
        func find(_ view: UIView) -> UITabBar? { view as? UITabBar ?? view.subviews.lazy.compactMap(find).first }
        return find(window)
    }

    /// The names VoiceOver reads on the bar, each with whether it is the tab chosen.
    var spoken: [String] { Self.spoken(in: window) }

    /// Waits until every item has its chrome icon, and sees that it keeps it. The item's own image stays the grey one.
    func settles(_ when: String, _ theme: ChromeTheme, _ finish: ChromeFinish) async throws {
        let increased = window.traitCollection.accessibilityContrast == .high
        let icons = TabBarIcons(theme: theme, finish: finish, increasedContrast: increased)
        var carried: Bool {
            guard let items = bar?.items, items.count == tabs.count else { return false }
            return zip(items, tabs).allSatisfy { $0.showsWhenChosen(icons.chrome($1)) }
        }
        try await wait("the icons, \(when)") { carried }
        for _ in 0..<20 {
            try await Task.sleep(for: .milliseconds(20))
            #expect(carried, "kept, \(when)")
        }
        for (item, tab) in zip(bar?.items ?? [], tabs) {
            // The grey one is the symbol itself in its own colour, the chrome one a drawing.
            #expect(item.image?.isSymbolImage == true && item.image?.renderingMode == .alwaysOriginal, "\(tab), \(when)")
        }
    }

    func wait(_ what: String, _ condition: () -> Bool) async throws {
        let start = ContinuousClock.now
        while !condition() {
            guard ContinuousClock.now - start < .seconds(ShownApp.patience) else { throw ShownApp.TookTooLong(what: what) }
            try await Task.sleep(for: .milliseconds(4))
        }
    }

    static func window(_ root: some View) throws -> UIWindow {
        let window = UIWindow(windowScene: try #require(UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }.first))
        window.overrideUserInterfaceStyle = .dark
        window.rootViewController = UIHostingController(rootView: root)
        window.makeKeyAndVisible()
        return window
    }

    static func close(_ window: UIWindow) {
        window.isHidden = true
        window.rootViewController = nil
    }

    static func spoken(in window: UIWindow) -> [String] {
        func bar(_ view: UIView) -> UITabBar? { view as? UITabBar ?? view.subviews.lazy.compactMap(bar).first }
        var names: [String] = []
        func collect(_ node: NSObject) {
            if node.isAccessibilityElement {
                names.append((node.accessibilityLabel ?? "") + (node.accessibilityTraits.contains(.selected) ? ", chosen" : ""))
                return
            }
            ((node.accessibilityElements as? [NSObject]) ?? (node as? UIView)?.subviews ?? []).forEach(collect)
        }
        if let bar = bar(window) { collect(bar) }
        return names
    }
}

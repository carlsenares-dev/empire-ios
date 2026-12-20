import SwiftUI
import Testing
import UIKit
@testable import Aresium

/// The new look's foundations: Aresium's tokens, its identity's look fields, Wine as the appearance only it offers
/// (on red mode's flag), and the launch decision that shows the new look in every launch.
struct RedesignLookTests {
    // MARK: the new look in every launch

    /// Without any launch argument, as a release build starts, and with the arguments that chose it before (still
    /// accepted), Aresium shows the new look, and Aresium's own identity besides.
    @Test(arguments: [[], ["-sampleData"], ["-samplePhone"], ["-sampleData", "-sampleRed"], ["-redesignLook"],
                      ["-lookSampler"]])
    func aresiumRunsInTheNewLookInEveryLaunch(arguments: [String]) {
        #expect(AresiumLaunchLook.showsRedesign(arguments: arguments))
        let identity = AresiumLaunchLook.identity(arguments: arguments)
        #expect(identity.look.text == AppLook.aresium.text && identity.look.colors == AppLook.aresium.colors)
        #expect(identity.look.extraAppearance?.key == ThemeState.key(arguments: arguments))
        #expect(identity.service == "aresium" && identity.name == "Aresium")
        #expect(identity.legalSite == EmpireAppIdentity.aresium.legalSite)
    }

    @Test func withoutASampleTheIdentityIsTheNewLooksOwn() {
        #expect(AresiumLaunchLook.identity(arguments: []).look == .aresium)
        #expect(AresiumLaunchLook.identity(arguments: ["-redesignLook"]).look == .aresium)
    }

    // MARK: Aresium's look fields

    @Test func aresiumsLookFields() {
        let look = AppLook.aresium
        #expect(look.text == .sfPro)
        #expect(look.numbers == .system(tabularDigits: true))
        #expect(look.accent == AresiumColor.steel)
        #expect(look.surface == .panel(fill: AresiumColor.fill, edge: nil, shadow: false), "no edge, no shadow")
        #expect(look.colors.ground == AresiumColor.ground && look.colors.coverGround == AresiumColor.ground)
        #expect(look.colors.ink == AresiumColor.ink && look.colors.secondary == AresiumColor.ink2)
        #expect(look.colors.muted == AresiumColor.ink2, "words in ink 2; ink 3 is for marks only")
        #expect(look.colors.mark == AresiumColor.ink3)
        #expect(look.colors.line == AresiumColor.line && look.colors.press == AresiumColor.press)
        #expect(look.extraAppearance == .wine)
    }

    @Test func wineIsTheRedModesFlagAndADarkLook() {
        #expect(ExtraAppearance.wine.key == ThemeState.preferenceKey)
        #expect(ExtraAppearance.wine.key == "aresium.red")
        #expect(ExtraAppearance.wine.scheme == .dark)
        AppLanguage.$scoped.withValue(.english) { #expect(ExtraAppearance.wine.name() == "Wine") }
        AppLanguage.$scoped.withValue(.german) { #expect(ExtraAppearance.wine.name() == "Wein") }
    }

    /// Settings → Appearance lists Wine after the three only in the redesign's look.
    @Test func appearanceOffersWineOnlyInTheRedesignsLook() {
        let today = AppearanceSetting(saved: .iPhone, extraOn: true, offered: AppLook.empire.extraAppearance)
        #expect(today.options == [.standard(.iPhone), .standard(.light), .standard(.dark)])
        #expect(today.chosen == .standard(.iPhone), "red mode's flag alone is no Wine in today's look")
        let redesign = AppearanceSetting(saved: .iPhone, extraOn: true, offered: AppLook.aresium.extraAppearance)
        #expect(redesign.options == [.standard(.iPhone), .standard(.light), .standard(.dark), .extra])
        #expect(redesign.chosen == .extra, "who has red on opens in Wine")
        AppLanguage.$scoped.withValue(.german) { #expect(redesign.name(of: .extra) == "Wein") }
    }

    /// Each appearance with Wine on or off: the window and the switcher cover take the same look, the cover's ground
    /// Wine's own in Wine.
    @Test(arguments: Appearance.allCases)
    func windowAndCoverLookPerAppearanceAndWine(saved: Appearance) {
        for wine in [false, true] {
            let shown = AppearanceSetting(saved: saved, extraOn: wine, offered: .wine).shown
            #expect(shown.extra == wine)
            #expect(shown.interfaceStyle == (wine ? .dark : saved.interfaceStyle))
            #expect(shown.windowLook(showing: .light) == (wine ? .extra : saved == .dark ? .dark : .light))
            let cover = PrivacyCoverView.ground(.aresium, extra: shown.extra)
            if wine {
                #expect(cover.map { hex($0, .dark) } == 0x34060F)
            } else {
                #expect(cover.map { hex($0, .light) } == 0xF4F5F8)
                #expect(cover.map { hex($0, .dark) } == 0x000000)
            }
            // Today's look: the flag (red mode) changes neither the window's look nor the cover's.
            let today = AppearanceSetting(saved: saved, extraOn: wine, offered: nil).shown
            #expect(!today.extra && today.scheme == saved.colorScheme)
        }
    }

    @Test func turningWineOffReturnsToTheStoredAppearance() {
        var setting = AppearanceSetting(saved: .light, extraOn: false, offered: .wine)
        setting.choose(.extra)
        #expect(setting.saved == .light && setting.shown.extra)
        setting.extraOn = false                             // the band turns red mode off
        #expect(setting.shown == ShownAppearance(scheme: .light, extra: false))
        setting.choose(.extra)
        setting.choose(.standard(.dark))
        #expect(!setting.extraOn && setting.shown == ShownAppearance(scheme: .dark, extra: false))
    }

    /// Wine chosen in Settings turns red mode on at once (no intro), and off again; a running intro decides itself.
    @Test func redModeFollowsTheFlag() {
        var state = ThemeState()
        state.follow(red: true)
        #expect(state.red && !state.isAnimating)
        state.follow(red: false)
        #expect(!state.red)
        state.send(.band, reduceMotion: false)
        state.follow(red: false)
        #expect(state.isAnimating && state.transition?.entering == true)
    }

    // MARK: tokens

    @Test func coloursAreTheTokenValuesInEachLook() {
        let expected: [(LookColor, [UInt32])] = [
            (AresiumColor.ground, [0xF4F5F8, 0x000000, 0x34060F]), (AresiumColor.ink, [0x0A0C12, 0xF2F2F7, 0xFFF5F5]),
            (AresiumColor.ink2, [0x686868, 0x979798, 0xBAA3AA]), (AresiumColor.ink3, [0xACACAC, 0x535353, 0x88606B]),
            (AresiumColor.fill, [0xFFFFFF, 0x1D1D1D, 0x4A1220]), (AresiumColor.line, [0xE1E4E9, 0x2C2C2C, 0x5A2633]),
            (AresiumColor.steel, [0x5B636E, 0xC5CAD1, 0xD4D8DE]), (AresiumColor.top, [0xF4F5F8, 0x000000, 0x3F0815]),
            (AresiumColor.muted, [0x646B77, 0x868E9A, 0xFFD6DA]), (AresiumColor.dim, [0x69707C, 0x828993, 0xFFD6DA]),
            (AresiumColor.card.top, [0xFFFFFF, 0x1E2025, 0x45101C]),
            (AresiumColor.card.bottom, [0xFFFFFF, 0x0C0D10, 0x2A050D]),
        ]
        for (token, values) in expected {
            #expect([hex(token, .light), hex(token, .dark), hex(token, .extra)] == values)
        }
    }

    /// Steel and the second ink read as text on every ground; ink on every panel.
    @Test func steelAndInkRead() {
        for look in WindowLook.allCases {
            #expect(contrast(AresiumColor.steel, AresiumColor.ground, look) >= 4.5)
            #expect(contrast(AresiumColor.ink2, AresiumColor.ground, look) >= 4.5)
            #expect(contrast(AresiumColor.ink, AresiumColor.fill, look) >= 7)
            #expect(contrast(AresiumColor.ink, AresiumColor.card.top, look) >= 7)
        }
        #expect(contrast(AresiumColor.muted, AresiumColor.ground, .dark) >= 4.5, "the other months in dark")
    }

    /// Every grey for words reads at 4.5:1 on the wall, a panel and a card of each look (see-through ones laid over
    /// it), and at 7:1 under Increase Contrast; the graph's month initials read at 4.5:1 on the wall.
    @Test func textGreysReadOnEverySurface() {
        let greys: [(String, LookColor)] = [("ink2", AresiumColor.ink2), ("muted", AresiumColor.muted),
                                            ("dim", AresiumColor.dim), ("label", AresiumColor.label),
                                            ("link", AresiumColor.link), ("more", AresiumColor.more),
                                            ("side", AresiumColor.side), ("card label", AresiumColor.card.label)]
        let surfaces = [AresiumColor.ground, AresiumColor.fill, AresiumColor.card.top]
        for look in WindowLook.allCases {
            for (name, grey) in greys {
                for surface in surfaces {
                    #expect(overContrast(grey, on: surface, look, increased: false) >= 4.5, "\(name) in \(look)")
                    #expect(overContrast(grey, on: surface, look, increased: true) >= 7, "\(name) in \(look), more contrast")
                }
            }
            let label = ChromeStyle(theme: ChromeTheme(look)).graphLabel.color
            #expect(overContrast(LookColor(light: label, dark: label, extra: label), on: AresiumColor.ground, look,
                                 increased: false) >= 4.5, "graph labels in \(look)")
        }
        #expect(hex(AresiumColor.muted, .light, increased: true) == 0x4D535E)
        #expect(hex(AresiumColor.ink3, .dark, increased: true) == 0x8A8A8A, "marks get stronger too")
    }

    /// The Month screen's cards in light mode are flat: no shadow, a hairline edge that shows on the wall.
    @Test func lightCardsAreFlat() {
        #expect(rgba(AresiumColor.card.shadow, .light, increased: false)[3] == 0)
        #expect(rgba(AresiumColor.card.edge, .light, increased: false)[3] >= 0.1)
        #expect(hex(AresiumColor.card.top, .light, increased: false) != hex(AresiumColor.ground, .light, increased: false))
    }

    @Test func typeStyles() {
        let measures = AresiumType.allCases.map { "\($0) \(Int($0.size))" }
        #expect(measures == ["title 32", "heading 22", "body 17", "bodyStrong 17", "note 15", "figure 56"])
        #expect(AresiumType.title.weight == .semibold && AresiumType.heading.weight == .semibold)
        #expect(AresiumType.body.weight == .medium && AresiumType.note.weight == .medium)
        #expect(AresiumType.bodyStrong.weight == .semibold && AresiumType.figure.weight == .light)
        #expect(AresiumType.allCases.filter(\.tabularDigits) == [.bodyStrong])
        #expect(AresiumType.allCases.allSatisfy { $0.face == .system(tabularDigits: $0.tabularDigits) }, "SF Pro only")
        #expect(AresiumType.figure.largest == 76 && AresiumType.body.largest == nil)
    }

    /// `LongestWord` measures the face it is given: SF Pro sets the same words to another width than Space Grotesk.
    @Test func longestWordMeasuresTheFaceItIsGiven() {
        AppFont.register()
        let words = ["Versicherungen", "Bus & Bahn"]
        let grotesk = LongestWord.width(in: words, face: .spaceGrotesk, size: 13, at: .large)
        let sf = LongestWord.width(in: words, face: .sfPro, size: 13, at: .large)
        #expect(sf > 60 && grotesk > 60 && sf != grotesk)
        let sfWidth = ceil(("Versicherungen" as NSString).size(withAttributes: [
            .font: UIFont.systemFont(ofSize: 13, weight: .semibold)]).width)
        #expect(sf == sfWidth)
        #expect(LongestWord.amounts(["1.703 €"], face: .sfPro, size: 15, at: .large) > 0)
    }

    // MARK: helpers

    private func hex(_ token: LookColor, _ look: WindowLook) -> UInt32 {
        hex(UIColor(token.color(look)), look == .light ? .light : .dark)
    }

    private func hex(_ color: UIColor, _ style: UIUserInterfaceStyle) -> UInt32 {
        let (r, g, b) = components(color, style)
        func byte(_ value: Double) -> UInt32 { UInt32((value * 255).rounded()) }
        return byte(r) << 16 | byte(g) << 8 | byte(b)
    }

    private func components(_ color: UIColor, _ style: UIUserInterfaceStyle) -> (Double, Double, Double) {
        let ui = color.resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        ui.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return (Double(red), Double(green), Double(blue))
    }

    private func traits(_ look: WindowLook, increased: Bool) -> UITraitCollection {
        UITraitCollection { traits in
            traits.userInterfaceStyle = look == .light ? .light : .dark
            traits.accessibilityContrast = increased ? .high : .normal
        }
    }

    private func rgba(_ token: LookColor, _ look: WindowLook, increased: Bool) -> [Double] {
        let ui = UIColor(token.color(look)).resolvedColor(with: traits(look, increased: increased))
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        ui.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return [Double(red), Double(green), Double(blue), Double(alpha)]
    }

    private func hex(_ token: LookColor, _ look: WindowLook, increased: Bool) -> UInt32 {
        rgba(token, look, increased: increased).prefix(3).reduce(0) { $0 << 8 | UInt32(($1 * 255).rounded()) }
    }

    /// The contrast of `text` laid over `surface` (both may be see-through; the surface over the look's wall).
    private func overContrast(_ text: LookColor, on surface: LookColor, _ look: WindowLook, increased: Bool) -> Double {
        func over(_ top: [Double], _ under: [Double]) -> [Double] {
            (0..<3).map { top[$0] * top[3] + under[$0] * (1 - top[3]) } + [1]
        }
        let wall = rgba(AresiumColor.ground, look, increased: increased)
        let back = over(rgba(surface, look, increased: increased), wall)
        let front = over(rgba(text, look, increased: increased), back)
        func linear(_ c: Double) -> Double { c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        func luminance(_ c: [Double]) -> Double { 0.2126 * linear(c[0]) + 0.7152 * linear(c[1]) + 0.0722 * linear(c[2]) }
        let (a, b) = (luminance(front), luminance(back))
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    private func luminance(_ token: LookColor, _ look: WindowLook) -> Double {
        let (r, g, b) = components(UIColor(token.color(look)), look == .light ? .light : .dark)
        func linear(_ c: Double) -> Double { c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
    }

    private func contrast(_ a: LookColor, _ b: LookColor, _ look: WindowLook) -> Double {
        let (high, low) = (max(luminance(a, look), luminance(b, look)), min(luminance(a, look), luminance(b, look)))
        return (high + 0.05) / (low + 0.05)
    }
}

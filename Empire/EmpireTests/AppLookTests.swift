import SwiftUI
import Testing
import UIKit
@testable import Empire

/// App looks (Shared/Design/AppLook.swift): an identity's look fields default to the Empire's look as it was drawn before
/// looks existed, the appearance an app offers beyond the three, and how the root resolves the window's and the
/// switcher cover's look from the saved appearance and an extra appearance's flag.
struct AppLookTests {
    /// A made-up extra appearance (Aresium's Wine is in Aresium's own tests).
    private let extra = ExtraAppearance(key: "demo.extra", scheme: .dark) { "Extra" }

    // MARK: the defaults are today's look

    @Test func everyIdentityDefaultsToTheEmpiresLook() {
        for app in EmpireAppIdentity.all + [EmpireAppIdentity(service: "demo", name: "Demo")] {
            #expect(app.look == .empire)
        }
        #expect(EmpireAppIdentity.aresium.styled(.empire) == .aresium)
    }

    @Test func theEmpiresLookIsTodaysValues() {
        let look = AppLook.empire
        #expect(look.text == .named("SpaceGrotesk-Light_Regular"))
        #expect(look.numbers == .named("JetBrainsMono-Regular"))
        #expect(look.accent == nil, "the accent each app hands the pieces, as before")
        #expect(look.switchOn == nil)
        #expect(look.surface == .glass, "GlassCard")
        #expect(look.extraAppearance == nil)
        #expect(look.colors.coverGround == nil, "the switcher cover keeps the launch background")
        let colors = look.colors
        #expect(colors.ground.pair == Ink.background && colors.ink.pair == Ink.primary)
        #expect(colors.secondary.pair == Ink.secondary && colors.muted.pair == Ink.muted && colors.mark.pair == Ink.muted)
        #expect(colors.line.pair == Ink.line && colors.press.pair == Ink.press && colors.raised.pair == Ink.card2)
        #expect(colors.edge.pair == Ink.edge)
    }

    /// The shared pieces' fonts: the same `Font` as `AppFont` gave them.
    @Test func theEmpiresFacesSetTheSameFontsAsAppFont() {
        for (size, weight) in [(CGFloat(15), Font.Weight.medium), (12, .regular), (11, .semibold), (22, .bold)] {
            #expect(LookFace.spaceGrotesk.font(size: size, scaled: size * 1.3, weight: weight)
                    == AppFont.text(size, weight: weight))
            #expect(LookFace.jetBrainsMono.font(size: size, scaled: size * 1.3, weight: weight)
                    == AppFont.number(size, weight: weight))
        }
        #expect(LookFace.spaceGrotesk.font(fixedSize: 80, weight: .bold) == .custom(AppFont.textName, fixedSize: 80).weight(.bold))
    }

    /// What a piece draws with in the Empire's look: the very colours it named before, and the app's accent.
    @Test func theEmpiresLookDrawsWithInkAndTheAppsAccent() {
        for window in WindowLook.allCases {
            let drawn = DrawnLook(look: .empire, window: window)
            #expect(drawn.ground == Ink.background && drawn.ink == Ink.primary && drawn.secondary == Ink.secondary)
            #expect(drawn.muted == Ink.muted && drawn.mark == Ink.muted && drawn.line == Ink.line)
            #expect(drawn.press == Ink.press && drawn.raised == Ink.card2 && drawn.edge == Ink.edge)
            #expect(drawn.ownAccent == nil)
            #expect(drawn.accent(.arestemis) == AppAccent.arestemis.color)
            #expect(drawn.accent(nil) == nil)
            #expect(drawn.wallLight(.arestemis) != nil)
            #expect(drawn.wallLight(AppAccent(color: .red, deep: .red, lightsWall: false)) == nil)
            #expect(drawn.switchOn(.arestemis) == EmpireSwitchStyle.onColor(.arestemis))
            #expect(drawn.switchOn(nil) == EmpireSwitchStyle.onColor(nil))
        }
    }

    /// A look's own accent wins over the app's, and the app's accent then no longer lights the wall.
    @Test func aLooksOwnAccentReplacesTheAppsAccent() {
        var look = AppLook.empire
        look.accent = LookColor(light: 0x111111, dark: 0x222222, extra: 0x333333)
        let drawn = DrawnLook(look: look, window: .extra)
        #expect(hex(drawn.accent(.arestemis)!, .dark) == 0x333333)
        #expect(drawn.wallLight(.arestemis) == nil)
    }

    // MARK: colours per look

    @Test func lookColoursResolvePerWindowLook() {
        let color = LookColor(light: 0xFFFFFF, dark: 0x000000, extra: 0x4A0E1E)
        #expect(hex(color.color(.light), .light) == 0xFFFFFF)
        #expect(hex(color.color(.dark), .dark) == 0x000000)
        #expect(hex(color.color(.extra), .dark) == 0x4A0E1E)
        #expect(hex(color.color(.extra), .light) == 0x4A0E1E, "the extra one whatever the trait")
        // An Empire pair shows its dark side in an extra appearance (a dark one).
        #expect(LookColor(Ink.background).color(.extra) == Ink.background)
    }

    // MARK: Settings → Appearance per identity

    @Test func appearanceListsTheThreeChoicesAndTheIdentitysExtraOneLast() {
        let three: [AppearanceOption] = [.standard(.iPhone), .standard(.light), .standard(.dark)]
        #expect(AppearanceSetting(saved: .iPhone, extraOn: false, offered: nil).options == three)
        #expect(AppearanceSetting(saved: .iPhone, extraOn: false, offered: extra).options == three + [.extra])
        #expect(AppearanceSetting(saved: .light, extraOn: true, offered: extra).name(of: .extra) == "Extra")
        AppLanguage.$scoped.withValue(.german) {
            #expect(AppearanceSetting(saved: .light, extraOn: false, offered: nil).name(of: .standard(.light)) == "Hell")
        }
    }

    /// Choosing like the iPhone, light or dark turns the extra one off; the extra one keeps the choice under it, so
    /// turning it off returns there.
    @Test func turningTheExtraAppearanceOffReturnsToTheSavedOne() {
        for saved in Appearance.allCases {
            var setting = AppearanceSetting(saved: saved, extraOn: false, offered: extra)
            setting.choose(.extra)
            #expect(setting.extraOn && setting.saved == saved && setting.chosen == .extra)
            #expect(setting.shown == ShownAppearance(scheme: .dark, extra: true))
            setting.extraOn = false                         // its flag turned off elsewhere (Aresium's band)
            #expect(setting.chosen == .standard(saved))
            #expect(setting.shown == ShownAppearance(scheme: saved.colorScheme, extra: false))
            setting.extraOn = true
            setting.choose(.standard(.light))
            #expect(!setting.extraOn && setting.saved == .light && setting.chosen == .standard(.light))
        }
    }

    /// An app that offers no extra appearance shows and changes nothing for a flag of that name.
    @Test func withoutAnExtraAppearanceItsFlagChangesNothing() {
        var setting = AppearanceSetting(saved: .dark, extraOn: true, offered: nil)
        #expect(setting.chosen == .standard(.dark))
        #expect(setting.shown == ShownAppearance(scheme: .dark, extra: false))
        setting.choose(.standard(.light))
        #expect(setting.extraOn, "the flag is not the app's to write")
        setting.choose(.extra)
        #expect(setting.saved == .light && setting.chosen == .standard(.light))
    }

    // MARK: the window's and the cover's look

    /// Each appearance with the flag on or off, offered or not: what the window is held in and what its tokens and the
    /// switcher cover resolve to. The cover is handed the same `ShownAppearance` the window gets (`WindowReference`).
    @Test(arguments: Appearance.allCases)
    func theRootResolvesTheWindowAndCoverLook(saved: Appearance) {
        for offered in [nil, extra] {
            for flag in [false, true] {
                let shown = AppearanceSetting(saved: saved, extraOn: flag, offered: offered).shown
                if flag && offered != nil {
                    #expect(shown == ShownAppearance(scheme: .dark, extra: true))
                    #expect(shown.interfaceStyle == .dark)
                    #expect(shown.windowLook(showing: .light) == .extra)
                    #expect(shown.windowLook(showing: .dark) == .extra)
                } else {
                    #expect(shown == ShownAppearance(scheme: saved.colorScheme, extra: false))
                    #expect(shown.interfaceStyle == saved.interfaceStyle)
                    #expect(shown.windowLook(showing: .light) == (saved == .dark ? .dark : .light))
                    #expect(shown.windowLook(showing: .dark) == (saved == .light ? .light : .dark))
                }
            }
        }
    }

    /// A screen holding a look (Aresium's red mode) holds the window and the cover in it over light or dark; the extra
    /// appearance stays as it is, scheme included.
    @Test func aHeldLookGoesOverTheChoice() {
        let light = ShownAppearance(scheme: .light, extra: false)
        #expect(light.holding(.dark) == ShownAppearance(scheme: .dark, extra: false))
        #expect(light.holding(nil) == light)
        let extra = ShownAppearance(scheme: .dark, extra: true)
        #expect(extra.holding(.dark) == extra && extra.holding(.light) == extra)
    }

    /// The cover's wall: the launch background in the Empire's look, a look's own ground (and its extra one) otherwise.
    @Test func theCoverTakesTheLooksGround() {
        let launch = UIColor(named: "LaunchBackground")
        for extra in [false, true] {
            for style in [UIUserInterfaceStyle.light, .dark] {
                #expect(PrivacyCoverView.ground(.empire, extra: extra).map { hex($0, style) } == launch.map { hex($0, style) })
            }
        }
        var look = AppLook.empire
        look.colors.coverGround = LookColor(light: 0xFFFFFF, dark: 0x000000, extra: 0x4A0E1E)
        look.extraAppearance = extra
        #expect(PrivacyCoverView.ground(look, extra: true).map { hex($0, .dark) } == 0x4A0E1E)
        #expect(PrivacyCoverView.ground(look, extra: false).map { hex($0, .light) } == 0xFFFFFF)
        #expect(PrivacyCoverView.ground(look, extra: false).map { hex($0, .dark) } == 0x000000)
    }

    // MARK: helpers

    private func hex(_ color: Color, _ style: UIUserInterfaceStyle) -> UInt32 { hex(UIColor(color), style) }

    private func hex(_ color: UIColor, _ style: UIUserInterfaceStyle) -> UInt32 {
        let ui = color.resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        ui.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        func byte(_ value: CGFloat) -> UInt32 { UInt32((value * 255).rounded()) }
        return byte(red) << 16 | byte(green) << 8 | byte(blue)
    }
}

import Testing
import UIKit
@testable import Aresium

/// The app icon choice: the names iOS knows the icons by, what a stored name reads as, and that the built app holds
/// every icon and preview it names.
@MainActor
struct AppIconTests {
    @Test func eachIconReadsBackFromItsName() {
        for icon in AresiumAppIcon.allCases {
            #expect(AresiumAppIcon(alternateName: icon.alternateName) == icon, "\(icon)")
        }
        #expect(AresiumAppIcon.silver.alternateName == nil)
        #expect(AresiumAppIcon.allCases.compactMap(\.alternateName)
                == ["CubeGold", "CubeRoseGold", "CubeBlue", "CubeGreen", "CubeRed"])
    }

    /// Names of icons earlier builds had, an empty name and an unknown one read as silver, the primary icon.
    @Test(arguments: ["CubeMirror", "CubeOneLine", "AppIcon", "CubeSilver", "", "cubegold"])
    func removedOrUnknownNamesReadAsSilver(_ name: String) {
        #expect(AresiumAppIcon(alternateName: name) == .silver)
    }

    @Test(arguments: ["CubeMirror", "CubeOneLine", "AppIcon"])
    func choosingSilverClearsANameAnOlderBuildSet(_ name: String) {
        #expect(AresiumAppIcon(alternateName: name) == .silver, "it reads as silver")
        #expect(AresiumAppIcon.silver.needsSetting(over: name), "yet iOS still shows it, so silver sets the primary icon")
        #expect(AresiumAppIcon.gold.needsSetting(over: name))
    }

    @Test func theIconIOSAlreadyShowsAsksNothing() {
        for icon in AresiumAppIcon.allCases {
            #expect(!icon.needsSetting(over: icon.alternateName), "\(icon)")
        }
        #expect(AresiumAppIcon.gold.needsSetting(over: nil) && AresiumAppIcon.silver.needsSetting(over: "CubeGold"))
    }

    @Test func eachIconIsNamedForItsFinish() {
        #expect(AresiumAppIcon.allCases.map(\.finish) == ChromeFinish.allCases)
        #expect(AresiumAppIcon.allCases.map(\.finish.name) == ["Silver", "Gold", "Rose gold", "Blue", "Green", "Red"])
        AppLanguage.$scoped.withValue(.german) {
            #expect(AresiumAppIcon.allCases.map(\.finish.name) == ["Silber", "Gold", "Roségold", "Blau", "Grün", "Rot"])
        }
    }

    /// The built app's Info.plist names silver as the primary icon and the five others as alternates, and every
    /// preview image is in the asset catalog.
    @Test func theAppHoldsEveryIconAndPreview() throws {
        let icons = try #require(Bundle.main.infoDictionary?["CFBundleIcons"] as? [String: Any])
        let primary = try #require(icons["CFBundlePrimaryIcon"] as? [String: Any])
        #expect(primary["CFBundleIconName"] as? String == AresiumAppIcon.silver.iconName)
        let alternates = try #require(icons["CFBundleAlternateIcons"] as? [String: Any])
        #expect(Set(alternates.keys) == Set(AresiumAppIcon.allCases.compactMap(\.alternateName)))
        for icon in AresiumAppIcon.allCases {
            #expect(UIImage(named: icon.preview) != nil, "\(icon.preview)")
        }
    }

    /// Each preview is as large as it is ever shown and no larger: an SVG's own size is what the catalog keeps a picture of.
    @Test func aPreviewIsAsLargeAsItIsShown() throws {
        let side = AresiumAppIcon.largestPreview
        for icon in AresiumAppIcon.allCases {
            #expect(try #require(UIImage(named: icon.preview)).size == CGSize(width: side, height: side), "\(icon.preview)")
        }
    }
}

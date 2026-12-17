import CoreText
import SwiftUI

/// Marcellus, Aresium's face for its name only ("ARESIUM" at the top of the Month screen and in the band at its end),
/// bundled in the app with its licence (SIL Open Font License 1.1). Text and numbers stay in SF Pro.
nonisolated enum AresiumFont {
    /// Its PostScript name.
    static let wordmarkName = "Marcellus-Regular"
    static let file = "Marcellus-Regular"

    /// Once at launch, beside `AppFont.register()`.
    static func register(in bundle: Bundle = .main) {
        guard let url = bundle.url(forResource: file, withExtension: "ttf") else { return }
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
    }

    /// The wordmark at one size whatever the text size: it is a name, drawn as a mark.
    static func wordmark(_ size: CGFloat) -> Font { .custom(wordmarkName, fixedSize: size) }
}

extension BundledLicence {
    /// The wordmark's face; its licence travels with it, shown on Settings → About → Fonts & licences.
    static func marcellus() -> BundledLicence {
        BundledLicence(name: "Marcellus", purpose: String(localized: "The name Aresium"),
                       licenceName: "SIL Open Font License 1.1", file: "OFL-Marcellus")
    }
}

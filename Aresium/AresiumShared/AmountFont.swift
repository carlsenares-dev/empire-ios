import CoreText
import SwiftUI
import UIKit

extension AppFont {
    static func amount(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        text(size, weight: weight).monospacedDigit()
    }

    /// The same face as a UIKit font, for measuring a column of amounts before they are laid out (`LongestWord`).
    static func amountDescriptor(size: CGFloat, weight: UIFont.Weight) -> UIFontDescriptor {
        UIFontDescriptor(name: textName, size: size).addingAttributes([
            .traits: [UIFontDescriptor.TraitKey.weight: weight],
            .featureSettings: [[UIFontDescriptor.FeatureKey.type: kNumberSpacingType,
                                UIFontDescriptor.FeatureKey.selector: kMonospacedNumbersSelector]]
        ])
    }
}

import CoreText
import SwiftUI
import UIKit

extension AppFont {
    static func amount(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        text(size, weight: weight).monospacedDigit()
    }
}

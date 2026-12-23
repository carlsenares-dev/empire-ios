import SwiftUI

// `WholeWords` and `LongWords` are Shared's (`Shared/Design/WholeWords.swift`).

/// A row's words with its amount: side by side, and at the accessibility sizes the amount below them, where beside it a
/// name would keep room for a few letters.
struct RowColumns<Words: View, Amount: View>: View {
    var alignment: VerticalAlignment = .center
    var spacing: CGFloat = 12
    @ViewBuilder let words: Words
    @ViewBuilder let amount: Amount
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: alignment, spacing: spacing))
        layout {
            words.frame(maxWidth: .infinity, alignment: .leading)
            amount
        }
    }
}

extension DynamicTypeSize {
    /// How many lines a text of `standard` lines takes as it grows: one more above the standard size, and at the
    /// accessibility sizes as many as it needs.
    func lines(_ standard: Int) -> Int? {
        isAccessibilitySize ? nil : self > .large ? standard + 1 : standard
    }
}

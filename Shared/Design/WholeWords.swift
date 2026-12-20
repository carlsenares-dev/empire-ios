import SwiftUI

// Text that never breaks inside a word at the larger text sizes, for every app: a row's title, a sheet's title, a name.

/// Text that wraps between its words and never inside one: at the larger text sizes it is drawn at the largest size up to
/// the person's at which its longest word still fits the room. An amount is one word (its currency is joined to it), so
/// it is never cut. Font, colour and line limit come from outside; a face set by `FaceFont` (`lookFont`, a scaled
/// metric's fixed size) is set again at each smaller size, so it gets smaller too. A word too wide even at the standard
/// size is hyphenated at the person's size (`LongWords`).
struct WholeWords: View {
    let text: String
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.font) private var font
    @Environment(\.scaledFace) private var scaledFace

    init(_ text: String) { self.text = text }

    var body: some View {
        if typeSize <= .large {
            LongWords(text, betweenWords: false)
        } else {
            // The face is set again only while its font is the one in effect (no other font set between).
            let face = scaledFace.flatMap { $0.font == font ? $0 : nil }
            // Each candidate is as wide as its longest word, so the first that fits keeps every word on one line.
            ViewThatFits(in: .horizontal) {
                ForEach(Self.sizes(from: typeSize), id: \.self) { size in
                    ZStack {
                        ForEach(Self.words(of: text), id: \.self) { Text(verbatim: $0).lineLimit(1).hidden() }
                        whole.frame(idealWidth: 1)
                    }
                    .modifier(FaceAgain(face: face))
                    .dynamicTypeSize(size)
                }
                // A word too wide even at the standard size: hyphenated where it stands.
                whole.typesettingLanguage(LongWords.hyphenating)
            }
        }
    }

    private var whole: some View { Text(verbatim: text).fixedSize(horizontal: false, vertical: true) }

    /// The person's size, then every smaller one down to the standard size.
    static func sizes(from typeSize: DynamicTypeSize) -> [DynamicTypeSize] {
        DynamicTypeSize.allCases.filter { $0 <= typeSize && $0 >= .large }.reversed()
    }

    static func words(of text: String) -> [String] {
        var seen = Set<Substring>()
        return text.split { $0 == " " || $0.isNewline }.filter { seen.insert($0).inserted }.map(String.init)
    }
}

/// A `FaceFont` set again inside a smaller text size, where its scaled metric gives the smaller size; nothing without one.
private struct FaceAgain: ViewModifier {
    let face: ScaledFace?

    func body(content: Content) -> some View {
        if let face { content.modifier(face.modifier) } else { content }
    }
}

/// Words whose lines break where the line ends: where every word fits on a line, between words
/// (`wrapsBetweenWords`), or as the app's language does with `betweenWords` off; where a word is wider than the line,
/// the whole text is typeset by German rules, which hyphenate that word ("Haushalts-waren"), as a German label is
/// ("sor-tiert"), instead of breaking it at a bare letter. The font comes from outside, so the words measured have it.
struct LongWords: View {
    let text: String
    var betweenWords = true

    /// The rules that hyphenate a word wider than the line, in either language of the app: English rules never do.
    static let hyphenating = Locale.Language(identifier: "de")

    init(_ text: String, betweenWords: Bool = true) {
        self.text = text
        self.betweenWords = betweenWords
    }

    var body: some View {
        // The first candidate is as wide as the longest word, so it fits only where every word fits on a line.
        ViewThatFits(in: .horizontal) {
            ZStack {
                ForEach(WholeWords.words(of: text), id: \.self) { Text(verbatim: $0).lineLimit(1).hidden() }
                fitting.frame(idealWidth: 1)
            }
            whole.typesettingLanguage(Self.hyphenating)
        }
    }

    @ViewBuilder private var fitting: some View {
        if betweenWords { whole.wrapsBetweenWords() } else { whole }
    }

    private var whole: some View { Text(verbatim: text).fixedSize(horizontal: false, vertical: true) }
}

extension View {
    /// Its lines break between words only. Typeset as German, the system hyphenates a long word where a line wraps
    /// ("Ein-nahmen"); typeset by English rules (which change nothing else in a German text) it moves the word to the next
    /// line. A single word wider than the line still breaks.
    func wrapsBetweenWords() -> some View { typesettingLanguage(Locale.Language(identifier: "en")) }
}

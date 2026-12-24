import SwiftUI

/// Another account has payments of the file: how many, and what each answer does. Under it some of them.
struct FileCheckOverlap: View {
    let words: OverlapWords

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            title(words.found)
            if let number = words.number { detail(number) }
            title(words.question)
            if let does = words.yesDoes { detail("\(words.yes): \(does)") }
            if let does = words.noDoes { detail("\(words.no): \(does)") }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.top, 14).padding(.horizontal, 4)
        .accessibilityIdentifier("importOverlap")
    }

    private func title(_ text: String) -> some View {
        Text(verbatim: text).font(Font.system(.subheadline, weight: .semibold)).foregroundStyle(AresiumColor.ink).lineSpacing(3)
    }

    private func detail(_ text: String) -> some View {
        Text(verbatim: text).font(Font.system(.footnote, weight: .medium)).foregroundStyle(AresiumColor.ink2).lineSpacing(2)
    }
}

/// Its answers, all alike: none is the one to take.
struct FileCheckOverlapButtons: View {
    let words: OverlapWords
    let yes: () -> Void
    let no: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            Button(action: yes) { Text(verbatim: words.yes) }.accessibilityIdentifier("overlapYes")
            Button(action: no) { Text(verbatim: words.no) }.accessibilityIdentifier("overlapNo")
        }
        .buttonStyle(LookWordButtonStyle())
    }
}

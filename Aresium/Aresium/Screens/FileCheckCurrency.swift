import SwiftUI

/// "Amounts in GBP · Change" with its small lines, and "Add up in GBP · Change" under it where a new store asks: the same
/// in the readings, the column check and the short sheet. Nothing for a file that states every payment's currency.
struct FileCheckCurrency: View {
    let lines: CurrencyLines
    /// The file is being read again.
    let isReading: Bool
    let changeRows: (String) -> Void
    let changeHome: (HomeCurrency) -> Void

    var body: some View {
        if !lines.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                if let code = lines.rows {
                    CurrencyLine(text: FileCheckWording.amounts(in: code), code: code, currencies: ReadableCurrency.codes,
                                 suggested: lines.suggested, pick: changeRows)
                        .disabled(isReading)
                    ForEach(lines.details(), id: \.self) { detail in
                        Text(verbatim: detail).font(Font.system(.footnote, weight: .medium)).foregroundStyle(AresiumColor.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                if let home = lines.home {
                    CurrencyLine(text: FileCheckWording.addUp(in: home.code), code: home.code,
                                 currencies: lines.homeChoices.map(\.code), suggested: [home.code] + lines.suggested,
                                 pick: { if let home = HomeCurrency($0) { changeHome(home) } })
                        .disabled(isReading)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
        }
    }
}

/// One currency in words, with Change, which opens the list. The words wrap; Change goes under them where the two don't
/// fit side by side.
struct CurrencyLine: View {
    let text: String
    let code: String
    let currencies: [String]
    let suggested: [String]
    /// Without it the line only says what is.
    var canChange = true
    /// The import's result writes smaller than the file check.
    var font = Font.system(.subheadline, weight: .semibold)
    let pick: (String) -> Void
    @State private var picks = false

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) {
                words
                if canChange {
                    Text(verbatim: "·").font(font).foregroundStyle(AresiumColor.muted).accessibilityHidden(true)
                    change
                }
            }
            VStack(alignment: .leading, spacing: 0) {
                words.fixedSize(horizontal: false, vertical: true)
                if canChange { change }
            }
        }
        .sheet(isPresented: $picks) { CurrencyListSheet(currencies: currencies, suggested: suggested, selected: code, pick: pick) }
        #if DEBUG
        .task {
            // Screenshots: `-openCurrencyList` opens the list at once.
            if LaunchArguments.current.contains("-openCurrencyList") { picks = true }
        }
        #endif
    }

    private var words: some View { Text(verbatim: text).font(font).foregroundStyle(AresiumColor.ink) }

    private var change: some View {
        Button { picks = true } label: {
            Text("Change").font(font).foregroundStyle(AresiumColor.ink).underline()
                .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: FileCheckWording.changeLabel(code)))
        .accessibilityIdentifier("changeCurrency")
    }
}

import SwiftUI

/// Why a file doesn't fit the payments its account has, and what each of the buttons below does. In the readings, the
/// column check and the short sheet.
struct FileCheckStop: View {
    let stop: ImportStop
    let home: HomeCurrency
    let choices: FileCheckChoices

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let reread = stop.readDifferently {
                let words = ImportWording.readDifferently(reread, home: home)
                title(words.title)
                ForEach(Array(words.rows.enumerated()), id: \.offset) { _, row in detail(row) }
                detail(words.remedy)
            }
            if let days = stop.knownDays { title(ImportWording.knownDays(days)) }
            ForEach(choices.lines(), id: \.self) { detail($0) }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.top, 16).padding(.horizontal, 4)
        .accessibilityIdentifier("importStop")
    }

    private func title(_ text: String) -> some View {
        Text(verbatim: text).font(Font.system(.subheadline, weight: .semibold)).foregroundStyle(AresiumColor.ink).lineSpacing(3)
    }

    private func detail(_ text: String) -> some View {
        Text(verbatim: text).font(Font.system(.footnote, weight: .medium)).foregroundStyle(AresiumColor.ink2).lineSpacing(2)
    }
}

/// The buttons of a file that doesn't fit, all alike: none is the one to take.
struct FileCheckStopButtons: View {
    let choices: FileCheckChoices
    let account: AccountQuestion?
    let changeAccount: (AccountPick) -> Void
    let changeColumns: () -> Void
    let importAnyway: () -> Void
    @State private var picksAccount = false

    var body: some View {
        VStack(spacing: 10) {
            if choices.canChangeAccount {
                Button { picksAccount = true } label: { Text("Change account") }
                    .accessibilityIdentifier("changeStoppedAccount")
            }
            if choices.canChangeColumns {
                Button(action: changeColumns) { Text("Change columns") }
                    .accessibilityIdentifier("changeColumns")
            }
            if choices.canImportAnyway {
                Button(action: importAnyway) { Text(verbatim: choices.importLabel()) }
                    .accessibilityIdentifier("importAnyway")
            }
        }
        .buttonStyle(LookWordButtonStyle())
        .sheet(isPresented: $picksAccount) {
            if let account { AccountListSheet(question: account, pick: changeAccount) }
        }
    }
}

import SwiftUI

/// Settings → Data → Currency: the list with the current one ticked. A tap asks once, then the app adds up in it.
struct CurrencySettingsScreen: View {
    @Bindable var model: CurrencyChoiceModel

    var body: some View {
        CurrencyList(currencies: model.currencies, suggested: model.suggested, selected: model.home.code,
                     working: model.changing?.code, problem: model.problem, note: CurrencyChoiceWording.note(),
                     pick: model.pick)
            .task { await model.load() }
            .alert(Text(verbatim: model.question.map { CurrencyChoiceWording.title($0) } ?? ""), isPresented: $model.asks,
                   presenting: model.question) { question in
                Button { model.confirm(question) } label: { Text(verbatim: CurrencyChoiceWording.confirm(question)) }
                Button("Cancel", role: .cancel) {}
            } message: { question in
                Text(verbatim: CurrencyChoiceWording.message(question))
            }
            .tint(AresiumColor.ink)
    }
}

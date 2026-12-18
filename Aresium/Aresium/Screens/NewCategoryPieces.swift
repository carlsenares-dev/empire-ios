import SwiftUI

extension View {
    /// The picker uses the same plain ink action and keyboard Return as New category.
    func renameCategoryAlert(_ model: CategoryPickerModel) -> some View {
        modifier(RenameCategoryAlert(model: model))
    }

    func useFittingAlert(_ model: CategoryPickerModel, closed: @escaping () -> Void) -> some View {
        modifier(UseFittingAlert(model: model, closed: closed))
    }

    func newCategoryAlert(_ model: NewCategoryModel, tint: Color = FormButtonStyle.ink,
                          create: @escaping () async -> Void) -> some View {
        modifier(NewCategoryAlert(model: model, tint: tint, create: create))
    }
}

private struct UseFittingAlert: ViewModifier {
    @Bindable var model: CategoryPickerModel
    let closed: () -> Void

    func body(content: Content) -> some View {
        content.alert(Text(verbatim: ChooseCategoriesWording.question(model.fittingAsked)),
                      isPresented: $model.asksToUseFitting) {
            Button(role: .cancel) { closed() } label: { Text(verbatim: ChooseCategoriesWording.notNow()) }
            Button { Task { if await model.useFitting() { closed() } } } label: {
                Text(verbatim: ChooseCategoriesWording.use())
            }
        } message: {
            Text(verbatim: ChooseCategoriesWording.questionLine())
        }
    }
}

private struct RenameCategoryAlert: ViewModifier {
    @Bindable var model: CategoryPickerModel

    func body(content: Content) -> some View {
        content.alert("Rename category", isPresented: $model.showsRename) {
            TextField("Name", text: $model.renameName)
                .textInputAutocapitalization(.sentences)
                .submitLabel(.done)
                .onSubmit {
                    model.showsRename = false
                    Task { await model.rename() }
                }
            Button("Cancel", role: .cancel) { model.cancelRename() }
            Button("Rename") {
                model.showsRename = false
                Task { await model.rename() }
            }
            .disabled(!model.canRename)
        }
        .tint(AresiumColor.ink)
    }
}

private struct NewCategoryAlert: ViewModifier {
    @Bindable var model: NewCategoryModel
    let tint: Color
    let create: () async -> Void

    func body(content: Content) -> some View {
        content
            .alert("New category", isPresented: $model.isAsking) {
                TextField("Name", text: $model.name)
                    .textInputAutocapitalization(.sentences)
                    .submitLabel(.done)
                    .onSubmit {
                        model.isAsking = false
                        Task { await create() }
                    }
                Button("Cancel", role: .cancel) { model.cancel() }
                Button("Create") { Task { await create() } }
                    .disabled(!model.canCreate)
            }
            .tint(tint)
    }
}

/// The receipt window's and Add cash's Category: Apple's menu of the window's choices on the column check's chip, ending
/// with New category… after a divider (the same alert, the category made and picked in the window). While it is made
/// the chip shows the busy sign; a name problem is one line under the row in the windows' problem style.
struct CategoryMenuRow: View {
    @Binding var selection: String?
    let choices: [ReceiptCheckModel.Choice]
    let newCategory: NewCategoryModel
    let create: () async -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            FieldRow(label: String(localized: "Category")) {
                Menu {
                    Picker(selection: $selection) {
                        ForEach(choices) { choice in Text(verbatim: choice.name).tag(choice.id) }
                    } label: { EmptyView() }
                    Divider()
                    Button { newCategory.begin() } label: { Label("New category…", systemImage: "plus") }
                } label: {
                    HStack(spacing: 8) {
                        if newCategory.isMaking { ProgressView().tint(AresiumColor.ink2) }
                        MenuChip(text: choices.first { $0.id == selection }?.name ?? "")
                    }
                }
                .disabled(newCategory.isMaking)
                .accessibilityLabel(Text("Category"))
                .accessibilityIdentifier("categoryMenu")
            }
            if let problem = newCategory.problem {
                FormProblem(text: problem).padding(.horizontal, 12).padding(.bottom, 12)
                    .accessibilityIdentifier("newCategoryProblem")
            }
        }
        .newCategoryAlert(newCategory, create: create)
        #if DEBUG
        .task { _ = await newCategory.debugLaunch(begin: newCategory.begin, create: create) }
        #endif
    }
}

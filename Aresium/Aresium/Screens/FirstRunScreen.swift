import SwiftUI

/// The empty ledger, with a sample month and the ways to get started.
struct FirstRunScreen: View {
    let imports: ImportStore
    let band: AresiumBand
    let catalog: CategoryCatalog?
    /// Why the last restore did not go through.
    var restoreProblem: String?
    /// Import: Choose file, Scan receipt (where the iPhone can), Choose receipt photo, Add cash.
    let importChoices: ImportChoices
    /// The bank guide (`BankGuideSheet`).
    let openGuide: () -> Void
    /// Look around with sample data: the made-up store, apart from the person's.
    let lookAround: () -> Void
    /// An export can be restored now: only while Aresium keeps nothing on this iPhone (`PhoneDataModel.canRestore`).
    let canRestore: Bool
    /// An export or a restore is under way.
    let dataBusy: Bool
    /// The restore's file picker.
    let restore: () -> Void
    let openSettings: () -> Void
    /// The scroll view's height, and the heights of the words and the actions: the actions stand at the end of the first
    /// screenful, as far below the words as it leaves room for.
    @State private var visibleHeight: CGFloat = 0
    @State private var exampleHeight: CGFloat = 0
    @State private var actionsHeight: CGFloat = 0
    @Environment(\.windowLook) private var windowLook
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.locale) private var locale

    var body: some View {
        WordmarkScrollView {
            content
                .padding(.horizontal, 24).padding(.top, Self.top).padding(.bottom, Self.bottom)
                .frame(maxWidth: .infinity, alignment: .leading)
                .onGeometryChange(for: CGFloat.self) { $0.bounds(of: .scrollView)?.height ?? 0 } action: {
                    visibleHeight = $0
                }
        } band: { _ in band }
        .safeAreaInset(edge: .top, spacing: 0) {
            TabRootHeader(dropPoint: true, openSettings: openSettings)
                .background(alignment: .top) { HeaderGround() }
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.hidden)
        .accessibilityElement(children: .contain)
        .background { Rectangle().fill(AresiumColor.ground).ignoresSafeArea() }
    }

    private static let top: CGFloat = 24
    private static let bottom: CGFloat = 12
    private static let gap: CGFloat = 24

    private var content: some View {
        let extra = max(0, visibleHeight - Self.top - Self.bottom - Self.gap - exampleHeight - actionsHeight)
        return VStack(alignment: .leading, spacing: 0) {
            Color.clear.frame(height: extra / 2)
                .accessibilityHidden(true)
            example
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { exampleHeight = $0 }
            Color.clear
                .frame(height: Self.gap + extra / 2)
                .accessibilityHidden(true)
            actions
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { actionsHeight = $0 }
        }
    }

    private var example: some View {
        let language = AppLanguage.preferred([locale.identifier])
        let rows = catalog.map { TourData.exampleMonth(catalog: $0, language: language) } ?? []
        let total = rows.reduce(0) { $0 + $1.cents }
        return VStack(spacing: 10) {
            Text("Example").aresiumType(.note).foregroundStyle(AresiumColor.muted)
                .accessibilityAddTraits(.isHeader)
            if let bar = IncomeBar(side: .expenses, income: total, expenses: total, rows: rows, withCents: false,
                                   language: language) {
                IncomeBarView(bar: bar, showsCaption: false)
            }
            if !typeSize.isAccessibilitySize, let catalog {
                let ids = ["rent", "groceries", "cash"]
                ForEach(Array(zip(ids, rows.prefix(3))), id: \.0) { id, row in
                    SideRow(symbol: CategorySymbol.name(for: catalog.look(id).icon), color: row.color, name: row.name,
                            amount: Money.total(Double(row.cents) / 100, language: language),
                            share: ExpenseShares.label(Int128(row.cents), of: Int128(total), language: language))
                }
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityIdentifier("firstRunExample")
    }

    /// Import, then the three ways on and, after a restore that did not go through, why.
    private var actions: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Sorts your bank's payments. Everything stays on this iPhone.")
                .font(.caption2)
                .foregroundStyle(AresiumColor.muted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, -4)
                .padding(.bottom, 12)
            ImportMenu(choices: importChoices) {
                BusyLabel(text: imports.isBusy ? Text("Reading the file…") : Text("Import"), busy: imports.isBusy,
                          tint: AresiumColor.ground.color(windowLook))
            }
            .buttonStyle(FirstRunImportStyle(busy: imports.isBusy))
            .allowsHitTesting(!imports.isBusy)
            .accessibilityIdentifier("firstRunImport")
            VStack(alignment: .leading, spacing: 0) {
                link(Text("How do I get my file?"), id: "firstRunGuide", action: openGuide)
                link(Text("Look around with sample data"), id: "lookAround", action: lookAround)
                link(Text("Restore from an export"), id: "firstRunRestore", action: restore)
                    .opacity(canRestore ? 1 : 0.5)
                    .disabled(dataBusy || !canRestore)
                if !canRestore {
                    Text("Only while Aresium has no data on this iPhone").aresiumType(.note)
                        .foregroundStyle(AresiumColor.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.bottom, 8)
                }
            }
            .padding(.top, 12)
            if let restoreProblem { FormProblem(text: restoreProblem).padding(.top, 8) }
        }
    }

    /// A way on, in steel: the whole row's width takes the tap; wrapped at large text sizes, room above and below keeps
    /// each one apart from the next.
    private func link(_ title: Text, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            title.aresiumType(.body).foregroundStyle(AresiumColor.steel)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(FirstRunLinkStyle())
        .accessibilityIdentifier(id)
    }

}

/// Import on First run: filled as the other main buttons are (`FormButtonStyle`), the panel's radius; the words wrap
/// rather than shrink at large text sizes.
private struct FirstRunImportStyle: ButtonStyle {
    let busy: Bool
    @Environment(\.drawnLook) private var look

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: AresiumRadius.large, style: .continuous)
        configuration.label
            .aresiumType(.bodyStrong)
            .foregroundStyle(FormButtonStyle.ink)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 20).padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(shape.fill(look.accent(nil) ?? FormButtonStyle.ivory))
            .contentShape(shape)
            .opacity(configuration.isPressed || busy ? 0.7 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

/// The steel ways on: dimmed while pressed.
private struct FirstRunLinkStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.55 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

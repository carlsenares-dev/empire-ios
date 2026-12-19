import SwiftUI

/// First run in the new look, full screen while Aresium has no data: what it does, then Import (its menu: the import's
/// choices) and three ways on in steel: how to get the file, a look around with made-up data, restoring an export (off,
/// and saying why, where Settings has it off). Ink
/// on the ground, no card around the words; the gear for Settings at the top. VoiceOver reads the title first, then
/// Import, then the rest. It ends with the band, as the first screen always has.
struct FirstRunScreen: View {
    let imports: ImportStore
    let band: AresiumBand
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
    @State private var wordsHeight: CGFloat = 0
    @State private var actionsHeight: CGFloat = 0
    @Environment(\.windowLook) private var windowLook

    var body: some View {
        WordmarkScrollView {
            content
                .padding(.horizontal, 24).padding(.top, Self.top).padding(.bottom, Self.bottom)
                .frame(maxWidth: .infinity, alignment: .leading)
                .onGeometryChange(for: CGFloat.self) { $0.bounds(of: .scrollView)?.height ?? 0 } action: {
                    visibleHeight = $0
                }
                .overlay(alignment: .topTrailing) { settings }  // scrolls with the words, never over them
        } band: { _ in band }
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.hidden)
        .accessibilityElement(children: .contain)
        .background { Rectangle().fill(AresiumColor.ground).ignoresSafeArea() }
    }

    /// Above the words: room for the gear. Below the actions: a little room before the screenful ends.
    private static let top: CGFloat = 64
    private static let bottom: CGFloat = 12
    /// At least this much between the words and the actions.
    private static let gap: CGFloat = 40

    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            words
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { wordsHeight = $0 }
            Color.clear
                .frame(height: max(Self.gap, visibleHeight - Self.top - Self.bottom - wordsHeight - actionsHeight))
                .accessibilityHidden(true)
            actions
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { actionsHeight = $0 }
        }
    }

    /// The title (where VoiceOver can drop files) and what Aresium does.
    private var words: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Start with your bank’s file").aresiumType(.title).foregroundStyle(AresiumColor.ink)
                .accessibilityAddTraits(.isHeader)
                .modifier(FileDropPoint(on: true))
            Text("Aresium sorts the payments in it into categories and adds them up. Everything stays on this iPhone.")
                .aresiumType(.body).foregroundStyle(AresiumColor.ink2)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilitySortPriority(3)
    }

    /// Import, then the three ways on and, after a restore that did not go through, why.
    private var actions: some View {
        VStack(alignment: .leading, spacing: 0) {
            ImportMenu(choices: importChoices) {
                BusyLabel(text: imports.isBusy ? Text("Reading the file…") : Text("Import"), busy: imports.isBusy,
                          tint: AresiumColor.ground.color(windowLook))
            }
            .buttonStyle(FirstRunImportStyle(busy: imports.isBusy))
            .allowsHitTesting(!imports.isBusy)
            .accessibilityIdentifier("firstRunImport")
            .accessibilitySortPriority(2)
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
            .accessibilitySortPriority(1)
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

    /// Settings, as on every screen: the gear at the top, read last.
    private var settings: some View {
        Button(action: openSettings) {
            Image(systemName: "gearshape").scaledFont(19, weight: .semibold)
                .foregroundStyle(AresiumColor.steel)
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(FirstRunLinkStyle())
        .accessibilityLabel(Text("Settings"))
        .accessibilitySortPriority(-1)
        .padding(.trailing, 12).padding(.top, 4)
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

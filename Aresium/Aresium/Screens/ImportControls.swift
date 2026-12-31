import SwiftUI
import UniformTypeIdentifiers
import VisionKit

/// The import's symbol wherever it shows (Month's header, Settings → Imports, the drop screen): a document being added,
/// not an arrow that reads as a download.
enum ImportSymbol {
    static let name = "doc.badge.plus"
}

struct ImportChoices {
    let chooseFile: () -> Void
    let scanReceipt: (() -> Void)?
    let choosePhoto: () -> Void
    let addCash: () -> Void
    let paymentsToCheck: Int
    let review: (() -> Void)?

    init(chooseFile: @escaping () -> Void, scanReceipt: @escaping () -> Void, choosePhoto: @escaping () -> Void,
         addCash: @escaping () -> Void, paymentsToCheck: Int = 0, review: (() -> Void)? = nil) {
        self.chooseFile = chooseFile
        self.scanReceipt = VNDocumentCameraViewController.isSupported ? scanReceipt : nil
        self.choosePhoto = choosePhoto
        self.addCash = addCash
        self.paymentsToCheck = paymentsToCheck
        self.review = review
    }

    /// The tour: every choice only answers its import step; nothing is picked, scanned, read or entered.
    static func tour(_ answer: @escaping () -> Void) -> ImportChoices {
        ImportChoices(chooseFile: answer, scanReceipt: answer, choosePhoto: answer, addCash: answer)
    }
}

/// Import as Apple's usual menu: Choose file, Scan receipt, Choose receipt photo, Add cash, opened from `label` (the first
/// screen's main button, the dashboard's import button).
struct ImportMenu<Label: View>: View {
    let choices: ImportChoices
    @ViewBuilder let label: () -> Label

    var body: some View {
        Menu {
            Button("Choose file", systemImage: "doc", action: choices.chooseFile)
            if let scan = choices.scanReceipt {
                Button("Scan receipt", systemImage: "doc.viewfinder", action: scan)
            }
            Button("Choose receipt photo", systemImage: "photo", action: choices.choosePhoto)
            Button("Add cash", systemImage: "banknote", action: choices.addCash)
            if let review = choices.review, choices.paymentsToCheck > 0 {
                Section {
                    Button(ImportPresentation.openChecks(choices.paymentsToCheck), systemImage: "doc.on.doc", action: review)
                }
            }
        } label: {
            label()
        }
        .menuStyle(.button)
    }
}

struct ImportFeedback: View {
    let store: ImportStore
    let palette: Palette
    var offer: ReminderOfferChoice? = nil
    var quickSort: QuickSortOfferChoice? = nil
    let openGuide: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            // One toast per result: a new result starts unmoved (`BottomToast`'s swipe).
            if let banner = store.banner {
                ImportToast(banner: banner, store: store, palette: palette, openGuide: openGuide).id(banner.id)
            } else if let quickSort {
                // Later, also as a swipe down.
                BottomToast(palette: palette, closesBySwipe: { true }, close: quickSort.later) {
                    QuickSortOfferCard(offer: quickSort, palette: palette)
                }
                .id("quick-sort-offer")
                .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            } else if let offer {
                // Not now, also as a swipe down, as the send card's.
                BottomToast(palette: palette, closesBySwipe: { true }, close: offer.notNow) {
                    ReminderOfferCard(offer: offer, palette: palette)
                }
                .id("reminder-offer")
                .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        // An offer comes by itself after the result: it rises into place rather than appearing at once.
        .animation(reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.35), value: shownOffer)
    }

    /// Which offer shows: none, the messages' or the quick sort's.
    private var shownOffer: Int { quickSort != nil ? 2 : offer != nil ? 1 : 0 }
}

private struct ImportToast: View {
    let banner: ImportBanner
    let store: ImportStore
    let palette: Palette
    let openGuide: () -> Void
    @Environment(\.locale) private var locale

    private var asking: Bool {
        guard let share = banner.share else { return false }
        return share.shown == .asking || share.shown == .sending
    }

    var body: some View {
        BottomToast(palette: palette, closesBySwipe: { store.closesBySwipe }, close: { [id = banner.id] in
            if store.banner?.id == id { store.close() }
        }) {
            content
        }
    }

    private var content: some View {
        let language = AppLanguage.preferred([locale.identifier])
        let paypalCard = store.paypalCardQuestion(in: banner)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 9) {
                Image(systemName: banner.success ? "checkmark.circle" : "exclamationmark.circle")
                    .foregroundStyle(banner.success ? AnyShapeStyle(AresiumColor.ink) : AnyShapeStyle(FormProblem.ink))
                Text(banner.message(language: language)).font(Font.system(.footnote, weight: .semibold))
                    .foregroundStyle(AresiumColor.ink).fixedSize(horizontal: false, vertical: true)
            }
            if let unread = banner.unread(language: language) {
                HStack(alignment: .firstTextBaseline, spacing: 9) {
                    Image(systemName: "exclamationmark.triangle").accessibilityHidden(true)
                    Text(verbatim: unread).fixedSize(horizontal: false, vertical: true)
                }
                .font(Font.system(.footnote, weight: .medium)).foregroundStyle(FormProblem.ink)
                .accessibilityElement(children: .combine)
            }
            ForEach(Array(banner.files(language: language).enumerated()), id: \.offset) { _, result in
                Text(result).font(Font.system(.caption, weight: .medium)).foregroundStyle(AresiumColor.ink2)
            }
            ForEach(banner.differences(language: language) + [banner.untold(language: language)].compactMap(\.self), id: \.self) { line in
                Text(verbatim: line).font(Font.system(.caption, weight: .medium)).foregroundStyle(AresiumColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(store.visiblePaypalNotices(banner)) { notice in
                Button { store.openPaypalNotice = notice } label: {
                    HStack(spacing: 9) {
                        Text(verbatim: notice.message(language: language))
                            .font(Font.system(.footnote, weight: notice.waits ? .semibold : .medium))
                            .foregroundStyle(notice.waits ? AresiumColor.ink : AresiumColor.ink2)
                            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").scaledFont(11, weight: .medium)
                            .foregroundStyle(AresiumColor.muted).accessibilityHidden(true)
                    }
                    .frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            if let home = banner.home {
                // What a new store adds up in, where its first file could not say.
                CurrencyLine(text: FileCheckWording.addUp(in: home.chosen.code, language: language), code: home.chosen.code,
                             currencies: home.among.map(\.code), suggested: [home.chosen.code], canChange: store.canChangeHome,
                             font: Font.system(.footnote, weight: .semibold)) { code in
                    guard let currency = HomeCurrency(code) else { return }
                    Task { await store.changeHome(to: currency) }
                }
                if let problem = home.problem { FormProblem(text: problem) }
            }
            if !banner.results.isEmpty, store.paymentsToCheck > 0 {
                Rectangle().fill(AresiumColor.rowLine).frame(height: 1).padding(.vertical, 2)
                Button(action: store.reviewPayments) {
                    HStack(spacing: 9) {
                        Image(systemName: "doc.on.doc").foregroundStyle(AresiumColor.ink2).accessibilityHidden(true)
                        Text(verbatim: ImportPresentation.openChecks(store.paymentsToCheck, language: language))
                            .font(Font.system(.footnote, weight: .semibold)).foregroundStyle(AresiumColor.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.right").scaledFont(11, weight: .medium)
                            .foregroundStyle(AresiumColor.muted).accessibilityHidden(true)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            if !banner.pdfNames.isEmpty {
                if !banner.isPDFOnly {
                    Text(ImportBanner.pdfNotice(language: language)).font(Font.system(.caption, weight: .medium))
                        .foregroundStyle(AresiumColor.ink2)
                }
                ForEach(Array(banner.pdfNames.enumerated()), id: \.offset) { _, name in
                    Text(verbatim: name).font(Font.system(.caption, weight: .medium)).foregroundStyle(AresiumColor.ink2)
                }
                Button(action: openGuide) {
                    Text("How do I get my file?").minimumTapArea()
                }
                .font(Font.system(.footnote, weight: .bold)).tint(AresiumColor.ink)
            }
            if let paypalCard {
                Rectangle().fill(AresiumColor.rowLine).frame(height: 1).padding(.vertical, 2)
                PaypalCardQuestionContent(question: paypalCard) { choice, revision in
                    try await store.answerPaypalCard(choice, matching: revision, in: banner)
                }
            }
            if let share = banner.share {
                // An unknown bank's file just read with the confirmed layout: the offer to send its format.
                Rectangle().fill(AresiumColor.rowLine).frame(height: 1).padding(.vertical, 2)
                BankFormatCardView(card: share, palette: palette) { store.close() }
            }
            if !asking {
                HStack(spacing: 24) {
                    if store.canRetry {
                        Button { Task { await store.importPendingFiles() } } label: { Text("Retry").minimumTapArea() }
                        Button { store.discard() } label: { Text("Discard").minimumTapArea() }
                    } else if paypalCard != nil {
                        // In Close's place: the question goes, the result stays a moment. Month keeps a line for it.
                        Button { store.deferPaypalCard(in: banner) } label: { Text("Later").minimumTapArea() }
                    } else {
                        Button { store.close() } label: {
                            Text("Close", comment: "The import result's button: closes the notice, nothing else.")
                                .minimumTapArea()
                        }
                    }
                }.font(Font.system(.footnote, weight: .bold)).tint(AresiumColor.ink)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct BottomToast<Content: View>: View {
    let palette: Palette
    /// Whether a swipe may close it now (read as the swipe ends, so a state that changed meanwhile counts).
    let closesBySwipe: () -> Bool
    let close: () -> Void
    @ViewBuilder let content: () -> Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The content's own height: the card is never taller, and scrolls when the screen is shorter.
    @State private var height: CGFloat = 0
    /// The height it is shown at (less than `height` when it scrolls).
    @State private var shownHeight: CGFloat = 0
    /// How far the finger has moved it; back to 0 by itself when the drag ends or is cancelled.
    @GestureState private var dragging: CGFloat = 0
    /// Where it is after the finger let go: sliding off, or back into place.
    #if DEBUG
    /// Screenshots: `-sampleBannerDrag <points>` shows it moved down as a swipe moves it.
    @State private var released = CGFloat(Double(LaunchArguments.value("-sampleBannerDrag") ?? "") ?? 0)
    #else
    @State private var released: CGFloat = 0
    #endif

    var body: some View {
        ScrollView {
            content()
                .padding(14)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.hidden)
        .frame(maxHeight: height)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { shownHeight = $0 }
        .clipShape(RoundedRectangle(cornerRadius: AresiumRadius.medium))
        .background {
            ZStack {
                RoundedRectangle(cornerRadius: AresiumRadius.medium)
                    .fill(Material.ultraThinMaterial.shadow(.drop(color: Ink.shadow, radius: 20, y: 12)))
                RoundedRectangle(cornerRadius: AresiumRadius.medium).fill(AresiumColor.fill)
            }
        }
        .overlay(RoundedRectangle(cornerRadius: AresiumRadius.medium).stroke(AresiumColor.rowLine))
        .padding(.horizontal, 18).padding(.bottom, 14)
        .offset(y: dragging + released)
        .gesture(swipeAway, isEnabled: closesBySwipe() && height <= shownHeight + 1)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.updatesFrequently)
        .accessibilityAction(.escape) { if closesBySwipe() { close() } }
    }

    /// The swipe: the card follows the finger down (upwards only a little, as a sheet does); let go far or fast enough
    /// it slides off and closes, else it goes back. With Reduce Motion it closes without sliding off.
    private var swipeAway: some Gesture {
        DragGesture(minimumDistance: 8)
            .updating($dragging) { value, state, _ in state = Self.follow(value.translation.height) }
            .onEnded { value in
                // The finger's offset ends here (`dragging` is 0 again); `released` takes over from where it is.
                released = Self.follow(value.translation.height)
                let closes = value.translation.height > 44 || value.predictedEndTranslation.height > 140
                guard closes, closesBySwipe() else {
                    withAnimation(reduceMotion ? nil : .spring(duration: 0.3)) { released = 0 }
                    return
                }
                if reduceMotion {
                    close()
                    return
                }
                withAnimation(.easeOut(duration: 0.2)) {
                    released = shownHeight + 60          // below the screen's edge, shadow and all
                } completion: {
                    close()
                }
            }
    }

    /// Down follows the finger; up gives only a little.
    private static func follow(_ translation: CGFloat) -> CGFloat { translation > 0 ? translation : translation / 6 }
}

struct ReminderOfferChoice {
    /// How often the reminder would come (the line names it).
    let interval: MessageInterval
    let turnOn: () -> Void
    let notNow: () -> Void
}

struct ReminderOfferCard: View {
    let offer: ReminderOfferChoice
    let palette: Palette

    var body: some View {
        OfferCard(symbol: "bell", title: String(localized: "Remind you to import your bank’s new file?"),
                  line: MessageWording.offerLine(offer.interval), main: Text("Turn on"), quiet: Text("Not now"),
                  palette: palette, act: offer.turnOn, decline: offer.notNow)
    }
}

struct OfferCard: View {
    let symbol: String
    let title: String
    let line: String
    let main: Text
    let quiet: Text
    let palette: Palette
    let act: () -> Void
    let decline: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 9) {
                Image(systemName: symbol).foregroundStyle(AresiumColor.ink2).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: title).font(Font.system(.subheadline, weight: .semibold))
                        .foregroundStyle(AresiumColor.ink).fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    Text(verbatim: line).font(Font.system(.footnote, weight: .medium))
                        .foregroundStyle(AresiumColor.ink2).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
                }
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 24) {
                    mainButton.fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: 0)
                    quietButton
                }
                VStack(alignment: .leading, spacing: 10) {
                    mainButton
                    quietButton
                }
            }
            .padding(.top, 12)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var mainButton: some View {
        Button(action: act) { main }
            .buttonStyle(FormButtonStyle(accent: nil))
    }

    private var quietButton: some View {
        Button(action: decline) { quiet.minimumTapArea() }
            .buttonStyle(.plain)
            .font(Font.system(.footnote, weight: .bold)).foregroundStyle(AresiumColor.ink)
            .fixedSize(horizontal: false, vertical: true)
    }
}

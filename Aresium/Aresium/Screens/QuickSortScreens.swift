import SwiftUI

/// The flow: a sheet at full height. The bar: "Not sorted" with the progress under it ("3 of 12, 41 sorted") and Done;
/// a thin line shows how far through the cards. One card at a time: its name, money, months and example lines, then its
/// side's tiles; a tap sorts and the next card slides in (Reduce Motion: a fade). Undo, Leave unsorted and Skip in the
/// bar at the bottom. At the end, what was sorted and Done.
struct QuickSortSheet: View {
    let flow: QuickSortFlow
    let palette: Palette
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                QuickSortProgress(fraction: flow.fraction, palette: palette)
                    .padding(.horizontal, 20).padding(.top, 4)
                ZStack(alignment: .top) {
                    if let card = flow.card {
                        QuickSortCardPage(card: card, flow: flow, palette: palette)
                            .id(card.id)
                            .transition(cardTransition)
                    } else {
                        QuickSortEnd(flow: flow, palette: palette) { dismiss() }
                            .transition(.opacity)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .clipped()
                .animation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(duration: 0.38, bounce: 0),
                           value: flow.position)
                // Under the card, not as a safe-area inset: the card's scroll view would reach under an inset bar and
                // end its grid there.
                if flow.card != nil || flow.canUndo {
                    BottomBar(palette: palette) {
                        BarItem(symbol: "arrow.uturn.backward", title: Text("Undo", tableName: "Shared"),
                                enabled: flow.canUndo, busy: flow.isUndoing, palette: palette) {
                            Task { await flow.undo() }
                        }
                        .accessibilityIdentifier("quickSortUndo")
                        if let card = flow.card {
                            BarItem(symbol: "tray", title: Text(verbatim: QuickSortWording.leave()),
                                    enabled: flow.canLeave, busy: flow.isLeaving, palette: palette) {
                                Task { await flow.leave() }
                            }
                            .accessibilityLabel(Text(verbatim: QuickSortWording.spokenLeave(card.ids.count)))
                            .accessibilityIdentifier("quickSortLeave")
                            BarItem(symbol: "arrow.forward", title: Text(verbatim: QuickSortWording.skip()),
                                    enabled: flow.canSkip, palette: palette) { flow.skip() }
                                .accessibilityIdentifier("quickSortSkip")
                        }
                    }
                }
            }
            .background { Wall(palette: palette) }
            .navigationTitle(Text("Not sorted"))
            .navigationSubtitle(Text(verbatim: flow.progress))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // At the end the summary's own Done is the way out; one Done is enough.
                if flow.card != nil {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Done") { dismiss() }.accessibilityIdentifier("quickSortDone")
                    }
                    .sharedBackgroundVisibility(.hidden)
                }
            }
        }
        .environment(\.font, nil)
        .task { await flow.prepare() }
        // A light tap as a card is sorted or left unsorted (none for an undo).
        .sensoryFeedback(.impact(weight: .light), trigger: flow.sortedPayments + flow.leftPayments) { old, new in new > old }
        .tourCard()
        .tint(AresiumColor.ink)
        .interactiveDismissDisabled(flow.isBusy)
        .makesWay(!flow.isBusy && flow.card?.newCategory.holdsName != true)
    }

    /// The next card slides in from the right (from the left when Undo brings one back) while the one before fades; with
    /// Reduce Motion both fade.
    private var cardTransition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        return .asymmetric(insertion: .move(edge: flow.cameBack ? .leading : .trailing).combined(with: .opacity),
                           removal: .opacity)
    }
}

/// How far through the cards: a thin bar, in ink.
private struct QuickSortProgress: View {
    let fraction: Double
    let palette: Palette

    var body: some View {
        GeometryReader { geometry in
            Capsule().fill(AresiumColor.rowLine).overlay(alignment: .leading) {
                Capsule().fill(AresiumColor.ink2).frame(width: geometry.size.width * min(1, max(0, fraction)))
            }
        }
        .frame(height: 3)
        .animation(.easeOut(duration: 0.3), value: fraction)
        .accessibilityHidden(true)
    }
}

/// One card and its tiles, scrolling as one when the tiles are many.
private struct QuickSortCardPage: View {
    let card: QuickSortCard
    let flow: QuickSortFlow
    let palette: Palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                QuickSortCardView(card: card, palette: palette)
                VStack(alignment: .leading, spacing: 10) {
                    Text(verbatim: QuickSortWording.tapLine(card.ids.count, left: card.leftIDs.count, alone: card.group.isAlone,
                                                              remembers: card.group.teachesName))
                        .font(Font.system(.footnote, weight: .medium)).foregroundStyle(AresiumColor.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                    CategoryGrid(window: card, palette: palette, working: card.isSaving,
                                 pick: { name in
                                     Task {
                                         guard flow.canUseTiles, flow.card === card else { return }
                                         await card.sort(name)
                                     }
                                 },
                                 pickFromOtherSide: { name in
                                     Task {
                                         guard flow.canUseTiles, flow.card === card else { return }
                                         await card.sortFromOtherSide(name)
                                     }
                                 })
                        .opacity(flow.isPrepared ? 1 : 0).disabled(!flow.canUseTiles).accessibilityHidden(!flow.isPrepared)
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: flow.isPrepared)
                }
                ForEach([card.newCategory.problem, card.saveError, flow.problem].compactMap { $0 }, id: \.self) { line in
                    QuickSortProblem(line: line)
                }
            }
            .padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 24)
            .foregroundStyle(AresiumColor.ink)
        }
        .scrollBounceBehavior(.basedOnSize)
        .newCategoryAlert(card.newCategory) { await card.createAndSort() }
    }
}

/// The card: the direction in the list headings' small capitals, the name in the payment page's title style, the money
/// signed in its side's colour as the payment page shows it, how many and over which months, then up to three of the
/// payments' texts in quiet type. VoiceOver reads it as one.
private struct QuickSortCardView: View {
    let card: QuickSortCard
    let palette: Palette
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let group = card.group
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: QuickSortWording.side(group.side))
                .font(Font.system(.footnote, weight: .medium)).foregroundStyle(AresiumColor.ink2)
            WholeWords(card.title).font(Font.system(.title2, weight: .bold)).foregroundStyle(AresiumColor.ink)
                .padding(.top, 6)
            WholeWords(Money.transaction(group.signedTotal)).font(Font.system(.title3, weight: .bold).monospacedDigit())
                .foregroundStyle(AresiumColor.ink)                 // in ink with its sign, as every amount
                .padding(.top, 4)
            Text(verbatim: QuickSortWording.line(group)).font(Font.system(.footnote, weight: .medium)).foregroundStyle(AresiumColor.ink2)
                .padding(.top, 2)
            if !group.examples.isEmpty {
                Rectangle().fill(AresiumColor.rowLine).frame(height: 0.5).padding(.vertical, 12)
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(group.examples, id: \.self) { line in
                        Text(verbatim: line).font(Font.system(.footnote, weight: .medium)).foregroundStyle(AresiumColor.muted).lineLimit(typeSize.lines(1))
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: QuickSortWording.spoken(group, title: card.title)))
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("quickSortCard")
    }
}

/// Why something could not be done: a line VoiceOver says as it comes.
private struct QuickSortProblem: View {
    let line: String

    var body: some View {
        Text(verbatim: line).font(Font.system(.footnote, weight: .medium)).foregroundStyle(AresiumColor.ink)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("quickSortProblem")
            .onChange(of: line, initial: true) { _, line in AccessibilityNotification.Announcement(line).post() }
    }
}

/// The end: what was sorted, from how many names, how many were skipped or left unsorted (or that nothing is left), why an
/// undo could not be done, and Done.
private struct QuickSortEnd: View {
    let flow: QuickSortFlow
    let palette: Palette
    let done: () -> Void

    var body: some View {
        // Scrolls only when it doesn't fit: at the largest text sizes the line is several lines long.
        ScrollView {
            VStack(spacing: 0) {
                Image(systemName: flow.sortedPayments > 0 ? "checkmark" : "tray")
                    .scaledFont(26, weight: .medium).foregroundStyle(AresiumColor.ink2)
                    .frame(width: 64, height: 64)
                    .overlay(Circle().stroke(AresiumColor.rowLine))
                    .accessibilityHidden(true)
                WholeWords(flow.summaryTitle).font(Font.system(.title2, weight: .bold)).foregroundStyle(AresiumColor.ink)
                    .multilineTextAlignment(.center).padding(.top, 18)
                    .accessibilityAddTraits(.isHeader)
                let line = flow.summaryLine
                if !line.isEmpty {
                    Text(verbatim: line).font(Font.system(.subheadline, weight: .medium)).foregroundStyle(AresiumColor.ink2)
                        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).padding(.top, 6)
                }
                if let problem = flow.problem {
                    QuickSortProblem(line: problem).multilineTextAlignment(.center).padding(.top, 14)
                }
                Button("Done", action: done)
                    .buttonStyle(FormButtonStyle(accent: nil))
                    .frame(maxWidth: 260)
                    .padding(.top, 26)
                    .accessibilityIdentifier("quickSortEndDone")
            }
            .padding(.horizontal, 32)
            .frame(maxWidth: .infinity)
            .padding(.top, 72).padding(.bottom, 20)
        }
        .scrollBounceBehavior(.basedOnSize)
    }
}

/// The card at the top of Not sorted's month list (Current and Overview): the way through what is Not sorted, name by
/// name, over all months, in the look of `ListCard`, the stack in the day's tile's place.
struct QuickSortListCard: View {
    let tally: QuickSortTally
    let palette: Palette
    let open: () -> Void

    var body: some View {
        ListCard(symbol: "square.stack.3d.up", title: QuickSortWording.cardTitle(),
                 line: QuickSortWording.cardLine(tally), palette: palette, open: open)
            .tourAnchor(.quickSortCard)
            .accessibilityIdentifier("quickSortListCard")
    }
}

struct CategoriesCard: View {
    let palette: Palette
    let open: () -> Void

    var body: some View {
        ListCard(symbol: "square.grid.2x2", title: ChooseCategoriesWording.cardTitle(),
                 line: ChooseCategoriesWording.cardLine(), palette: palette, open: open)
            .accessibilityIdentifier("categoriesCard")
    }
}

/// A row in a list that leads somewhere (the quick sort's, the categories'): a steel symbol in the category symbol's
/// place, the title, a quiet line and the row's chevron, on the wall as the list's rows.
struct ListCard: View {
    let symbol: String
    let title: String
    let line: String
    let palette: Palette
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: 12) {
                LookSymbol(name: symbol)
                VStack(alignment: .leading, spacing: 2) {
                    LookText(title)
                    LookText(line, .note, ink: AresiumColor.ink2).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").scaledFont(13, weight: .semibold)
                    .foregroundStyle(AresiumColor.rowChevron)
            }
            .padding(.vertical, 8)
            .frame(minHeight: LookSpace.row)
        }
        .buttonStyle(LookPressStyle())
        .accessibilityElement(children: .combine)
    }
}

struct QuickSortOfferChoice {
    let tally: QuickSortTally
    let goThrough: () -> Void
    let later: () -> Void
}

struct QuickSortOfferCard: View {
    let offer: QuickSortOfferChoice
    let palette: Palette

    var body: some View {
        OfferCard(symbol: "square.stack.3d.up", title: QuickSortWording.offerTitle(offer.tally),
                  line: QuickSortWording.offerLine(offer.tally), main: Text(verbatim: QuickSortWording.goThrough()),
                  quiet: Text(verbatim: QuickSortWording.later()), palette: palette, act: offer.goThrough,
                  decline: offer.later)
            .accessibilityIdentifier("quickSortOffer")
    }
}

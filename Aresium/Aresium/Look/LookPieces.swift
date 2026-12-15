import SwiftUI

// The new look's pieces, built from its tokens only (`AresiumType`, `AresiumColor`): words, a category's bare symbol,
// rows you tap, links, section heads, tables with lined-up columns, notices, the loading line and a pushed page.

/// The new look's measures: the margins, a row's height, the space between sections.
enum LookSpace {
    static let margin: CGFloat = 24
    static let row: CGFloat = 56
    static let section: CGFloat = 40
}

/// Words in one of the type styles and one of the inks.
struct LookText: View {
    let text: String
    var style = AresiumType.body
    var ink = AresiumColor.ink

    init(_ text: String, _ style: AresiumType = .body, ink: LookColor = AresiumColor.ink) {
        self.text = text
        self.style = style
        self.ink = ink
    }

    var body: some View {
        Text(verbatim: text).aresiumType(style).foregroundStyle(ink)
    }
}

/// A row you tap: no chevron; while it is pressed, a fill behind it that reaches a little past the margins.
struct LookPressStyle: ButtonStyle {
    /// The pressed fill: the panel colour on the ground; on the silver panel a veil of ink, which shows on every part
    /// of the sheen.
    var pressed = AnyShapeStyle(AresiumColor.fill)

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .padding(.horizontal, 12)
            .background {
                RoundedRectangle(cornerRadius: 16, style: .continuous).fill(pressed)
                    .opacity(configuration.isPressed ? 1 : 0)
            }
            .padding(.horizontal, -12)
    }
}

/// A category's bare symbol: the fill variant, semibold, in ink, no container; 19 pt in a 28 pt box, growing with
/// the text up to twice that.
struct LookSymbol: View {
    let name: String
    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 19
    @ScaledMetric(relativeTo: .body) private var box: CGFloat = 28

    var body: some View {
        Image(systemName: name)
            .symbolVariant(.fill)
            .font(.system(size: min(size, 38), weight: .semibold))
            .foregroundStyle(AresiumColor.ink)
            .frame(width: min(box, 56), height: min(box, 56))
            .accessibilityHidden(true)
    }
}

/// A section's head in the Heading style, with what belongs at the end of its line (a table's column heads).
struct LookSectionHead<Trailing: View>: View {
    let title: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            LookText(title, .heading).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            trailing
        }
    }
}

extension LookSectionHead where Trailing == EmptyView {
    init(_ title: String) { self.init(title: title) { EmptyView() } }
}

/// A link: its words and "›" in steel. On a line of its own it takes the line's width; `fills: false` keeps it as
/// wide as its words, for links set side by side.
struct LookLink: View {
    let title: String
    var fills = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 0) {
                LookText(title + "\u{00A0}›", ink: AresiumColor.steel).fixedSize(horizontal: false, vertical: true)
                if fills { Spacer(minLength: 0) }
            }
            .frame(minHeight: 44)
        }
        .buttonStyle(LookPressStyle())
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityAddTraits(.isLink)
    }
}

// MARK: - Tables

struct LookTableRow: Identifiable {
    let id: String
    var symbol: String? = nil
    let name: String
    var detail: String? = nil
    var share: String? = nil
    var amount: String? = nil
    /// Ink 2 for an amount that counts in no total.
    var amountInk = AresiumColor.ink
    /// The row's test and screenshot name.
    var identifier: String? = nil
}

/// Names, an optional share column and amounts, on the ground. The columns line up across the rows (each as wide as
/// its widest entry, its head included); a row whose name does not fit beside them stacks, its amount under its name,
/// as every row does at the accessibility sizes.
struct LookTable: View {
    let rows: [LookTableRow]
    var title: String? = nil
    var shareHead: String? = nil
    var amountHead: String? = nil
    /// A tap on a row; nil: the rows only show.
    var open: ((LookTableRow) -> Void)? = nil
    @Environment(\.dynamicTypeSize) private var typeSize
    /// From the symbol's middle down to the name's baseline, so the symbol sits on the name's line.
    @ScaledMetric(relativeTo: .body) private var symbolDrop: CGFloat = 6

    private var hasShares: Bool { rows.contains { $0.share != nil } }
    private var shares: [String] { rows.compactMap(\.share) + (shareHead.map { [$0] } ?? []) }
    private var amounts: [String] { rows.compactMap(\.amount) + (amountHead.map { [$0] } ?? []) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let title {
                LookSectionHead(title: title) {
                    if !typeSize.isAccessibilitySize {
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            if hasShares, let shareHead {
                                column(shareHead, all: shares, style: .note, measure: .body, ink: AresiumColor.ink2)
                            }
                            if let amountHead, !amounts.isEmpty {
                                column(amountHead, all: amounts, style: .note, measure: .bodyStrong, ink: AresiumColor.ink2)
                            }
                        }
                        .accessibilityHidden(true)
                    }
                }
                .padding(.bottom, 4)
            }
            ForEach(rows) { row in
                if let open {
                    Button { open(row) } label: { line(row) }
                        .buttonStyle(LookPressStyle())
                        .accessibilityIdentifier(row.identifier ?? row.id)
                } else {
                    line(row)
                }
            }
        }
    }

    private func line(_ row: LookTableRow) -> some View {
        let drop = symbolDrop
        return Group {
            if typeSize.isAccessibilitySize {
                stacked(row)
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        if let symbol = row.symbol {
                            LookSymbol(name: symbol)
                                .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + drop }
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            LookText(row.name).fixedSize()
                            if let detail = row.detail {
                                // A detail may wrap beside the columns; only the name decides whether the row stacks
                                // (no ideal width of its own, so ViewThatFits measures the row without it).
                                LookText(detail, .note, ink: AresiumColor.ink2).fixedSize(horizontal: false, vertical: true)
                                    .frame(minWidth: 0, idealWidth: 0, maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        if hasShares { column(row.share ?? "", all: shares, style: .body, measure: .body, ink: AresiumColor.ink2) }
                        if !amounts.isEmpty {
                            column(row.amount ?? "", all: amounts, style: .bodyStrong, measure: .bodyStrong, ink: row.amountInk)
                        }
                    }
                    .padding(.vertical, 8)
                    .frame(minHeight: LookSpace.row)
                    stacked(row)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func stacked(_ row: LookTableRow) -> some View {
        HStack(alignment: .top, spacing: 12) {
            if let symbol = row.symbol { LookSymbol(name: symbol) }
            VStack(alignment: .leading, spacing: 4) {
                LookText(row.name).fixedSize(horizontal: false, vertical: true)
                if let detail = row.detail {
                    LookText(detail, .note, ink: AresiumColor.ink2).fixedSize(horizontal: false, vertical: true)
                }
                if row.amount != nil || row.share != nil {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        if let amount = row.amount { LookText(amount, .bodyStrong, ink: row.amountInk) }
                        if let share = row.share { LookText(share, ink: AresiumColor.ink2) }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 12)
        .frame(minHeight: LookSpace.row)
    }

    /// A cell as wide as the widest entry of its column (each measured in the column's style, so the head lines up),
    /// the entry at its end.
    private func column(_ text: String, all: [String], style: AresiumType, measure: AresiumType,
                        ink: LookColor) -> some View {
        ZStack(alignment: .trailing) {
            ForEach(Array(Set(all)).sorted(), id: \.self) { LookText($0, measure).hidden() }
            LookText(text, style, ink: ink)
        }
        .fixedSize()
    }
}

// MARK: - Notices, the loading line

/// A notice: one thing to act on, as a unit, on a filled panel; its action's words in steel.
struct LookNotice: View {
    let title: String
    let line: String
    let action: String
    let perform: () -> Void

    var body: some View {
        Button(action: perform) {
            VStack(alignment: .leading, spacing: 4) {
                LookText(title, .bodyStrong)
                LookText(line, .note, ink: AresiumColor.ink2)
                LookText(action + "\u{00A0}›", ink: AresiumColor.steel).padding(.top, 8)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
        }
        .buttonStyle(NoticeStyle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private struct NoticeStyle: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .background(configuration.isPressed ? AresiumColor.press : AresiumColor.fill,
                            in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }
}

/// While the numbers load, one quiet line; when they could not, what went wrong with Retry, on a filled panel.
struct LookStatus: View {
    let store: DashboardStore

    var body: some View {
        if store.isLoading {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small).tint(AresiumColor.ink2)
                LookText(String(localized: "Loading dashboard…"), .note, ink: AresiumColor.ink2)
            }
            .padding(8)
        }
        if let error = store.error {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                LookText(error, .note).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button { Task { await store.reload() } } label: {
                    LookText(String(localized: "Retry"), .bodyStrong, ink: AresiumColor.steel).frame(minHeight: 44)
                }
                .buttonStyle(.plain)
                .disabled(store.isLoading)
            }
            .padding(.horizontal, 16).padding(.vertical, 4)
            .background(AresiumColor.fill, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .padding(.horizontal, LookSpace.margin - 8)
            .accessibilityElement(children: .contain)
        }
    }
}

// MARK: - A pushed page

/// A page pushed from the Month screen: the back arrow, its subject in the Title style with what it covers under it,
/// then its content, on the ground. The back swipe stays the system's.
struct LookPage<Content: View>: View {
    let title: String
    var subtitle: String? = nil
    let back: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button(action: back) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(AresiumColor.steel)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Back"))
                Spacer(minLength: 0)
            }
            .padding(.horizontal, LookSpace.margin - 14)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: 2) {
                        LookText(title, .title).fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                        if let subtitle {
                            LookText(subtitle, .note, ink: AresiumColor.ink2).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.bottom, 20)
                    content
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, LookSpace.margin)
                .padding(.top, 4)
                .padding(.bottom, LookSpace.section)
            }
        }
        .background { Rectangle().fill(AresiumColor.ground).ignoresSafeArea() }
    }
}

import SwiftUI
import UIKit

// The icons on the system's tab bar: grey for the tabs not chosen, chrome for the chosen one. The bar stays the
// system's (words, pill, sizes, places, motion); only the icons bring their colours. Each half is set where it holds:
// - Every tab's SwiftUI label carries its grey icon, always (`TabBarLabel`). SwiftUI writes its labels' images to the bar
//   again at each change of tab, so a grey set only in UIKit flashes white or black.
// - UIKit's `UITabBarItem.selectedImage` carries the chrome icon (`TabBarChosenIcons`). The bar shows it under the finger
//   while pressing and sliding, before a tab is chosen; a label swapped by the selection comes only after that.
// iOS 26 keeps the system's icons and the tint (`ChromeStyle.tabTint`).

/// The bar's icons for one look, finish and contrast. Each is drawn once and kept.
struct TabBarIcons: Hashable {
    let theme: ChromeTheme
    let finish: ChromeFinish
    let increasedContrast: Bool

    /// What an icon depends on: a grey one not on the finish, a chrome one not on the contrast.
    private enum Kind: Hashable {
        case grey(DashboardTab, ChromeTheme, increasedContrast: Bool)
        case chrome(DashboardTab, ChromeTheme, ChromeFinish)
    }

    /// At most one per tab and look, finish or contrast, each a few kilobytes.
    private static var kept: [Kind: UIImage] = [:]

    /// The icon of a tab that is not chosen.
    func grey(_ tab: DashboardTab) -> UIImage {
        Self.image(.grey(tab, theme, increasedContrast: increasedContrast)) {
            tab.barSymbol?.withTintColor(UIColor(theme.tabGrey(increasedContrast: increasedContrast).color),
                                         renderingMode: .alwaysOriginal)
        }
    }

    /// The icon of the chosen tab, and of the one under the finger.
    func chrome(_ tab: DashboardTab) -> UIImage {
        Self.image(.chrome(tab, theme, finish)) {
            tab.barSymbol?.filled(with: ChromeStyle.chosenTabIcon(theme, finish))
        }
    }

    private static func image(_ kind: Kind, draw: () -> UIImage?) -> UIImage {
        if let image = kept[kind] { return image }
        let image = draw() ?? UIImage()
        kept[kind] = image
        return image
    }
}

extension DashboardTab {
    /// The symbol a SwiftUI label names.
    var symbolName: String {
        switch self {
        case .month: "calendar"
        case .history: "chart.bar.xaxis"
        case .accounts: "creditcard"
        case .search: "magnifyingglass"
        }
    }

    /// The symbol as the system's bar draws it, in its size and weight: the filled variant where there is one.
    fileprivate var barSymbol: UIImage? {
        UIImage(systemName: self == .accounts ? "creditcard.fill" : symbolName,
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 18, weight: .medium, scale: .large))
    }
}

private extension UIImage {
    /// The symbol with a gradient laid over its box, keeping its size, baseline and alignment.
    func filled(with gradient: ChromeGradient) -> UIImage? {
        let stops = gradient.clippedStops
        guard case let .points(start, end) = gradient.axis,
              let colors = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                                      colors: stops.map { UIColor($0.color.color).cgColor } as CFArray,
                                      locations: stops.map { CGFloat($0.location) }) else { return nil }
        let symbol = withTintColor(.black, renderingMode: .alwaysOriginal)
        // On whole pixels: the renderer rounds up, and a hair over one would make the image a pixel wider than the symbol.
        let box = CGRect(x: 0, y: 0, width: (size.width * scale).rounded() / scale,
                         height: (size.height * scale).rounded() / scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        var image = UIGraphicsImageRenderer(size: box.size, format: format).image { context in
            symbol.draw(in: box)
            context.cgContext.setBlendMode(.sourceIn)
            context.cgContext.drawLinearGradient(colors,
                                                 start: CGPoint(x: start.x * box.width, y: start.y * box.height),
                                                 end: CGPoint(x: end.x * box.width, y: end.y * box.height),
                                                 options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
        image = image.withAlignmentRectInsets(alignmentRectInsets)
        if let baselineOffsetFromBottom { image = image.withBaselineOffset(fromBottom: baselineOffsetFromBottom) }
        return image.withRenderingMode(.alwaysOriginal)
    }
}

extension UITabBarItem {
    /// Whether the item already carries this drawn image for its chosen state. UIKit hands out an image object of its own
    /// for the one it was given, over the same bitmap.
    func showsWhenChosen(_ image: UIImage) -> Bool {
        guard let bitmap = image.cgImage else { return false }
        return selectedImage?.cgImage === bitmap
    }
}

/// A tab's label: its name and its grey icon, whether it is chosen or not.
struct TabBarLabel: View {
    let title: LocalizedStringKey
    let tab: DashboardTab
    let icons: TabBarIcons

    var body: some View {
        if #available(iOS 27, *) {
            Label { Text(title) } icon: { Image(uiImage: icons.grey(tab)).renderingMode(.original) }
        } else {
            Label(title, systemImage: tab.symbolName)
        }
    }
}

/// Gives the bar's items their chrome icons, from inside one of the tabs' screens. SwiftUI writes the items when a tab is
/// chosen and when a label changes; both also update this view, and its layout runs after SwiftUI's writing and before
/// the frame is drawn. A bar without exactly these tabs is left alone: its icons stay grey, the chosen one in the pill.
struct TabBarChosenIcons: UIViewControllerRepresentable {
    let icons: TabBarIcons
    /// The bar's tabs in its order.
    let tabs: [DashboardTab]
    /// Read by nothing here: a change of tab, or the bar coming back, updates the view.
    let chosen: DashboardTab
    let barHidden: Bool

    func makeUIViewController(context: Context) -> Probe { Probe() }

    func updateUIViewController(_ probe: Probe, context: Context) {
        probe.show(icons, on: tabs)
    }

    final class Probe: UIViewController {
        private var icons: TabBarIcons?
        private var tabs: [DashboardTab] = []

        func show(_ icons: TabBarIcons, on tabs: [DashboardTab]) {
            self.icons = icons
            self.tabs = tabs
            apply()
            viewIfLoaded?.setNeedsLayout()
        }

        // Not in `viewWillAppear`: a tab off screen may still hold the icons of the look or accent before.
        override func didMove(toParent parent: UIViewController?) {
            super.didMove(toParent: parent)
            apply()
        }

        override func viewDidLayoutSubviews() {
            super.viewDidLayoutSubviews()
            apply()
        }

        private func apply() {
            guard #available(iOS 27, *), let icons, let items = tabBarController?.tabBar.items,
                  items.count == tabs.count else { return }
            for (item, tab) in zip(items, tabs) {
                let image = icons.chrome(tab)
                if !item.showsWhenChosen(image) { item.selectedImage = image }
            }
        }
    }
}

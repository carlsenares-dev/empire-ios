import Foundation

/// Amounts in the home currency: its symbol and its decimals, figures and signs as the language writes them.
nonisolated enum Money {
    static func total(_ value: Double, currency: HomeCurrency = .current, language: AppLanguage = .current) -> String {
        written(formatted(value, digits: 0, language: language), currency, language)
    }
    /// With the currency's decimals. `rounding`: how a half of the last digit goes.
    static func precise(_ value: Double, currency: HomeCurrency = .current,
                        rounding: NumberFormatter.RoundingMode = .halfUp, language: AppLanguage = .current) -> String {
        written(formatted(value, digits: currency.decimals, rounding: rounding, language: language), currency, language)
    }
    static func signedTotal(_ value: Double, currency: HomeCurrency = .current,
                            language: AppLanguage = .current) -> String {
        let amount = total(abs(value), currency: currency, language: language)
        return abs(value) < 0.5 ? amount : (value < 0 ? "−" : "+") + amount
    }
    static func transaction(_ value: Double, currency: HomeCurrency = .current,
                            language: AppLanguage = .current) -> String {
        (value < 0 ? "−" : "+") + formatted(abs(value), digits: currency.decimals, language: language)
    }
    /// German after the number; English before it, after a sign ("-€1,234.56", "-CHF 1,234.56").
    private static func written(_ amount: String, _ currency: HomeCurrency, _ language: AppLanguage) -> String {
        let mark = currency.mark(language: language)
        guard language != .german else { return amount + mark.space + mark.symbol }
        let lead = mark.symbol + mark.space
        return amount.hasPrefix("-") ? "-" + lead + amount.dropFirst() : lead + amount
    }
    private static func formatted(_ value: Double, digits: Int, rounding: NumberFormatter.RoundingMode = .halfUp,
                                  language: AppLanguage) -> String {
        let formatter = NumberFormatter()
        formatter.locale = language.locale
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = digits
        formatter.maximumFractionDigits = digits
        formatter.roundingMode = rounding
        return formatter.string(from: NSNumber(value: value)) ?? String(value)
    }
}

nonisolated enum CategorySymbol {
    static func name(for icon: String) -> String { name(for: icon, currency: .current) }
    /// "Coins" shows the currency's own coin.
    static func name(for icon: String, currency: HomeCurrency) -> String {
        icon == "Coins" ? currency.coinsSymbol : symbols[icon] ?? "tag"
    }
    /// Whether the app has a symbol for this icon name (else it draws the tag).
    static func knows(_ icon: String) -> Bool { icon == "Coins" || symbols[icon] != nil }
    private static let symbols = [
        "Beer": "mug", "CircleHelp": "questionmark.circle", "Code": "chevron.left.forwardslash.chevron.right",
        "Dumbbell": "dumbbell", "GraduationCap": "graduationcap", "Handshake": "hands.clap",
        "House": "house", "Laptop": "laptopcomputer", "Palmtree": "tree", "Pill": "pills",
        "Receipt": "receipt", "Repeat": "repeat", "RotateCcw": "arrow.counterclockwise",
        "Scissors": "scissors", "Shirt": "tshirt", "ShoppingBag": "bag", "ShoppingCart": "cart",
        "SprayCan": "bubbles.and.sparkles", "Tag": "tag", "TrainFront": "tram",
        "TrendingUp": "chart.line.uptrend.xyaxis", "Tv": "tv", "Users": "person.2",
        "Trash2": "trash", "Utensils": "fork.knife", "Wallet": "wallet.bifold",

        "Baby": "figure.child", "Banknote": "banknote", "BookOpen": "book", "Briefcase": "briefcase",
        "CarTaxiFront": "car", "Coffee": "cup.and.saucer", "Ellipsis": "ellipsis.circle",
        "Fuel": "fuelpump", "Gift": "gift", "HandHeart": "heart", "HeartHandshake": "figure.2.and.child.holdinghands",
        "Landmark": "building.columns", "Package": "shippingbox", "Palette": "paintpalette", "PawPrint": "pawprint",
        "Percent": "percent", "Plane": "airplane", "Shield": "shield", "Smartphone": "iphone", "Sofa": "sofa",
        "Ticket": "ticket", "Zap": "bolt",
        "Bike": "bicycle", "Book": "book.closed", "Cake": "birthday.cake", "Camera": "camera", "Car": "car.side",
        "Cat": "cat", "Dice5": "die.face.5", "Dog": "dog", "Drama": "theatermasks", "Film": "film",
        "Flower2": "camera.macro", "Gamepad2": "gamecontroller", "Glasses": "eyeglasses", "Guitar": "guitars",
        "Hammer": "hammer", "Headphones": "headphones", "Lamp": "lamp.desk", "Luggage": "suitcase.rolling",
        "Mountain": "mountain.2", "Music": "music.note", "PartyPopper": "party.popper", "Popcorn": "popcorn",
        "Puzzle": "puzzlepiece", "Sparkles": "sparkles", "Sprout": "leaf", "Stethoscope": "stethoscope",
        "Tent": "tent", "Trophy": "trophy", "Waves": "water.waves", "Wine": "wineglass",
        "Wrench": "wrench.and.screwdriver",
        "Bell": "bell", "Bookmark": "bookmark", "Diamond": "diamond", "Flag": "flag", "Hexagon": "hexagon",
        "Key": "key", "Lightbulb": "lightbulb", "Shapes": "square.on.circle", "Star": "star",
        "Globe": "globe"
    ]
}

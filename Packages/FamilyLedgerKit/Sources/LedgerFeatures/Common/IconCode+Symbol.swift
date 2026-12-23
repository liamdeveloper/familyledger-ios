import LedgerCore

extension IconCode {
    /// Shown for a stored code this version does not know.
    static let unknownSymbolName = "tag"

    /// The SF Symbol for a stored icon code.
    static func symbolName(for code: String) -> String {
        IconCode(rawValue: code)?.symbolName ?? unknownSymbolName
    }

    var symbolName: String {
        switch self {
        case .food: "fork.knife"
        case .coffee: "cup.and.saucer"
        case .cart: "cart"
        case .bag: "bag"
        case .car: "car"
        case .fuel: "fuelpump"
        case .bus: "bus"
        case .airplane: "airplane"
        case .house: "house"
        case .electricity: "bolt"
        case .water: "drop"
        case .wifi: "wifi"
        case .phone: "phone"
        case .tv: "tv"
        case .game: "gamecontroller"
        case .movie: "film"
        case .book: "book"
        case .graduation: "graduationcap"
        case .medical: "cross.case"
        case .heart: "heart"
        case .pet: "pawprint"
        case .running: "figure.run"
        case .clothes: "tshirt"
        case .scissors: "scissors"
        case .gift: "gift"
        case .cash: "banknote"
        case .card: "creditcard"
        case .chart: "chart.line.uptrend.xyaxis"
        case .briefcase: "briefcase"
        case .people: "person.2"
        case .tools: "wrench.and.screwdriver"
        case .sofa: "sofa"
        case .document: "doc.text"
        case .other: "ellipsis.circle"
        case .plus: "plus.circle"
        case .wallet: "wallet.bifold"
        case .bank: "building.columns"
        case .coin: "dollarsign.circle"
        }
    }
}

/// The totals of a month, overall and by category.
///
/// The Android app must compute the same numbers: `monthly-report.json` is the specification.
public struct MonthlyReport: Equatable, Sendable {
    /// A top-level category with everything recorded in it and in its children.
    public struct Entry: Identifiable, Equatable, Sendable {
        /// `nil` for transactions whose category is not in the list.
        public let category: Category?
        /// Includes the children.
        public let total: Money
        /// Recorded in the category itself, not in a child.
        public let direct: Money
        /// Share of all entries of the same kind. The shares add up to exactly 100, so a small
        /// entry can have 0.
        public let percent: Int
        /// Only children with transactions, largest first.
        public let children: [Child]

        public var id: Category.ID? { category?.id }
    }

    public struct Child: Identifiable, Equatable, Sendable {
        public let category: Category
        public let total: Money

        public var id: Category.ID { category.id }
    }

    public let summary: MonthSummary
    private let expense: [Entry]
    private let income: [Entry]

    /// - Parameter categories: Archived ones included. Their order decides between equal totals.
    public init(transactions: [LedgerTransaction], categories: [Category]) {
        summary = MonthSummary(transactions)
        expense = Self.entries(of: .expense, transactions: transactions, categories: categories)
        income = Self.entries(of: .income, transactions: transactions, categories: categories)
    }

    /// Largest first.
    public func entries(of kind: TransactionKind) -> [Entry] {
        switch kind {
        case .expense: expense
        case .income: income
        }
    }

    /// Goes by the kind of the transaction, not of its category, so the entries always add up to
    /// the total in `summary`.
    private static func entries(
        of kind: TransactionKind, transactions: [LedgerTransaction], categories: [Category]
    ) -> [Entry] {
        var recorded: [Category.ID: Money] = [:]
        for transaction in transactions where transaction.kind == kind {
            recorded[transaction.categoryId, default: .zero] += transaction.amount
        }

        let tree = CategoryTree(categories)
        var drafts: [(category: Category?, total: Money, direct: Money, children: [Child])] = []
        for category in categories where tree.parent(of: category) == nil {
            let children = tree.children(of: category).compactMap { child in
                recorded.removeValue(forKey: child.id).map { Child(category: child, total: $0) }
            }
            let direct = recorded.removeValue(forKey: category.id)
            guard direct != nil || !children.isEmpty else { continue }
            drafts.append((
                category,
                total: children.reduce(direct ?? .zero) { $0 + $1.total },
                direct: direct ?? .zero,
                children: largestFirst(children, by: \.total)
            ))
        }
        // What is left belongs to no known category.
        if !recorded.isEmpty {
            let total = recorded.values.reduce(.zero, +)
            drafts.append((nil, total: total, direct: total, children: []))
        }

        drafts = largestFirst(drafts, by: \.total)
        return zip(drafts, percentages(of: drafts.map(\.total))).map { draft, percent in
            Entry(
                category: draft.category, total: draft.total, direct: draft.direct,
                percent: percent, children: draft.children
            )
        }
    }

    /// Equal totals keep their order.
    private static func largestFirst<Element>(_ elements: [Element], by total: (Element) -> Money) -> [Element] {
        elements.enumerated()
            .sorted { lhs, rhs in
                let (left, right) = (total(lhs.element), total(rhs.element))
                return left == right ? lhs.offset < rhs.offset : left > right
            }
            .map(\.element)
    }

    /// Whole percentages that add up to exactly 100 (largest remainder method): rounds every
    /// share down, then gives the missing points to the largest remainders, the first of equal
    /// ones before the others. A larger amount never gets a smaller percentage.
    private static func percentages(of amounts: [Money]) -> [Int] {
        // 128 bits: a hundred times an amount close to the limit of `Int64` does not fit in 64.
        let whole = amounts.reduce(Int128(0)) { $0 + Int128($1.minorUnits) }
        guard whole > 0 else { return amounts.map { _ in 0 } }

        let shares = amounts.map { (Int128($0.minorUnits) * 100).quotientAndRemainder(dividingBy: whole) }
        var percentages = shares.map { Int($0.quotient) }
        let missing = 100 - percentages.reduce(0, +)
        let byRemainder = shares.indices.sorted {
            (shares[$1].remainder, $0) < (shares[$0].remainder, $1)
        }
        for index in byRemainder.prefix(max(missing, 0)) { percentages[index] += 1 }
        return percentages
    }
}

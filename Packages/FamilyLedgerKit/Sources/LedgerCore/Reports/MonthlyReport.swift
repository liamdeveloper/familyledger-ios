import Foundation

/// The totals of a month, overall, by category and by day.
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

    /// What was spent or received on one day.
    public struct Day: Identifiable, Equatable, Sendable {
        /// 1...31
        public let day: Int
        public let total: Money

        public var id: Int { day }
    }

    public let summary: MonthSummary
    private let expense: [Entry]
    private let income: [Entry]
    private let expenseDays: [Day]
    private let incomeDays: [Day]

    /// - Parameters:
    ///   - transactions: Those stored with the `monthKey` of `month`.
    ///   - categories: Archived ones included. Their order decides between equal totals.
    ///   - calendar: Decides, with its time zone, which day a transaction belongs to.
    public init(transactions: [LedgerTransaction], categories: [Category], month: MonthKey, calendar: Calendar) {
        summary = MonthSummary(transactions)
        expense = Self.entries(of: .expense, transactions: transactions, categories: categories)
        income = Self.entries(of: .income, transactions: transactions, categories: categories)
        expenseDays = Self.days(of: .expense, transactions: transactions, month: month, calendar: calendar)
        incomeDays = Self.days(of: .income, transactions: transactions, month: month, calendar: calendar)
    }

    /// Largest first.
    public func entries(of kind: TransactionKind) -> [Entry] {
        switch kind {
        case .expense: expense
        case .income: income
        }
    }

    /// Every day of the month in order, also those without transactions. The days add up to the
    /// total in `summary`.
    public func days(of kind: TransactionKind) -> [Day] {
        switch kind {
        case .expense: expenseDays
        case .income: incomeDays
        }
    }

    /// The totals by category, without those that have no transactions. The total of a parent
    /// includes its children.
    static func totals(
        of kind: TransactionKind, transactions: [LedgerTransaction], categories: [Category]
    ) -> [Category.ID: Money] {
        var totals: [Category.ID: Money] = [:]
        for entry in entries(of: kind, transactions: transactions, categories: categories) {
            if let id = entry.id { totals[id] = entry.total }
            for child in entry.children { totals[child.id] = child.total }
        }
        return totals
    }

    private static func days(
        of kind: TransactionKind, transactions: [LedgerTransaction], month: MonthKey, calendar: Calendar
    ) -> [Day] {
        let count = month.dayCount(in: calendar)
        var totals: [Int: Money] = [:]
        for transaction in transactions where transaction.kind == kind {
            // The stored `monthKey` never follows a change of time zone, so the date can now be in
            // the month before or after. It still counts here, on the nearest day.
            let dateMonth = MonthKey(date: transaction.date, calendar: calendar)
            let day = if dateMonth < month {
                1
            } else if dateMonth > month {
                count
            } else {
                calendar.component(.day, from: transaction.date)
            }
            totals[day, default: .zero] += transaction.amount
        }
        return (1...count).map { Day(day: $0, total: totals[$0] ?? .zero) }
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

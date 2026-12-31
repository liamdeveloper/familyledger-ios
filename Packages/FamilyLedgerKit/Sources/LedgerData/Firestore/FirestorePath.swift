/// Collection names and document fields shared by the Firestore repositories.
/// Names are part of the stored data and of `firestore.rules`: renaming a Swift property must
/// not rename them.
enum FirestorePath {
    static let users = "users"
    static let households = "households"
    static let wallets = "wallets"
    static let categories = "categories"
    static let transactions = "transactions"
    static let budgets = "budgets"
    static let recurringRules = "recurringRules"

    enum UserField {
        static let householdId = "householdId"
        static let createdAt = "createdAt"
    }

    enum HouseholdField {
        static let name = "name"
        static let ownerId = "ownerId"
        static let memberIds = "memberIds"
        static let currencyCode = "currencyCode"
        static let createdAt = "createdAt"
    }

    enum WalletField {
        static let name = "name"
        static let icon = "icon"
        static let initialBalance = "initialBalance"
        static let transactionsTotal = "transactionsTotal"
        static let isArchived = "isArchived"
        static let createdAt = "createdAt"
    }

    enum CategoryField {
        static let name = "name"
        static let kind = "kind"
        static let icon = "icon"
        static let colorHex = "colorHex"
        static let isDefault = "isDefault"
        static let isArchived = "isArchived"
        /// Missing on top-level categories.
        static let parentId = "parentId"
    }

    enum TransactionField {
        /// Both only on transactions recorded for a recurring rule.
        static let recurringRuleId = "recurringRuleId"
        static let occurrenceDay = "occurrenceDay"
        static let amount = "amount"
        static let kind = "kind"
        static let walletId = "walletId"
        static let categoryId = "categoryId"
        static let date = "date"
        static let monthKey = "monthKey"
        static let note = "note"
        static let createdBy = "createdBy"
        static let createdAt = "createdAt"
        static let updatedAt = "updatedAt"
    }

    enum BudgetField {
        static let categoryId = "categoryId"
        static let monthKey = "monthKey"
        static let limit = "limit"
        static let isRemoved = "isRemoved"
        static let updatedAt = "updatedAt"
    }

    enum RecurringRuleField {
        static let amount = "amount"
        static let kind = "kind"
        static let walletId = "walletId"
        static let categoryId = "categoryId"
        static let note = "note"
        static let frequency = "frequency"
        static let startDay = "startDay"
        /// Missing on rules without an end.
        static let endDay = "endDay"
        /// Missing until an occurrence is recorded.
        static let lastOccurrence = "lastOccurrence"
        static let isArchived = "isArchived"
        static let createdBy = "createdBy"
        static let createdAt = "createdAt"
        static let updatedAt = "updatedAt"
    }
}

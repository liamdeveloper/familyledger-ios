import Foundation
@preconcurrency import FirebaseFirestore
import LedgerCore

// Model ⇄ document data.
//
// `firestoreData` is the whole document, for creating it. `editableFirestoreData` holds only the
// fields an edit may change. Creation fields must stay out of it: `createdAt` loses up to 1µs on
// its way through `Date`, and the security rules reject an update that changes it.

extension Household {
    var firestoreData: [String: Any] {
        typealias Field = FirestorePath.HouseholdField
        return [
            Field.name: name,
            Field.ownerId: ownerId.rawValue,
            Field.memberIds: memberIds.map(\.rawValue),
            Field.currencyCode: currencyCode,
            Field.createdAt: createdAt,
        ]
    }
}

extension Wallet {
    private typealias Field = FirestorePath.WalletField

    init(_ document: FirestoreDocument) throws {
        self.init(
            id: ID(rawValue: document.id),
            name: try document.string(Field.name),
            icon: try document.string(Field.icon),
            initialBalance: try document.money(Field.initialBalance),
            transactionsTotal: try document.money(Field.transactionsTotal),
            isArchived: try document.bool(Field.isArchived),
            createdAt: try document.date(Field.createdAt)
        )
    }

    /// A new wallet has no transactions, so its total is always written as zero.
    var firestoreData: [String: Any] {
        editableFirestoreData.merging([
            Field.transactionsTotal: Money.zero.minorUnits,
            Field.createdAt: createdAt,
        ]) { $1 }
    }

    /// Without `transactionsTotal`, which only changes through increments.
    var editableFirestoreData: [String: Any] {
        [
            Field.name: name,
            Field.icon: icon,
            Field.initialBalance: initialBalance.minorUnits,
            Field.isArchived: isArchived,
        ]
    }
}

// Qualified: the Objective-C runtime also declares a `Category` type.
extension LedgerCore.Category {
    private typealias Field = FirestorePath.CategoryField

    init(_ document: FirestoreDocument) throws {
        self.init(
            id: ID(rawValue: document.id),
            name: try document.string(Field.name),
            kind: try document.kind(Field.kind),
            icon: try document.string(Field.icon),
            colorHex: try document.string(Field.colorHex),
            isDefault: try document.bool(Field.isDefault),
            isArchived: try document.bool(Field.isArchived),
            parentId: try document.optionalString(Field.parentId).map(ID.init(rawValue:))
        )
    }

    /// A top-level category has no `parentId` field.
    var firestoreData: [String: Any] {
        var data = commonFirestoreData
        data[Field.parentId] = parentId?.rawValue
        return data
    }

    /// Every field is editable. An edit has to delete `parentId` explicitly: a field that is
    /// merely left out of an update keeps its old value.
    var editableFirestoreData: [String: Any] {
        var data = commonFirestoreData
        data[Field.parentId] = parentId?.rawValue ?? FieldValue.delete()
        return data
    }

    private var commonFirestoreData: [String: Any] {
        [
            Field.name: name,
            Field.kind: kind.rawValue,
            Field.icon: icon,
            Field.colorHex: colorHex,
            Field.isDefault: isDefault,
            Field.isArchived: isArchived,
        ]
    }
}

extension LedgerTransaction {
    private typealias Field = FirestorePath.TransactionField

    init(_ document: FirestoreDocument) throws {
        self.init(
            id: ID(rawValue: document.id),
            amount: try document.money(Field.amount),
            kind: try document.kind(Field.kind),
            walletId: Wallet.ID(rawValue: try document.string(Field.walletId)),
            categoryId: Category.ID(rawValue: try document.string(Field.categoryId)),
            date: try document.date(Field.date),
            note: try document.string(Field.note),
            occurrence: try Self.occurrence(in: document),
            createdBy: UserID(rawValue: try document.string(Field.createdBy)),
            createdAt: try document.date(Field.createdAt),
            updatedAt: try document.date(Field.updatedAt)
        )
    }

    /// `nil` unless both fields are there: without one of them it is an ordinary transaction.
    private static func occurrence(in document: FirestoreDocument) throws -> RecurringOccurrence? {
        guard let ruleId = try document.optionalString(Field.recurringRuleId),
              let day = try document.optionalDay(Field.occurrenceDay)
        else { return nil }
        return RecurringOccurrence(ruleId: .init(rawValue: ruleId), day: day)
    }

    /// A transaction the user added has neither `recurringRuleId` nor `occurrenceDay`.
    /// - Parameter calendar: Decides which month `date` falls in.
    func firestoreData(calendar: Calendar) -> [String: Any] {
        var data = editableFirestoreData(calendar: calendar)
        data[Field.createdBy] = createdBy.rawValue
        data[Field.createdAt] = createdAt
        data[Field.recurringRuleId] = occurrence?.ruleId.rawValue
        data[Field.occurrenceDay] = occurrence?.day.rawValue
        return data
    }

    /// The fields to write when this version replaces `old`.
    ///
    /// `monthKey` is written only with a new date. Otherwise an edit made in another time zone,
    /// even one that only changes the note, could move the transaction to a different month.
    func updateFirestoreData(replacing old: LedgerTransaction, calendar: Calendar) -> [String: Any] {
        var data = editableFirestoreData(calendar: calendar)
        if date == old.date { data[Field.monthKey] = nil }
        return data
    }

    private func editableFirestoreData(calendar: Calendar) -> [String: Any] {
        [
            Field.amount: amount.minorUnits,
            Field.kind: kind.rawValue,
            Field.walletId: walletId.rawValue,
            Field.categoryId: categoryId.rawValue,
            Field.date: date,
            Field.monthKey: MonthKey(date: date, calendar: calendar).rawValue,
            Field.note: note,
            Field.updatedAt: updatedAt,
        ]
    }
}

extension Budget {
    private typealias Field = FirestorePath.BudgetField

    /// Goes by the fields: the security rules make sure that the document ID fits them.
    init(_ document: FirestoreDocument) throws {
        self.init(
            categoryId: Category.ID(rawValue: try document.string(Field.categoryId)),
            month: try document.month(Field.monthKey),
            limit: try document.money(Field.limit),
            isRemoved: try document.bool(Field.isRemoved),
            updatedAt: try document.date(Field.updatedAt)
        )
    }

    /// Every field, to be written with merge: saving creates the document or changes it.
    var firestoreData: [String: Any] {
        [
            Field.categoryId: categoryId.rawValue,
            Field.monthKey: month.rawValue,
            Field.limit: limit.minorUnits,
            Field.isRemoved: isRemoved,
            Field.updatedAt: updatedAt,
        ]
    }
}

extension RecurringRule {
    private typealias Field = FirestorePath.RecurringRuleField

    init(_ document: FirestoreDocument) throws {
        self.init(
            id: ID(rawValue: document.id),
            amount: try document.money(Field.amount),
            kind: try document.kind(Field.kind),
            walletId: Wallet.ID(rawValue: try document.string(Field.walletId)),
            categoryId: Category.ID(rawValue: try document.string(Field.categoryId)),
            note: try document.string(Field.note),
            frequency: try document.frequency(Field.frequency),
            startDay: try document.day(Field.startDay),
            endDay: try document.optionalDay(Field.endDay),
            lastOccurrence: try document.optionalDay(Field.lastOccurrence),
            isArchived: try document.bool(Field.isArchived),
            createdBy: UserID(rawValue: try document.string(Field.createdBy)),
            createdAt: try document.date(Field.createdAt),
            updatedAt: try document.date(Field.updatedAt)
        )
    }

    /// A rule without an end has no `endDay` field. `lastOccurrence` is never here: only recording
    /// an occurrence writes it.
    var firestoreData: [String: Any] {
        var data: [String: Any] = [
            Field.amount: amount.minorUnits,
            Field.kind: kind.rawValue,
            Field.walletId: walletId.rawValue,
            Field.categoryId: categoryId.rawValue,
            Field.note: note,
            Field.frequency: frequency.rawValue,
            Field.startDay: startDay.rawValue,
            Field.isArchived: isArchived,
            Field.createdBy: createdBy.rawValue,
            Field.createdAt: createdAt,
            Field.updatedAt: updatedAt,
        ]
        data[Field.endDay] = endDay?.rawValue
        return data
    }

    /// The fields to write when this version replaces `old`: only those that differ.
    ///
    /// The kind and the category go together, because a category belongs to one kind. Alone, one of
    /// them could end up next to the other one from a device that was offline.
    /// `isArchived` is not among them, because an old copy would try to start a stopped rule again.
    /// A last day that was taken away has to be deleted explicitly, as `parentId` of a category.
    func updateFirestoreData(replacing old: RecurringRule) -> [String: Any] {
        var data: [String: Any] = [Field.updatedAt: updatedAt]
        if amount != old.amount { data[Field.amount] = amount.minorUnits }
        if kind != old.kind || categoryId != old.categoryId {
            data[Field.kind] = kind.rawValue
            data[Field.categoryId] = categoryId.rawValue
        }
        if walletId != old.walletId { data[Field.walletId] = walletId.rawValue }
        if note != old.note { data[Field.note] = note }
        if frequency != old.frequency { data[Field.frequency] = frequency.rawValue }
        if startDay != old.startDay { data[Field.startDay] = startDay.rawValue }
        if endDay != old.endDay { data[Field.endDay] = endDay?.rawValue ?? FieldValue.delete() }
        return data
    }

    /// Not `updatedAt`: recording an occurrence is not an edit.
    static func recordFirestoreData(_ day: DayKey) -> [String: Any] {
        [Field.lastOccurrence: day.rawValue]
    }

    static func stopFirestoreData(at date: Date) -> [String: Any] {
        [Field.isArchived: true, Field.updatedAt: date]
    }
}

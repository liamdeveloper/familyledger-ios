import FirebaseFirestore
import Foundation
import LedgerCore
import Testing
@testable import LedgerData

/// Field names are written out on purpose instead of using `FirestorePath`: they are the stored
/// format and must match `firestore.rules`, so renaming a constant has to break a test.
struct FirestoreMappingTests {
    let createdAt = Timestamp(seconds: 1_780_000_000, nanoseconds: 0)
    let date = Timestamp(seconds: 1_798_747_200, nanoseconds: 0)  // 31 Dec 2026, 20:00 UTC

    var vietnam: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh") ?? .gmt
        return calendar
    }

    var walletFields: [String: Any] {
        [
            "name": "Cash", "icon": "cash", "initialBalance": Int64(1_000),
            "transactionsTotal": Int64(-300), "isArchived": true, "createdAt": createdAt,
        ]
    }

    var transactionFields: [String: Any] {
        [
            "amount": Int64(300), "kind": "expense", "walletId": "cash", "categoryId": "food",
            "date": date, "monthKey": "2027-01", "note": "Lunch", "createdBy": "user-1",
            "createdAt": createdAt, "updatedAt": date,
        ]
    }

    var budgetFields: [String: Any] {
        ["categoryId": "food", "monthKey": "2027-01", "limit": Int64(2_000), "isRemoved": true, "updatedAt": date]
    }

    var ruleFields: [String: Any] {
        [
            "amount": Int64(5_000), "kind": "expense", "walletId": "cash", "categoryId": "rent", "note": "Flat",
            "frequency": "monthly", "startDay": "2026-12-31", "endDay": "2027-12-31", "lastOccurrence": "2027-01-31",
            "isArchived": true, "createdBy": "user-1", "createdAt": createdAt, "updatedAt": date,
        ]
    }

    private func document(_ id: String, _ fields: [String: Any]) -> FirestoreDocument {
        FirestoreDocument(id: id, path: "test/\(id)", fields: fields)
    }

    // MARK: Reading

    @Test func readsWallet() throws {
        let wallet = try Wallet(document("cash", walletFields))
        #expect(wallet == Wallet(
            id: .init(rawValue: "cash"), name: "Cash", icon: "cash", initialBalance: 1_000,
            transactionsTotal: -300, isArchived: true, createdAt: createdAt.dateValue()
        ))
    }

    @Test func readsCategory() throws {
        let category = try LedgerCore.Category(document("food", [
            "name": "Food", "kind": "expense", "icon": "food", "colorHex": "#FF9500",
            "isDefault": true, "isArchived": false,
        ]))
        #expect(category == LedgerCore.Category(
            id: .init(rawValue: "food"), name: "Food", kind: .expense, icon: "food",
            colorHex: "#FF9500", isDefault: true
        ))
    }

    @Test func readsParentCategoryAndRejectsOtherTypes() throws {
        let fields: [String: Any] = [
            "name": "Rent", "kind": "expense", "icon": "house", "colorHex": "#FFCC00",
            "isDefault": true, "isArchived": false,
        ]
        let child = try LedgerCore.Category(document("rent", fields.merging(["parentId": "bills"]) { $1 }))
        #expect(child.parentId == LedgerCore.Category.ID(rawValue: "bills"))
        #expect(try LedgerCore.Category(document("rent", fields.merging(["parentId": NSNull()]) { $1 })).parentId == nil)
        #expect(throws: LedgerDataError.invalidDocument(path: "test/rent", field: "parentId")) {
            try LedgerCore.Category(document("rent", fields.merging(["parentId": 1]) { $1 }))
        }
    }

    @Test func readsTransactionAndIgnoresUnknownFields() throws {
        let fields = transactionFields.merging(["recurringRuleId": "rule"]) { $1 }
        let transaction = try LedgerTransaction(document("tx", fields))
        #expect(transaction == LedgerTransaction(
            id: .init(rawValue: "tx"), amount: 300, kind: .expense,
            walletId: .init(rawValue: "cash"), categoryId: .init(rawValue: "food"),
            date: date.dateValue(), note: "Lunch", createdBy: UserID(rawValue: "user-1"),
            createdAt: createdAt.dateValue(), updatedAt: date.dateValue()
        ))
    }

    @Test(arguments: ["amount", "kind", "walletId", "categoryId", "date", "note", "createdBy", "createdAt", "updatedAt"])
    func missingFieldIsReported(field: String) {
        var fields = transactionFields
        fields[field] = nil
        #expect(throws: LedgerDataError.invalidDocument(path: "test/tx", field: field)) {
            try LedgerTransaction(document("tx", fields))
        }
    }

    @Test func wrongValuesAreReported() {
        let unknownKind = transactionFields.merging(["kind": "transfer"]) { $1 }
        #expect(throws: LedgerDataError.invalidDocument(path: "test/tx", field: "kind")) {
            try LedgerTransaction(document("tx", unknownKind))
        }
        let fractionalAmount = transactionFields.merging(["amount": 300.5]) { $1 }
        #expect(throws: LedgerDataError.invalidDocument(path: "test/tx", field: "amount")) {
            try LedgerTransaction(document("tx", fractionalAmount))
        }
    }

    /// Only the two together make it an occurrence; it still counts as a transaction without one.
    @Test func readsTheOccurrenceOfARule() throws {
        let fields: [String: Any] = ["recurringRuleId": "Rent", "occurrenceDay": "2026-12-31"]
        let recorded = try LedgerTransaction(document("tx", transactionFields.merging(fields) { $1 }))
        #expect(recorded.occurrence?.ruleId.rawValue == "Rent")
        #expect(recorded.occurrence?.day.rawValue == "2026-12-31")
        for (field, value) in fields {
            #expect(try LedgerTransaction(document("tx", transactionFields.merging([field: value]) { $1 })).occurrence == nil)
        }
        #expect(throws: LedgerDataError.invalidDocument(path: "test/tx", field: "occurrenceDay")) {
            try LedgerTransaction(document("tx", transactionFields.merging(fields.merging(["occurrenceDay": "2027-02-30"]) { $1 }) { $1 }))
        }
    }

    @Test func readsBudgetAndIgnoresUnknownFields() throws {
        let budget = try Budget(document("food_2027-01", budgetFields.merging(["alertPercent": 80]) { $1 }))
        let january = try #require(MonthKey(year: 2027, month: 1))
        #expect(budget == Budget(
            categoryId: .init(rawValue: "food"), month: january, limit: 2_000, isRemoved: true, updatedAt: date.dateValue()
        ))
        #expect(budget.id.rawValue == "food_2027-01")
    }

    @Test(arguments: ["categoryId", "monthKey", "limit", "isRemoved", "updatedAt"])
    func missingBudgetFieldIsReported(field: String) {
        var fields = budgetFields
        fields[field] = nil
        #expect(throws: LedgerDataError.invalidDocument(path: "test/b", field: field)) {
            try Budget(document("b", fields))
        }
    }

    @Test func invalidBudgetMonthIsReported() {
        #expect(throws: LedgerDataError.invalidDocument(path: "test/b", field: "monthKey")) {
            try Budget(document("b", budgetFields.merging(["monthKey": "2027-1"]) { $1 }))
        }
    }

    @Test func readsRecurringRuleAndIgnoresUnknownFields() throws {
        let rule = try RecurringRule(document("rule", ruleFields.merging(["interval": 2]) { $1 }))
        #expect(rule == RecurringRule(
            id: .init(rawValue: "rule"), amount: 5_000, kind: .expense, walletId: .init(rawValue: "cash"),
            categoryId: .init(rawValue: "rent"), note: "Flat", frequency: .monthly,
            startDay: try #require(DayKey(rawValue: "2026-12-31")), endDay: DayKey(rawValue: "2027-12-31"),
            lastOccurrence: DayKey(rawValue: "2027-01-31"), isArchived: true, createdBy: UserID(rawValue: "user-1"),
            createdAt: createdAt.dateValue(), updatedAt: date.dateValue()
        ))
    }

    @Test(arguments: ["endDay", "lastOccurrence"])
    func aRuleCanBeWithoutADay(field: String) throws {
        for missing in [nil, NSNull()] as [Any?] {
            var fields = ruleFields
            fields[field] = missing
            let rule = try RecurringRule(document("rule", fields))
            #expect((field == "endDay" ? rule.endDay : rule.lastOccurrence) == nil)
            #expect((field == "endDay" ? rule.lastOccurrence : rule.endDay) != nil)
        }
    }

    @Test(arguments: [
        "amount", "kind", "walletId", "categoryId", "note", "frequency", "startDay", "isArchived",
        "createdBy", "createdAt", "updatedAt",
    ])
    func missingRuleFieldIsReported(field: String) {
        var fields = ruleFields
        fields[field] = nil
        #expect(throws: LedgerDataError.invalidDocument(path: "test/rule", field: field)) {
            try RecurringRule(document("rule", fields))
        }
    }

    /// The security rules check the shape of a day only, so a day that does not exist can be stored.
    @Test(arguments: [
        ("frequency", "hourly"), ("startDay", "2027-02-30"), ("endDay", "2027-02-30"), ("lastOccurrence", "2027-2-1"),
    ])
    func invalidRuleValueIsReported(field: String, value: String) {
        #expect(throws: LedgerDataError.invalidDocument(path: "test/rule", field: field)) {
            try RecurringRule(document("rule", ruleFields.merging([field: value]) { $1 }))
        }
    }

    // MARK: Writing

    @Test func newRuleWritesEveryFieldButTheLastOccurrence() throws {
        let data = try RecurringRule(document("rule", ruleFields)).firestoreData
        #expect(Set(data.keys) == Set(ruleFields.keys).subtracting(["lastOccurrence"]))
        #expect(data["amount"] as? Int64 == 5_000)
        #expect(data["kind"] as? String == "expense")
        #expect(data["frequency"] as? String == "monthly")
        #expect(data["startDay"] as? String == "2026-12-31")
        #expect(data["endDay"] as? String == "2027-12-31")
        #expect(data["isArchived"] as? Bool == true)
        #expect(data["createdBy"] as? String == "user-1")
    }

    @Test func aRuleWithoutAnEndLeavesTheFieldOut() throws {
        var fields = ruleFields
        fields["endDay"] = nil
        let data = try RecurringRule(document("rule", fields)).firestoreData
        #expect(!data.keys.contains("endDay"))
    }

    /// The rule in these tests is stopped and has a last occurrence: neither may be written back.
    @Test func editingARuleWritesOnlyWhatChanged() throws {
        let old = try RecurringRule(document("rule", ruleFields))
        #expect(Set(old.updateFirestoreData(replacing: old).keys) == ["updatedAt"])

        func written(_ change: (inout RecurringRule) throws -> Void) throws -> [String: Any] {
            var new = old
            try change(&new)
            var data = new.updateFirestoreData(replacing: old)
            #expect(data.removeValue(forKey: "updatedAt") as? Date == new.updatedAt)
            #expect(data.count == 1, "\(data)")
            return data
        }
        #expect(try written { $0.amount = 6_000 }["amount"] as? Int64 == 6_000)
        #expect(try written { $0.walletId = .init(rawValue: "bank") }["walletId"] as? String == "bank")
        #expect(try written { $0.note = "" }["note"] as? String == "")
        #expect(try written { $0.frequency = .weekly }["frequency"] as? String == "weekly")
        #expect(try written { $0.startDay = try #require(DayKey(rawValue: "2027-01-05")) }["startDay"] as? String == "2027-01-05")
        #expect(try written { $0.endDay = DayKey(rawValue: "2028-01-31") }["endDay"] as? String == "2028-01-31")
        // Leaving the field out would keep the old day.
        #expect(try written { $0.endDay = nil }["endDay"] is FieldValue)
    }

    /// Alone, one could end up next to the other one from a device that was offline.
    @Test func theKindAndTheCategoryOfARuleAreWrittenTogether() throws {
        let old = try RecurringRule(document("rule", ruleFields))
        var otherCategory = old
        otherCategory.categoryId = .init(rawValue: "food")
        var otherKind = old
        otherKind.kind = .income
        for new in [otherCategory, otherKind] {
            let data = new.updateFirestoreData(replacing: old)
            #expect(Set(data.keys) == ["kind", "categoryId", "updatedAt"])
            #expect(data["kind"] as? String == new.kind.rawValue)
            #expect(data["categoryId"] as? String == new.categoryId.rawValue)
        }
    }

    /// The rules reject `null`, so an ordinary transaction must not have the fields at all.
    @Test func onlyARecordedTransactionNamesItsRule() throws {
        let ordinary = try LedgerTransaction(document("tx", transactionFields)).firestoreData(calendar: vietnam)
        #expect(Set(ordinary.keys) == Set(transactionFields.keys))

        let rule = try RecurringRule(document("Rent", ruleFields))
        let day = try #require(DayKey(rawValue: "2026-12-31"))
        let recorded = rule.transaction(on: day, createdBy: UserID(rawValue: "user-2"), at: date.dateValue(), calendar: vietnam)
        let data = recorded.firestoreData(calendar: vietnam)
        #expect(recorded.id.rawValue == "Rent_2026-12-31")
        #expect(Set(data.keys) == Set(transactionFields.keys).union(["recurringRuleId", "occurrenceDay"]))
        #expect(data["recurringRuleId"] as? String == "Rent")
        #expect(data["occurrenceDay"] as? String == "2026-12-31")
        #expect(data["monthKey"] as? String == "2026-12")
        #expect(data["createdBy"] as? String == "user-2")

        var edited = recorded
        edited.date = date.dateValue()
        let update = edited.updateFirestoreData(replacing: recorded, calendar: vietnam)
        #expect(Set(update.keys).isDisjoint(with: ["recurringRuleId", "occurrenceDay", "createdBy", "createdAt"]))
        #expect(edited.occurrence == recorded.occurrence)
    }

    @Test func recordingAnOccurrenceMovesOnlyTheLastOne() throws {
        let data = RecurringRule.recordFirestoreData(try #require(DayKey(rawValue: "2027-02-28")))
        #expect(data as? [String: String] == ["lastOccurrence": "2027-02-28"])
    }

    @Test func stoppingARuleWritesNothingElse() {
        let data = RecurringRule.stopFirestoreData(at: date.dateValue())
        #expect(Set(data.keys) == ["isArchived", "updatedAt"])
        #expect(data["isArchived"] as? Bool == true)
        #expect(data["updatedAt"] as? Date == date.dateValue())
    }

    /// Part of the stored data, so renaming a case must break a test.
    @Test func frequenciesAreStoredByName() {
        #expect(RecurrenceFrequency.allCases.map(\.rawValue) == ["daily", "weekly", "monthly", "yearly"])
    }

    /// `false` too: setting a budget again in the month it was removed depends on it.
    @Test(arguments: [true, false])
    func budgetWritesEveryField(isRemoved: Bool) throws {
        let fields = budgetFields.merging(["isRemoved": isRemoved]) { $1 }
        let data = try Budget(document("food_2027-01", fields)).firestoreData
        #expect(Set(data.keys) == Set(budgetFields.keys))
        #expect(data["categoryId"] as? String == "food")
        #expect(data["monthKey"] as? String == "2027-01")
        #expect(data["limit"] as? Int64 == 2_000)
        #expect(data["isRemoved"] as? Bool == isRemoved)
        #expect(data["updatedAt"] as? Date == date.dateValue())
    }

    @Test func newWalletAlwaysStartsWithZeroTotal() throws {
        let data = try Wallet(document("cash", walletFields)).firestoreData
        #expect(Set(data.keys) == Set(walletFields.keys))
        #expect(data["initialBalance"] as? Int64 == 1_000)
        #expect(data["transactionsTotal"] as? Int64 == 0)
    }

    @Test func walletEditLeavesOutTotalAndCreation() throws {
        let data = try Wallet(document("cash", walletFields)).editableFirestoreData
        #expect(Set(data.keys) == ["name", "icon", "initialBalance", "isArchived"])
    }

    @Test func newTransactionWritesEveryField() throws {
        let data = try LedgerTransaction(document("tx", transactionFields)).firestoreData(calendar: vietnam)
        #expect(Set(data.keys) == Set(transactionFields.keys))
        #expect(data["amount"] as? Int64 == 300)
        #expect(data["kind"] as? String == "expense")
        #expect(data["createdBy"] as? String == "user-1")
    }

    @Test func monthKeyUsesTheCalendarTimeZone() throws {
        let transaction = try LedgerTransaction(document("tx", transactionFields))
        var utc = vietnam
        utc.timeZone = .gmt
        #expect(transaction.firestoreData(calendar: vietnam)["monthKey"] as? String == "2027-01")
        #expect(transaction.firestoreData(calendar: utc)["monthKey"] as? String == "2026-12")
    }

    @Test func transactionEditLeavesOutCreation() throws {
        let old = try LedgerTransaction(document("tx", transactionFields))
        var new = old
        new.date = old.date.addingTimeInterval(86_400)
        let data = new.updateFirestoreData(replacing: old, calendar: vietnam)
        #expect(Set(data.keys) == Set(transactionFields.keys).subtracting(["createdBy", "createdAt"]))
        #expect(data["monthKey"] as? String == "2027-01")
    }

    /// Stored in January by a phone in Vietnam, edited while the phone is in a time zone where the
    /// same moment is still December.
    @Test func editingOnlyTheNoteInAnotherTimeZoneKeepsTheMonth() throws {
        var utc = vietnam
        utc.timeZone = .gmt
        let old = try LedgerTransaction(document("tx", transactionFields))
        var new = old
        new.note = "Dinner"

        let data = new.updateFirestoreData(replacing: old, calendar: utc)

        #expect(data["note"] as? String == "Dinner")
        #expect(data["monthKey"] == nil)
    }

    @Test func householdAndCategoryFieldNames() {
        let user = UserID(rawValue: "user-1")
        let household = Household(name: "Home", ownerId: user, memberIds: [user])
        #expect(Set(household.firestoreData.keys) == ["name", "ownerId", "memberIds", "currencyCode", "createdAt"])

        let category = LedgerCore.Category(name: "Food", kind: .expense, icon: "food", colorHex: "#FF9500")
        #expect(Set(category.firestoreData.keys) == ["name", "kind", "icon", "colorHex", "isDefault", "isArchived"])

        var child = category
        child.parentId = .init(rawValue: "bills")
        #expect(child.firestoreData["parentId"] as? String == "bills")
        #expect(child.editableFirestoreData["parentId"] as? String == "bills")
        // Moving to the top level must delete the stored parent, not leave it as it was.
        #expect(category.editableFirestoreData["parentId"] is FieldValue)
    }
}

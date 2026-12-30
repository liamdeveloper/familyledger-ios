import Foundation
import LedgerCore
import Observation
import os

/// The form to add a recurring rule.
@MainActor @Observable
final class RecurringEditorModel: EntryFormModel {
    enum SaveOutcome: Equatable {
        case saved
        /// The form is incomplete; Save is disabled in that state, so this is a safeguard.
        case invalid
        /// The start day was today when the form opened, and a new day has begun since.
        case startPassed
        /// The repository rejected the write.
        case failed
    }

    var kind: TransactionKind = .expense {
        didSet {
            if kind != oldValue { dropCategoryOfOtherKind() }
        }
    }
    var amountText = ""
    var walletId: Wallet.ID?
    var categoryId: LedgerCore.Category.ID?
    var note = ""
    var frequency: RecurrenceFrequency = .monthly
    var startDay: DayKey {
        didSet {
            if let endDay, endDay < startDay { self.endDay = startDay }
        }
    }
    /// `nil` to go on until the rule is stopped.
    var endDay: DayKey?

    /// The earliest start: the day the form opened. `save` checks it against the day it is then.
    @ObservationIgnored let earliestStart: DayKey
    @ObservationIgnored let calendar: Calendar
    @ObservationIgnored let wallets: [Wallet]
    @ObservationIgnored let categories: [LedgerCore.Category]
    @ObservationIgnored private let repository: any RecurringRuleRepository
    @ObservationIgnored private let userID: UserID
    /// A quick second tap on Save while the form closes must not add the rule twice.
    @ObservationIgnored private var hasSaved = false
    @ObservationIgnored private let logger = Logger(subsystem: "FamilyLedger", category: "RecurringEditor")

    /// - Parameters:
    ///   - wallets: All wallets, hidden ones included.
    ///   - categories: All categories, hidden ones included.
    init(
        wallets: [Wallet], categories: [LedgerCore.Category], repository: any RecurringRuleRepository, userID: UserID,
        calendar: Calendar = .ledger, now: Date = .now
    ) {
        self.wallets = wallets
        self.categories = categories
        self.repository = repository
        self.userID = userID
        self.calendar = calendar
        let today = DayKey(date: now, calendar: calendar)
        earliestStart = today
        startDay = today
        // As in the transaction form: most people have one main wallet.
        walletId = wallets.first { !$0.isArchived }?.id
    }

    var isNew: Bool { true }
    var originalWalletId: Wallet.ID? { nil }
    var originalCategoryId: LedgerCore.Category.ID? { nil }

    var canSave: Bool { isEntryComplete }

    /// Turning it on suggests the second occurrence, so the rule repeats at least once.
    var hasEnd: Bool {
        get { endDay != nil }
        set {
            endDay = newValue
                ? RecurrenceSchedule(startDay: startDay, frequency: frequency).next(onOrAfter: startDay.adding(days: 1))
                : nil
        }
    }

    /// Some of the days it is due on do not exist in every month or year.
    var usesLastDayOfShorterMonths: Bool {
        switch frequency {
        case .daily, .weekly: false
        case .monthly: startDay.day > 28
        case .yearly: startDay.month.month == 2 && startDay.day == 29
        }
    }

    /// Saves to the local cache without waiting for the server. Once saved, further calls do nothing.
    func save(now: Date = .now) -> SaveOutcome {
        guard !hasSaved else { return .saved }
        guard canSave, let amount, let walletId, let categoryId else { return .invalid }
        // A start in the past would record old transactions all at once.
        guard startDay >= DayKey(date: now, calendar: calendar) else { return .startPassed }
        do {
            try repository.add(RecurringRule(
                amount: amount, kind: kind, walletId: walletId, categoryId: categoryId, note: trimmedNote,
                frequency: frequency, startDay: startDay, endDay: endDay, createdBy: userID, createdAt: now, updatedAt: now
            ))
            hasSaved = true
            return .saved
        } catch {
            logger.error("Saving recurring rule failed: \(error.localizedDescription, privacy: .public)")
            return .failed
        }
    }
}

import Foundation
import LedgerCore
import Observation
import os

/// The form to add, change or stop a recurring rule.
@MainActor @Observable
final class RecurringEditorModel: EntryFormModel {
    enum Mode {
        case create
        /// A rule that is not over.
        case edit(RecurringRule)
    }

    enum SaveOutcome: Equatable {
        case saved
        /// The form is incomplete; Save is disabled in that state, so this is a safeguard.
        case invalid
        /// The start day was today when the form opened, and a new day has begun since.
        case startPassed
        /// The same for the last day.
        case endPassed
        /// The rule was stopped or has ended while the form was open.
        case over
        /// Its days changed while the form was open, and what was chosen here does not fit them.
        case outdated
        /// The repository rejected the write.
        case failed
    }

    var kind: TransactionKind {
        didSet {
            if kind != oldValue { dropCategoryOfOtherKind() }
        }
    }
    var amountText: String
    var walletId: Wallet.ID?
    var categoryId: LedgerCore.Category.ID?
    var note: String
    var frequency: RecurrenceFrequency {
        didSet {
            if frequency != oldValue { adjustEnd() }
        }
    }
    var startDay: DayKey {
        didSet {
            if startDay != oldValue { adjustEnd() }
        }
    }
    /// `nil` to go on until the rule is stopped.
    var endDay: DayKey? {
        didSet {
            if endDay != oldValue { isEndSuggested = false }
        }
    }

    /// The day the form opened, the earliest one to choose. `save` checks against the day it is then.
    @ObservationIgnored let earliestDay: DayKey
    /// The first occurrence was recorded, or its day has passed.
    @ObservationIgnored let isScheduleLocked: Bool
    @ObservationIgnored let mode: Mode
    @ObservationIgnored let calendar: Calendar
    @ObservationIgnored let wallets: [Wallet]
    @ObservationIgnored let categories: [LedgerCore.Category]
    @ObservationIgnored private let repository: any RecurringRuleRepository
    @ObservationIgnored private let userID: UserID
    @ObservationIgnored private let latestVersion: @MainActor (RecurringRule.ID) -> RecurringRule?
    /// The last day is still the one the form suggested, so it follows the frequency and the start.
    @ObservationIgnored private var isEndSuggested = false
    /// A quick second tap on Save while the form closes must not add the rule twice.
    @ObservationIgnored private var hasSaved = false
    @ObservationIgnored private let logger = Logger(subsystem: "FamilyLedger", category: "RecurringEditor")

    /// - Parameters:
    ///   - wallets: All wallets, hidden ones included.
    ///   - categories: All categories, hidden ones included.
    ///   - latestVersion: Looks up the stored version when saving an edit.
    init(
        mode: Mode, wallets: [Wallet], categories: [LedgerCore.Category], repository: any RecurringRuleRepository,
        userID: UserID, latestVersion: @escaping @MainActor (RecurringRule.ID) -> RecurringRule?,
        calendar: Calendar = .ledger, now: Date = .now
    ) {
        self.mode = mode
        self.wallets = wallets
        self.categories = categories
        self.repository = repository
        self.userID = userID
        self.latestVersion = latestVersion
        self.calendar = calendar
        let today = DayKey(date: now, calendar: calendar)
        earliestDay = today
        switch mode {
        case .create:
            kind = .expense
            amountText = ""
            // As in the transaction form: most people have one main wallet.
            walletId = wallets.first { !$0.isArchived }?.id
            categoryId = nil
            note = ""
            frequency = .monthly
            startDay = today
            endDay = nil
            isScheduleLocked = false
        case .edit(let rule):
            kind = rule.kind
            amountText = MoneyInput.editingText(for: rule.amount)
            walletId = rule.walletId
            categoryId = rule.categoryId
            note = rule.note
            frequency = rule.frequency
            startDay = rule.startDay
            endDay = rule.endDay
            isScheduleLocked = rule.isScheduleLocked(today: today)
        }
    }

    var isNew: Bool { original == nil }
    var originalWalletId: Wallet.ID? { original?.walletId }
    var originalCategoryId: LedgerCore.Category.ID? { original?.categoryId }

    private var original: RecurringRule? {
        if case .edit(let rule) = mode { rule } else { nil }
    }

    var canSave: Bool { isEntryComplete }

    var hasEnd: Bool {
        get { endDay != nil }
        set {
            if newValue { suggestEnd() } else { endDay = nil }
        }
    }

    var earliestEnd: DayKey { max(startDay, earliestDay) }

    /// The second occurrence, or for a rule that goes on already the one after today, so it repeats
    /// at least once more.
    private func suggestEnd() {
        endDay = RecurrenceSchedule(startDay: startDay, frequency: frequency).next(onOrAfter: earliestEnd.adding(days: 1))
        isEndSuggested = true
    }

    /// A last day the user chose stays, but never before the start.
    private func adjustEnd() {
        guard let endDay else { return }
        if isEndSuggested {
            suggestEnd()
        } else if endDay < startDay {
            self.endDay = startDay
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
        let today = DayKey(date: now, calendar: calendar)
        let entered = RecurringRule(
            amount: amount, kind: kind, walletId: walletId, categoryId: categoryId, note: trimmedNote,
            frequency: frequency, startDay: startDay, endDay: endDay, createdBy: userID, createdAt: now, updatedAt: now
        )
        do {
            let outcome = if let original {
                try update(original, to: entered, today: today)
            } else {
                try add(entered, today: today)
            }
            hasSaved = outcome == .saved
            return outcome
        } catch {
            logger.error("Saving recurring rule failed: \(error.localizedDescription, privacy: .public)")
            return .failed
        }
    }

    /// Stops the rule for good, without saving what was changed in the form. Returns whether it is stopped.
    func stop(now: Date = .now) -> Bool {
        guard !hasSaved, let original else { return true }
        do {
            // Nothing to write if another device was faster.
            if latestVersion(original.id)?.isArchived != true { try repository.stop(original.id, at: now) }
            hasSaved = true
            return true
        } catch {
            logger.error("Stopping recurring rule failed: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }

    private func add(_ rule: RecurringRule, today: DayKey) throws -> SaveOutcome {
        // A start in the past would record old transactions all at once.
        guard rule.startDay >= today else { return .startPassed }
        try repository.add(rule)
        return .saved
    }

    /// Puts only what was changed in this form on top of what is stored now: the rule may have
    /// changed since the form opened, for example on another device.
    private func update(_ opened: RecurringRule, to entered: RecurringRule, today: DayKey) throws -> SaveOutcome {
        guard let stored = latestVersion(opened.id) else { return .failed }
        guard !stored.isOver(today: today) else { return .over }

        var updated = stored
        if entered.amount != opened.amount { updated.amount = entered.amount }
        if entered.kind != opened.kind || entered.categoryId != opened.categoryId {
            // Together: a category belongs to one kind.
            updated.kind = entered.kind
            updated.categoryId = entered.categoryId
        }
        if entered.walletId != opened.walletId { updated.walletId = entered.walletId }
        if entered.note != opened.note { updated.note = entered.note }
        if entered.frequency != opened.frequency { updated.frequency = entered.frequency }
        if entered.startDay != opened.startDay { updated.startDay = entered.startDay }
        if entered.endDay != opened.endDay { updated.endDay = entered.endDay }

        if updated.frequency != stored.frequency || updated.startDay != stored.startDay {
            guard !stored.isScheduleLocked(today: today) else { return .outdated }
            guard updated.startDay >= today else { return .startPassed }
        }
        if let endDay = updated.endDay {
            guard endDay >= today else { return .endPassed }
            guard endDay >= updated.startDay else { return .outdated }
        }
        guard updated != stored else { return .saved }
        updated.updatedAt = entered.updatedAt
        try repository.update(updated, replacing: stored)
        return .saved
    }
}

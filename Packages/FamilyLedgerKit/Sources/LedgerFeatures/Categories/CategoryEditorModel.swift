import Foundation
import LedgerCore
import Observation
import os

/// The form to create a category or edit one.
@MainActor @Observable
final class CategoryEditorModel {
    enum Mode {
        case create(TransactionKind)
        case edit(LedgerCore.Category)
    }

    static let icons = [
        "fork.knife", "cup.and.saucer", "cart", "bag", "car", "fuelpump", "bus", "airplane",
        "house", "bolt", "drop", "wifi", "phone", "tv", "gamecontroller", "film",
        "book", "graduationcap", "cross.case", "heart", "pawprint", "figure.run", "tshirt", "scissors",
        "gift", "banknote", "creditcard", "chart.line.uptrend.xyaxis", "briefcase", "person.2",
        "wrench.and.screwdriver", "ellipsis.circle",
    ]

    /// Category colors, as stored in Firestore.
    static let colors = [
        "#FF3B30", "#FF9500", "#FFCC00", "#34C759", "#00C7BE", "#30B0C7",
        "#007AFF", "#5856D6", "#AF52DE", "#FF2D55", "#A2845E", "#8E8E93",
    ]

    var name: String
    var icon: String
    var colorHex: String
    /// Fixed once the category exists: its transactions store their own kind, and an expense
    /// filed under an income category would put it in the wrong report.
    let kind: TransactionKind

    @ObservationIgnored let mode: Mode
    @ObservationIgnored private let repository: any CategoryRepository
    @ObservationIgnored private let logger = Logger(subsystem: "FamilyLedger", category: "CategoryEditor")

    init(mode: Mode, repository: any CategoryRepository) {
        self.mode = mode
        self.repository = repository
        switch mode {
        case .create(let kind):
            self.kind = kind
            name = ""
            icon = Self.icons[0]
            colorHex = Self.colors[0]
        case .edit(let category):
            kind = category.kind
            name = category.name
            icon = category.icon
            colorHex = category.colorHex
        }
    }

    var isNew: Bool {
        if case .create = mode { true } else { false }
    }

    var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var canSave: Bool { !trimmedName.isEmpty }

    /// - Returns: `false` if the form is invalid or the repository rejected the write.
    func save() -> Bool {
        guard canSave else { return false }
        do {
            switch mode {
            case .create:
                try repository.add(LedgerCore.Category(name: trimmedName, kind: kind, icon: icon, colorHex: colorHex))
            case .edit(let original):
                var category = original
                category.name = trimmedName
                category.icon = icon
                category.colorHex = colorHex
                try repository.update(category)
            }
            return true
        } catch {
            logger.error("Saving category failed: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }
}

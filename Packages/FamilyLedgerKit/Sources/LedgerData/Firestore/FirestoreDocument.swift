import Foundation
@preconcurrency import FirebaseFirestore
import LedgerCore

/// Typed access to the fields of one stored document.
///
/// Takes a plain dictionary, so mapping can be tested without a Firestore instance.
struct FirestoreDocument {
    let id: String
    let path: String
    let fields: [String: Any]

    func string(_ field: String) throws -> String { try value(field) }
    /// `nil` when the field is missing or null; still throws for any other type.
    func optionalString(_ field: String) throws -> String? {
        guard let stored = fields[field], !(stored is NSNull) else { return nil }
        return try string(field)
    }

    func bool(_ field: String) throws -> Bool { try value(field) }
    func money(_ field: String) throws -> Money { Money(minorUnits: try value(field)) }
    func date(_ field: String) throws -> Date { try (value(field) as Timestamp).dateValue() }

    func kind(_ field: String) throws -> TransactionKind {
        guard let kind = TransactionKind(rawValue: try string(field)) else { throw invalid(field) }
        return kind
    }

    func month(_ field: String) throws -> MonthKey {
        guard let month = MonthKey(rawValue: try string(field)) else { throw invalid(field) }
        return month
    }

    func frequency(_ field: String) throws -> RecurrenceFrequency {
        guard let frequency = RecurrenceFrequency(rawValue: try string(field)) else { throw invalid(field) }
        return frequency
    }

    func day(_ field: String) throws -> DayKey {
        guard let day = DayKey(rawValue: try string(field)) else { throw invalid(field) }
        return day
    }

    /// `nil` when the field is missing or null; still throws for anything else that is not a day.
    func optionalDay(_ field: String) throws -> DayKey? {
        try optionalString(field) == nil ? nil : day(field)
    }

    private func value<Value>(_ field: String) throws -> Value {
        guard let value = fields[field] as? Value else { throw invalid(field) }
        return value
    }

    private func invalid(_ field: String) -> LedgerDataError {
        .invalidDocument(path: path, field: field)
    }
}

extension FirestoreDocument {
    init(_ snapshot: QueryDocumentSnapshot) {
        self.init(id: snapshot.documentID, path: snapshot.reference.path, fields: snapshot.data())
    }
}

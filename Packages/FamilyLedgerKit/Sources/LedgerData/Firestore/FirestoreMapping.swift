import Foundation
import LedgerCore

/// Model → document data. Readers are added with the repositories that need them (T6).
extension Household {
    var firestoreData: [String: Any] {
        [
            "name": name,
            "ownerId": ownerId.rawValue,
            "memberIds": memberIds.map(\.rawValue),
            "currencyCode": currencyCode,
            "createdAt": createdAt,
        ]
    }
}

// Qualified: the Objective-C runtime also declares a `Category` type.
extension LedgerCore.Category {
    var firestoreData: [String: Any] {
        [
            "name": name,
            "kind": kind.rawValue,
            "icon": icon,
            "colorHex": colorHex,
            "isDefault": isDefault,
            "isArchived": isArchived,
        ]
    }
}

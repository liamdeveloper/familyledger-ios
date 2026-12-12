import Foundation

/// A type-safe document ID. `Identifier<Wallet>` and `Identifier<Category>` are different
/// types, so passing a category ID where a wallet ID is expected does not compile.
public struct Identifier<Owner>: Hashable, Sendable, Codable, RawRepresentable, CustomStringConvertible {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// A new unique ID. IDs are created on the device so writes work offline.
    public static func random() -> Self {
        Self(rawValue: UUID().uuidString)
    }

    public var description: String { rawValue }
}

/// The ID of an authenticated user (Firebase Auth uid).
public struct UserID: Hashable, Sendable, Codable, RawRepresentable, CustomStringConvertible {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    public var description: String { rawValue }
}

/// Categories of one household. Writes follow the same offline rules as `WalletRepository`.
public protocol CategoryRepository: Sendable {
    /// Emits the current categories, including archived ones, sorted by name,
    /// then again after every change.
    func categories() -> AsyncThrowingStream<[Category], any Error>

    func add(_ category: Category) throws

    /// Saves every field. Archive by setting `isArchived`; categories are never deleted.
    func update(_ category: Category) throws
}

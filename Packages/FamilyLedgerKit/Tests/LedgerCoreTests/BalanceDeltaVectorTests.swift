import Foundation
import Testing
@testable import LedgerCore

struct BalanceDeltaVectorTests {
    struct File: Decodable {
        let cases: [Case]
    }

    struct Case: Decodable, Sendable, CustomTestStringConvertible {
        struct Transaction: Decodable, Sendable {
            let amount: Int64
            let kind: TransactionKind
            let walletId: String

            var model: LedgerTransaction {
                Fixtures.transaction(amount: Money(minorUnits: amount), kind: kind, wallet: .init(rawValue: walletId))
            }
        }

        let name: String
        let old: Transaction?
        let new: Transaction?
        let expected: [String: Int64]

        var testDescription: String { name }
    }

    @Test func fileHasCases() throws {
        #expect(try !VectorFile.load("balance-delta", as: File.self).cases.isEmpty)
    }

    @Test(arguments: try VectorFile.load("balance-delta", as: File.self).cases)
    func matchesVector(_ vector: Case) {
        let changes = BalanceDelta.changes(from: vector.old?.model, to: vector.new?.model)
        let actual = Dictionary(uniqueKeysWithValues: changes.map { ($0.key.rawValue, $0.value.minorUnits) })
        #expect(actual == vector.expected)
    }
}

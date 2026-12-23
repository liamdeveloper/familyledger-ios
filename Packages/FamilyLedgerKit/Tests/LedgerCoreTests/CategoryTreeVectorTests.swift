import Foundation
import Testing
@testable import LedgerCore

struct CategoryTreeVectorTests {
    struct File: Decodable {
        let cases: [Case]
    }

    struct Case: Decodable, Sendable, CustomTestStringConvertible {
        struct Stored: Decodable, Sendable {
            let id: String
            let kind: TransactionKind
            let isArchived: Bool
            let parentId: String?

            var model: LedgerCore.Category {
                LedgerCore.Category(
                    id: .init(rawValue: id), name: id, kind: kind, icon: "bag", colorHex: "#FF2D55",
                    isArchived: isArchived, parentId: parentId.map(LedgerCore.Category.ID.init(rawValue:))
                )
            }
        }

        struct Group: Decodable, Sendable, Equatable {
            let id: String
            let children: [String]
        }

        struct GroupsByKind: Decodable, Sendable, Equatable {
            let expense: [Group]
            let income: [Group]
        }

        struct Expected: Decodable, Sendable {
            let parents: [String: String]
            let hidden: Set<String>
            let visibleGroups: GroupsByKind
            let hiddenGroups: GroupsByKind
        }

        let name: String
        let categories: [Stored]
        let keptId: String?
        let expected: Expected

        var testDescription: String { name }
    }

    @Test func fileHasCases() throws {
        #expect(try !VectorFile.load("category-tree", as: File.self).cases.isEmpty)
    }

    @Test(arguments: try VectorFile.load("category-tree", as: File.self).cases)
    func matchesVector(_ vector: Case) {
        let categories = vector.categories.map(\.model)
        let tree = CategoryTree(categories)
        let keptID = vector.keptId.map(LedgerCore.Category.ID.init(rawValue:))

        let parents = categories.reduce(into: [String: String]()) { result, category in
            result[category.id.rawValue] = tree.parent(of: category)?.id.rawValue
        }
        #expect(parents == vector.expected.parents)
        #expect(Set(categories.filter(tree.isHidden).map(\.id.rawValue)) == vector.expected.hidden)
        #expect(groups { tree.visibleGroups(of: $0, keeping: keptID) } == vector.expected.visibleGroups)
        #expect(groups { tree.hiddenGroups(of: $0) } == vector.expected.hiddenGroups)
    }

    private func groups(_ make: (TransactionKind) -> [CategoryTree.Group]) -> Case.GroupsByKind {
        func ids(_ kind: TransactionKind) -> [Case.Group] {
            make(kind).map { Case.Group(id: $0.category.id.rawValue, children: $0.children.map(\.id.rawValue)) }
        }
        return Case.GroupsByKind(expense: ids(.expense), income: ids(.income))
    }
}

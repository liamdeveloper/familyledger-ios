import LedgerCore
@testable import LedgerFeatures
import Testing
import UIKit

@MainActor
struct IconSymbolTests {
    @Test(arguments: IconCode.allCases)
    func everyCodeHasASymbolOnThisSystem(code: IconCode) {
        #expect(UIImage(systemName: code.symbolName) != nil)
        #expect(IconCode.symbolName(for: code.rawValue) == code.symbolName)
    }

    @Test func noTwoCodesLookTheSame() {
        let symbols = IconCode.allCases.map(\.symbolName) + [IconCode.unknownSymbolName]
        #expect(Set(symbols).count == symbols.count)
    }

    /// An SF Symbol name is not a code, even though earlier builds stored them.
    @Test(arguments: ["", "rocket", "Food", "fork.knife"])
    func unknownCodeShowsTheDefaultIcon(code: String) {
        #expect(IconCode.symbolName(for: code) == "tag")
        #expect(UIImage(systemName: IconCode.symbolName(for: code)) != nil)
    }

    @Test func formsOfferEachIconOnce() {
        #expect(Set(WalletEditorModel.icons).count == WalletEditorModel.icons.count)
        #expect(Set(CategoryEditorModel.icons).count == CategoryEditorModel.icons.count)
    }
}

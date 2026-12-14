import Foundation
import LedgerData
import LedgerFeatures
import SwiftUI

@main
struct FamilyLedgerApp: App {
    @State private var rootModel: AppRootModel

    init() {
        // Tests use in-memory fakes and must never touch Firebase.
        let bootstrapper = Self.isRunningTests ? nil : LedgerFirebase.configure()
        _rootModel = State(initialValue: AppRootModel(bootstrapper: bootstrapper))
    }

    var body: some Scene {
        WindowGroup {
            RootView(model: rootModel)
        }
    }

    private static var isRunningTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }
}

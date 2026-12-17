import Foundation
import LedgerData
import LedgerFeatures
import SwiftUI

@main
struct FamilyLedgerApp: App {
    @State private var rootModel: AppRootModel

    init() {
        // Tests use in-memory fakes and must never touch Firebase.
        let dependencies = Self.isRunningTests ? nil : LedgerFirebase.configure()
        _rootModel = State(initialValue: AppRootModel(dependencies: dependencies))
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

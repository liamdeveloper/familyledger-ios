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
        // Here, not later: a tap that starts the app is reported only to a notifier that exists before
        // launching has finished.
        let notifier = Self.isRunningTests ? nil : SystemNotifier()
        _rootModel = State(initialValue: AppRootModel(dependencies: dependencies, notifier: notifier))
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

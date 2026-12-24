import LedgerCore
@testable import LedgerFeatures
import SwiftUI
import Testing
import UIKit

@MainActor
struct StatusBarTests {
    /// Which view controller SwiftUI asks is not documented. If an iOS version changes it, the
    /// status bar can turn black on the header again, without any error.
    @available(iOS 27, *)
    @Test func theTabsAskForLightText() throws {
        let session = Session(userID: UserID(rawValue: "user"), householdID: Household.ID(rawValue: "household"))
        let host = UIHostingController(
            rootView: MainTabView(repositories: .inMemory(), session: session, networkControl: nil)
        )
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 402, height: 874))
        window.rootViewController = host
        window.isHidden = false
        host.view.layoutIfNeeded()

        let asked = try #require(host.childForStatusBarStyle)
        #expect(asked.preferredStatusBarStyle == .lightContent)
    }
}

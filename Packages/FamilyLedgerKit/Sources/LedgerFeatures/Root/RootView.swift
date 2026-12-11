import SwiftUI

/// Top-level tab navigation. Each tab is a placeholder until its feature task lands.
public struct RootView: View {
    @State private var selectedTab: AppTab = .transactions

    public init() {}

    public var body: some View {
        TabView(selection: $selectedTab) {
            ForEach(AppTab.allCases) { tab in
                Tab(value: tab) {
                    NavigationStack {
                        ContentUnavailableView(tab.title, systemImage: tab.systemImage)
                            .navigationTitle(tab.title)
                    }
                } label: {
                    Label(tab.title, systemImage: tab.systemImage)
                }
            }
        }
    }
}

enum AppTab: String, CaseIterable, Identifiable {
    case transactions
    case wallets
    case settings

    var id: Self { self }

    var title: String {
        switch self {
        case .transactions: String(localized: "Transactions", bundle: .module)
        case .wallets: String(localized: "Wallets", bundle: .module)
        case .settings: String(localized: "Settings", bundle: .module)
        }
    }

    var systemImage: String {
        switch self {
        case .transactions: "list.bullet.rectangle"
        case .wallets: "wallet.bifold"
        case .settings: "gearshape"
        }
    }
}

#Preview {
    RootView()
}

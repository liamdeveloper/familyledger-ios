import LedgerCore
import SwiftUI

/// The Settings tab. Categories live here in week 1.
struct SettingsView: View {
    let repositories: LedgerRepositories
    /// `nil` for fakes and previews.
    let networkSwitch: NetworkSwitchModel?

    var body: some View {
        List {
            Section {
                NavigationLink {
                    CategoryListView(repository: repositories.categories)
                } label: {
                    Label {
                        Text("Categories", bundle: .module)
                    } icon: {
                        Image(systemName: "square.grid.2x2")
                    }
                }
            }
            .listRowBackground(Theme.card)
            #if DEBUG
            if let networkSwitch {
                NetworkSwitchSection(model: networkSwitch)
                    .listRowBackground(Theme.card)
            }
            #endif
        }
        .ledgerGroupedList()
        .ledgerSurface()
        .tabBarSpace()
        .ledgerScreen()
    }
}

#if DEBUG
/// Turns Firestore's network off to test offline behavior on a simulator.
/// Not localized: it is never part of a release build.
private struct NetworkSwitchSection: View {
    let model: NetworkSwitchModel

    var body: some View {
        Section {
            Toggle(isOn: Binding(
                get: { model.isNetworkEnabled },
                set: { isEnabled in Task { await model.setNetworkEnabled(isEnabled) } }
            )) {
                HStack {
                    Text(verbatim: "Firestore network")
                    if model.isUpdating { ProgressView() }
                }
            }
        } header: {
            Text(verbatim: "Debug")
        } footer: {
            Text(verbatim: "Off: reads come from the cache and writes wait on the device until it is turned back on. Resets to on when the app restarts.")
        }
    }
}
#endif

#Preview {
    NavigationStack {
        SettingsView(
            repositories: .inMemory(store: InMemoryLedgerStore(categories: HouseholdDefaults.categories())),
            networkSwitch: nil
        )
    }
}

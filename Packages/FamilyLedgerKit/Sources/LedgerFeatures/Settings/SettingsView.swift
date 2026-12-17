import LedgerCore
import SwiftUI

/// The Settings tab. Categories live here in week 1.
struct SettingsView: View {
    let repositories: LedgerRepositories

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
            #if DEBUG
            Section {
                NavigationLink {
                    LiveDataDebugView(repositories: repositories)
                } label: {
                    Text(verbatim: "Live data")
                }
            } header: {
                Text(verbatim: "Debug")
            }
            #endif
        }
    }
}

#Preview {
    NavigationStack {
        SettingsView(repositories: .inMemory(store: InMemoryLedgerStore(categories: HouseholdDefaults.categories())))
    }
}

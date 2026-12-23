import LedgerCore
import SwiftUI

/// Expense or income categories. The info button edits a category, a swipe hides or shows it.
struct CategoryListView: View {
    private enum EditorRoute: Identifiable {
        case create(TransactionKind)
        case edit(LedgerCore.Category)

        var id: String {
            switch self {
            case .create(let kind): "create-\(kind.rawValue)"
            case .edit(let category): category.id.rawValue
            }
        }
    }

    @State private var model: CategoryListModel
    @State private var editorRoute: EditorRoute?
    private let repository: any CategoryRepository

    init(repository: any CategoryRepository) {
        self.repository = repository
        _model = State(initialValue: CategoryListModel(repository: repository))
    }

    var body: some View {
        VStack(spacing: 0) {
            KindPicker(selection: $model.kind)
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
            content
                .alert(Text("Couldn't Save the Change", bundle: .module), isPresented: $model.writeFailed) {}
                .ledgerSurface()
                .tabBarSpace()
        }
        .ledgerScreen()
        .navigationTitle(Text("Categories", bundle: .module))
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    editorRoute = .create(model.kind)
                } label: {
                    Label {
                        Text("Add Category", bundle: .module)
                    } icon: {
                        Image(systemName: "plus")
                    }
                }
            }
        }
        .sheet(item: $editorRoute) { route in
            NavigationStack {
                CategoryEditorView(model: CategoryEditorModel(
                    mode: mode(for: route),
                    categories: model.categories,
                    repository: repository
                ))
            }
            .ledgerNavigation()
        }
        .task { await model.observe() }
    }

    @ViewBuilder
    private var content: some View {
        if model.loadFailed {
            ContentUnavailableView {
                Label {
                    Text("Couldn't Load Categories", bundle: .module)
                } icon: {
                    Image(systemName: "exclamationmark.triangle")
                }
            }
        } else if !model.hasLoaded {
            ProgressView()
        } else {
            list
        }
    }

    private var list: some View {
        List {
            Section {
                ForEach(model.visibleGroups) { group in
                    row(for: group.category)
                        .swipeActions { hideButton(for: group.category) }
                    ForEach(group.children) { child in
                        row(for: child, isChild: true)
                            .swipeActions { hideButton(for: child) }
                    }
                }
            }
            .listSectionSeparator(.hidden)
            if !model.hiddenGroups.isEmpty {
                Section {
                    ForEach(model.hiddenGroups) { group in
                        row(for: group.category, hiddenChildren: group.children)
                            .opacity(0.6)
                            .swipeActions { showButton(for: group.category) }
                    }
                } header: {
                    Text("Hidden", bundle: .module)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.inkSecondary)
                        .listRowInsets(EdgeInsets(top: 12, leading: 20, bottom: 4, trailing: 20))
                }
                .listSectionSeparator(.hidden)
            }
        }
        .ledgerList()
        .contentMargins(.top, 14, for: .scrollContent)
    }

    /// - Parameter hiddenChildren: Listed under a hidden parent, because they are hidden with it.
    private func row(
        for category: LedgerCore.Category,
        isChild: Bool = false,
        hiddenChildren: [LedgerCore.Category] = []
    ) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                CategoryLabel(category: category, isChild: isChild)
                if !hiddenChildren.isEmpty {
                    Text(verbatim: hiddenChildren.map(\.name).formatted(.list(type: .and)))
                        .font(.caption)
                        .foregroundStyle(Theme.inkSecondary)
                        .padding(.leading, 54)
                }
            }
            .accessibilityElement(children: .combine)
            InfoButton(name: category.name) { editorRoute = .edit(category) }
        }
        .ledgerRow(trailing: 8)
    }

    private func hideButton(for category: LedgerCore.Category) -> some View {
        Button {
            model.setArchived(true, for: category)
        } label: {
            Label {
                Text("Hide", bundle: .module)
            } icon: {
                Image(systemName: "eye.slash")
            }
        }
        .tint(.orange)
    }

    private func showButton(for category: LedgerCore.Category) -> some View {
        Button {
            model.setArchived(false, for: category)
        } label: {
            Label {
                Text("Show", bundle: .module)
            } icon: {
                Image(systemName: "eye")
            }
        }
        .tint(.blue)
    }

    private func mode(for route: EditorRoute) -> CategoryEditorModel.Mode {
        switch route {
        case .create(let kind): .create(kind)
        case .edit(let category): .edit(category)
        }
    }
}

#Preview {
    NavigationStack {
        CategoryListView(repository: InMemoryCategoryRepository(store: InMemoryLedgerStore(
            categories: HouseholdDefaults.categories()
        )))
    }
}

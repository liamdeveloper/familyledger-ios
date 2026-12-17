import LedgerCore
import SwiftUI

/// Expense or income categories. Tap to edit, swipe to archive or restore.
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
        content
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
                    CategoryEditorView(model: CategoryEditorModel(mode: mode(for: route), repository: repository))
                }
            }
            .alert(Text("Couldn't Save the Change", bundle: .module), isPresented: $model.writeFailed) {}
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
                Picker(selection: $model.kind) {
                    ForEach(TransactionKind.displayOrder, id: \.self) { kind in
                        Text(verbatim: kind.title).tag(kind)
                    }
                } label: {
                    Text("Type", bundle: .module)
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }
            Section {
                ForEach(model.activeCategories) { category in
                    row(for: category)
                        .swipeActions {
                            Button {
                                model.setArchived(true, for: category)
                            } label: {
                                Label {
                                    Text("Archive", bundle: .module)
                                } icon: {
                                    Image(systemName: "archivebox")
                                }
                            }
                            .tint(.orange)
                        }
                }
            }
            if !model.archivedCategories.isEmpty {
                Section {
                    ForEach(model.archivedCategories) { category in
                        row(for: category)
                            .opacity(0.6)
                            .swipeActions {
                                Button {
                                    model.setArchived(false, for: category)
                                } label: {
                                    Label {
                                        Text("Restore", bundle: .module)
                                    } icon: {
                                        Image(systemName: "arrow.uturn.backward")
                                    }
                                }
                                .tint(.blue)
                            }
                    }
                } header: {
                    Text("Archived", bundle: .module)
                }
            }
        }
    }

    private func row(for category: LedgerCore.Category) -> some View {
        Button {
            editorRoute = .edit(category)
        } label: {
            Label {
                Text(verbatim: category.name)
            } icon: {
                CategoryIcon(category)
            }
        }
        .tint(.primary)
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

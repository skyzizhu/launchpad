import SwiftUI

extension OrbitPadRootView {
    var displayPages: [Page] { gridDragSession.operation?.pages ?? viewModel.pages }
    var displayPage: Int { gridDragSession.operation?.page ?? viewModel.currentPage }

    func selectDisplayPage(_ page: Int) {
        if let drag = gridDragSession.operation { drag.page = page }
        else { viewModel.selectPage(page) }
    }

    var homeItems: [GridItem] {
        if !viewModel.searchQuery.isEmpty { return viewModel.searchResults }
        if vertical { return displayPages.flatMap(\.items) }
        return displayPages.indices.contains(displayPage) ? displayPages[displayPage].items : []
    }

    var searchTextBinding: Binding<String> {
        Binding(
            get: { viewModel.searchQuery },
            set: applySearchText
        )
    }

    func applySearchText(_ newValue: String) {
        guard viewModel.searchQuery != newValue else { return }
        cancelDrag()
        resetPaging()
        viewModel.searchQuery = newValue
        viewModel.updateSearch()
    }

    @ViewBuilder
    func contentArea(width: CGFloat) -> some View {
        if !viewModel.searchQuery.isEmpty {
            // Search results use a continuous grid in either layout.
            searchResultsView
        } else if vertical {
            continuousGrid
        } else {
            pagedGrid(width: width)
        }
    }

    /// The horizontal page and continuous list share the same icon actions.
    func itemGrid(page: Page, geometry: GridGeometry, section: Int,
                  selection: IndexPath?, continuous: Bool = false) -> some View {
        PageGridView(
            drag: gridDragSession.appearance, page: page, geometry: geometry,
            language: settings.effectiveLanguage,
            isEditing: editingGrid,
            selection: selection, section: section, continuous: continuous,
            launchPhase: actions.phase, launchingItemId: actions.launchingID,
            onItemTap: handleTap, onItemShowInFinder: showInFinder,
            onItemRemove: remove, onItemDeleteRequest: requestTrash,
            onBeginEditing: { viewModel.isEditing = true }
        )
        .equatable()
    }

    var editingGrid: Bool {
        viewModel.isEditing && isPresented && !folders.homeHidden
    }

    private var continuousGrid: some View {
        let layout = ContinuousGrid(pages: displayPages)
        let selection = viewModel.selection.flatMap { layout.index(of: $0) }
        let items = homeItems
        let geometry = viewModel.geometry.continuous(itemCount: items.count)
        return ContinuousScrollView(state: homeScroll, selectedID: viewModel.selectedItem?.id, onScroll: { offset in
            viewModel.firstVisibleIndex = geometry.firstVisibleItem(offset: offset)
            if gridDragSession.isDragging && viewModel.openFolder == nil {
                updateDestination()
            }
        }, onManualScroll: {
            if viewModel.selection != nil { viewModel.selection = nil }
        }) {
            if let first = displayPages.first {
                itemGrid(page: Page(id: first.id, items: items), geometry: geometry, section: 0,
                         selection: selection.map { IndexPath(item: $0, section: 0) }, continuous: true)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .orbitPadScrollToEnd)) { notification in
            guard viewModel.openFolder == nil, !gridDragSession.isDragging else { return }
            viewModel.selection = nil
            withAnimation(reduceMotion ? nil : .smooth(duration: 0.24)) {
                homeScroll.scroll(to: notification.object as? Bool == true ? homeScroll.limit : 0)
            }
        }
    }

    private enum SearchAnchor { case top }

    private var searchResultsView: some View {
        ScrollViewReader { reader in
            ScrollView {
                LazyVGrid(columns: viewModel.geometry.gridColumns, spacing: viewModel.geometry.lineSpacing) {
                    ForEach(Array(viewModel.searchResults.enumerated()), id: \.element.id) { index, item in
                        AppIconView(
                            item: item,
                            geometry: viewModel.geometry,
                            isEditing: editingGrid,
                            isSelected: viewModel.selection == IndexPath(item: index, section: 0),
                            phase: Double(index % 5) * 0.31,
                            isDropTarget: false,
                            isFolderMergeCandidate: false,
                            isFolderMergeTarget: false,
                            launchPhase: actions.phase,
                            launchingItemId: actions.launchingID,
                            onClick: { handleTap(item) },
                            onShowInFinder: { showInFinder(item) },
                            onRemove: { remove(item) },
                            onDeleteRequest: { requestTrash(item) },
                            onBeginEditing: { viewModel.isEditing = true }
                        )
                        .applicationFileDrag(item.app)
                    }
                }
                .padding(.horizontal, viewModel.geometry.horizontalInset)
                .padding(.top, viewModel.geometry.topInset)
                .padding(.bottom, viewModel.geometry.bottomInset)
                .id(SearchAnchor.top)
            }
            .scrollBounceBehavior(.basedOnSize)
            .overlay {
                if viewModel.searchResults.isEmpty {
                    if viewModel.isPreparingSearch {
                        ProgressView().controlSize(.small)
                    } else {
                        SearchEmptyState()
                            .allowsHitTesting(false)
                    }
                }
            }
            .onChange(of: viewModel.searchQuery) { _, _ in
                reader.scrollTo(SearchAnchor.top, anchor: .top)
            }
            .onChange(of: viewModel.selection) { _, selection in
                guard let index = selection?.item, viewModel.searchResults.indices.contains(index) else { return }
                reader.scrollTo(viewModel.searchResults[index].id)
            }
        }
    }
}

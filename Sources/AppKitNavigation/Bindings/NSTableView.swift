#if canImport(AppKit) && !targetEnvironment(macCatalyst)
@_spi(Internals) public import SwiftNavigation
public import AppKit

extension NSTableView {
    /// Establishes a two-way connection between a binding and the table's selected row.
    ///
    /// The binding holds the identifier of the selected item, and two functions translate between
    /// identifiers and rows. A diffable data source has both:
    ///
    /// ```swift
    /// outlineView.bind(
    ///   selection: $model.selectedItem,
    ///   row: dataSource.row(forItemIdentifier:),
    ///   itemIdentifier: dataSource.itemIdentifier(forRow:)
    /// )
    /// ```
    ///
    /// When the binding changes, the table selects the identifier's row, or no row if `row` finds
    /// none. When the selection changes otherwise — the user clicks or uses the keyboard, or the
    /// selected row goes away — the selected row's identifier is written back, and `nil` when no
    /// row is selected. Selecting a row for the binding writes nothing back, so the binding and the
    /// table never echo each other.
    ///
    /// The selection is matched again whenever the binding changes, and whenever observable state
    /// that `row` reads changes: look rows up in an observable model to have the selection follow
    /// a reload. It is also matched again when a reload drops the selection, as a diffable data
    /// source does each time it applies a snapshot without animating. An identifier that has no row
    /// yet stays in the binding, and its row is selected once it has one — when a snapshot brings
    /// the item, say, or an outline expands the item's parent. An item that a reload removes stays
    /// in the binding the same way.
    ///
    /// > Important: A table whose `allowsEmptySelection` is `false` selects its first row when a
    /// > reload drops its selection, and reports that like any other choice, so the binding takes
    /// > the first item on. Animate the snapshots of such a table, or allow it an empty selection.
    ///
    /// This binds a single selection; outline views bind theirs the same way. To bind all the
    /// selected rows of a table that allows several, bind a set with
    /// ``AppKit/NSTableView/bind(selection:row:itemIdentifier:)-(UIBinding<Set<ItemIdentifier>>,_,_)``.
    ///
    /// - Parameters:
    ///   - selection: The binding to read from for the selected item, and write to when the
    ///     selection changes.
    ///   - row: The row of an item, or `nil` (or a negative row) when it has none.
    ///   - itemIdentifier: The identifier of the item in a row, or `nil` when the row has none.
    /// - Returns: A cancel token.
    @discardableResult
    public func bind<ItemIdentifier: Hashable>(
        selection: UIBinding<ItemIdentifier?>,
        row: @escaping (ItemIdentifier) -> Int?,
        itemIdentifier: @escaping (Int) -> ItemIdentifier?
    ) -> ObserveToken {
        // NB: 'selectedRow' rather than the first of the selected rows: when the table allows
        //     several, it is the one selected last.
        bindSelectedRows(
            read: { selection.wrappedValue.map { [$0] } ?? [] },
            write: { identifiers in selection.wrappedValue = identifiers.first },
            rowsToWriteBack: { tableView in
                tableView.selectedRow >= 0 ? IndexSet(integer: tableView.selectedRow) : IndexSet()
            },
            keepsItemsThatAReloadRemoves: true,
            row: row,
            itemIdentifier: itemIdentifier
        )
    }

    /// Establishes a two-way connection between a binding and all the rows the table has selected.
    ///
    /// The binding holds the identifiers of the selected items, and two functions translate
    /// between identifiers and rows. A diffable data source has both, which
    /// ``AppKit/NSTableView/bind(selection:dataSource:)-(UIBinding<Set<ItemIdentifier>>,NSTableViewDiffableDataSource<SectionIdentifier,ItemIdentifier>)``
    /// passes for you.
    ///
    /// Turn on the table's `allowsMultipleSelection` yourself; the binding leaves it as it is, and
    /// without it the user can only select one row at a time.
    ///
    /// When the binding changes, the table selects the identifiers' rows. When the selection
    /// changes otherwise, the binding is set to the identifiers of the rows that are selected now.
    /// That goes for the user's changes, and for selected rows that go away — deleted, filtered
    /// out, or inside an outline item that collapses — whose identifiers leave the set, so that a
    /// command that acts on the bound items does not act on ones the user cannot see. This
    /// deliberately differs from a collection view's binding, and from the binding of a table's
    /// single selection, which keep the identifiers of items a reload removes.
    ///
    /// Identifiers the binding is given before they have a row stay in the set, and their rows are
    /// selected as they appear. If the user changes the selection before that, the user's
    /// selection replaces the whole set, and the identifiers still without a row are dropped.
    ///
    /// The selection is matched again whenever the binding changes, whenever observable state that
    /// `row` reads changes, and when a reload drops the selection, as a diffable data source does
    /// each time it applies a snapshot without animating. Outline views bind their selection the
    /// same way.
    ///
    /// > Important: A table whose `allowsEmptySelection` is `false` selects its first row when a
    /// > reload drops its selection, and reports that like any other choice, so the binding takes
    /// > the first item on. Animate the snapshots of such a table, or allow it an empty selection.
    ///
    /// - Parameters:
    ///   - selection: The binding to read from for the selected items, and write to when the
    ///     selection changes.
    ///   - row: The row of an item, or `nil` (or a negative row) when it has none.
    ///   - itemIdentifier: The identifier of the item in a row, or `nil` when the row has none.
    /// - Returns: A cancel token.
    @discardableResult
    public func bind<ItemIdentifier: Hashable>(
        selection: UIBinding<Set<ItemIdentifier>>,
        row: @escaping (ItemIdentifier) -> Int?,
        itemIdentifier: @escaping (Int) -> ItemIdentifier?
    ) -> ObserveToken {
        bindSelectedRows(
            read: { selection.wrappedValue },
            write: { identifiers in selection.wrappedValue = identifiers },
            rowsToWriteBack: { tableView in tableView.selectedRowIndexes },
            keepsItemsThatAReloadRemoves: false,
            row: row,
            itemIdentifier: itemIdentifier
        )
    }

    /// Establishes a two-way connection between a binding and the table's selected row, through
    /// the row lookups of the table's diffable data source.
    ///
    /// ```swift
    /// tableView.bind(selection: $model.selectedApplicationID, dataSource: dataSource)
    /// ```
    ///
    /// See
    /// ``AppKit/NSTableView/bind(selection:row:itemIdentifier:)-(UIBinding<ItemIdentifier?>,_,_)``
    /// for how the binding and the selection follow each other.
    ///
    /// - Parameters:
    ///   - selection: The binding to read from for the selected item, and write to when the
    ///     selection changes.
    ///   - dataSource: The table's diffable data source.
    /// - Returns: A cancel token.
    // NB: The manifests for Swift 6.2 and earlier support macOS releases before diffable data
    //     sources.
    @available(macOS 11, *)
    @discardableResult
    public func bind<SectionIdentifier, ItemIdentifier>(
        selection: UIBinding<ItemIdentifier?>,
        dataSource: NSTableViewDiffableDataSource<SectionIdentifier, ItemIdentifier>
    ) -> ObserveToken {
        // NB: Held weakly: the table keeps this binding for as long as it lives, and the data
        //     source may hold on to the table.
        bind(
            selection: selection,
            row: { [weak dataSource] identifier in dataSource?.row(forItemIdentifier: identifier) },
            itemIdentifier: { [weak dataSource] row in dataSource?.itemIdentifier(forRow: row) }
        )
    }

    /// Establishes a two-way connection between a binding and all the rows the table has selected,
    /// through the row lookups of the table's diffable data source.
    ///
    /// ```swift
    /// tableView.allowsMultipleSelection = true
    /// tableView.bind(selection: $model.selectedApplicationIDs, dataSource: dataSource)
    /// ```
    ///
    /// See
    /// ``AppKit/NSTableView/bind(selection:row:itemIdentifier:)-(UIBinding<Set<ItemIdentifier>>,_,_)``
    /// for how the binding and the selection follow each other.
    ///
    /// - Parameters:
    ///   - selection: The binding to read from for the selected items, and write to when the
    ///     selection changes.
    ///   - dataSource: The table's diffable data source.
    /// - Returns: A cancel token.
    @available(macOS 11, *)
    @discardableResult
    public func bind<SectionIdentifier, ItemIdentifier>(
        selection: UIBinding<Set<ItemIdentifier>>,
        dataSource: NSTableViewDiffableDataSource<SectionIdentifier, ItemIdentifier>
    ) -> ObserveToken {
        bind(
            selection: selection,
            row: { [weak dataSource] identifier in dataSource?.row(forItemIdentifier: identifier) },
            itemIdentifier: { [weak dataSource] row in dataSource?.itemIdentifier(forRow: row) }
        )
    }

    /// Removes a binding established with one of the table view's `bind(selection:…)` methods.
    public func unbindSelection() {
        removeBinding(to: \NSTableView.selectedRowIndexes)
    }

    private func bindSelectedRows<ItemIdentifier: Hashable>(
        read: @escaping () -> Set<ItemIdentifier>,
        write: @escaping (Set<ItemIdentifier>) -> Void,
        rowsToWriteBack: @escaping (NSTableView) -> IndexSet,
        keepsItemsThatAReloadRemoves: Bool,
        row: @escaping (ItemIdentifier) -> Int?,
        itemIdentifier: @escaping (Int) -> ItemIdentifier?
    ) -> ObserveToken {
        unbindSelection()
        let synchronizer = RowSelectionSynchronizer(
            tableView: self,
            read: read,
            write: write,
            rowsToWriteBack: rowsToWriteBack,
            keepsItemsThatAReloadRemoves: keepsItemsThatAReloadRemoves,
            row: row,
            itemIdentifier: itemIdentifier
        )
        let token = observe {
            synchronizer.bindingOrRowsDidChange()
        }
        // NB: An outline view posts its own notification instead of the table's.
        let notificationName =
            self is NSOutlineView
            ? NSOutlineView.selectionDidChangeNotification
            : NSTableView.selectionDidChangeNotification
        let observer = NotificationObserver(name: notificationName, object: self) { _ in
            synchronizer.selectionDidChange()
        }
        let stopChecking = RunLoopWait.onEachTurn {
            synchronizer.runLoopDidTurn()
        }
        let observationToken = ObserveToken {
            token.cancel()
            MainActor.runOnMainThread {
                observer.invalidate()
                stopChecking()
            }
        }
        observationTokens[\NSTableView.selectedRowIndexes] = observationToken
        return observationToken
    }
}

/// Keeps the rows a table has selected and the identifiers a binding holds in step.
@MainActor
private final class RowSelectionSynchronizer<ItemIdentifier: Hashable> {
    // NB: Held weakly: the table holds the binding's token, which holds this.
    private weak var tableView: NSTableView?
    private let read: () -> Set<ItemIdentifier>
    private let write: (Set<ItemIdentifier>) -> Void
    private let rowsToWriteBack: (NSTableView) -> IndexSet
    private let keepsItemsThatAReloadRemoves: Bool
    private let row: (ItemIdentifier) -> Int?
    private let itemIdentifier: (Int) -> ItemIdentifier?

    /// The bound items when the binding was last applied to the table, or written from it.
    private var appliedIdentifiers: Set<ItemIdentifier> = []
    /// Those of them whose rows were selected then. The others had no row.
    private var selectedIdentifiers: Set<ItemIdentifier> = []
    /// Whether the table had any row selected then.
    private var hadSelection = false
    private var isSelecting = false
    /// Whether the bound rows are still to be selected, once the user is done selecting others.
    private var isWaitingForTheUser = false
    /// Whether the mouse went down in the table, while events are tracked.
    private var isMouseDownInTheTable: Bool?

    init(
        tableView: NSTableView,
        read: @escaping () -> Set<ItemIdentifier>,
        write: @escaping (Set<ItemIdentifier>) -> Void,
        rowsToWriteBack: @escaping (NSTableView) -> IndexSet,
        keepsItemsThatAReloadRemoves: Bool,
        row: @escaping (ItemIdentifier) -> Int?,
        itemIdentifier: @escaping (Int) -> ItemIdentifier?
    ) {
        self.tableView = tableView
        self.read = read
        self.write = write
        self.rowsToWriteBack = rowsToWriteBack
        self.keepsItemsThatAReloadRemoves = keepsItemsThatAReloadRemoves
        self.row = row
        self.itemIdentifier = itemIdentifier
    }

    /// Selects the rows of the bound items that have one, unless the user is in the middle of
    /// selecting others. Reads the binding and looks the rows up either way, so that an observation
    /// that calls this keeps following them.
    func bindingOrRowsDidChange() {
        guard let tableView else { return }
        if isUserSelecting(in: tableView) {
            for identifier in read() {
                _ = row(identifier)
            }
            isWaitingForTheUser = true
        } else {
            selectBoundRows()
        }
    }

    private func selectBoundRows() {
        guard let tableView else { return }
        isWaitingForTheUser = false
        var boundIdentifiers = read()
        if !keepsItemsThatAReloadRemoves {
            // NB: Only items whose rows were selected are gone when they have none. Others never
            //     had one, and are still waiting for it.
            let removedIdentifiers = boundIdentifiers.filter { identifier in
                selectedIdentifiers.contains(identifier) && !hasRow(identifier)
            }
            if !removedIdentifiers.isEmpty {
                boundIdentifiers.subtract(removedIdentifiers)
                write(boundIdentifiers)
            }
        }
        appliedIdentifiers = boundIdentifiers
        selectedIdentifiers = []
        var rowsToSelect = IndexSet()
        for identifier in boundIdentifiers {
            guard let row = rowInTable(of: identifier) else { continue }
            rowsToSelect.insert(row)
            selectedIdentifiers.insert(identifier)
        }
        if tableView.selectedRowIndexes != rowsToSelect {
            isSelecting = true
            defer { isSelecting = false }
            tableView.selectRowIndexes(rowsToSelect, byExtendingSelection: false)
        }
        // NB: Read back rather than taken for granted: the rows a table does select are up to it.
        hadSelection = !tableView.selectedRowIndexes.isEmpty
    }

    /// Writes a change of the selection back that the table reported: the user's, the app's, or
    /// that of selected rows that went away.
    func selectionDidChange() {
        guard let tableView, !isSelecting else { return }
        let boundIdentifiers = read()
        var identifiers = Set(rowsToWriteBack(tableView).compactMap(itemIdentifier))
        let remainingIdentifiers = selectedIdentifiers.filter(hasRow)
        let haveRowsGoneAway =
            remainingIdentifiers != selectedIdentifiers && identifiers == remainingIdentifiers
        let waitingIdentifiers = appliedIdentifiers.subtracting(selectedIdentifiers)
        hadSelection = !tableView.selectedRowIndexes.isEmpty
        // NB: The model has chosen other items already, which the observation is about to select.
        //     It also drops those of the previous ones that are still bound but have no row any
        //     more, so they have to stay among the selected ones until then.
        if haveRowsGoneAway, boundIdentifiers != appliedIdentifiers { return }
        selectedIdentifiers = identifiers
        if haveRowsGoneAway {
            // NB: Nobody chose other rows, so the bound items that wait for a row go on waiting.
            identifiers.formUnion(waitingIdentifiers)
        }
        appliedIdentifiers = identifiers
        guard boundIdentifiers != identifiers else { return }
        write(identifiers)
    }

    /// Makes up for what nothing reports. A diffable data source that applies a snapshot without
    /// animating reloads the table, which then has no selection any more, and neither notifies
    /// anyone nor shows through key-value observation. The same goes for an item that gets a row —
    /// from a snapshot, say, or as an outline expands its parent.
    func runLoopDidTurn() {
        guard let tableView, !isUserSelecting(in: tableView) else { return }
        let hasLostItsSelection = hadSelection && tableView.selectedRowIndexes.isEmpty
        if isWaitingForTheUser || hasLostItsSelection || hasRowForWaitingItem {
            selectBoundRows()
        }
    }

    /// Whether the user is in the middle of a click or a drag in the table. The table selects rows as
    /// the mouse goes along, and only reports the selection once the button is released.
    private func isUserSelecting(in tableView: NSTableView) -> Bool {
        // NB: Measured on macOS 26.6 and 27.2: the run loop is in this mode from mouse down to
        //     mouse up, whether the table tracks the mouse itself or through gesture recognizers.
        guard RunLoop.current.currentMode == .eventTracking else {
            isMouseDownInTheTable = nil
            // NB: For gestures that are not the mouse's.
            return tableView.gestureRecognizers.contains { gestureRecognizer in
                gestureRecognizer.state == .began || gestureRecognizer.state == .changed
            }
        }
        // NB: Asked once, right after the mouse went down: the pointer may leave the table before
        //     the button is released, and a slider dragged elsewhere may well be what moves the
        //     bound selection.
        if let isMouseDownInTheTable {
            return isMouseDownInTheTable
        }
        let isMouseDownInTheTable = isMouseEvent(NSApplication.shared.currentEvent, in: tableView)
        self.isMouseDownInTheTable = isMouseDownInTheTable
        return isMouseDownInTheTable
    }

    private func isMouseEvent(_ event: NSEvent?, in tableView: NSTableView) -> Bool {
        guard
            let event,
            [.leftMouseDown, .leftMouseDragged, .leftMouseUp].contains(event.type),
            let window = event.window,
            window === tableView.window
        else { return false }
        let location = tableView.convert(event.locationInWindow, from: nil)
        return tableView.visibleRect.contains(location)
    }

    private var hasRowForWaitingItem: Bool {
        appliedIdentifiers.count > selectedIdentifiers.count
            && read().contains { identifier in
                !selectedIdentifiers.contains(identifier) && rowInTable(of: identifier) != nil
            }
    }

    private func hasRow(_ identifier: ItemIdentifier) -> Bool {
        (row(identifier) ?? -1) >= 0
    }

    /// The row of an item, or `nil` while the table has none for it. A lookup in the app's own data
    /// may be ahead of the table, which has yet to reload.
    private func rowInTable(of identifier: ItemIdentifier) -> Int? {
        guard let tableView, let row = row(identifier), row >= 0, row < tableView.numberOfRows
        else { return nil }
        return row
    }
}
#endif

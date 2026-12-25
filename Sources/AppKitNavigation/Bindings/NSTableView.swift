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
    /// a reload. A diffable data source's snapshots keep the selection on the same items already.
    /// An identifier that has no row yet stays in the binding, and its row is selected once it has
    /// one — when a snapshot brings the item, say, or an outline expands the item's parent.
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
    /// deliberately differs from a collection view's binding, which keeps such identifiers: a
    /// collection view does not report that selected items went away, while a table does when its
    /// rows are deleted, by a diffable data source's snapshot for one. A plain `reloadData()` tells
    /// a table nothing about which items went away.
    ///
    /// Identifiers the binding is given before they have a row stay in the set, and their rows are
    /// selected as they appear. If the user changes the selection before that, the user's
    /// selection replaces the whole set, and the identifiers still without a row are dropped.
    ///
    /// The selection is matched again whenever the binding changes, and whenever observable state
    /// that `row` reads changes. Outline views bind their selection the same way.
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
        rowsToWriteBack: @escaping @MainActor (NSTableView) -> IndexSet,
        row: @escaping (ItemIdentifier) -> Int?,
        itemIdentifier: @escaping (Int) -> ItemIdentifier?
    ) -> ObserveToken {
        unbindSelection()
        let isSelecting = LockIsolated(false)
        let rowWait = RowWait()
        let token = observe { [weak self] in
            rowWait.cancel()
            self?.selectBoundRows(
                read: read, row: row, isSelecting: isSelecting, rowWait: rowWait
            )
        }
        // NB: An outline view posts its own notification instead of the table's.
        let notificationName =
            self is NSOutlineView
            ? NSOutlineView.selectionDidChangeNotification
            : NSTableView.selectionDidChangeNotification
        let observer = NotificationObserver(name: notificationName, object: self) {
            [weak self] _ in
            guard let self, isSelecting.withLock({ !$0 }) else { return }
            var identifiers = Set(rowsToWriteBack(self).compactMap(itemIdentifier))
            let boundIdentifiers = read()
            // NB: Selected rows that go away also change the selection. That is not the user
            //     choosing another one, so what still waits for a row goes on waiting. A single
            //     selection never gets here: it is either selected or waiting, not both.
            let waitingIdentifiers = boundIdentifiers.filter { rowWait.isWaiting(for: $0) }
            let settledIdentifiers = boundIdentifiers.subtracting(waitingIdentifiers)
            if !waitingIdentifiers.isEmpty, !settledIdentifiers.isEmpty {
                let remainingIdentifiers = settledIdentifiers.filter { (row($0) ?? -1) >= 0 }
                if identifiers == remainingIdentifiers {
                    identifiers.formUnion(waitingIdentifiers)
                }
            }
            guard boundIdentifiers != identifiers else { return }
            // NB: Writing runs the observation above again, which stops waiting for identifiers
            //     that are no longer bound. Until then the wait sees that the bound value is not
            //     the one it was started for, and leaves the selection alone.
            write(identifiers)
        }
        let observationToken = ObserveToken {
            token.cancel()
            MainActor.runOnMainThread {
                observer.invalidate()
                rowWait.cancel()
            }
        }
        observationTokens[\NSTableView.selectedRowIndexes] = observationToken
        return observationToken
    }

    /// Selects the rows of the bound items, and does so again once one that has no row gets one.
    private func selectBoundRows<ItemIdentifier: Hashable>(
        read: @escaping () -> Set<ItemIdentifier>,
        row: @escaping (ItemIdentifier) -> Int?,
        isSelecting: LockIsolated<Bool>,
        rowWait: RowWait
    ) {
        let identifiers = read()
        var rowsToSelect = IndexSet()
        var identifiersWithoutARow: Set<ItemIdentifier> = []
        for identifier in identifiers {
            if let row = row(identifier), row >= 0 {
                rowsToSelect.insert(row)
            } else {
                identifiersWithoutARow.insert(identifier)
            }
        }
        if selectedRowIndexes != rowsToSelect {
            isSelecting.withLock { $0 = true }
            defer { isSelecting.withLock { $0 = false } }
            selectRowIndexes(rowsToSelect, byExtendingSelection: false)
        }
        guard !identifiersWithoutARow.isEmpty else { return }
        // NB: Nothing tells the binding when an item gets a row: a data source that is not
        //     observable applies a snapshot, or an outline expands the item's parent. So it looks
        //     again each turn of the run loop, for as long as an item has none.
        rowWait.wait(
            for: identifiersWithoutARow,
            until: { [weak self, identifiersWithoutARow] in
                self == nil || identifiersWithoutARow.contains { (row($0) ?? -1) >= 0 }
            },
            then: { [weak self] in
                // NB: A bound value that changed since is about to be selected by the observation.
                guard let self, read() == identifiers else { return }
                selectBoundRows(read: read, row: row, isSelecting: isSelecting, rowWait: rowWait)
            }
        )
    }
}

/// The wait for bound items to get a row, while there are any without one.
@MainActor
private final class RowWait {
    private var identifiers: Set<AnyHashable> = []
    private var cancellations: [@MainActor () -> Void] = []

    func isWaiting(for identifier: some Hashable) -> Bool {
        identifiers.contains(AnyHashable(identifier))
    }

    /// Calls `body` once `condition` holds. The wait is over by then, so `body` may start another
    /// for the items that are still without a row.
    func wait(
        for identifiers: Set<some Hashable>,
        until condition: @escaping @MainActor () -> Bool,
        then body: @escaping @MainActor () -> Void
    ) {
        self.identifiers = Set(identifiers.map { AnyHashable($0) })
        // NB: Added to the cancellations rather than replacing them: when the condition holds
        //     right away, `body` has run by the time `until` returns, and may have started the
        //     next wait already.
        cancellations.append(
            RunLoopWait.until(
                condition,
                then: { [weak self] in
                    self?.cancel()
                    body()
                }
            )
        )
    }

    func cancel() {
        for cancellation in cancellations {
            cancellation()
        }
        cancellations = []
        identifiers = []
    }
}
#endif

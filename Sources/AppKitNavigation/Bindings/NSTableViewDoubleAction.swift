#if canImport(AppKit) && !targetEnvironment(macCatalyst)
public import AppKit

extension NSTableView {
    /// Adds a closure that runs when the user double-clicks a row.
    ///
    /// ```swift
    /// tableView.addDoubleAction { [unowned self] row in
    ///   model.open(files[row])
    /// }
    /// ```
    ///
    /// The closure does not run for double clicks on the table's header or on the empty space
    /// around its rows. Outline views inherit this method.
    ///
    /// Everything the table did for a double click before goes on, for the header and empty space
    /// too: it sends its `action` for the first click, and its `doubleAction` for the second one,
    /// or its `action` again if it has no `doubleAction`. The closures run after that.
    ///
    /// > Important: Set the table's `target`, `action` and `doubleAction` before you add the first
    /// > closure. Adding it takes them over, so setting them afterwards replaces the closures, or
    /// > sends the table's actions to the wrong target.
    ///
    /// - Parameter action: A closure that is called with the row the user double-clicked.
    /// - Returns: An identifier to remove the closure with, using
    ///   ``AppKit/NSTableView/removeDoubleAction(for:)``.
    @discardableResult
    public func addDoubleAction(_ action: @escaping (_ row: Int) -> Void) -> UUID {
        addDoubleAction(prepare: { row in { action(row) } })
    }

    /// Adds a closure that runs when the user double-clicks a row, and receives the row's item.
    ///
    /// A diffable data source looks the item up:
    ///
    /// ```swift
    /// tableView.addDoubleAction(
    ///   itemIdentifier: dataSource.itemIdentifier(forRow:)
    /// ) { [unowned self] item in
    ///   model.open(item)
    /// }
    /// ```
    ///
    /// The item is looked up before anything has reacted to the double click, so it is the one the
    /// user meant even if the table's own `doubleAction` removes rows. The closure does not run for
    /// a row without an item. Everything else works as in
    /// ``AppKit/NSTableView/addDoubleAction(_:)``, including that the table's `target`, `action`
    /// and `doubleAction` have to be set first.
    ///
    /// - Parameters:
    ///   - itemIdentifier: The identifier of the item in a row, or `nil` when the row has none.
    ///   - action: A closure that is called with the identifier of the item the user
    ///     double-clicked.
    /// - Returns: An identifier to remove the closure with, using
    ///   ``AppKit/NSTableView/removeDoubleAction(for:)``.
    @discardableResult
    public func addDoubleAction<ItemIdentifier>(
        itemIdentifier: @escaping (_ row: Int) -> ItemIdentifier?,
        _ action: @escaping (ItemIdentifier) -> Void
    ) -> UUID {
        addDoubleAction(prepare: { row in
            itemIdentifier(row).map { identifier in { action(identifier) } }
        })
    }

    /// Adds a closure that runs when the user double-clicks a row, and that `prepare` makes for the
    /// row before anything has reacted to the double click.
    private func addDoubleAction(prepare: @escaping (_ row: Int) -> (() -> Void)?) -> UUID {
        createActionProxyIfNeeded().addDoubleAction(on: self) { [weak self] in
            // NB: The table sends its double action for the header and for empty space as well,
            //     and has no clicked row then.
            guard let self, clickedRow >= 0 else { return nil }
            return prepare(clickedRow)
        }
    }

    /// Removes a closure added with ``AppKit/NSTableView/addDoubleAction(_:)`` or
    /// ``AppKit/NSTableView/addDoubleAction(itemIdentifier:_:)``.
    ///
    /// The table's own `action` and `doubleAction` keep being sent.
    ///
    /// - Parameter id: The identifier that was returned when the closure was added.
    public func removeDoubleAction(for id: UUID) {
        actionProxy?.removeDoubleAction(for: id)
    }

    /// Removes every closure added with ``AppKit/NSTableView/addDoubleAction(_:)`` or
    /// ``AppKit/NSTableView/addDoubleAction(itemIdentifier:_:)``, as
    /// ``AppKit/NSTableView/removeDoubleAction(for:)`` does for one.
    public func removeAllDoubleActions() {
        actionProxy?.removeAllDoubleActions()
    }
}
#endif

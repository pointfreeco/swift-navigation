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
    /// The table's own `action` and `doubleAction`, if it has them, keep being sent to its
    /// `target`, for the header and empty space too. The `doubleAction` is sent before the closures
    /// run.
    ///
    /// > Important: Set the table's `target`, `action` and `doubleAction` before you add the first
    /// > closure. Adding it takes them over, so setting them afterwards replaces the closures, or
    /// > sends the table's actions to the wrong target.
    ///
    /// A table that has a double action sends it for the second click *instead of* its `action`;
    /// without one it sends its `action` for both clicks. So once you add a closure here, the
    /// table's `action` is sent only for the first click of a double click. Closures added with
    /// ``TargetActionProtocol/addAction(_:)`` run only for the first click too, except from
    /// macOS 27 on, where they run for both.
    ///
    /// - Parameter action: A closure that is called with the row the user double-clicked.
    /// - Returns: An identifier to remove the closure with, using
    ///   ``AppKit/NSTableView/removeDoubleAction(for:)``.
    @discardableResult
    public func addDoubleAction(_ action: @escaping (_ row: Int) -> Void) -> UUID {
        createActionProxyIfNeeded().addDoubleAction(on: self) { [weak self] _ in
            // NB: The table sends its double action for the header and for empty space as well,
            //     and has no clicked row then.
            guard let self, clickedRow >= 0 else { return }
            action(clickedRow)
        }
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
    /// The closure does not run for a row without an item. Everything else works as in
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
        addDoubleAction { row in
            guard let identifier = itemIdentifier(row) else { return }
            action(identifier)
        }
    }

    /// Removes a closure added with ``AppKit/NSTableView/addDoubleAction(_:)`` or
    /// ``AppKit/NSTableView/addDoubleAction(itemIdentifier:_:)``.
    ///
    /// The table's own `doubleAction` keeps being sent. A table that had none sends its `action`
    /// for both clicks of a double click again, once its last closure is removed.
    ///
    /// - Parameter id: The identifier that was returned when the closure was added.
    public func removeDoubleAction(for id: UUID) {
        actionProxy?.removeDoubleAction(for: id, on: self)
    }

    /// Removes every closure added with ``AppKit/NSTableView/addDoubleAction(_:)`` or
    /// ``AppKit/NSTableView/addDoubleAction(itemIdentifier:_:)``, as
    /// ``AppKit/NSTableView/removeDoubleAction(for:)`` does for one.
    public func removeAllDoubleActions() {
        actionProxy?.removeAllDoubleActions(on: self)
    }
}
#endif

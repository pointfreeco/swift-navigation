#if canImport(AppKit) && !targetEnvironment(macCatalyst)
public import AppKit
public import SwiftNavigation

extension NSTableView {
    /// Shows a context menu for the items the user opens it on.
    ///
    /// Each time the menu is about to open, `update` gets the menu, emptied of the items it had
    /// before, and the identifiers of the items the menu is for. A diffable data source has the
    /// lookup of an item in a row:
    ///
    /// ```swift
    /// tableView.contextMenu(itemIdentifier: dataSource.itemIdentifier(forRow:)) {
    ///   [unowned self] menu, documents in
    ///   guard !documents.isEmpty else { return }
    ///   let openItem = NSMenuItem(title: "Open", action: nil, keyEquivalent: "")
    ///   openItem.addAction { [unowned self] _ in model.open(documents) }
    ///   menu.addItem(openItem)
    /// }
    /// ```
    ///
    /// As in the Finder, a menu opened on a selected row is for the whole selection, in the order
    /// of the rows, and one opened on any other row is for that row alone, which leaves the
    /// selection as it is. A menu opened from the keyboard is for the selection. Below the last
    /// row there is no item to act on, so `identifiers` is empty; the menu can still offer a "New"
    /// command there. No menu opens when `update` adds nothing to it.
    ///
    /// Outline views show their context menus the same way.
    ///
    /// This sets the table's `menu`. Showing another context menu replaces it, and so does setting
    /// `menu` yourself.
    ///
    /// - Parameters:
    ///   - itemIdentifier: The identifier of the item in a row, or `nil` when the row has none.
    ///   - update: A closure that adds the items to the menu that is about to open. It gets the
    ///     menu, and the identifiers of the items the menu is for, in the order of their rows.
    /// - Returns: A cancel token.
    @discardableResult
    public func contextMenu<ItemIdentifier>(
        itemIdentifier: @escaping (_ row: Int) -> ItemIdentifier?,
        update: @escaping (_ menu: NSMenu, _ identifiers: [ItemIdentifier]) -> Void
    ) -> ObserveToken {
        removeContextMenu()
        let presenter = ContextMenuPresenter { [weak self] menu in
            guard let self else { return }
            update(menu, rowsForContextMenu.compactMap(itemIdentifier))
        }
        menu = presenter.menu
        // NB: The token holds the presenter, which the menu refers to only weakly, and the table
        //     holds the token.
        let token = ObserveToken { [weak self] in
            MainActor.runOnMainThread {
                guard let self, self.menu === presenter.menu else { return }
                self.menu = nil
            }
        }
        observationTokens[\NSTableView.menu] = token
        return token
    }

    /// Removes the context menu established with
    /// ``AppKit/NSTableView/contextMenu(itemIdentifier:update:)``, unless the table shows another
    /// menu by now.
    public func removeContextMenu() {
        removeBinding(to: \NSTableView.menu)
    }

    /// The rows a context menu that is about to open is for.
    private var rowsForContextMenu: IndexSet {
        // NB: Opened from the keyboard, the table reports one of its selected rows as clicked on
        //     macOS 26 and 27. That was not measured on macOS 15, the first release with a keyboard
        //     shortcut for context menus, so the event decides there.
        if NSApplication.shared.currentEvent?.type == .keyDown {
            return selectedRowIndexes
        }
        guard clickedRow >= 0 else { return [] }
        return selectedRowIndexes.contains(clickedRow)
            ? selectedRowIndexes : IndexSet(integer: clickedRow)
    }
}

/// Fills a table's context menu each time it is about to open.
@MainActor
private final class ContextMenuPresenter: NSObject, NSMenuDelegate {
    let menu = NSMenu()
    private let update: (NSMenu) -> Void

    init(update: @escaping (NSMenu) -> Void) {
        self.update = update
        super.init()
        menu.delegate = self
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        update(menu)
    }
}
#endif

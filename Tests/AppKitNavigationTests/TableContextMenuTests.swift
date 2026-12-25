#if canImport(AppKit) && !targetEnvironment(macCatalyst)
  import AppKit
  import AppKitNavigation
  import Testing

  /// A table's context menu is filled each time it opens, for the items it is opened on.
  @MainActor
  @Suite struct TableContextMenuTests {
    init() {
      _ = NSApplication.shared
    }

    @Test("a menu opened on a selected row is for the whole selection, in the order of the rows")
    func menuOnASelectedRowIsForTheSelection() throws {
      let list = PlanetList()
      list.tableView.selectRowIndexes([0, 2, 3], byExtendingSelection: false)

      try list.openContextMenu(onRow: 2)

      #expect(list.planetsOfTheMenu == ["Mercury", "Earth", "Mars"])
    }

    @Test("a menu opened outside the selection is for that row alone and leaves the selection")
    func menuOutsideTheSelectionIsForThatRow() throws {
      let list = PlanetList()
      list.tableView.selectRowIndexes([0, 2], byExtendingSelection: false)

      try list.openContextMenu(onRow: 1)

      #expect(list.planetsOfTheMenu == ["Venus"])
      #expect(list.tableView.selectedRowIndexes == [0, 2])
    }

    @Test("a menu opened below the rows is for no item, and still opens")
    func menuBelowTheRowsIsForNoItem() throws {
      let list = PlanetList()
      list.tableView.selectRowIndexes([0], byExtendingSelection: false)

      let menu = try list.openContextMenu(onRow: -1)

      #expect(list.planetsOfTheMenu == [])
      #expect(menu.numberOfItems == 1)
    }

    @Test("each time it opens, the menu only has the items for the row it is opened on")
    func menuIsEmptiedBeforeItOpens() throws {
      let list = PlanetList()

      try list.openContextMenu(onRow: 0)
      let menu = try list.openContextMenu(onRow: 3)

      #expect(menu.items.map(\.title) == ["Open Mars"])
    }

    @Test("a row without an identifier is left out")
    func rowWithoutAnIdentifierIsLeftOut() throws {
      let list = PlanetList(rowWithoutAnIdentifier: 1)
      list.tableView.selectRowIndexes([0, 1], byExtendingSelection: false)

      try list.openContextMenu(onRow: 1)

      #expect(list.planetsOfTheMenu == ["Mercury"])
    }

    @Test("removing the context menu leaves the table without one")
    func removingTheContextMenu() {
      let list = PlanetList()

      list.tableView.removeContextMenu()

      #expect(list.tableView.menu == nil)
    }

    @Test("removing the context menu leaves a menu the app set later alone")
    func removingTheContextMenuLeavesTheAppsMenu() {
      let list = PlanetList()
      let menuOfTheApp = NSMenu()
      list.tableView.menu = menuOfTheApp

      list.tableView.removeContextMenu()

      #expect(list.tableView.menu === menuOfTheApp)
    }

    // NB: Not asserted of the menu itself, which AppKit holds on to for another turn of the run
    //     loop.
    @Test("what the context menu's closure captures goes away with the table")
    func capturesGoAwayWithTheTable() {
      final class Capture {}
      weak var weakCapture: Capture?
      autoreleasepool {
        let tableView = NSTableView()
        let capture = Capture()
        tableView.contextMenu(itemIdentifier: { $0 }) { _, _ in _ = capture }
        weakCapture = capture
      }

      #expect(weakCapture == nil)
    }

    /// A table of planets, with a context menu that opens the planets it is for.
    @MainActor
    private final class PlanetList: NSObject, NSTableViewDataSource {
      let tableView = ClickableTableView()
      private let planets = ["Mercury", "Venus", "Earth", "Mars"]
      private(set) var planetsOfTheMenu: [String]?

      init(rowWithoutAnIdentifier: Int? = nil) {
        super.init()
        tableView.allowsMultipleSelection = true
        tableView.addTableColumn(NSTableColumn(identifier: NSUserInterfaceItemIdentifier("Planet")))
        tableView.dataSource = self
        tableView.reloadData()
        tableView.contextMenu(
          itemIdentifier: { [planets] row in row == rowWithoutAnIdentifier ? nil : planets[row] }
        ) { [unowned self] menu, planets in
          planetsOfTheMenu = planets
          let title = planets.isEmpty ? "New Planet" : "Open \(planets.formatted(.list(type: .and)))"
          menu.addItem(NSMenuItem(title: title, action: nil, keyEquivalent: ""))
        }
      }

      func numberOfRows(in tableView: NSTableView) -> Int {
        planets.count
      }

      /// What AppKit does for a right click: the table notes the row, and the menu asks its
      /// delegate for its items before it opens.
      @discardableResult
      func openContextMenu(onRow row: Int) throws -> NSMenu {
        tableView.rowUnderThePointer = row
        let menu = try #require(tableView.menu)
        let menuDelegate = try #require(menu.delegate)
        menuDelegate.menuNeedsUpdate?(menu)
        return menu
      }
    }

    /// A table that reports a row as clicked without a click.
    private final class ClickableTableView: NSTableView, @unchecked Sendable {
      var rowUnderThePointer = -1
      override var clickedRow: Int { rowUnderThePointer }
    }
  }
#endif

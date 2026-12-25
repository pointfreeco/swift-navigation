#if canImport(AppKit) && !targetEnvironment(macCatalyst)
  #if compiler(<6.4)
    // NB: Swift 6.2 treats the data sources' conformances below as public, and a public
    //     conformance needs a public import.
    public import AppKit
  #else
    import AppKit
  #endif
  import AppKitNavigation
  import Testing

  /// A table's or an outline's selected row, and an outline's expanded items, stay in step with a
  /// binding: the view follows the bound value, and writes back what the user changes, but not
  /// what the binding itself changed.
  @MainActor
  @Suite struct TableSelectionBindingTests {
    // MARK: - Selection

    @Test("a table view's selection stays in step with its binding")
    func tableViewSelectionStaysInStep() async {
      let categories = ["Colors", "Shapes", "Weather"]
      let rowCount = RowCount(categories.count)
      let tableView = makeTableView(dataSource: rowCount)
      @UIBinding var selectedCategory: String? = "Shapes"
      tableView.bind(
        selection: $selectedCategory,
        row: { category in categories.firstIndex(of: category) },
        itemIdentifier: { row in categories[row] }
      )
      #expect(tableView.selectedRow == 1)

      selectedCategory = "Weather"
      await Task.yield()
      #expect(tableView.selectedRow == 2)

      // NB: What the table does when the user clicks a row.
      tableView.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
      #expect(selectedCategory == "Colors")
    }

    @Test("a table view with no selected row writes nil to its binding")
    func clearingTheSelectionWritesNil() {
      let categories = ["Colors", "Shapes"]
      let rowCount = RowCount(categories.count)
      let tableView = makeTableView(dataSource: rowCount)
      @UIBinding var selectedCategory: String? = "Shapes"
      tableView.bind(
        selection: $selectedCategory,
        row: { category in categories.firstIndex(of: category) },
        itemIdentifier: { row in categories[row] }
      )

      tableView.deselectAll(nil)

      #expect(selectedCategory == nil)
    }

    @Test("an identifier with no visible row deselects the table and stays in the binding")
    func identifierWithoutARowDeselectsTheTable() async {
      let categories = ["Colors", "Shapes"]
      let rowCount = RowCount(categories.count)
      let tableView = makeTableView(dataSource: rowCount)
      @UIBinding var selectedCategory: String? = "Shapes"
      tableView.bind(
        selection: $selectedCategory,
        row: { category in categories.firstIndex(of: category) },
        itemIdentifier: { row in categories[row] }
      )

      selectedCategory = "Hidden"
      await Task.yield()

      #expect(tableView.selectedRow == -1)
      #expect(selectedCategory == "Hidden")
    }

    @Test("unbinding a table view's selection stops writing to the binding")
    func unbindingTheSelectionStopsWriting() {
      let categories = ["Colors", "Shapes"]
      let rowCount = RowCount(categories.count)
      let tableView = makeTableView(dataSource: rowCount)
      @UIBinding var selectedCategory: String? = "Shapes"
      tableView.bind(
        selection: $selectedCategory,
        row: { category in categories.firstIndex(of: category) },
        itemIdentifier: { row in categories[row] }
      )

      tableView.unbindSelection()
      tableView.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)

      #expect(selectedCategory == "Shapes")
    }

    @Test("a table view's selection stays in step through its diffable data source")
    func selectionThroughADiffableDataSource() {
      let tableView = NSTableView()
      tableView.addTableColumn(NSTableColumn(identifier: NSUserInterfaceItemIdentifier("Column")))
      let dataSource = NSTableViewDiffableDataSource<Int, String>(tableView: tableView) {
        _, _, _, _ in NSView()
      }
      retain(dataSource, by: tableView)
      var snapshot = NSDiffableDataSourceSnapshot<Int, String>()
      snapshot.appendSections([0])
      snapshot.appendItems(["Colors", "Shapes", "Weather"])
      dataSource.apply(snapshot, animatingDifferences: false)
      @UIBinding var selectedCategory: String? = "Weather"
      tableView.bind(selection: $selectedCategory, dataSource: dataSource)
      #expect(tableView.selectedRow == 2)

      tableView.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
      #expect(selectedCategory == "Colors")
    }

    /// Applied without animating, a snapshot reloads the table, which drops its selection without
    /// telling anyone.
    @Test("a snapshot applied without animating leaves the bound item selected")
    func snapshotWithoutAnimatingLeavesTheItemSelected() async {
      let (tableView, dataSource) = makeDiffableTableView(items: ["Colors", "Shapes"])
      @UIBinding var selectedCategory: String? = "Shapes"
      tableView.bind(selection: $selectedCategory, dataSource: dataSource)

      apply(["Airports", "Colors", "Shapes"], to: dataSource)
      await waitUntilMainRunLoopIsIdle()

      #expect(tableView.selectedRow == 2)
      #expect(selectedCategory == "Shapes")
    }

    /// A diffable data source is not observable, so nothing re-runs the binding when a snapshot
    /// brings the bound item's row.
    @Test("an identifier whose row a later snapshot brings is selected once the row is there")
    func identifierIsSelectedOnceASnapshotBringsItsRow() async {
      let tableView = NSTableView()
      tableView.addTableColumn(NSTableColumn(identifier: NSUserInterfaceItemIdentifier("Column")))
      let dataSource = NSTableViewDiffableDataSource<Int, String>(tableView: tableView) {
        _, _, _, _ in NSView()
      }
      retain(dataSource, by: tableView)
      var snapshot = NSDiffableDataSourceSnapshot<Int, String>()
      snapshot.appendSections([0])
      dataSource.apply(snapshot, animatingDifferences: false)
      @UIBinding var selectedCategory: String? = "Weather"
      tableView.bind(selection: $selectedCategory, dataSource: dataSource)
      #expect(tableView.selectedRow == -1)

      snapshot.appendItems(["Colors", "Shapes", "Weather"])
      dataSource.apply(snapshot, animatingDifferences: false)
      await waitUntilMainRunLoopIsIdle()

      #expect(tableView.selectedRow == 2)
      #expect(selectedCategory == "Weather")
    }

    @Test("a table whose bound item has no row yet goes away once nothing else holds it")
    func tableWaitingForARowGoesAway() async {
      var tableView: NSTableView? = makeTableView(dataSource: RowCount(0))
      @UIBinding var selectedCategory: String? = "Weather"
      tableView?.bind(
        selection: $selectedCategory,
        row: { _ in nil },
        itemIdentifier: { _ in nil }
      )
      weak let releasedTableView = tableView

      tableView = nil
      await waitUntilMainRunLoopIsIdle()

      #expect(releasedTableView == nil)
    }

    @Test("an outline selects the bound item once its parent is expanded")
    func outlineSelectsTheBoundItemOnceItsParentExpands() async {
      let tree = Tree.fruitsAndVegetables
      let outlineView = makeOutlineView(dataSource: tree)
      @UIBinding var selection: String? = "Pear"
      bindSelection($selection, of: outlineView, in: tree)
      #expect(outlineView.selectedRow == -1)

      outlineView.expandItem(tree.node(named: "Fruits"))
      await waitUntilMainRunLoopIsIdle()

      #expect(outlineView.selectedRow == 2)
      #expect(selection == "Pear")
    }

    /// An outline reports its selection under its own notification name, not the table's.
    @Test("an outline view's selection stays in step with its binding")
    func outlineViewSelectionStaysInStep() async {
      let tree = Tree.fruitsAndVegetables
      let outlineView = makeOutlineView(dataSource: tree)
      outlineView.expandItem(tree.node(named: "Fruits"))
      @UIBinding var selection: String? = "Pear"
      bindSelection($selection, of: outlineView, in: tree)
      #expect(outlineView.selectedRow == 2)

      // NB: What the outline does when the user clicks a row.
      outlineView.selectRowIndexes(IndexSet(integer: 3), byExtendingSelection: false)
      #expect(selection == "Vegetables")
    }

    @Test("collapsing the parent of the selected item clears the binding")
    func collapsingTheSelectedItemsParentClearsTheSelection() async {
      let tree = Tree.fruitsAndVegetables
      let outlineView = makeOutlineView(dataSource: tree)
      outlineView.expandItem(tree.node(named: "Fruits"))
      @UIBinding var selection: String? = "Apple"
      bindSelection($selection, of: outlineView, in: tree)
      #expect(outlineView.selectedRow == 1)

      outlineView.collapseItem(tree.node(named: "Fruits"))

      #expect(selection == nil)
    }

    /// The binding applies the new item a moment later, so the outline reports the loss of a
    /// selection the model has moved on from.
    @Test("an item chosen just before the selected item goes away stays chosen")
    func itemChosenBeforeTheSelectedItemGoesAwayStaysChosen() async {
      let tree = Tree.fruitsAndVegetables
      let outlineView = makeOutlineView(dataSource: tree)
      outlineView.expandItem(tree.node(named: "Fruits"))
      @UIBinding var selection: String? = "Apple"
      bindSelection($selection, of: outlineView, in: tree)

      selection = "Vegetables"
      outlineView.collapseItem(tree.node(named: "Fruits"))
      await waitUntilMainRunLoopIsIdle()

      #expect(selection == "Vegetables")
      #expect(outlineView.selectedRow == 1)
    }

    // MARK: - Selection of several rows

    @Test("a table view's selected rows stay in step with a bound set")
    func selectedRowsStayInStepWithASet() async {
      let categories = ["Colors", "Shapes", "Weather"]
      let tableView = makeTableView(dataSource: RowCount(categories.count))
      tableView.allowsMultipleSelection = true
      @UIBinding var selectedCategories: Set<String> = ["Colors", "Weather"]
      tableView.bind(
        selection: $selectedCategories,
        row: { category in categories.firstIndex(of: category) },
        itemIdentifier: { row in categories[row] }
      )
      #expect(tableView.selectedRowIndexes == [0, 2])

      selectedCategories = ["Shapes", "Weather"]
      await Task.yield()
      #expect(tableView.selectedRowIndexes == [1, 2])

      // NB: What the table does when the user Command-clicks another row.
      tableView.selectRowIndexes([0], byExtendingSelection: true)
      #expect(selectedCategories == ["Colors", "Shapes", "Weather"])

      tableView.deselectRow(1)
      #expect(selectedCategories == ["Colors", "Weather"])

      tableView.deselectAll(nil)
      #expect(selectedCategories.isEmpty)
    }

    /// Writing the selected rows back would drop the identifier that has no row.
    @Test("selecting the rows of a bound set writes nothing back")
    func selectingTheRowsOfASetWritesNothingBack() async {
      let categories = ["Colors", "Shapes"]
      let tableView = makeTableView(dataSource: RowCount(categories.count))
      tableView.allowsMultipleSelection = true
      @UIBinding var selectedCategories: Set<String> = ["Colors", "Hidden"]
      tableView.bind(
        selection: $selectedCategories,
        row: { category in categories.firstIndex(of: category) },
        itemIdentifier: { row in categories[row] }
      )
      #expect(tableView.selectedRowIndexes == [0])
      #expect(selectedCategories == ["Colors", "Hidden"])

      selectedCategories = ["Shapes", "Hidden"]
      await Task.yield()

      #expect(tableView.selectedRowIndexes == [1])
      #expect(selectedCategories == ["Shapes", "Hidden"])
    }

    /// The table reports the change when the snapshot is animated, and says nothing otherwise.
    @Test(
      "deleting a selected row takes its identifier out of the bound set", arguments: [false, true]
    )
    func deletingASelectedRowTakesItOutOfTheSet(isAnimated: Bool) async {
      let (tableView, dataSource) = makeDiffableTableView(items: ["Colors", "Shapes", "Weather"])
      @UIBinding var selectedCategories: Set<String> = ["Colors", "Weather"]
      tableView.bind(selection: $selectedCategories, dataSource: dataSource)
      #expect(tableView.selectedRowIndexes == [0, 2])

      apply(["Shapes", "Weather"], to: dataSource, isAnimated: isAnimated)
      await waitUntilMainRunLoopIsIdle()

      #expect(selectedCategories == ["Weather"])
      #expect(tableView.selectedRowIndexes == [1])
    }

    @Test("removing a selected item from the model takes it out of the bound set")
    func removingASelectedItemFromTheModelTakesItOutOfTheSet() async {
      @UIBinding var categories = ["Colors", "Shapes", "Weather"]
      let tableView = makeTableView(dataSource: RowCount(3))
      tableView.allowsMultipleSelection = true
      @UIBinding var selectedCategories: Set<String> = ["Shapes", "Weather"]
      tableView.bind(
        selection: $selectedCategories,
        row: { category in categories.firstIndex(of: category) },
        itemIdentifier: { row in categories[row] }
      )

      // NB: As many rows as before, so the table keeps its selected rows and reports nothing.
      categories[1] = "Music"
      tableView.reloadData()
      await waitUntilMainRunLoopIsIdle()

      #expect(selectedCategories == ["Weather"])
      #expect(tableView.selectedRowIndexes == [2])
    }

    /// The model already has the new row, which the table only learns of when it reloads.
    @Test("an item whose row is ahead of the table stays in the bound set")
    func itemWhoseRowIsAheadOfTheTableStaysInTheSet() async {
      @UIBinding var categories = ["Colors", "Shapes"]
      let rowCount = RowCount(2)
      let tableView = makeTableView(dataSource: rowCount)
      tableView.allowsMultipleSelection = true
      @UIBinding var selectedCategories: Set<String> = ["Shapes"]
      tableView.bind(
        selection: $selectedCategories,
        row: { category in categories.firstIndex(of: category) },
        itemIdentifier: { row in categories[row] }
      )

      categories.insert("Airports", at: 0)
      await waitUntilMainRunLoopIsIdle()
      #expect(selectedCategories == ["Shapes"])

      rowCount.count = 3
      tableView.reloadData()
      await waitUntilMainRunLoopIsIdle()
      #expect(selectedCategories == ["Shapes"])
      #expect(tableView.selectedRowIndexes == [2])
    }

    @Test(
      "an item removed while the bound set changes leaves the set all the same",
      arguments: [false, true]
    )
    func itemRemovedWhileTheSetChangesLeavesIt(isAnimated: Bool) async {
      let (tableView, dataSource) = makeDiffableTableView(items: ["Colors", "Shapes", "Weather"])
      @UIBinding var selectedCategories: Set<String> = ["Colors", "Shapes"]
      tableView.bind(selection: $selectedCategories, dataSource: dataSource)

      selectedCategories.insert("Weather")
      apply(["Colors", "Weather"], to: dataSource, isAnimated: isAnimated)
      await waitUntilMainRunLoopIsIdle()

      #expect(selectedCategories == ["Colors", "Weather"])
      #expect(tableView.selectedRowIndexes == [0, 1])
    }

    @Test("a set chosen just before the selected items go away stays chosen")
    func setChosenBeforeTheSelectedItemsGoAwayStaysChosen() async {
      let tree = Tree.fruitsAndVegetables
      let outlineView = makeOutlineView(dataSource: tree)
      outlineView.allowsMultipleSelection = true
      outlineView.expandItem(tree.node(named: "Fruits"))
      @UIBinding var selection: Set<String> = ["Apple"]
      bindSelection($selection, of: outlineView, in: tree)

      selection = ["Vegetables"]
      outlineView.collapseItem(tree.node(named: "Fruits"))
      await waitUntilMainRunLoopIsIdle()

      #expect(selection == ["Vegetables"])
      #expect(outlineView.selectedRowIndexes == [1])
    }

    @Test("collapsing a parent takes the selected items inside it out of the bound set")
    func collapsingAParentTakesItsItemsOutOfTheSet() async {
      let tree = Tree.fruitsAndVegetables
      let outlineView = makeOutlineView(dataSource: tree)
      outlineView.allowsMultipleSelection = true
      outlineView.expandItem(tree.node(named: "Fruits"))
      @UIBinding var selection: Set<String> = ["Apple", "Vegetables"]
      bindSelection($selection, of: outlineView, in: tree)
      #expect(outlineView.selectedRowIndexes == [1, 3])

      outlineView.collapseItem(tree.node(named: "Fruits"))
      await waitUntilMainRunLoopIsIdle()

      #expect(selection == ["Vegetables"])
      #expect(outlineView.selectedRowIndexes == [1])
    }

    @Test("identifiers without a row stay in the bound set, and are selected as their rows appear")
    func identifiersOfASetAreSelectedAsTheirRowsAppear() async {
      let (tableView, dataSource) = makeDiffableTableView(items: ["Colors"])
      @UIBinding var selectedCategories: Set<String> = ["Colors", "Shapes", "Weather"]
      tableView.bind(selection: $selectedCategories, dataSource: dataSource)
      #expect(tableView.selectedRowIndexes == [0])

      // NB: The new first row moves the row that is selected already.
      apply(["Airports", "Colors", "Shapes"], to: dataSource)
      await waitUntilMainRunLoopIsIdle()
      #expect(tableView.selectedRowIndexes == [1, 2])
      #expect(selectedCategories == ["Colors", "Shapes", "Weather"])

      apply(["Airports", "Colors", "Shapes", "Weather"], to: dataSource)
      await waitUntilMainRunLoopIsIdle()
      #expect(tableView.selectedRowIndexes == [1, 2, 3])
      #expect(selectedCategories == ["Colors", "Shapes", "Weather"])
    }

    @Test(
      "deleting a selected row leaves the identifiers that wait for a row in the bound set",
      arguments: [false, true]
    )
    func deletingASelectedRowKeepsWaitingIdentifiers(isAnimated: Bool) async {
      let (tableView, dataSource) = makeDiffableTableView(items: ["Colors", "Shapes"])
      @UIBinding var selectedCategories: Set<String> = ["Colors", "Shapes", "Weather"]
      tableView.bind(selection: $selectedCategories, dataSource: dataSource)

      apply(["Colors"], to: dataSource, isAnimated: isAnimated)
      await waitUntilMainRunLoopIsIdle()
      #expect(selectedCategories == ["Colors", "Weather"])

      apply(["Colors", "Weather"], to: dataSource, isAnimated: isAnimated)
      await waitUntilMainRunLoopIsIdle()
      #expect(tableView.selectedRowIndexes == [0, 1])
    }

    @Test("the user's selection replaces a bound set that still waits for a row")
    func theUsersSelectionReplacesAWaitingSet() async {
      let (tableView, dataSource) = makeDiffableTableView(items: ["Colors", "Shapes"])
      @UIBinding var selectedCategories: Set<String> = ["Colors", "Weather"]
      tableView.bind(selection: $selectedCategories, dataSource: dataSource)

      tableView.selectRowIndexes([1], byExtendingSelection: false)
      #expect(selectedCategories == ["Shapes"])

      apply(["Colors", "Shapes", "Weather"], to: dataSource)
      await waitUntilMainRunLoopIsIdle()

      #expect(tableView.selectedRowIndexes == [1])
      #expect(selectedCategories == ["Shapes"])
    }

    @Test("a set bound to other items meanwhile does not select the ones it waited for")
    func aChangedSetDoesNotSelectWhatItWaitedFor() async {
      let (tableView, dataSource) = makeDiffableTableView(items: ["Colors", "Shapes"])
      @UIBinding var selectedCategories: Set<String> = ["Colors", "Weather"]
      tableView.bind(selection: $selectedCategories, dataSource: dataSource)

      selectedCategories = ["Shapes"]
      apply(["Colors", "Shapes", "Weather"], to: dataSource)
      await waitUntilMainRunLoopIsIdle()

      #expect(tableView.selectedRowIndexes == [1])
      #expect(selectedCategories == ["Shapes"])
    }

    @Test("cancelling the token of a bound set stops waiting for rows")
    func cancellingTheTokenOfASetStopsWaiting() async {
      let (tableView, dataSource) = makeDiffableTableView(items: ["Colors"])
      @UIBinding var selectedCategories: Set<String> = ["Colors", "Weather"]
      let token = tableView.bind(selection: $selectedCategories, dataSource: dataSource)

      token.cancel()
      // NB: Animated, so that the table keeps the selection it has.
      apply(["Colors", "Weather"], to: dataSource, isAnimated: true)
      await waitUntilMainRunLoopIsIdle()

      #expect(tableView.selectedRowIndexes == [0])
    }

    @Test("a table whose bound set still waits for a row goes away once nothing else holds it")
    func tableWaitingForTheRowsOfASetGoesAway() async {
      var tableView: NSTableView? = makeTableView(dataSource: RowCount(1))
      @UIBinding var selectedCategories: Set<String> = ["Colors", "Weather"]
      tableView?.bind(
        selection: $selectedCategories,
        row: { category in category == "Colors" ? 0 : nil },
        itemIdentifier: { _ in "Colors" }
      )
      weak let releasedTableView = tableView

      tableView = nil
      await waitUntilMainRunLoopIsIdle()

      #expect(releasedTableView == nil)
    }

    // MARK: - Expansion

    @Test("an outline view's expanded items stay in step with their binding")
    func expandedItemsStayInStep() async {
      let tree = Tree.nestedFruitsAndVegetables
      let outlineView = makeOutlineView(dataSource: tree)
      @UIBinding var expandedItems: Set<String> = ["Fruits", "Citrus"]
      bindExpandedItems($expandedItems, of: outlineView)
      // NB: Citrus only has a row once Fruits is expanded.
      #expect(outlineView.isItemExpanded(tree.node(named: "Fruits")))
      #expect(outlineView.isItemExpanded(tree.node(named: "Citrus")))
      #expect(!outlineView.isItemExpanded(tree.node(named: "Vegetables")))

      expandedItems = ["Citrus", "Vegetables"]
      await Task.yield()
      #expect(!outlineView.isItemExpanded(tree.node(named: "Fruits")))
      #expect(outlineView.isItemExpanded(tree.node(named: "Vegetables")))

      // NB: What the outline does when the user clicks a disclosure triangle.
      outlineView.expandItem(tree.node(named: "Fruits"))
      #expect(expandedItems == ["Fruits", "Citrus", "Vegetables"])

      outlineView.collapseItem(tree.node(named: "Vegetables"))
      #expect(expandedItems == ["Fruits", "Citrus"])
    }

    @Test("unbinding an outline view's expanded items stops writing to the binding")
    func unbindingTheExpandedItemsStopsWriting() {
      let tree = Tree.nestedFruitsAndVegetables
      let outlineView = makeOutlineView(dataSource: tree)
      @UIBinding var expandedItems: Set<String> = []
      bindExpandedItems($expandedItems, of: outlineView)

      outlineView.unbindExpandedItems()
      outlineView.expandItem(tree.node(named: "Fruits"))

      #expect(expandedItems.isEmpty)
    }

    // MARK: - Helpers

    private func bindExpandedItems(_ expandedItems: UIBinding<Set<String>>, of outlineView: NSOutlineView) {
      outlineView.bind(
        expandedItems: expandedItems,
        itemIdentifier: { [weak outlineView] row in
          (outlineView?.item(atRow: row) as? Node)?.name
        }
      )
    }

    private func bindSelection(
      _ selection: UIBinding<String?>, of outlineView: NSOutlineView, in tree: Tree
    ) {
      outlineView.bind(
        selection: selection,
        row: { [weak outlineView] name in outlineView?.row(forItem: tree.node(named: name)) },
        itemIdentifier: { [weak outlineView] row in
          (outlineView?.item(atRow: row) as? Node)?.name
        }
      )
    }

    private func bindSelection(
      _ selection: UIBinding<Set<String>>, of outlineView: NSOutlineView, in tree: Tree
    ) {
      outlineView.bind(
        selection: selection,
        row: { [weak outlineView] name in outlineView?.row(forItem: tree.node(named: name)) },
        itemIdentifier: { [weak outlineView] row in
          (outlineView?.item(atRow: row) as? Node)?.name
        }
      )
    }

    /// A table that allows several selected rows, with a diffable data source that has `items`.
    private func makeDiffableTableView(
      items: [String]
    ) -> (NSTableView, NSTableViewDiffableDataSource<Int, String>) {
      let tableView = NSTableView()
      tableView.allowsMultipleSelection = true
      tableView.addTableColumn(NSTableColumn(identifier: NSUserInterfaceItemIdentifier("Column")))
      let dataSource = NSTableViewDiffableDataSource<Int, String>(tableView: tableView) {
        _, _, _, _ in NSView()
      }
      retain(dataSource, by: tableView)
      apply(items, to: dataSource)
      return (tableView, dataSource)
    }

    private func apply(
      _ items: [String],
      to dataSource: NSTableViewDiffableDataSource<Int, String>,
      isAnimated: Bool = false
    ) {
      var snapshot = NSDiffableDataSourceSnapshot<Int, String>()
      snapshot.appendSections([0])
      snapshot.appendItems(items)
      dataSource.apply(snapshot, animatingDifferences: isAnimated)
    }

    private func makeTableView(dataSource: some NSTableViewDataSource) -> NSTableView {
      let tableView = NSTableView()
      tableView.addTableColumn(NSTableColumn(identifier: NSUserInterfaceItemIdentifier("Column")))
      tableView.dataSource = dataSource
      retain(dataSource, by: tableView)
      tableView.reloadData()
      return tableView
    }

    private func makeOutlineView(dataSource: some NSOutlineViewDataSource) -> NSOutlineView {
      let outlineView = NSOutlineView()
      let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("Column"))
      outlineView.addTableColumn(column)
      outlineView.outlineTableColumn = column
      outlineView.dataSource = dataSource
      retain(dataSource, by: outlineView)
      outlineView.reloadData()
      return outlineView
    }

    /// A table only holds its data source weakly, and a test may stop using its data source long
    /// before the table is done with it.
    private func retain(_ dataSource: AnyObject, by tableView: NSTableView) {
      objc_setAssociatedObject(
        tableView, Self.dataSourceKey, dataSource, .OBJC_ASSOCIATION_RETAIN_NONATOMIC
      )
    }

    private static let dataSourceKey = malloc(1)!

    /// A table's rows, with nothing in them.
    private final class RowCount: NSObject, NSTableViewDataSource {
      var count: Int

      init(_ count: Int) {
        self.count = count
      }

      func numberOfRows(in tableView: NSTableView) -> Int {
        count
      }
    }

    private final class Node: NSObject {
      let name: String
      let children: [Node]

      init(_ name: String, children: [Node] = []) {
        self.name = name
        self.children = children
      }
    }

    /// An outline's items.
    private final class Tree: NSObject, NSOutlineViewDataSource {
      let roots: [Node]

      init(_ roots: [Node]) {
        self.roots = roots
      }

      /// Fruits, with Apple and Pear inside, then Vegetables, with Carrot inside.
      static var fruitsAndVegetables: Tree {
        Tree([
          Node("Fruits", children: [Node("Apple"), Node("Pear")]),
          Node("Vegetables", children: [Node("Carrot")]),
        ])
      }

      /// Fruits, with Apple and Citrus inside and Lemon inside Citrus, then Vegetables, with Carrot
      /// inside.
      static var nestedFruitsAndVegetables: Tree {
        Tree([
          Node("Fruits", children: [Node("Apple"), Node("Citrus", children: [Node("Lemon")])]),
          Node("Vegetables", children: [Node("Carrot")]),
        ])
      }

      func node(named name: String) -> Node? {
        var pending = roots
        while let node = pending.popLast() {
          if node.name == name { return node }
          pending += node.children
        }
        return nil
      }

      func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
        (item as? Node)?.children.count ?? roots.count
      }

      func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
        (item as? Node)?.children[index] ?? roots[index]
      }

      func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {
        !((item as? Node)?.children.isEmpty ?? true)
      }
    }
  }
#endif

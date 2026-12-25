#if canImport(AppKit) && !targetEnvironment(macCatalyst)
  import AppKit
  import AppKitNavigation
  import XCTest

  /// A table changes its selection as soon as the mouse goes down, and again while it is dragged,
  /// but only reports the change once the button is released. The run loop keeps turning in between,
  /// and a selection binding must not take the unreported selection for one that a reload dropped.
  // NB: These set up what a binding sees in the middle of a click rather than click: a table in a
  //     test process ignores mouse events, since the app is not running. Checked with real clicks
  //     and drags in an app on macOS 26.6 and 27.2 when this was written.
  final class TableSelectionTrackingTests: XCTestCase {
    /// AppKit tracks the mouse in this mode on every release, through gesture recognizers too.
    @MainActor
    func testSelectionIsLeftAloneWhileTheRunLoopTracksEvents() {
      let list = CategoryList()
      @UIBinding var selectedCategories: Set<String> = ["Colors"]
      list.tableView.bind(selection: $selectedCategories, dataSource: list.dataSource)

      list.reload()
      turnRunLoop(in: .eventTracking)
      XCTAssertEqual(list.tableView.selectedRowIndexes, [])

      turnRunLoop(in: .default)
      XCTAssertEqual(list.tableView.selectedRowIndexes, [0])
      XCTAssertEqual(selectedCategories, ["Colors"])
    }

    @MainActor
    func testSelectionIsLeftAloneWhileAGestureOfTheTableIsInProgress() {
      let list = CategoryList()
      let gestureRecognizer = InProgressGestureRecognizer()
      list.tableView.addGestureRecognizer(gestureRecognizer)
      @UIBinding var selectedCategories: Set<String> = ["Colors"]
      list.tableView.bind(selection: $selectedCategories, dataSource: list.dataSource)

      list.reload()
      turnRunLoop(in: .default)
      XCTAssertEqual(list.tableView.selectedRowIndexes, [])

      gestureRecognizer.isInProgress = false
      turnRunLoop(in: .default)
      XCTAssertEqual(list.tableView.selectedRowIndexes, [0])
      XCTAssertEqual(selectedCategories, ["Colors"])
    }

    /// A reload never leaves other rows selected than before, only none.
    @MainActor
    func testRowsTheTableHasNotReportedYetStaySelected() {
      let list = CategoryList()
      @UIBinding var selectedCategory: String? = "Colors"
      list.tableView.bind(selection: $selectedCategory, dataSource: list.dataSource)

      list.tableView.unreportedRowIndexes = [2]
      turnRunLoop(in: .default)

      XCTAssertEqual(list.tableView.selectedRowIndexes, [2])
      XCTAssertEqual(selectedCategory, "Colors")
    }

    /// A list that refreshes in the background has the binding look its rows up again.
    @MainActor
    func testRowsBeingSelectedStaySelectedWhenTheBindingLooksItsRowsUpAgain() {
      let list = CategoryList()
      @UIBinding var refreshCount = 0
      @UIBinding var selectedCategories: Set<String> = ["Colors"]
      list.tableView.bind(
        selection: $selectedCategories,
        row: { [dataSource = list.dataSource] category in
          _ = refreshCount
          return dataSource.row(forItemIdentifier: category)
        },
        itemIdentifier: list.dataSource.itemIdentifier(forRow:)
      )

      list.tableView.unreportedRowIndexes = [1, 2]
      refreshCount += 1
      turnRunLoop(in: .eventTracking)
      XCTAssertEqual(list.tableView.selectedRowIndexes, [1, 2])

      // NB: What the table does once the button is released.
      list.tableView.selectRowIndexes([1, 2], byExtendingSelection: false)
      turnRunLoop(in: .default)
      XCTAssertEqual(list.tableView.selectedRowIndexes, [1, 2])
      XCTAssertEqual(selectedCategories, ["Shapes", "Weather"])
    }

    /// Dragging a slider, say, tracks events too, and may well be what moves the selection.
    @MainActor
    func testTableFollowsTheBindingWhileSomethingElseTracksEvents() {
      let list = CategoryList()
      @UIBinding var selectedCategory: String? = "Colors"
      list.tableView.bind(selection: $selectedCategory, dataSource: list.dataSource)

      selectedCategory = "Weather"
      turnRunLoop(in: .eventTracking)

      XCTAssertEqual(list.tableView.selectedRowIndexes, [2])
    }

    /// Runs the main run loop in `mode` for long enough that it is about to wait several times.
    @MainActor
    private func turnRunLoop(in mode: RunLoop.Mode) {
      // NB: A run loop without anything to wait for in a mode returns right away.
      let timer = Timer(timeInterval: 0.01, repeats: true) { _ in }
      RunLoop.main.add(timer, forMode: mode)
      defer { timer.invalidate() }
      let deadline = Date(timeIntervalSinceNow: 0.1)
      while Date() < deadline {
        RunLoop.main.run(mode: mode, before: deadline)
      }
    }
  }

  /// A table of three categories with a diffable data source.
  @MainActor
  private final class CategoryList {
    let tableView = PartlyReportingTableView()
    let dataSource: NSTableViewDiffableDataSource<Int, String>

    init() {
      _ = NSApplication.shared
      tableView.allowsMultipleSelection = true
      tableView.addTableColumn(NSTableColumn(identifier: NSUserInterfaceItemIdentifier("Category")))
      dataSource = NSTableViewDiffableDataSource(tableView: tableView) { _, _, _, _ in NSView() }
      reload()
    }

    /// Applies the same items without animating, which drops the table's selection without a word.
    func reload() {
      var snapshot = NSDiffableDataSourceSnapshot<Int, String>()
      snapshot.appendSections([0])
      snapshot.appendItems(["Colors", "Shapes", "Weather"])
      dataSource.apply(snapshot, animatingDifferences: false)
    }
  }

  /// A table that can have rows selected which it has not told anyone about.
  private final class PartlyReportingTableView: NSTableView, @unchecked Sendable {
    var unreportedRowIndexes: IndexSet?

    override var selectedRowIndexes: IndexSet {
      unreportedRowIndexes ?? super.selectedRowIndexes
    }

    override func selectRowIndexes(_ indexes: IndexSet, byExtendingSelection extend: Bool) {
      unreportedRowIndexes = nil
      super.selectRowIndexes(indexes, byExtendingSelection: extend)
    }
  }

  private final class InProgressGestureRecognizer: NSGestureRecognizer {
    var isInProgress = true

    override var state: NSGestureRecognizer.State {
      get { isInProgress ? .changed : .possible }
      set {}
    }
  }
#endif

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
    func testSelectionIsLeftAloneWhileTheMouseIsDownInTheTable() throws {
      let list = CategoryList()
      @UIBinding var selectedCategories: Set<String> = ["Colors"]
      list.tableView.bind(selection: $selectedCategories, dataSource: list.dataSource)

      try pressMouse(in: list.window, at: list.pointInTheTable)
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
    func testRowsBeingSelectedStaySelectedWhenTheBindingLooksItsRowsUpAgain() throws {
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

      try pressMouse(in: list.window, at: list.pointInTheTable)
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
    func testTableFollowsTheBindingWhileTheMouseIsDownElsewhere() throws {
      let list = CategoryList()
      @UIBinding var selectedCategory: String? = "Colors"
      list.tableView.bind(selection: $selectedCategory, dataSource: list.dataSource)
      try pressMouse(in: list.window, at: list.pointNextToTheTable)

      selectedCategory = "Weather"
      turnRunLoop(in: .eventTracking)
      XCTAssertEqual(list.tableView.selectedRowIndexes, [2])

      // NB: The slider changes the list too, which drops the table's selection.
      selectedCategory = "Shapes"
      list.reload()
      turnRunLoop(in: .eventTracking)
      XCTAssertEqual(list.tableView.selectedRowIndexes, [1])
    }

    /// An animated snapshot moves the selected rows along without reporting anything.
    @MainActor
    func testTableFollowsTheBindingAfterItsRowsHaveMoved() throws {
      let list = CategoryList()
      @UIBinding var selectedCategory: String? = "Colors"
      list.tableView.bind(selection: $selectedCategory, dataSource: list.dataSource)
      list.show(["Airports", "Colors", "Shapes", "Weather"], isAnimated: true)
      turnRunLoop(in: .default)
      XCTAssertEqual(list.tableView.selectedRowIndexes, [1])
      try pressMouse(in: list.window, at: list.pointNextToTheTable)

      selectedCategory = "Weather"
      turnRunLoop(in: .eventTracking)

      XCTAssertEqual(list.tableView.selectedRowIndexes, [3])
    }

    /// The row the user presses is where the selected row used to be.
    @MainActor
    func testPressedRowStaysSelectedAfterTheRowsHaveMoved() throws {
      let list = CategoryList()
      @UIBinding var refreshCount = 0
      @UIBinding var selectedCategory: String? = "Colors"
      list.tableView.bind(
        selection: $selectedCategory,
        row: { [dataSource = list.dataSource] category in
          _ = refreshCount
          return dataSource.row(forItemIdentifier: category)
        },
        itemIdentifier: list.dataSource.itemIdentifier(forRow:)
      )
      list.show(["Airports", "Colors", "Shapes", "Weather"], isAnimated: true)
      turnRunLoop(in: .default)

      try pressMouse(in: list.window, at: list.pointInTheTable)
      list.tableView.unreportedRowIndexes = [0]
      refreshCount += 1
      turnRunLoop(in: .eventTracking)

      XCTAssertEqual(list.tableView.selectedRowIndexes, [0])
    }

    /// Makes a press of the mouse button the application's current event, which it is while the
    /// mouse is tracked.
    @MainActor
    private func pressMouse(in window: NSWindow, at location: NSPoint) throws {
      // NB: An event for a window that was made this very turn comes out somewhere else.
      turnRunLoop(in: .default)
      let mouseDown = try XCTUnwrap(
        NSEvent.mouseEvent(
          with: .leftMouseDown,
          location: location,
          modifierFlags: [],
          timestamp: ProcessInfo.processInfo.systemUptime,
          windowNumber: window.windowNumber,
          context: nil,
          eventNumber: 0,
          clickCount: 1,
          pressure: 1
        )
      )
      NSApplication.shared.postEvent(mouseDown, atStart: true)
      let dequeuedEvent = NSApplication.shared.nextEvent(
        matching: .leftMouseDown, until: .distantPast, inMode: .default, dequeue: true
      )
      XCTAssertNotNil(dequeuedEvent)
      XCTAssertEqual(NSApplication.shared.currentEvent?.type, .leftMouseDown)
      XCTAssert(NSApplication.shared.currentEvent?.window === window)
      XCTAssertEqual(NSApplication.shared.currentEvent?.locationInWindow, location)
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

  /// A table of three categories with a diffable data source, in the left half of a window that is
  /// never shown.
  @MainActor
  private final class CategoryList {
    let window: NSWindow
    let tableView = PartlyReportingTableView()
    let dataSource: NSTableViewDiffableDataSource<Int, String>
    let pointNextToTheTable = NSPoint(x: 180, y: 80)

    var pointInTheTable: NSPoint {
      let rowRect = tableView.rect(ofRow: 0)
      return tableView.convert(NSPoint(x: 20, y: rowRect.midY), to: nil)
    }

    init() {
      _ = NSApplication.shared
      window = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 240, height: 160),
        styleMask: [.titled],
        backing: .buffered,
        defer: false
      )
      window.isReleasedWhenClosed = false
      let scrollView = NSScrollView(frame: NSRect(x: 0, y: 0, width: 120, height: 160))
      scrollView.documentView = tableView
      window.contentView?.addSubview(scrollView)
      tableView.allowsMultipleSelection = true
      tableView.addTableColumn(NSTableColumn(identifier: NSUserInterfaceItemIdentifier("Category")))
      dataSource = NSTableViewDiffableDataSource(tableView: tableView) { _, _, _, _ in NSView() }
      reload()
    }

    /// Applies the same items without animating, which drops the table's selection without a word.
    func reload() {
      show(["Colors", "Shapes", "Weather"], isAnimated: false)
    }

    func show(_ categories: [String], isAnimated: Bool) {
      var snapshot = NSDiffableDataSourceSnapshot<Int, String>()
      snapshot.appendSections([0])
      snapshot.appendItems(categories)
      dataSource.apply(snapshot, animatingDifferences: isAnimated)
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

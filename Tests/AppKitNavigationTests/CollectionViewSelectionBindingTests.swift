#if canImport(AppKit) && !targetEnvironment(macCatalyst)
  #if compiler(<6.4)
    // NB: Swift 6.2 treats the delegate's conformance below as public, and a public conformance
    //     needs a public import.
    public import AppKit
  #else
    import AppKit
  #endif
  import AppKitNavigation
  import Testing

  /// A collection view's selected items stay in step with a binding: the collection view follows
  /// the bound identifiers, and writes back what the user, or the app, changes.
  @MainActor
  @Suite struct CollectionViewSelectionBindingTests {
    @Test("a collection view's selected items stay in step with a set")
    func selectedItemsStayInStep() async {
      let (collectionView, dataSource) = makeCollectionView(symbols: ["star", "heart", "bolt"])
      @UIBinding var selectedSymbols: Set<String> = ["heart"]
      collectionView.bind(selection: $selectedSymbols, dataSource: dataSource)
      #expect(collectionView.selectionIndexPaths == [IndexPath(item: 1, section: 0)])

      selectedSymbols = ["star", "bolt"]
      await Task.yield()
      #expect(
        collectionView.selectionIndexPaths
          == [IndexPath(item: 0, section: 0), IndexPath(item: 2, section: 0)]
      )

      // NB: What the collection view does when the user chooses Select All.
      collectionView.selectAll(nil)
      #expect(selectedSymbols == ["star", "heart", "bolt"])

      collectionView.deselectAll(nil)
      #expect(selectedSymbols.isEmpty)
    }

    @Test("a collection view's one selected item stays in step with an optional")
    func selectedItemStaysInStep() async {
      let (collectionView, dataSource) = makeCollectionView(symbols: ["star", "heart"])
      collectionView.allowsMultipleSelection = false
      @UIBinding var selectedSymbol: String? = "heart"
      collectionView.bind(selection: $selectedSymbol, dataSource: dataSource)
      #expect(collectionView.selectionIndexPaths == [IndexPath(item: 1, section: 0)])

      selectedSymbol = nil
      await Task.yield()
      #expect(collectionView.selectionIndexPaths.isEmpty)

      collectionView.selectionIndexPaths = [IndexPath(item: 0, section: 0)]
      #expect(selectedSymbol == "star")
    }

    @Test("an identifier without an item selects nothing and stays in the binding")
    func identifierWithoutAnItemStaysInTheBinding() async {
      let (collectionView, dataSource) = makeCollectionView(symbols: ["star"])
      @UIBinding var selectedSymbols: Set<String> = ["star", "moon"]
      collectionView.bind(selection: $selectedSymbols, dataSource: dataSource)

      #expect(collectionView.selectionIndexPaths == [IndexPath(item: 0, section: 0)])
      #expect(selectedSymbols == ["star", "moon"])
    }

    /// A collection view reports neither through key-value observation nor to its delegate that
    /// a data source update took selected items away.
    @Test("a selected item that a data source update takes away stays in the binding")
    func removedItemStaysInTheBinding() {
      let (collectionView, dataSource) = makeCollectionView(symbols: ["star", "heart"])
      @UIBinding var selectedSymbols: Set<String> = ["star", "heart"]
      collectionView.bind(selection: $selectedSymbols, dataSource: dataSource)

      var snapshot = dataSource.snapshot()
      snapshot.deleteItems(["heart"])
      dataSource.apply(snapshot, animatingDifferences: false)

      #expect(selectedSymbols == ["star", "heart"])
    }

    /// An update without animation reloads the collection view, which drops its selection without
    /// a word; the binding selects the items that are still there again as they come on screen.
    @Test("a selected item that an update takes away stays in the binding when the selection changes")
    func removedItemSurvivesASelectionChange() {
      let (collectionView, dataSource) = makeCollectionView(symbols: ["star", "heart", "bolt"])
      let window = putOnScreen(collectionView)
      @UIBinding var selectedSymbols: Set<String> = ["star", "heart"]
      collectionView.bind(selection: $selectedSymbols, dataSource: dataSource)
      var snapshot = dataSource.snapshot()
      snapshot.deleteItems(["heart"])
      dataSource.apply(snapshot, animatingDifferences: false)
      collectionView.layoutSubtreeIfNeeded()

      // NB: What the collection view does when the user Command-clicks another item.
      collectionView.selectionIndexPaths.insert(IndexPath(item: 1, section: 0))
      #expect(selectedSymbols == ["star", "heart", "bolt"])

      collectionView.deselectAll(nil)
      #expect(selectedSymbols == ["heart"])
      withExtendedLifetime(window) {}
    }

    @Test("a selected item off screen stays in the binding when a reload is followed by a change")
    func offScreenItemSurvivesAReloadAndASelectionChange() {
      let symbols = (0..<200).map { "symbol \($0)" }
      let (collectionView, dataSource) = makeCollectionView(symbols: symbols)
      let window = putOnScreen(collectionView)
      @UIBinding var selectedSymbols: Set<String> = ["symbol 0", "symbol 190"]
      collectionView.bind(selection: $selectedSymbols, dataSource: dataSource)
      #expect(
        !collectionView.indexPathsForVisibleItems().contains(IndexPath(item: 190, section: 0))
      )
      var snapshot = dataSource.snapshot()
      snapshot.deleteItems(["symbol 100"])
      dataSource.apply(snapshot, animatingDifferences: false)
      collectionView.layoutSubtreeIfNeeded()

      collectionView.selectionIndexPaths.insert(IndexPath(item: 1, section: 0))

      #expect(selectedSymbols == ["symbol 0", "symbol 1", "symbol 190"])
      #expect(collectionView.selectionIndexPaths.contains(IndexPath(item: 189, section: 0)))
      withExtendedLifetime(window) {}
    }

    @Test("the app's delegate keeps getting its messages, including one set after binding")
    func appDelegateKeepsGettingItsMessages() {
      let (collectionView, dataSource) = makeCollectionView(symbols: ["star", "heart"])
      let firstDelegate = SelectionRecordingDelegate()
      collectionView.delegate = firstDelegate
      @UIBinding var selectedSymbols: Set<String> = []
      collectionView.bind(selection: $selectedSymbols, dataSource: dataSource)

      collectionView.selectAll(nil)
      #expect(firstDelegate.selectionCount == 1)
      #expect(selectedSymbols == ["star", "heart"])

      let secondDelegate = SelectionRecordingDelegate()
      collectionView.delegate = secondDelegate
      collectionView.deselectAll(nil)
      #expect(secondDelegate.selectionCount == 1)
      #expect(selectedSymbols.isEmpty)

      collectionView.unbindSelection()
      #expect(collectionView.delegate === secondDelegate)
    }

    /// A token cancelled off the main thread takes its proxy away once the main thread gets to it,
    /// which may be after the collection view is bound again.
    @Test("binding again before an off-main-thread cancellation ends keeps the app's delegate")
    func bindingAgainBeforeAnOffMainThreadCancellationEndsKeepsTheAppDelegate() async {
      let (collectionView, dataSource) = makeCollectionView(symbols: ["star", "heart"])
      let appDelegate = SelectionRecordingDelegate()
      collectionView.delegate = appDelegate
      @UIBinding var firstSelection: Set<String> = []
      let firstToken = collectionView.bind(selection: $firstSelection, dataSource: dataSource)

      cancelOnAnotherThread(firstToken)
      @UIBinding var secondSelection: Set<String> = []
      collectionView.bind(selection: $secondSelection, dataSource: dataSource)
      await runMainQueue()
      collectionView.selectAll(nil)

      #expect(appDelegate.selectionCount == 1)
      #expect(secondSelection == ["star", "heart"])
      #expect(firstSelection.isEmpty)

      collectionView.unbindSelection()
      #expect(collectionView.delegate === appDelegate)
    }

    @Test("a selected item made again by a reload still shows as selected")
    func reloadedItemStillShowsAsSelected() throws {
      let (collectionView, dataSource) = makeCollectionView(symbols: ["star", "heart"])
      let window = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 300, height: 200),
        styleMask: [.titled],
        backing: .buffered,
        defer: false
      )
      let scrollView = NSScrollView(frame: NSRect(x: 0, y: 0, width: 300, height: 200))
      scrollView.documentView = collectionView
      window.contentView = scrollView
      collectionView.layoutSubtreeIfNeeded()
      @UIBinding var selectedSymbols: Set<String> = ["heart"]
      collectionView.bind(selection: $selectedSymbols, dataSource: dataSource)

      var snapshot = dataSource.snapshot()
      snapshot.reloadItems(["heart"])
      dataSource.apply(snapshot, animatingDifferences: false)
      collectionView.layoutSubtreeIfNeeded()

      let item = try #require(collectionView.item(at: IndexPath(item: 1, section: 0)))
      #expect(item.isSelected)
      #expect(collectionView.selectionIndexPaths == [IndexPath(item: 1, section: 0)])
      #expect(selectedSymbols == ["heart"])
      withExtendedLifetime(window) {}
    }

    @Test("unbinding a collection view stops writing its selection to the binding")
    func unbindingStopsWritingTheSelection() {
      let (collectionView, dataSource) = makeCollectionView(symbols: ["star", "heart"])
      @UIBinding var selectedSymbols: Set<String> = []
      collectionView.bind(selection: $selectedSymbols, dataSource: dataSource)

      collectionView.unbindSelection()
      collectionView.selectAll(nil)

      #expect(selectedSymbols.isEmpty)
    }

    private func makeCollectionView(
      symbols: [String]
    ) -> (NSCollectionView, NSCollectionViewDiffableDataSource<Int, String>) {
      let collectionView = NSCollectionView(frame: NSRect(x: 0, y: 0, width: 300, height: 200))
      let layout = NSCollectionViewFlowLayout()
      layout.itemSize = NSSize(width: 40, height: 40)
      collectionView.collectionViewLayout = layout
      collectionView.isSelectable = true
      collectionView.allowsMultipleSelection = true
      collectionView.register(SymbolItem.self, forItemWithIdentifier: SymbolItem.identifier)
      let dataSource = NSCollectionViewDiffableDataSource<Int, String>(
        collectionView: collectionView
      ) { collectionView, indexPath, _ in
        collectionView.makeItem(withIdentifier: SymbolItem.identifier, for: indexPath)
      }
      var snapshot = NSDiffableDataSourceSnapshot<Int, String>()
      snapshot.appendSections([0])
      snapshot.appendItems(symbols, toSection: 0)
      dataSource.apply(snapshot, animatingDifferences: false)
      return (collectionView, dataSource)
    }

    /// Puts the collection view in a scroll view in a window, so that it lays out and shows items.
    private func putOnScreen(_ collectionView: NSCollectionView) -> NSWindow {
      let window = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 300, height: 200),
        styleMask: [.titled],
        backing: .buffered,
        defer: false
      )
      let scrollView = NSScrollView(frame: NSRect(x: 0, y: 0, width: 300, height: 200))
      scrollView.documentView = collectionView
      window.contentView = scrollView
      collectionView.layoutSubtreeIfNeeded()
      return window
    }
  }

  private final class SelectionRecordingDelegate: NSObject, NSCollectionViewDelegate {
    private(set) var selectionCount = 0

    func collectionView(
      _ collectionView: NSCollectionView, didSelectItemsAt indexPaths: Set<IndexPath>
    ) {
      selectionCount += 1
    }

    func collectionView(
      _ collectionView: NSCollectionView, didDeselectItemsAt indexPaths: Set<IndexPath>
    ) {
      selectionCount += 1
    }
  }

  private final class SymbolItem: NSCollectionViewItem {
    static let identifier = NSUserInterfaceItemIdentifier("SymbolItem")

    override func loadView() {
      view = NSView()
    }
  }
#endif

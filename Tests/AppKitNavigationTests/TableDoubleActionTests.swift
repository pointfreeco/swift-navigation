#if canImport(AppKit) && !targetEnvironment(macCatalyst)
  // NB: Imported publicly because Swift 6.2 rejects the 'NSApplicationDelegate' conformance below
  //     as public otherwise, even on a private class. Later compilers accept either import.
  public import AppKit
  import AppKitNavigation
  import Testing

  /// Double-clicking a row runs the closures added for it, and the actions the app gave the table
  /// itself keep firing as if the library were not there.
  @MainActor
  @Suite struct TableDoubleActionTests {
    init() {
      // NB: 'sendAction(_:to:)' routes through 'NSApplication', which silently does nothing when
      //     no application object exists yet.
      _ = NSApplication.shared
    }

    // MARK: - Closures

    @Test("double-clicking a row runs the closure with that row")
    func doubleClickingARowPassesTheRow() {
      let tableView = ClickSimulatingTableView()
      var doubleClickedRows: [Int] = []
      tableView.addDoubleAction { row in doubleClickedRows.append(row) }

      tableView.simulateDoubleClick(onRow: 2)

      #expect(doubleClickedRows == [2])
    }

    @Test("double-clicking a row runs the closure with the row's item")
    func doubleClickingARowPassesTheItem() {
      let categories = ["Colors", "Shapes", "Weather"]
      let tableView = ClickSimulatingTableView()
      var doubleClickedCategories: [String] = []
      tableView.addDoubleAction(itemIdentifier: { row in categories[row] }) { category in
        doubleClickedCategories.append(category)
      }

      tableView.simulateDoubleClick(onRow: 1)

      #expect(doubleClickedCategories == ["Shapes"])
    }

    /// The app's own double action, or a closure added earlier, may well change the list.
    @Test("a closure gets the item that was double-clicked even if the row is gone by then")
    func closureGetsTheItemThatWasDoubleClicked() {
      var categories = ["Colors", "Shapes", "Weather"]
      let tableView = ClickSimulatingTableView()
      var doubleClickedCategories: [String] = []
      tableView.addDoubleAction { row in categories.remove(at: row) }
      tableView.addDoubleAction(itemIdentifier: { row in categories[row] }) { category in
        doubleClickedCategories.append(category)
      }

      tableView.simulateDoubleClick(onRow: 2)

      #expect(categories == ["Colors", "Shapes"])
      #expect(doubleClickedCategories == ["Weather"])
    }

    @Test("double-clicking a row without an item does not run the closure")
    func doubleClickingARowWithoutAnItemDoesNothing() {
      let tableView = ClickSimulatingTableView()
      var doubleClickedCategories: [String] = []
      tableView.addDoubleAction(itemIdentifier: { _ in String?.none }) { category in
        doubleClickedCategories.append(category)
      }

      tableView.simulateDoubleClick(onRow: 1)

      #expect(doubleClickedCategories.isEmpty)
    }

    @Test("clicking a row once does not run the closure")
    func clickingARowOnceDoesNothing() {
      let recipient = ActionRecipient()
      let tableView = makeTableView(recipient: recipient)
      var doubleClickedRows: [Int] = []
      tableView.addDoubleAction { row in doubleClickedRows.append(row) }

      tableView.simulateClick(onRow: 2)

      #expect(doubleClickedRows.isEmpty)
    }

    /// The table sends its double action for the header and for empty space too, without a clicked
    /// row.
    @Test("double-clicking the header or empty space only sends the app's double action")
    func doubleClickingOutsideTheRowsOnlySendsTheDoubleAction() {
      let recipient = ActionRecipient()
      let tableView = makeTableView(recipient: recipient)
      var doubleClickedRows: [Int] = []
      tableView.addDoubleAction { row in doubleClickedRows.append(row) }

      tableView.simulateDoubleClick(onRow: -1)

      #expect(doubleClickedRows.isEmpty)
      #expect(recipient.doubleActionCount == 1)
    }

    // MARK: - The app's own actions

    @Test("the app's double action fires once alongside several closures")
    func doubleActionKeepsFiringOnce() {
      let recipient = ActionRecipient()
      let tableView = makeTableView(recipient: recipient)
      tableView.addDoubleAction { _ in }
      tableView.addDoubleAction { _ in }

      tableView.simulateDoubleClick(onRow: 0)

      #expect(recipient.doubleActionCount == 1)
    }

    @Test("the app's action fires once per click after adding a closure for double clicks")
    func actionKeepsFiringOnce() {
      let recipient = ActionRecipient()
      let tableView = makeTableView(recipient: recipient)
      tableView.addDoubleAction { _ in }

      tableView.simulateClick(onRow: 0)

      #expect(recipient.actionCount == 1)
    }

    /// From macOS 27 on closure actions run through a control event, below that through the table's
    /// target-action pair. Taking the pair over for double clicks must not run them through both.
    @Test(
      "a click runs a closure action and the app's action once each",
      arguments: [false, true]
    )
    func closureActionKeepsRunningOnce(addsDoubleActionFirst: Bool) {
      let recipient = ActionRecipient()
      let tableView = makeTableView(recipient: recipient)
      var closureCallCount = 0
      if addsDoubleActionFirst {
        tableView.addDoubleAction { _ in }
      }
      tableView.addAction { _ in closureCallCount += 1 }
      if !addsDoubleActionFirst {
        tableView.addDoubleAction { _ in }
      }

      tableView.simulateClick(onRow: 0)

      #expect(closureCallCount == 1)
      #expect(recipient.actionCount == 1)
    }

    /// Without a target, the double action travels up the responder chain, which ends at the
    /// application's delegate.
    @Test("a responder-chain double action keeps firing alongside a closure")
    func responderChainDoubleActionKeepsFiring() {
      let recipient = ActionRecipient()
      let application = NSApplication.shared
      let previousDelegate = application.delegate
      application.delegate = recipient
      defer { application.delegate = previousDelegate }
      let tableView = ClickSimulatingTableView()
      tableView.doubleAction = #selector(ActionRecipient.receiveDoubleAction(_:))
      tableView.addDoubleAction { _ in }

      tableView.simulateDoubleClick(onRow: 0)

      #expect(recipient.doubleActionCount == 1)
    }

    /// A table's target is usually the view controller that owns the table.
    @Test("a table with a closure for double clicks does not keep its target alive")
    func targetIsNotRetained() {
      let tableView = ClickSimulatingTableView()
      weak var weakRecipient: ActionRecipient?
      autoreleasepool {
        let recipient = ActionRecipient()
        weakRecipient = recipient
        tableView.target = recipient
        tableView.doubleAction = #selector(ActionRecipient.receiveDoubleAction(_:))
        tableView.addDoubleAction { _ in }
      }

      withExtendedLifetime(tableView) {
        #expect(weakRecipient == nil)
      }
    }

    // MARK: - Removal

    @Test("removing a closure stops it and leaves the others")
    func removingAClosureStopsOnlyThatOne() {
      let tableView = ClickSimulatingTableView()
      var removedClosureRows: [Int] = []
      var remainingClosureRows: [Int] = []
      let id = tableView.addDoubleAction { row in removedClosureRows.append(row) }
      tableView.addDoubleAction { row in remainingClosureRows.append(row) }

      tableView.removeDoubleAction(for: id)
      tableView.simulateDoubleClick(onRow: 1)

      #expect(removedClosureRows.isEmpty)
      #expect(remainingClosureRows == [1])
    }

    @Test("removing every closure stops them and keeps the app's double action")
    func removingEveryClosureKeepsTheDoubleAction() {
      let recipient = ActionRecipient()
      let tableView = makeTableView(recipient: recipient)
      var doubleClickedRows: [Int] = []
      tableView.addDoubleAction { row in doubleClickedRows.append(row) }
      tableView.addDoubleAction { row in doubleClickedRows.append(row) }

      tableView.removeAllDoubleActions()
      tableView.simulateDoubleClick(onRow: 1)

      #expect(doubleClickedRows.isEmpty)
      #expect(recipient.doubleActionCount == 1)
    }

    // MARK: - Tables without a double action

    /// A table without a double action sends its action for both clicks, and reports the action
    /// when asked for its double action.
    @Test(
      "a table without a double action keeps sending its action for both clicks",
      arguments: [false, true]
    )
    func actionKeepsFiringForBothClicks(removesTheClosure: Bool) {
      let recipient = ActionRecipient()
      let tableView = ClickSimulatingTableView()
      tableView.target = recipient
      tableView.action = #selector(ActionRecipient.receiveAction(_:))
      let id = tableView.addDoubleAction { _ in }
      if removesTheClosure {
        tableView.removeDoubleAction(for: id)
      }

      tableView.simulateDoubleClick(onRow: 1)

      #expect(recipient.actionCount == 2)
    }

    @Test("a closure action keeps running for both clicks of a table without a double action")
    func closureActionKeepsRunningForBothClicks() {
      let tableView = ClickSimulatingTableView()
      var closureCallCount = 0
      tableView.addAction { _ in closureCallCount += 1 }
      tableView.addDoubleAction { _ in }

      tableView.simulateDoubleClick(onRow: 1)

      #expect(closureCallCount == 2)
    }

    // MARK: - Helpers

    private func makeTableView(recipient: ActionRecipient) -> ClickSimulatingTableView {
      let tableView = ClickSimulatingTableView()
      tableView.target = recipient
      tableView.action = #selector(ActionRecipient.receiveAction(_:))
      tableView.doubleAction = #selector(ActionRecipient.receiveDoubleAction(_:))
      return tableView
    }
  }

  private final class ActionRecipient: NSObject, NSApplicationDelegate {
    var actionCount = 0
    var doubleActionCount = 0

    @objc func receiveAction(_ sender: Any?) {
      actionCount += 1
    }

    @objc func receiveDoubleAction(_ sender: Any?) {
      doubleActionCount += 1
    }
  }

  /// A table that sends the actions AppKit sends for clicks, without any mouse events.
  ///
  /// Measured on macOS 26.6 and 27.2: the first click of a double click sends the action, and the
  /// second one the double action, or the action again if the table has no double action.
  private final class ClickSimulatingTableView: NSTableView, @unchecked Sendable {
    private var simulatedClickedRow = -1

    // NB: Only a real click sets the table's own value.
    override var clickedRow: Int { simulatedClickedRow }

    func simulateClick(onRow row: Int) {
      simulatedClickedRow = row
      sendAction(action, to: target)
    }

    func simulateDoubleClick(onRow row: Int) {
      simulateClick(onRow: row)
      sendAction(doubleAction ?? action, to: target)
    }
  }
#endif

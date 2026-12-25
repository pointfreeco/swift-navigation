#if canImport(AppKit) && !targetEnvironment(macCatalyst)
  import AppKitNavigation
  import XCTest

  final class TargetActionTests: XCTestCase {
    override func setUp() {
      super.setUp()
      // NB: 'performClick' routes through 'NSApplication.sendAction(_:to:from:)', which silently
      //     does nothing when no application object exists yet. XCTest runs 'setUp' on the main
      //     thread, so assuming main-actor isolation here is sound.
      MainActor.assumeIsolated {
        _ = NSApplication.shared
      }
    }

    private final class ActionRecipient: NSObject {
      nonisolated(unsafe) var callCount = 0

      @objc func recordAction(_ sender: Any?) {
        callCount += 1
      }
    }

    /// Whichever mechanism the proxy picks, a target-action pair installed *before* the first
    /// closure action has to keep firing, and exactly once.
    @MainActor
    func testExistingTargetActionKeepsFiringAlongsideClosureActions() {
      let recipient = ActionRecipient()
      let button = NSButton()
      button.target = recipient
      button.action = #selector(ActionRecipient.recordAction(_:))

      var closureCallCount = 0
      button.addAction { _ in closureCallCount += 1 }

      button.performClick(nil)

      XCTAssertEqual(recipient.callCount, 1)
      XCTAssertEqual(closureCallCount, 1)
    }

    @MainActor
    func testClosureActionFiresWithoutAnyTargetAction() {
      let button = NSButton()

      var closureCallCount = 0
      button.addAction { _ in closureCallCount += 1 }

      button.performClick(nil)
      button.performClick(nil)

      XCTAssertEqual(closureCallCount, 2)
    }

    @MainActor
    func testRemoveActionStopsTheClosure() {
      let button = NSButton()

      var closureCallCount = 0
      let id = button.addAction { _ in closureCallCount += 1 }
      button.removeAction(for: id)

      button.performClick(nil)

      XCTAssertEqual(closureCallCount, 0)
    }

    /// From macOS 27 on, AppKit delivers `primaryActionTriggered` to additional targets, so the
    /// proxy no longer has to seize the control's own pair. Below that it does, because only
    /// tracking events are sent and those do not stand for "the action fired".
    @MainActor
    func testProxyOnlySeizesTargetActionBelowMacOS27() {
      let recipient = ActionRecipient()
      let button = NSButton()
      button.target = recipient
      button.action = #selector(ActionRecipient.recordAction(_:))

      button.addAction { _ in }

      if #available(macOS 27, *) {
        XCTAssertIdentical(button.target as AnyObject?, recipient)
        XCTAssertEqual(button.action, #selector(ActionRecipient.recordAction(_:)))
      } else {
        XCTAssertNotIdentical(button.target as AnyObject?, recipient)
      }
    }

    /// A table sends its double action to the same target as its action, so a proxy that takes the
    /// target over has to pass the double action on as well.
    @MainActor
    func testTableViewDoubleActionKeepsFiringAlongsideClosureActions() {
      let recipient = ActionRecipient()
      let tableView = NSTableView()
      tableView.target = recipient
      tableView.doubleAction = #selector(ActionRecipient.recordAction(_:))

      tableView.addAction { _ in }

      // NB: What the table does for the second click of a double click.
      tableView.sendAction(tableView.doubleAction, to: tableView.target)

      XCTAssertEqual(recipient.callCount, 1)
    }

    /// A table without a double action reports its action as its double action, and sends it for
    /// the second click. The proxy must not take that for a double action of the app's.
    @MainActor
    func testTableViewWithoutADoubleActionKeepsSendingItsActionForTheSecondClick() {
      let recipient = ActionRecipient()
      let tableView = NSTableView()
      tableView.target = recipient
      tableView.action = #selector(ActionRecipient.recordAction(_:))
      var closureCallCount = 0

      tableView.addAction { _ in closureCallCount += 1 }
      tableView.sendAction(tableView.doubleAction, to: tableView.target)

      XCTAssertEqual(recipient.callCount, 1)
      XCTAssertEqual(closureCallCount, 1)
    }

    /// Set explicitly, the double action does not follow the action when the proxy takes that over.
    @MainActor
    func testDoubleActionThatEqualsTheActionKeepsFiringAlongsideClosureActions() {
      let recipient = ActionRecipient()
      let tableView = NSTableView()
      tableView.target = recipient
      tableView.action = #selector(ActionRecipient.recordAction(_:))
      tableView.doubleAction = #selector(ActionRecipient.recordAction(_:))

      tableView.addAction { _ in }
      tableView.sendAction(tableView.doubleAction, to: tableView.target)

      XCTAssertEqual(recipient.callCount, 1)
    }

    @MainActor
    func testPathControlDoubleActionKeepsFiringAlongsideURLBinding() {
      let recipient = ActionRecipient()
      @UIBinding var url: URL? = URL(fileURLWithPath: "/Applications")
      let pathControl = NSPathControl()
      pathControl.target = recipient
      pathControl.doubleAction = #selector(ActionRecipient.recordAction(_:))

      pathControl.bind(url: $url)

      // NB: What the path control does for the second click of a double click.
      pathControl.sendAction(pathControl.doubleAction, to: pathControl.target)

      XCTAssertEqual(recipient.callCount, 1)
    }

    /// A text field reports every keystroke through the notification on every OS version; the
    /// control events only cover the action it sends on Return.
    @MainActor
    func testTextFieldWritesBackOnEveryEdit() {
      @UIBinding var text = ""
      let textField = NSTextField(text: $text)

      textField.stringValue = "h"
      NotificationCenter.default.post(
        name: NSControl.textDidChangeNotification, object: textField
      )
      XCTAssertEqual(text, "h")

      textField.stringValue = "hi"
      NotificationCenter.default.post(
        name: NSControl.textDidChangeNotification, object: textField
      )
      XCTAssertEqual(text, "hi")
    }
  }
#endif

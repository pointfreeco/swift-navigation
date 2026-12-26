#if canImport(AppKit) && !targetEnvironment(macCatalyst)
  import AppKit
  import AppKitNavigation
  import XCTest

  /// A window of its own shown through `window(isPresented:)` and `window(item:)`.
  final class StandaloneWindowTests: XCTestCase {
    private struct Item: Identifiable {
      let id: Int
      var title = ""
    }

    override func setUp() {
      super.setUp()
      MainActor.assumeIsolated {
        _ = NSApplication.shared
      }
    }

    // MARK: - Opening and closing

    @MainActor
    func testTheWindowIsOpenWhileTheBindingIsTrue() {
      let host = NSObject()
      let window = makeWindow()
      @UIBinding var isPresented = false
      var dismissCount = 0
      host.window(isPresented: $isPresented, onDismiss: { dismissCount += 1 }) { window }
      spinRunLoop(for: 0.1)
      XCTAssertFalse(window.isVisible, "The window opened before the binding asked for it")

      isPresented = true
      XCTAssertTrue(waitUntil { window.isVisible }, "The window never opened")
      XCTAssertNil(NSApplication.shared.modalWindow, "The window keeps input from the others")

      isPresented = false
      XCTAssertTrue(waitUntil { !window.isVisible }, "The window never closed")
      spinRunLoop(for: 0.2)
      XCTAssertEqual(dismissCount, 1, "'onDismiss' did not run exactly once")
    }

    @MainActor
    func testTheUserClosingTheWindowClearsTheBindingBeforeOnDismissRuns() {
      let host = NSObject()
      let window = makeWindow()
      @UIBinding var isPresented = true
      var stateAtDismiss: [(isPresented: Bool, isVisible: Bool)] = []
      host.window(
        isPresented: $isPresented,
        onDismiss: { stateAtDismiss.append((isPresented, window.isVisible)) }
      ) { window }
      XCTAssertTrue(waitUntil { window.isVisible }, "The window never opened")

      window.close()

      XCTAssertTrue(waitUntil { !stateAtDismiss.isEmpty }, "'onDismiss' never ran")
      spinRunLoop(for: 0.2)
      XCTAssertEqual(stateAtDismiss.count, 1, "'onDismiss' did not run exactly once")
      XCTAssertEqual(stateAtDismiss.first?.isPresented, false, "The binding was still 'true'")
      XCTAssertEqual(stateAtDismiss.first?.isVisible, false, "The window was still on screen")
    }

    @MainActor
    func testAWindowThatRefusesToCloseLeavesTheBindingAsItIs() {
      final class Delegate: NSObject, NSWindowDelegate {
        var askedCount = 0

        func windowShouldClose(_ sender: NSWindow) -> Bool {
          askedCount += 1
          return false
        }
      }
      let host = NSObject()
      let window = makeWindow()
      let delegate = Delegate()
      window.delegate = delegate
      @UIBinding var isPresented = true
      host.window(isPresented: $isPresented) { window }
      XCTAssertTrue(waitUntil { window.isVisible }, "The window never opened")

      window.performClose(nil)
      spinRunLoop(for: 0.2)

      XCTAssertEqual(delegate.askedCount, 1)
      XCTAssertTrue(isPresented, "A window that stayed open cleared its binding")
      XCTAssertTrue(window.isVisible)

      isPresented = false
      XCTAssertTrue(waitUntil { !window.isVisible }, "The binding could not close the window")
      XCTAssertEqual(delegate.askedCount, 1, "The delegate was asked about the binding's close")
    }

    @MainActor
    func testMinimizingTheWindowDoesNotEndIt() {
      let host = NSObject()
      let window = makeWindow()
      window.styleMask.insert(.miniaturizable)
      @UIBinding var isPresented = true
      var dismissCount = 0
      host.window(isPresented: $isPresented, onDismiss: { dismissCount += 1 }) { window }
      XCTAssertTrue(waitUntil { window.isVisible }, "The window never opened")

      window.miniaturize(nil)
      XCTAssertTrue(waitUntil { window.isMiniaturized }, "The window was never minimized")
      spinRunLoop(for: 0.3)
      XCTAssertTrue(isPresented, "Minimizing the window cleared its binding")
      XCTAssertEqual(dismissCount, 0)

      isPresented = false
      XCTAssertTrue(waitUntil { dismissCount == 1 }, "The minimized window never closed")
      XCTAssertFalse(window.isMiniaturized)
    }

    /// The app may take the window off screen itself, without closing it.
    @MainActor
    func testAWindowOrderedOutByTheAppStaysOpenUntilTheBindingClosesIt() {
      let host = NSObject()
      let window = makeWindow()
      @UIBinding var isPresented = true
      var dismissCount = 0
      host.window(isPresented: $isPresented, onDismiss: { dismissCount += 1 }) { window }
      XCTAssertTrue(waitUntil { window.isVisible }, "The window never opened")

      window.orderOut(nil)
      spinRunLoop(for: 0.2)
      XCTAssertTrue(isPresented, "Ordering the window out cleared its binding")

      isPresented = false
      XCTAssertTrue(waitUntil { dismissCount == 1 }, "The window that was ordered out never ended")

      isPresented = true
      XCTAssertTrue(waitUntil { window.isVisible }, "The window did not open again")
    }

    @MainActor
    func testChangingTheItemClosesTheWindowBeforeTheNextOneOpens() {
      let host = NSObject()
      let firstWindow = makeWindow()
      let secondWindow = makeWindow()
      @UIBinding var item: Item? = Item(id: 1)
      var firstWasVisibleWhenSecondWasMade: Bool?
      var dismissCount = 0
      host.window(item: $item, onDismiss: { dismissCount += 1 }) { currentItem in
        guard currentItem.id == 2 else { return firstWindow }
        firstWasVisibleWhenSecondWasMade = firstWindow.isVisible
        return secondWindow
      }
      XCTAssertTrue(waitUntil { firstWindow.isVisible }, "The first window never opened")

      item?.title = "Renamed"
      spinRunLoop(for: 0.2)
      XCTAssertTrue(firstWindow.isVisible, "Changing the item's value closed its window")
      XCTAssertEqual(dismissCount, 0)

      item = Item(id: 2)
      XCTAssertTrue(waitUntil { secondWindow.isVisible }, "The second window never opened")
      XCTAssertEqual(firstWasVisibleWhenSecondWasMade, false)
      XCTAssertEqual(dismissCount, 1)
    }

    /// Content may be the same object every time. Off screen already, as a minimized window is, it
    /// must still have finished closing before it is shown for the next item.
    @MainActor
    func testChangingTheItemOfAMinimizedWindowShowsTheSameWindowAgain() {
      let host = NSObject()
      let window = makeWindow()
      window.styleMask.insert(.miniaturizable)
      @UIBinding var item: Item? = Item(id: 1)
      var dismissCount = 0
      host.window(item: $item, onDismiss: { dismissCount += 1 }) { _ in window }
      XCTAssertTrue(waitUntil { window.isVisible }, "The window never opened")
      window.miniaturize(nil)
      XCTAssertTrue(waitUntil { window.isMiniaturized && !window.isVisible })
      item = Item(id: 2)
      XCTAssertTrue(waitUntil { dismissCount == 1 }, "The first item never ended")
      spinRunLoop(for: 0.3)

      XCTAssertTrue(window.isVisible, "The window is not on screen for the second item")
      XCTAssertEqual(item?.id, 2)
    }

    @MainActor
    func testClosingThroughTheBindingEndsTheWindowsSheetAsWell() {
      let host = NSObject()
      let window = makeWindow()
      let sheetWindow = makeWindow()
      @UIBinding var isPresented = true
      @UIBinding var isSheetPresented = true
      host.window(isPresented: $isPresented) { window }
      window.sheet(isPresented: $isSheetPresented) { sheetWindow }
      XCTAssertTrue(
        waitUntil { window.attachedSheet === sheetWindow }, "The sheet never appeared"
      )

      isPresented = false

      XCTAssertTrue(waitUntil { !window.isVisible }, "The window never closed")
      XCTAssertTrue(waitUntil { !isSheetPresented }, "The sheet's binding still says it is up")
      XCTAssertFalse(sheetWindow.isVisible)
    }

    /// A sheet may have a sheet of its own.
    @MainActor
    func testClosingThroughTheBindingEndsNestedSheetsAsWell() {
      let host = NSObject()
      let window = makeWindow()
      let sheetWindow = makeWindow()
      let nestedSheetWindow = makeWindow()
      @UIBinding var isPresented = true
      @UIBinding var isSheetPresented = true
      @UIBinding var isNestedSheetPresented = true
      host.window(isPresented: $isPresented) { window }
      window.sheet(isPresented: $isSheetPresented) { sheetWindow }
      sheetWindow.sheet(isPresented: $isNestedSheetPresented) { nestedSheetWindow }
      XCTAssertTrue(
        waitUntil { sheetWindow.attachedSheet === nestedSheetWindow }, "The sheets never appeared"
      )

      isPresented = false

      XCTAssertTrue(waitUntil { !window.isVisible }, "The window never closed")
      XCTAssertTrue(waitUntil { !isSheetPresented }, "The sheet's binding still says it is up")
      XCTAssertTrue(
        waitUntil { !isNestedSheetPresented }, "The nested sheet's binding still says it is up"
      )
      XCTAssertFalse(nestedSheetWindow.isVisible)
    }

    /// A view controller in the window presents its sheet through AppKit's own presentation.
    @MainActor
    func testClosingThroughTheBindingEndsASheetItsContentPresented() {
      let host = NSObject()
      let content = makeViewController()
      let window = NSWindow(contentViewController: content)
      let child = makeViewController()
      @UIBinding var isPresented = true
      @UIBinding var isSheetPresented = true
      host.window(isPresented: $isPresented) { window }
      content.present(isPresented: $isSheetPresented, style: .sheet) { child }
      XCTAssertTrue(
        waitUntil { child.view.window?.isVisible == true }, "The sheet never appeared"
      )

      isPresented = false

      XCTAssertTrue(waitUntil { !window.isVisible }, "The window never closed")
      XCTAssertTrue(waitUntil { !isSheetPresented }, "The sheet's binding still says it is up")
    }

    /// A window may show a view controller's view without knowing the view controller.
    @MainActor
    func testClosingThroughTheBindingEndsWhatAViewControllerBehindItsViewPresented() {
      for style in ["sheet", "popover"] {
        let host = NSObject()
        let content = makeViewController()
        let window = makeWindow()
        window.contentView = NSView(frame: content.view.frame)
        window.contentView?.addSubview(content.view)
        let child = makeViewController(width: 80, height: 40)
        @UIBinding var isPresented = true
        @UIBinding var isChildPresented = true
        host.window(isPresented: $isPresented) { window }
        content.present(
          isPresented: $isChildPresented,
          style: style == "sheet"
            ? .sheet
            : .popover(
              rect: content.view.bounds, view: content.view, preferredEdge: .maxY,
              behavior: .applicationDefined
            )
        ) { child }
        XCTAssertTrue(
          waitUntil { child.viewIfLoaded?.window?.isVisible == true }, "The \(style) never appeared"
        )

        isPresented = false

        XCTAssertTrue(waitUntil { !window.isVisible }, "The window never closed")
        XCTAssertTrue(
          waitUntil { !isChildPresented }, "The \(style)'s binding still says it is up"
        )
      }
    }

    /// An animator of the app's own may show a view controller inside the window it is presented
    /// from, which may be a sheet.
    @MainActor
    func testClosingThroughTheBindingEndsWhatItsSheetShowsInPlace() {
      final class InPlaceAnimator: NSObject, NSViewControllerPresentationAnimator {
        func animatePresentation(
          of viewController: NSViewController, from fromViewController: NSViewController
        ) {
          fromViewController.view.addSubview(viewController.view)
        }

        func animateDismissal(
          of viewController: NSViewController, from fromViewController: NSViewController
        ) {
          viewController.view.removeFromSuperview()
        }
      }
      let host = NSObject()
      let window = makeWindow()
      let sheetContent = makeViewController()
      let sheetWindow = NSWindow(contentViewController: sheetContent)
      let child = makeViewController(width: 80, height: 40)
      @UIBinding var isPresented = true
      @UIBinding var isSheetPresented = true
      @UIBinding var isChildPresented = true
      host.window(isPresented: $isPresented) { window }
      window.sheet(isPresented: $isSheetPresented) { sheetWindow }
      sheetContent.present(isPresented: $isChildPresented, style: .custom(InPlaceAnimator())) {
        child
      }
      XCTAssertTrue(
        waitUntil { child.viewIfLoaded?.window === sheetWindow && sheetWindow.isVisible },
        "The view controller never appeared"
      )

      isPresented = false

      XCTAssertTrue(waitUntil { !window.isVisible }, "The window never closed")
      XCTAssertTrue(waitUntil { !isChildPresented }, "The view controller's binding says it is up")
    }

    @MainActor
    func testClosingThroughTheBindingEndsAPopoverInItsSheet() {
      let host = NSObject()
      let window = makeWindow()
      let sheetWindow = makeWindow()
      let popovers = recordShownPopovers()
      @UIBinding var isPresented = true
      @UIBinding var isSheetPresented = true
      @UIBinding var isPopoverPresented = true
      host.window(isPresented: $isPresented) { window }
      window.sheet(isPresented: $isSheetPresented) { sheetWindow }
      sheetWindow.contentView?.popover(
        isPresented: $isPopoverPresented, behavior: .applicationDefined
      ) { self.makeViewController(width: 80, height: 40) }
      XCTAssertTrue(
        waitUntil { popovers.shownPopovers.last?.isShown == true }, "The popover never appeared"
      )

      isPresented = false

      XCTAssertTrue(waitUntil { !window.isVisible }, "The window never closed")
      XCTAssertTrue(waitUntil { !isSheetPresented }, "The sheet's binding still says it is up")
      XCTAssertTrue(waitUntil { !isPopoverPresented }, "The popover's binding still says it is up")
    }

    @MainActor
    func testClosingThroughTheBindingEndsAPopoverInTheWindow() {
      let host = NSObject()
      let content = makeViewController()
      let window = NSWindow(contentViewController: content)
      let popovers = recordShownPopovers()
      @UIBinding var isPresented = true
      @UIBinding var isPopoverPresented = true
      host.window(isPresented: $isPresented) { window }
      content.view.popover(isPresented: $isPopoverPresented, preferredEdge: .maxY) {
        self.makeViewController(width: 80, height: 40)
      }
      XCTAssertTrue(
        waitUntil { popovers.shownPopovers.last?.isShown == true }, "The popover never appeared"
      )

      isPresented = false

      XCTAssertTrue(waitUntil { !window.isVisible }, "The window never closed")
      XCTAssertTrue(waitUntil { !isPopoverPresented }, "The popover's binding still says it is up")
    }

    @MainActor
    func testTheUserClosingTheWindowEndsAPopoverItsContentPresented() {
      let host = NSObject()
      let content = makeViewController()
      let window = NSWindow(contentViewController: content)
      let popovers = recordShownPopovers()
      @UIBinding var isPresented = true
      @UIBinding var isPopoverPresented = true
      host.window(isPresented: $isPresented) { window }
      content.present(
        isPresented: $isPopoverPresented,
        style: .popover(
          rect: content.view.bounds, view: content.view, preferredEdge: .maxY,
          behavior: .applicationDefined
        )
      ) { self.makeViewController(width: 80, height: 40) }
      XCTAssertTrue(
        waitUntil { popovers.shownPopovers.last?.isShown == true }, "The popover never appeared"
      )

      window.close()

      XCTAssertTrue(waitUntil { !isPresented }, "Closing the window did not write 'false' back")
      XCTAssertTrue(waitUntil { !isPopoverPresented }, "The popover's binding still says it is up")
    }

    // MARK: - Content

    @MainActor
    func testAWindowControllerIsKeptUntilItsWindowCloses() {
      let host = NSObject()
      weak var shownController: NSWindowController?
      @UIBinding var isPresented = true
      // NB: On macOS 27, showing a window leaves its controller in the autorelease pool, which for
      //     a window opened right here would be drained only once the test has returned.
      autoreleasepool {
        _ = host.window(isPresented: $isPresented) { [unowned self] in
          let controller = NSWindowController(window: makeUnmanagedWindow())
          shownController = controller
          return controller
        }
      }
      XCTAssertTrue(
        waitUntil { shownController?.window?.isVisible == true }, "The window never opened"
      )
      spinRunLoop(for: 0.2)
      XCTAssertNotNil(shownController, "The controller was let go of while its window was open")

      autoreleasepool {
        shownController?.window?.close()
      }

      XCTAssertTrue(waitUntil { !isPresented }, "Closing the window did not write 'false' back")
      XCTAssertTrue(
        waitUntil { shownController == nil }, "The controller is still held after its window closed"
      )
    }

    /// An app that keeps its window controller finds the window the way the user left it.
    @MainActor
    func testTheSameControllerOpensAgain() {
      let host = NSObject()
      let controller = NSWindowController(window: makeWindow())
      @UIBinding var isPresented = false
      var dismissCount = 0
      host.window(isPresented: $isPresented, onDismiss: { dismissCount += 1 }) { controller }

      for round in 1...3 {
        isPresented = true
        XCTAssertTrue(
          waitUntil { controller.window?.isVisible == true }, "Round \(round): never opened"
        )
        controller.close()
        XCTAssertTrue(waitUntil { dismissCount == round }, "Round \(round): never ended")
        XCTAssertFalse(isPresented)
      }
    }

    @MainActor
    func testClosingAndOpeningInOneGoOpensTheWindowAgain() {
      let host = NSObject()
      let window = makeWindow()
      @UIBinding var isPresented = true
      var contentCount = 0
      host.window(isPresented: $isPresented) {
        contentCount += 1
        return window
      }
      XCTAssertTrue(waitUntil { window.isVisible }, "The window never opened")

      window.close()
      XCTAssertTrue(waitUntil { !isPresented })
      isPresented = true

      XCTAssertTrue(waitUntil { window.isVisible && contentCount == 2 }, "It never opened again")
    }

    @MainActor
    func testAControllerWithoutAWindowReportsAnIssueAndWritesFalseBack() {
      let host = NSObject()
      @UIBinding var isPresented = false
      host.window(isPresented: $isPresented) { NSWindowController(window: nil) }

      let options = XCTExpectedFailure.Options()
      options.issueMatcher = { $0.compactDescription.contains("The window controller has no window") }
      XCTExpectFailure("A controller without a window reports an issue", options: options) {
        isPresented = true
        _ = waitUntil { !isPresented }
      }

      XCTAssertFalse(isPresented, "Content that could not be shown did not write 'false' back")
    }

    // MARK: - Owner and token

    @MainActor
    func testReleasingTheOwnerClosesItsWindow() {
      var owner: NSObject? = NSObject()
      let window = makeWindow()
      @UIBinding var isPresented = true
      var dismissCount = 0
      owner?.window(isPresented: $isPresented, onDismiss: { dismissCount += 1 }) { window }
      XCTAssertTrue(waitUntil { window.isVisible }, "The window never opened")

      autoreleasepool {
        owner = nil
      }

      XCTAssertTrue(waitUntil { !window.isVisible }, "Releasing the owner left its window open")
      XCTAssertTrue(waitUntil { !isPresented }, "The binding still says the window is open")
      XCTAssertEqual(dismissCount, 1)
    }

    @MainActor
    func testCancellingTheTokenLeavesTheWindowToTheUser() {
      let host = NSObject()
      let window = makeWindow()
      @UIBinding var isPresented = true
      var dismissCount = 0
      let token = host.window(isPresented: $isPresented, onDismiss: { dismissCount += 1 }) {
        window
      }
      XCTAssertTrue(waitUntil { window.isVisible }, "The window never opened")

      token.cancel()
      isPresented = false
      spinRunLoop(for: 0.2)
      XCTAssertTrue(window.isVisible, "The binding closed the window after its token was cancelled")

      isPresented = true
      window.close()
      XCTAssertTrue(waitUntil { !isPresented }, "Closing the window did not write 'false' back")
      XCTAssertTrue(waitUntil { dismissCount == 1 }, "'onDismiss' never ran")
    }

    /// A window nothing but the binding knows about.
    @MainActor
    private func makeUnmanagedWindow() -> NSWindow {
      NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 240, height: 160),
        styleMask: [.titled, .closable],
        backing: .buffered,
        defer: false
      )
    }
  }
#endif

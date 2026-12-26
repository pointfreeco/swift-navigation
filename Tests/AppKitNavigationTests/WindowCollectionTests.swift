#if canImport(AppKit) && !targetEnvironment(macCatalyst)
  import AppKit
  import AppKitNavigation
  import XCTest

  /// A window for each element of a collection, shown through `windows(items:)`.
  final class WindowCollectionTests: XCTestCase {
    private struct Note: Identifiable, Equatable {
      let id: Int
      var title = ""
    }

    /// The windows made for each element, in the order they were made.
    @MainActor
    private final class WindowLog {
      var windows: [Int: [NSWindow]] = [:]

      func isOpen(_ id: Int) -> Bool {
        windows[id]?.last?.isVisible == true
      }

      func madeCount(_ id: Int) -> Int {
        windows[id]?.count ?? 0
      }
    }

    override func setUp() {
      super.setUp()
      MainActor.assumeIsolated {
        _ = NSApplication.shared
      }
    }

    // MARK: - Following the collection

    @MainActor
    func testEveryElementHasAWindow() {
      let host = NSObject()
      let log = WindowLog()
      @UIBinding var notes = [Note(id: 1), Note(id: 2)]
      host.windows(items: $notes) { self.makeWindow(for: $0.id, log: log) }
      XCTAssertTrue(
        waitUntil { log.isOpen(1) && log.isOpen(2) },
        "The elements that were there from the start have no windows"
      )

      notes.append(Note(id: 3))

      XCTAssertTrue(waitUntil { log.isOpen(3) }, "The new element has no window")
      XCTAssertEqual([1, 2, 3].map(log.madeCount), [1, 1, 1])
    }

    @MainActor
    func testRemovingAnElementClosesOnlyItsWindow() {
      let host = NSObject()
      let log = WindowLog()
      @UIBinding var notes = [Note(id: 1), Note(id: 2), Note(id: 3)]
      var dismissed: [Int] = []
      host.windows(items: $notes, onDismiss: { dismissed.append($0) }) {
        self.makeWindow(for: $0.id, log: log)
      }
      XCTAssertTrue(waitUntil { [1, 2, 3].allSatisfy(log.isOpen) })

      notes.remove(at: 1)

      XCTAssertTrue(waitUntil { dismissed == [2] }, "The window never closed")
      spinRunLoop(for: 0.2)
      XCTAssertEqual([1, 2, 3].map(log.isOpen), [true, false, true])
      XCTAssertEqual([1, 2, 3].map(log.madeCount), [1, 1, 1], "Another window was made again")
      XCTAssertEqual(dismissed, [2])
    }

    @MainActor
    func testTheUserClosingAWindowRemovesItsElement() {
      let host = NSObject()
      let log = WindowLog()
      @UIBinding var notes = [Note(id: 1), Note(id: 2), Note(id: 3)]
      var notesAtDismiss: [Int: [Int]] = [:]
      host.windows(items: $notes, onDismiss: { notesAtDismiss[$0] = notes.map(\.id) }) {
        self.makeWindow(for: $0.id, log: log)
      }
      XCTAssertTrue(waitUntil { [1, 2, 3].allSatisfy(log.isOpen) })

      log.windows[2]?.last?.close()

      XCTAssertTrue(waitUntil { notes.map(\.id) == [1, 3] }, "The element was not removed")
      XCTAssertTrue(waitUntil { notesAtDismiss == [2: [1, 3]] }, "'onDismiss' ran too early")
      XCTAssertEqual([1, 2, 3].map(log.isOpen), [true, false, true])
    }

    @MainActor
    func testMovingAndChangingElementsLeavesTheirWindowsAlone() {
      let host = NSObject()
      let log = WindowLog()
      @UIBinding var notes = [Note(id: 1), Note(id: 2), Note(id: 3)]
      var dismissCount = 0
      host.windows(items: $notes, onDismiss: { _ in dismissCount += 1 }) {
        self.makeWindow(for: $0.id, log: log)
      }
      XCTAssertTrue(waitUntil { [1, 2, 3].allSatisfy(log.isOpen) })

      notes.reverse()
      notes[0].title = "Renamed"
      spinRunLoop(for: 0.3)

      XCTAssertEqual([1, 2, 3].map(log.isOpen), [true, true, true])
      XCTAssertEqual([1, 2, 3].map(log.madeCount), [1, 1, 1])
      XCTAssertEqual(dismissCount, 0)
    }

    @MainActor
    func testElementsWithTheSameIdentityShareAWindow() {
      let host = NSObject()
      let log = WindowLog()
      @UIBinding var notes = [Note(id: 1), Note(id: 2), Note(id: 1, title: "Again")]
      host.windows(items: $notes) { self.makeWindow(for: $0.id, log: log) }
      XCTAssertTrue(waitUntil { [1, 2].allSatisfy(log.isOpen) })
      XCTAssertEqual(log.madeCount(1), 1, "The element that is there twice has two windows")

      log.windows[1]?.last?.close()

      XCTAssertTrue(waitUntil { notes.map(\.id) == [2] }, "Only one of the elements was removed")
    }

    @MainActor
    func testAnElementThatComesBackHasAWindowAgain() {
      let host = NSObject()
      let log = WindowLog()
      @UIBinding var notes = [Note(id: 1)]
      host.windows(items: $notes) { self.makeWindow(for: $0.id, log: log) }
      XCTAssertTrue(waitUntil { log.isOpen(1) })

      // Gone long enough for the window to have closed.
      notes = []
      XCTAssertTrue(waitUntil { !log.isOpen(1) })
      spinRunLoop(for: 0.2)
      notes = [Note(id: 1)]
      XCTAssertTrue(waitUntil { log.madeCount(1) == 2 && log.isOpen(1) }, "It never came back")

    }

    @MainActor
    func testAnElementThatComesBackWhileItsWindowIsClosingHasAWindowAgain() throws {
      let host = NSObject()
      let log = WindowLog()
      @UIBinding var notes = [Note(id: 1)]
      host.windows(items: $notes) { self.makeWindow(for: $0.id, log: log) }
      XCTAssertTrue(waitUntil { log.isOpen(1) })
      // Posted from inside the close that removing the element leads to.
      let firstWindow = try XCTUnwrap(log.windows[1]?.last)
      whenClosing(firstWindow) { notes = [Note(id: 1, title: "Back")] }

      notes = []

      XCTAssertTrue(waitUntil { log.madeCount(1) == 2 && log.isOpen(1) }, "It never came back")
      spinRunLoop(for: 0.2)
      XCTAssertEqual(notes.map(\.title), ["Back"])
      XCTAssertFalse(firstWindow.isVisible)
    }

    @MainActor
    func testContentTakingABindingFollowsTheElement() {
      let host = NSObject()
      let log = WindowLog()
      @UIBinding var notes = [Note(id: 1, title: "One"), Note(id: 2, title: "Two")]
      host.windows(items: $notes) { $note in
        let window = self.makeWindow(for: note.id, log: log)
        window.observe { [unowned window] in window.title = note.title }
        return window
      }
      XCTAssertTrue(waitUntil { [1, 2].allSatisfy(log.isOpen) })
      XCTAssertEqual(log.windows[2]?.last?.title, "Two")

      notes[1].title = "Renamed"

      XCTAssertTrue(waitUntil { log.windows[2]?.last?.title == "Renamed" })
      XCTAssertEqual(log.windows[1]?.last?.title, "One")
      XCTAssertEqual(log.madeCount(2), 1)
    }

    @MainActor
    func testPlainIdentifiers() {
      let host = NSObject()
      let log = WindowLog()
      @UIBinding var identifiers = [1]
      host.windows(items: $identifiers, id: \.self) { self.makeWindow(for: $0, log: log) }
      XCTAssertTrue(waitUntil { log.isOpen(1) })

      identifiers.append(2)
      XCTAssertTrue(waitUntil { log.isOpen(2) })
      log.windows[1]?.last?.close()
      XCTAssertTrue(waitUntil { identifiers == [2] })
    }

    // MARK: - Lifetime

    /// The host may live as long as the app, so it must not collect what closed windows leave
    /// behind. What the library makes for an element knows the element by its identifier, so an
    /// identifier that is an object shows whether any of that is still around.
    @MainActor
    func testNothingIsKeptForAWindowThatClosed() {
      let host = NSObject()
      @UIBinding var identifiers: [NSObject] = []
      weak var shownController: NSWindowController?
      host.windows(items: $identifiers, id: \.self) { [unowned self] _ in
        let controller = NSWindowController(window: makeWindow())
        shownController = controller
        return controller
      }

      for isClosedByTheUser in [true, false] {
        weak var releasedIdentifier: NSObject?
        autoreleasepool {
          let identifier = NSObject()
          releasedIdentifier = identifier
          identifiers.append(identifier)
        }
        XCTAssertTrue(waitUntil { shownController?.window?.isVisible == true })
        spinRunLoop(for: 0.1)
        XCTAssertNotNil(shownController, "The controller was let go of while its window was open")

        autoreleasepool {
          if isClosedByTheUser {
            shownController?.window?.close()
          } else {
            identifiers = []
          }
        }

        XCTAssertTrue(waitUntil { identifiers.isEmpty && shownController == nil })
        XCTAssertTrue(
          waitUntil { releasedIdentifier == nil },
          "Something is still held for a window that \(isClosedByTheUser ? "the user" : "the binding") closed"
        )
      }
    }

    @MainActor
    func testReleasingTheOwnerClosesEveryWindow() {
      var owner: NSObject? = NSObject()
      let log = WindowLog()
      @UIBinding var identifiers = [1, 2]
      var dismissed: Set<Int> = []
      owner?.windows(items: $identifiers, id: \.self, onDismiss: { dismissed.insert($0) }) {
        self.makeWindow(for: $0, log: log)
      }
      XCTAssertTrue(waitUntil { [1, 2].allSatisfy(log.isOpen) })

      autoreleasepool {
        owner = nil
      }

      XCTAssertTrue(waitUntil { ![1, 2].contains(where: log.isOpen) }, "A window stayed open")
      XCTAssertTrue(waitUntil { identifiers.isEmpty && dismissed == [1, 2] })
    }

    @MainActor
    func testCancellingTheTokenLeavesTheWindowsToTheUser() {
      let host = NSObject()
      let log = WindowLog()
      @UIBinding var identifiers = [1, 2]
      var captured: NSObject? = NSObject()
      weak let releasedCapture = captured
      let token = host.windows(items: $identifiers, id: \.self) { [captured] identifier in
        withExtendedLifetime(captured) { self.makeWindow(for: identifier, log: log) }
      }
      captured = nil
      XCTAssertTrue(waitUntil { [1, 2].allSatisfy(log.isOpen) })

      token.cancel()
      identifiers.append(3)
      spinRunLoop(for: 0.2)
      XCTAssertEqual(log.madeCount(3), 0, "A window opened after the token was cancelled")

      log.windows[1]?.last?.close()
      XCTAssertTrue(waitUntil { identifiers == [2, 3] }, "Closing a window kept its element")

      identifiers = []
      spinRunLoop(for: 0.2)
      XCTAssertTrue(log.isOpen(2), "The binding closed a window after its token was cancelled")
      XCTAssertNotNil(releasedCapture, "The binding let go of its content while a window was open")
      log.windows[2]?.last?.close()
      XCTAssertTrue(
        waitUntil { releasedCapture == nil }, "The host still holds a binding that was cancelled"
      )
    }

    // MARK: - Support

    @MainActor
    private func makeWindow(for id: Int, log: WindowLog) -> NSWindow {
      let window = makeWindow()
      log.windows[id, default: []].append(window)
      return window
    }
  }
#endif

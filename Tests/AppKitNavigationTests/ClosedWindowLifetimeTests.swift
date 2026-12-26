#if canImport(AppKit) && !targetEnvironment(macCatalyst)
  import AppKit
  import AppKitNavigation
  import XCTest

  /// A window made in code asks AppKit to release it when it closes, unless told otherwise. ARC
  /// releases it as well, so a window the library shows and the user closes was released once more
  /// than it was retained, which crashes the app sooner or later.
  final class ClosedWindowLifetimeTests: XCTestCase {
    override func setUp() {
      super.setUp()
      MainActor.assumeIsolated {
        _ = NSApplication.shared
      }
    }

    @MainActor
    func testAWindowRunModallyIsNotOverreleasedWhenTheUserClosesIt() {
      abortModalLoops(after: 5)
      assertAPlainWindowSurvivesBeingClosed { host, isPresented, content in
        host.modal(isPresented: isPresented, content: content)
      }
    }

    @MainActor
    func testAWindowInAModalSessionIsNotOverreleasedWhenTheUserClosesIt() {
      assertAPlainWindowSurvivesBeingClosed { host, isPresented, content in
        host.modalSession(isPresented: isPresented, content: content)
      }
    }

    @MainActor
    func testAStandaloneWindowIsNotOverreleasedWhenTheUserClosesIt() {
      assertAPlainWindowSurvivesBeingClosed { host, isPresented, content in
        host.window(isPresented: isPresented, content: content)
      }
    }

    /// Shows a window that nothing configured with `present`, and closes it the way its close
    /// button does. Checks that the window is still there for a caller who owns it.
    @MainActor
    private func assertAPlainWindowSurvivesBeingClosed(
      file: StaticString = #filePath,
      line: UInt = #line,
      _ present: (
        _ host: NSObject, _ isPresented: UIBinding<Bool>, _ content: @escaping () -> NSWindow
      ) -> ObserveToken
    ) {
      weak var shownWindow: NSWindow?
      let ownership = Recorded<Unmanaged<NSWindow>?>(nil)
      let hasClosed = Recorded(false)
      autoreleasepool {
        let host = NSObject()
        @UIBinding var isPresented = false
        _ = present(host, $isPresented) {
          let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 240, height: 160),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
          )
          // NB: Retained by hand. A window released once too often is then gone although this
          //     never gave it up, where a strong reference would crash the tests instead.
          ownership.value = .passRetained(window)
          shownWindow = window
          return window
        }
        // NB: Scheduled, since a modal loop blocks this method until the window has closed.
        perform(after: 0.4) {
          XCTAssertEqual(shownWindow?.isVisible, true, "The window never appeared", file: file, line: line)
          shownWindow?.close()
          hasClosed.value = true
        }
        isPresented = true
        XCTAssertTrue(waitUntil { hasClosed.value }, "The window was never closed", file: file, line: line)
        spinRunLoop(for: 0.3)
      }
      spinRunLoop(for: 0.1)

      XCTAssertNotNil(shownWindow, "The window was released once too often", file: file, line: line)
      if shownWindow != nil {
        ownership.value?.release()
      }
    }
  }
#endif

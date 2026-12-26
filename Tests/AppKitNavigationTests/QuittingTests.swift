#if canImport(AppKit) && !targetEnvironment(macCatalyst)
  import AppKit
  import AppKitNavigation
  import Testing

  /// Quitting the app closes every window it has. The state that shows them has to stay as it is,
  /// so that an app that saves it opens the same windows again.
  @Suite struct QuittingTests {
    @Test("quitting leaves the state of an open window as it is", arguments: [false, true])
    func quitting(whileMinimized isMinimized: Bool) async {
      await #expect(processExitsWith: .success) { [isMinimized] in
        await MainActor.run { quitWithAWindowOpen(isMinimized: isMinimized) }
      }
    }
  }

  extension QuittingTests {
    /// Here the user did close the window, and quitting is only what follows from it.
    @Test("closing the last window clears its state, even when that quits the app")
    func closingTheLastWindow() async {
      await #expect(processExitsWith: .success) {
        await MainActor.run { closeTheLastWindow() }
      }
    }

    /// The first item's window is on its way out, and the second one's has not opened yet.
    @Test("quitting while one item's window takes the place of another's leaves the state as it is")
    func quittingWhileTheItemChanges() async throws {
      await #expect(processExitsWith: .success) {
        // NB: From the run loop, so that the main queue goes on running what 'observe' puts there.
        RunLoop.main.perform {
          MainActor.assumeIsolated { quitWhileTheItemChanges() }
        }
        try? await Task.sleep(for: .seconds(8))
        _exit(EXIT_FAILURE)
      }
    }
  }

  private struct Item: Identifiable {
    let id: Int
  }

  @Observable
  private final class ItemModel {
    var item: Item? = Item(id: 1) {
      didSet {
        if item == nil { _exit(EXIT_FAILURE) }
      }
    }
  }

  private final class QuitWhenClosed: NSObject, NSWindowDelegate {
    func windowWillClose(_ notification: Notification) {
      // NB: Once 'close()' has returned, and before the run loop gets to wait.
      RunLoop.main.perform {
        MainActor.assumeIsolated { NSApplication.shared.terminate(nil) }
      }
    }
  }

  /// Changes the item a window is shown for, and quits as soon as the first window has closed. The
  /// process exits with a failure when the state changes on the way out.
  @MainActor
  private func quitWhileTheItemChanges() {
    let host = NSObject()
    let firstWindow = makeWindow()
    let quitWhenClosed = QuitWhenClosed()
    firstWindow.delegate = quitWhenClosed
    @UIBindable var model = ItemModel()
    host.window(item: $model.item) { (item: Item) in
      item.id == 1 ? firstWindow : makeWindow()
    }
    spinRunLoop(until: { firstWindow.isVisible })
    precondition(firstWindow.isVisible, "The first window never appeared")

    model.item = Item(id: 2)
    let deadline = Date(timeIntervalSinceNow: 3)
    spinRunLoop(until: { Date() >= deadline })
    withExtendedLifetime((host, quitWhenClosed)) {}
    preconditionFailure("The app did not quit")
  }

  /// Runs an app that quits after its last window closes, and closes the one it has. The process
  /// exits with a failure when the state still says the window is open as the app quits.
  @MainActor
  private func closeTheLastWindow() {
    final class Delegate: NSObject, NSApplicationDelegate {
      let isWindowOpen: () -> Bool

      init(isWindowOpen: @escaping () -> Bool) {
        self.isWindowOpen = isWindowOpen
      }

      func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

      func applicationWillTerminate(_ notification: Notification) {
        _exit(isWindowOpen() ? EXIT_FAILURE : EXIT_SUCCESS)
      }
    }
    let application = NSApplication.shared
    application.setActivationPolicy(.accessory)
    let host = NSObject()
    let window = makeWindow()
    @UIBinding var isPresented = true
    host.window(isPresented: $isPresented) { window }
    let delegate = Delegate(isWindowOpen: { isPresented })
    application.delegate = delegate
    // NB: From a timer rather than the main queue, which this function keeps busy.
    let closeTimer = Timer(timeInterval: 0.5, repeats: false) { _ in
      MainActor.assumeIsolated { window.performClose(nil) }
    }
    RunLoop.main.add(closeTimer, forMode: .common)
    let failureTimer = Timer(timeInterval: 5, repeats: false) { _ in _exit(EXIT_FAILURE) }
    RunLoop.main.add(failureTimer, forMode: .common)
    application.run()
    withExtendedLifetime((host, delegate)) {}
  }

  /// Opens a window, minimizes it if asked to, and quits. The process exits with a failure when the
  /// state changes on the way out, or when the app does not quit.
  @MainActor
  private func quitWithAWindowOpen(isMinimized: Bool) {
    let host = NSObject()
    let window = makeWindow()
    @UIBindable var model = Model()
    host.window(isPresented: $model.isWindowOpen, onDismiss: { _exit(EXIT_FAILURE) }) { window }
    spinRunLoop(until: { window.isVisible })
    precondition(window.isVisible, "The window never appeared")
    if isMinimized {
      window.miniaturize(nil)
      spinRunLoop(until: { window.isMiniaturized && !window.isVisible })
      precondition(window.isMiniaturized, "The window was never minimized")
    }

    // NB: Closes after the one above, and keeps the run loop going meanwhile, as one that saves
    //     its document or asks a question does.
    let slowWindow = makeWindow()
    let slowWindowDelegate = SlowWindowDelegate()
    slowWindow.delegate = slowWindowDelegate
    slowWindow.orderFront(nil)

    NSApplication.shared.terminate(nil)
    withExtendedLifetime((host, slowWindowDelegate)) {}
    preconditionFailure("The app did not quit")
  }

  @Observable
  private final class Model {
    var isWindowOpen = true {
      didSet { _exit(EXIT_FAILURE) }
    }
  }

  private final class SlowWindowDelegate: NSObject, NSWindowDelegate {
    func windowWillClose(_ notification: Notification) {
      let deadline = Date(timeIntervalSinceNow: 0.3)
      spinRunLoop(until: { Date() >= deadline })
    }
  }

  @MainActor
  private func makeWindow() -> NSWindow {
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 240, height: 160),
      styleMask: [.titled, .closable, .miniaturizable],
      backing: .buffered,
      defer: false
    )
    window.isReleasedWhenClosed = false
    return window
  }

  @MainActor
  private func spinRunLoop(until condition: () -> Bool) {
    let deadline = Date(timeIntervalSinceNow: 3)
    while !condition(), Date() < deadline {
      _ = RunLoop.current.run(mode: .default, before: Date(timeIntervalSinceNow: 0.01))
    }
  }
#endif

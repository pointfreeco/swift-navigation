#if canImport(AppKit) && !targetEnvironment(macCatalyst)
  import AppKit

  /// Waits for a window to close, whoever closes it: one that a binding shows, or one that a
  /// popover a binding shows belongs to.
  @MainActor
  final class WindowCloseObserver {
    private var observers: [NotificationObserver] = []

    /// Calls `willClose` as `window` starts to close, and `didClose` once it has left the screen.
    ///
    /// Neither is called when the app quits, which closes every window it has: the user did not
    /// close them, so the state that shows them stays as it is, for the app to save and to show
    /// the same windows from when it is launched again.
    ///
    /// - Returns: A closure that stops waiting for the window to start closing.
    @discardableResult
    static func observe(
      _ window: NSWindow,
      willClose: @escaping @MainActor () -> Void = {},
      didClose: @escaping @MainActor () -> Void
    ) -> @MainActor () -> Void {
      // NB: The handlers keep the observer alive, until one of them has run.
      let observer = WindowCloseObserver()
      observer.observers = [
        NotificationObserver(name: NSWindow.willCloseNotification, object: window) { _ in
          observer.stop {
            willClose()
            // NB: Not from in here, even if the window is off screen already, as a minimized one
            //     is: AppKit has yet to finish closing it, and would take whatever 'didClose' shows
            //     in the same window off screen again.
            var isClosing = true
            _ = RunLoopWait.until(
              {
                defer { isClosing = false }
                return !isClosing && !window.isVisible
              },
              then: didClose
            )
          }
        },
        // NB: Posted before any window is closed.
        NotificationObserver(
          name: NSApplication.willTerminateNotification, object: NSApplication.shared
        ) { _ in
          observer.stop {}
        },
      ]
      return { observer.stop {} }
    }

    /// Stops observing, and runs `body` before letting go of the observers: the handler that calls
    /// this belongs to one of them.
    private func stop(_ body: () -> Void) {
      let stoppedObservers = observers
      observers = []
      for observer in stoppedObservers {
        observer.invalidate()
      }
      withExtendedLifetime(stoppedObservers, body)
    }
  }
#endif

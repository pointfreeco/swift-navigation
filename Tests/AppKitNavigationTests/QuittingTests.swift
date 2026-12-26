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

  /// Opens a window, minimizes it if asked to, and quits. The process exits with a failure when the
  /// window ends for its binding on the way out, or when the app does not quit.
  @MainActor
  private func quitWithAWindowOpen(isMinimized: Bool) {
    let host = NSObject()
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 240, height: 160),
      styleMask: [.titled, .closable, .miniaturizable],
      backing: .buffered,
      defer: false
    )
    @UIBinding var isPresented = true
    host.window(isPresented: $isPresented, onDismiss: { _exit(EXIT_FAILURE) }) { window }
    spinRunLoop(until: { window.isVisible })
    precondition(window.isVisible, "The window never appeared")
    if isMinimized {
      window.miniaturize(nil)
      spinRunLoop(until: { window.isMiniaturized && !window.isVisible })
      precondition(window.isMiniaturized, "The window was never minimized")
    }
    NSApplication.shared.terminate(nil)
    withExtendedLifetime(host) {}
    preconditionFailure("The app did not quit")
  }

  @MainActor
  private func spinRunLoop(until condition: () -> Bool) {
    let deadline = Date(timeIntervalSinceNow: 3)
    while !condition(), Date() < deadline {
      _ = RunLoop.current.run(mode: .default, before: Date(timeIntervalSinceNow: 0.01))
    }
  }
#endif

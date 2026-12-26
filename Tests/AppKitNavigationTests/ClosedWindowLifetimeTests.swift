#if canImport(AppKit) && !targetEnvironment(macCatalyst)
  import AppKit
  import AppKitNavigation
  import Testing

  /// A window made in code asks AppKit to release it when it closes, unless told otherwise. ARC
  /// releases it as well, so a window the library shows and the user closes would be released once
  /// too often, and crash the app.
  @Suite struct ClosedWindowLifetimeTests {
    @Test(
      "a window with AppKit's default settings outlives being closed by the user",
      arguments: WindowPresentation.allCases
    )
    func closingAPlainWindow(_ presentation: WindowPresentation) async {
      await #expect(processExitsWith: .success) { [presentation] in
        await MainActor.run { presentation.showAndClosePlainWindow() }
      }
    }
  }

  /// A way of showing a window of the app's own through a binding.
  enum WindowPresentation: String, CaseIterable, Codable, Sendable {
    case modal
    case modalSession
    case sheet

    /// Shows a window that nothing configured, closes it the way its close button does, and lets
    /// go of it.
    @MainActor
    func showAndClosePlainWindow() {
      _ = NSApplication.shared
      autoreleasepool {
        let host = NSObject()
        let parentWindow = Self.makePlainWindow()
        parentWindow.isReleasedWhenClosed = false
        var shownWindow: NSWindow?
        @UIBinding var isPresented = false
        let content = {
          let window = Self.makePlainWindow()
          shownWindow = window
          return window
        }
        switch self {
        case .modal:
          host.modal(isPresented: $isPresented, content: content)
        case .modalSession:
          host.modalSession(isPresented: $isPresented, content: content)
        case .sheet:
          parentWindow.orderFront(nil)
          parentWindow.sheet(isPresented: $isPresented, content: content)
        }
        // NB: Scheduled, since a modal loop blocks this method until the window has closed.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
          MainActor.assumeIsolated {
            precondition(shownWindow?.isVisible == true, "The window never appeared")
            shownWindow?.close()
            shownWindow = nil
          }
        }
        isPresented = true
        Self.spinRunLoop(for: 1)
        precondition(shownWindow == nil, "The window was never closed")
      }
      Self.spinRunLoop(for: 0.3)
    }

    @MainActor
    private static func makePlainWindow() -> NSWindow {
      NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 240, height: 160),
        styleMask: [.titled, .closable],
        backing: .buffered,
        defer: false
      )
    }

    @MainActor
    private static func spinRunLoop(for duration: TimeInterval) {
      let deadline = Date(timeIntervalSinceNow: duration)
      while Date() < deadline {
        autoreleasepool {
          _ = RunLoop.current.run(mode: .default, before: Date(timeIntervalSinceNow: 0.01))
        }
      }
    }
  }
#endif

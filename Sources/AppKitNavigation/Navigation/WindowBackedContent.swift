#if canImport(AppKit) && !targetEnvironment(macCatalyst)

  public import AppKit

  /// Content that AppKit shows in a window of its own — a window, an alert, or a save or open
  /// panel — either attached to another window as a sheet, or run as an application-modal window.
  ///
  /// Return a conforming value from the `content` closure of
  /// ``AppKit/NSWindow/sheet(isPresented:onDismiss:content:)`` to attach it as a sheet, or of
  /// ``ObjectiveC/NSObject/modal(isPresented:onDismiss:content:)`` to run it as a modal.
  /// `NSWindow`, and through it every panel, conforms, as does `NSAlert`.
  ///
  /// The protocol has no requirements: AppKitNavigation knows how to show each of these types.
  /// Conforming other types is not supported; presenting one reports an issue and shows nothing.
  @MainActor
  public protocol WindowBackedContent: AnyObject {}

  extension NSWindow: WindowBackedContent {}

  extension NSAlert: WindowBackedContent {}

  /// Content that AppKitNavigation knows how to attach as a sheet and run as a modal.
  ///
  /// Only the types that conform to ``WindowBackedContent`` inside AppKitNavigation conform to
  /// this protocol.
  @MainActor
  protocol PresentableWindowBackedContent: WindowBackedContent {
    /// The window that shows the content.
    var appKitNavigationWindow: NSWindow { get }

    /// Attaches the content to `parentWindow` as a sheet, and calls `completionHandler` once the
    /// sheet has ended.
    func appKitNavigationBeginSheet(
      attachedTo parentWindow: NSWindow,
      completionHandler: @escaping @MainActor () -> Void
    )

    /// Runs the content in an application-modal loop, and returns once the loop has ended.
    func appKitNavigationRunModal()
  }

  extension WindowBackedContent {
    /// The content as AppKitNavigation shows it, or `nil`, after reporting an issue, when the
    /// content is of a type conformed to ``WindowBackedContent`` outside AppKitNavigation.
    func presentableContent() -> (any PresentableWindowBackedContent)? {
      if let presentableContent = self as? any PresentableWindowBackedContent {
        return presentableContent
      }
      reportIssue(
        """
        Content of type '\(Self.self)' could not be shown.

        Only 'NSWindow', its subclasses such as the save and open panels, and 'NSAlert' can be \
        attached as a sheet or run as a modal. Conforming other types to 'WindowBackedContent' is \
        not supported.
        """
      )
      return nil
    }
  }

  extension NSWindow: PresentableWindowBackedContent {
    var appKitNavigationWindow: NSWindow { self }

    func appKitNavigationBeginSheet(
      attachedTo parentWindow: NSWindow,
      completionHandler: @escaping @MainActor () -> Void
    ) {
      // NB: A save or open panel has to go through its own method. Attached like a plain window,
      //     its Cancel button cannot end the sheet.
      if let savePanel = self as? NSSavePanel {
        savePanel.beginSheetModal(for: parentWindow) { response in
          if response == .OK {
            savePanel.appKitNavigationWriteConfirmedChoice()
          }
          completionHandler()
        }
      } else {
        appKitNavigationKeepWhenClosed()
        parentWindow.beginSheet(self) { _ in
          completionHandler()
        }
      }
    }

    func appKitNavigationRunModal() {
      if let savePanel = self as? NSSavePanel {
        if savePanel.runModal() == .OK {
          savePanel.appKitNavigationWriteConfirmedChoice()
        }
      } else {
        appKitNavigationKeepWhenClosed()
        _ = NSApplication.shared.runModal(for: self)
      }
    }

    /// Keeps AppKit from releasing the window when it closes.
    ///
    /// A window made in code asks for that unless told otherwise, on top of the release ARC does,
    /// and an app whose user closed such a window crashed. The presenter is what keeps a window
    /// alive while it is shown.
    func appKitNavigationKeepWhenClosed() {
      isReleasedWhenClosed = false
    }
  }

  extension NSAlert: PresentableWindowBackedContent {
    var appKitNavigationWindow: NSWindow { window }

    func appKitNavigationBeginSheet(
      attachedTo parentWindow: NSWindow,
      completionHandler: @escaping @MainActor () -> Void
    ) {
      beginSheetModal(for: parentWindow) { _ in
        completionHandler()
      }
    }

    func appKitNavigationRunModal() {
      _ = runModal()
    }
  }

#endif

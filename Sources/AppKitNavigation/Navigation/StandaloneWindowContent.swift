#if canImport(AppKit) && !targetEnvironment(macCatalyst)

  public import AppKit

  /// A window of its own, next to the app's other windows: a window, or a window controller.
  ///
  /// Return a conforming value from the `content` closure of
  /// ``ObjectiveC/NSObject/window(isPresented:onDismiss:content:)`` to show one window, or of
  /// ``ObjectiveC/NSObject/windows(items:onDismiss:content:)-(_,_,(Data.Element)->Content)`` to show
  /// one for each element of a collection. `NSWindow` and `NSWindowController` conform.
  ///
  /// The protocol has no requirements: AppKitNavigation knows how to show each of these types.
  /// Conforming other types is not supported; presenting one reports an issue and shows nothing.
  @MainActor
  public protocol StandaloneWindowContent: AnyObject {}

  extension NSWindow: StandaloneWindowContent {}

  extension NSWindowController: StandaloneWindowContent {}

  /// Content that AppKitNavigation knows how to show in a window of its own.
  ///
  /// Only the types that conform to ``StandaloneWindowContent`` inside AppKitNavigation conform to
  /// this protocol.
  @MainActor
  protocol PresentableStandaloneWindowContent: StandaloneWindowContent {
    /// The window that shows the content, or `nil` when a window controller has none.
    var appKitNavigationStandaloneWindow: NSWindow? { get }

    /// Brings the content on screen, in front of the app's other windows.
    func appKitNavigationShowWindow()

    /// Closes the content's window without asking its delegate.
    func appKitNavigationCloseWindow()
  }

  extension StandaloneWindowContent {
    /// The content as AppKitNavigation shows it and the window it shows it in, or `nil`, after
    /// reporting an issue, when there is no window to show.
    func presentableStandaloneContent() -> (
      content: any PresentableStandaloneWindowContent, window: NSWindow
    )? {
      guard let presentableContent = self as? any PresentableStandaloneWindowContent else {
        reportIssue(
          """
          Content of type '\(Self.self)' could not be shown.

          Only 'NSWindow', 'NSWindowController' and their subclasses can be shown in a window of \
          their own. Conforming other types to 'StandaloneWindowContent' is not supported.
          """
        )
        return nil
      }
      guard let window = presentableContent.appKitNavigationStandaloneWindow else {
        reportIssue(
          """
          Content of type '\(Self.self)' could not be shown.

          The window controller has no window. Give it one when creating it, or in its \
          'loadWindow()'.
          """
        )
        return nil
      }
      return (presentableContent, window)
    }
  }

  extension NSWindow: PresentableStandaloneWindowContent {
    var appKitNavigationStandaloneWindow: NSWindow? { self }

    func appKitNavigationShowWindow() {
      makeKeyAndOrderFront(nil)
    }

    func appKitNavigationCloseWindow() {
      appKitNavigationEndPresentedContent()
      close()
    }

    /// Ends the sheets attached to the window, and what the view controllers in it present, along
    /// with whatever those show in turn.
    ///
    /// Closing a window takes all of that off screen, but never tells whoever showed it, whose
    /// state would go on saying it is up.
    func appKitNavigationEndPresentedContent() {
      for sheet in sheets {
        sheet.appKitNavigationEndPresentedContent()
        if let viewController = sheet.contentViewController,
          let presentingViewController = viewController.presentingViewController
        {
          // NB: Ending the sheet would leave the view controller presented.
          presentingViewController.dismiss(viewController)
        } else {
          endSheet(sheet)
        }
      }
      // NB: From the frame view, which has the title bar's accessories in it as well.
      (contentView?.superview ?? contentView)?.appKitNavigationDismissPresentedViewControllers()
    }
  }

  extension NSView {
    /// Dismisses what the view controllers of this view and its subviews present, other than as a
    /// sheet of their window.
    fileprivate func appKitNavigationDismissPresentedViewControllers() {
      // NB: A view controller is its view's next responder. Its window need not know about it.
      if let viewController = nextResponder as? NSViewController {
        for presentedViewController in viewController.presentedViewControllers ?? [] {
          let view = presentedViewController.viewIfLoaded
          // NB: An animator of the app's own may have put it in this very window, which may be a
          //     sheet itself.
          guard view?.window === window || view?.window?.sheetParent == nil else { continue }
          view?.appKitNavigationDismissPresentedViewControllers()
          viewController.dismiss(presentedViewController)
        }
      }
      for subview in subviews {
        subview.appKitNavigationDismissPresentedViewControllers()
      }
    }
  }

  extension NSWindowController: PresentableStandaloneWindowContent {
    var appKitNavigationStandaloneWindow: NSWindow? { window }

    func appKitNavigationShowWindow() {
      showWindow(nil)
    }

    func appKitNavigationCloseWindow() {
      window?.appKitNavigationEndPresentedContent()
      close()
    }
  }

#endif

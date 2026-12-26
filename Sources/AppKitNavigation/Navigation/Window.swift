#if canImport(AppKit) && !targetEnvironment(macCatalyst)

  public import AppKit

  // MARK: - One window

  @MainActor
  extension NSObject {
    /// Shows a window while a binding to a Boolean value you provide is true.
    ///
    /// The window stands on its own next to the app's other windows, which go on taking input.
    /// Call this on an object that lives as long as the window may be open, such as the app
    /// delegate, the controller of another window or a view controller:
    ///
    /// ```swift
    /// window(isPresented: $model.isActivityWindowOpen) { [unowned self] in
    ///   ActivityWindowController(model: model.activity)
    /// }
    /// ```
    ///
    /// Setting the binding to `true` opens the window in front of the others, and setting it to
    /// `false` closes it, along with any sheet attached to it, without asking the window's
    /// delegate. When the user closes the window, the binding is set to `false`. A delegate whose
    /// `windowShouldClose(_:)` keeps the user from closing the window leaves the binding as it is,
    /// and so does minimizing the window. When the object this is called on goes away, the window
    /// closes.
    ///
    /// Return a window controller to have it kept alive while its window is open, or a window if
    /// it has no controller. A window does not keep its controller alive, so return the controller
    /// rather than its window. The closure runs each time the window opens: create the content
    /// there for a window that starts over, or return the same object every time for one that
    /// comes back the way the user left it.
    ///
    /// Setting the binding to `true` while the window is open changes nothing. To bring an open
    /// window to the front, bind its focus with ``AppKit/NSWindow/bind(focus:)``.
    ///
    /// Quitting the app closes its windows but leaves the binding as it is. An app that saves its
    /// model opens the same windows again the next time it is launched.
    ///
    /// - Parameters:
    ///   - isPresented: A binding to a Boolean value that determines whether the window is open.
    ///   - onDismiss: The closure to execute once the window has closed and left the screen.
    ///   - content: A closure that returns the window, or the window controller, to show.
    /// - Returns: A token that stops following the binding once cancelled. An open window then
    ///   stays until the user closes it.
    @discardableResult
    public func window<Content: StandaloneWindowContent>(
      isPresented: UIBinding<Bool>,
      onDismiss: (() -> Void)? = nil,
      content: @escaping () -> Content
    ) -> ObserveToken {
      bindPresentation(
        StandaloneWindowStyle<Content>(),
        item: isPresented.toOptionalUnit,
        id: { $0.id },
        onDismiss: onDismiss
      ) { _ in
        content()
      }
    }

    /// Shows a window while a binding to an optional item holds a value.
    ///
    /// The window behaves as with ``window(isPresented:onDismiss:content:)``. If the item's
    /// identity changes, the window closes, and once it has left the screen, a window for the new
    /// item opens. To have a window for each of several items at once, use
    /// ``windows(items:onDismiss:content:)``.
    ///
    /// - Parameters:
    ///   - item: A binding to an optional source of truth for the window. While it holds a value,
    ///     the value is passed to `content`. When the user closes the window, the binding is set
    ///     to `nil`.
    ///   - onDismiss: The closure to execute once the window has closed and left the screen.
    ///   - content: A closure that returns the window, or the window controller, to show for the
    ///     item.
    /// - Returns: A token that stops following the binding once cancelled.
    @discardableResult
    public func window<Item: Identifiable, Content: StandaloneWindowContent>(
      item: UIBinding<Item?>,
      onDismiss: (() -> Void)? = nil,
      content: @escaping (Item) -> Content
    ) -> ObserveToken {
      bindPresentation(
        StandaloneWindowStyle<Content>(), item: item, id: { $0.id }, onDismiss: onDismiss
      ) {
        content($0.wrappedValue)
      }
    }

    /// Shows a window while a binding to an optional item holds a value, passing the content a
    /// binding to the item.
    ///
    /// - Parameters:
    ///   - item: A binding to an optional source of truth for the window. While it holds a value,
    ///     a binding to the value is passed to `content`. When the user closes the window, the
    ///     binding is set to `nil`.
    ///   - onDismiss: The closure to execute once the window has closed and left the screen.
    ///   - content: A closure that returns the window, or the window controller, to show for the
    ///     item.
    /// - Returns: A token that stops following the binding once cancelled.
    @_disfavoredOverload
    @discardableResult
    public func window<Item: Identifiable, Content: StandaloneWindowContent>(
      item: UIBinding<Item?>,
      onDismiss: (() -> Void)? = nil,
      content: @escaping (UIBinding<Item>) -> Content
    ) -> ObserveToken {
      bindPresentation(
        StandaloneWindowStyle<Content>(),
        item: item,
        id: { $0.id },
        onDismiss: onDismiss,
        content: content
      )
    }

    /// Shows a window while a binding to an optional item holds a value, telling items apart by
    /// the identifier at a key path.
    ///
    /// - Parameters:
    ///   - item: A binding to an optional source of truth for the window. While it holds a value,
    ///     the value is passed to `content`. When the user closes the window, the binding is set
    ///     to `nil`.
    ///   - id: The key path to the item's identifier. When it changes, the window closes, and once
    ///     it has left the screen, a window for the new item opens.
    ///   - onDismiss: The closure to execute once the window has closed and left the screen.
    ///   - content: A closure that returns the window, or the window controller, to show for the
    ///     item.
    /// - Returns: A token that stops following the binding once cancelled.
    @discardableResult
    public func window<Item, Identifier: Hashable, Content: StandaloneWindowContent>(
      item: UIBinding<Item?>,
      id: KeyPath<Item, Identifier>,
      onDismiss: (() -> Void)? = nil,
      content: @escaping (Item) -> Content
    ) -> ObserveToken {
      bindPresentation(
        StandaloneWindowStyle<Content>(),
        item: item,
        id: { $0[keyPath: id] },
        onDismiss: onDismiss
      ) {
        content($0.wrappedValue)
      }
    }

    /// Shows a window while a binding to an optional item holds a value, telling items apart by
    /// the identifier at a key path and passing the content a binding to the item.
    ///
    /// - Parameters:
    ///   - item: A binding to an optional source of truth for the window. While it holds a value,
    ///     a binding to the value is passed to `content`. When the user closes the window, the
    ///     binding is set to `nil`.
    ///   - id: The key path to the item's identifier. When it changes, the window closes, and once
    ///     it has left the screen, a window for the new item opens.
    ///   - onDismiss: The closure to execute once the window has closed and left the screen.
    ///   - content: A closure that returns the window, or the window controller, to show for the
    ///     item.
    /// - Returns: A token that stops following the binding once cancelled.
    @_disfavoredOverload
    @discardableResult
    public func window<Item, Identifier: Hashable, Content: StandaloneWindowContent>(
      item: UIBinding<Item?>,
      id: KeyPath<Item, Identifier>,
      onDismiss: (() -> Void)? = nil,
      content: @escaping (UIBinding<Item>) -> Content
    ) -> ObserveToken {
      bindPresentation(
        StandaloneWindowStyle<Content>(),
        item: item,
        id: { $0[keyPath: id] },
        onDismiss: onDismiss,
        content: content
      )
    }
  }

  // MARK: - Style

  /// Shows content in a window of its own, which nothing else in the app waits for.
  @MainActor
  struct StandaloneWindowStyle<Content: StandaloneWindowContent>: PresentationStyle {
    func begin(
      _ content: Content,
      transaction: UITransaction,
      didEnd: @escaping @MainActor () -> Void
    ) {
      guard let (presentableContent, window) = content.presentableStandaloneContent() else {
        didEnd()
        return
      }
      window.appKitNavigationKeepWhenClosed()
      // NB: Only closing the window ends it. A window that is minimized, or that belongs to a
      //     hidden app, is off screen as well, but still open.
      WindowCloseObserver.observe(window, didClose: didEnd)
      presentableContent.appKitNavigationShowWindow()
    }

    func end(_ content: Content, transaction: UITransaction) {
      // NB: Content that could not be shown has already ended.
      (content as? any PresentableStandaloneWindowContent)?.appKitNavigationCloseWindow()
    }
  }

#endif

#if canImport(AppKit) && !targetEnvironment(macCatalyst)

  import AppKit
  import SwiftNavigation

  /// Shows a window for each element of a collection that a binding holds: one for every call of
  /// `windows`, kept alive by the object it was called on.
  ///
  /// Elements are told apart by their identifiers. Each one has a ``BindingPresenter`` of its own,
  /// which follows that element alone: it closes the window when the element leaves the
  /// collection, and removes the element when the user closes the window. All this presenter does
  /// is make one for every identifier it has not seen yet.
  @MainActor
  final class WindowCollectionPresenter<
    Data: RandomAccessCollection & RangeReplaceableCollection,
    Identifier: Hashable,
    Content: StandaloneWindowContent
  >: NSObject {
    private let items: UIBinding<Data>
    private let id: KeyPath<Data.Element, Identifier>
    private let onDismiss: ((Identifier) -> Void)?
    private let content: (UIBinding<Data.Element>) -> Content
    private weak var owner: NSObject?
    /// The tokens of the windows that are open, or on their way out.
    private var windowTokens: [Identifier: ObserveToken] = [:]
    private var observation: ObserveToken?

    init(
      items: UIBinding<Data>,
      id: KeyPath<Data.Element, Identifier>,
      owner: NSObject,
      onDismiss: ((Identifier) -> Void)?,
      content: @escaping (UIBinding<Data.Element>) -> Content
    ) {
      self.items = items
      self.id = id
      self.owner = owner
      self.onDismiss = onDismiss
      self.content = content
      super.init()
    }

    /// Opens the windows of the elements the collection holds now, and starts following it.
    func startFollowing() -> ObserveToken {
      let updates = observe { [weak self] in
        self?.openMissingWindows()
      }
      // NB: Held here as well as by the caller, who may well drop it.
      let observation = ObserveToken { [weak self] in
        updates.cancel()
        MainActor.runOnMainThread {
          self?.stopFollowing()
        }
      }
      self.observation = observation
      return observation
    }

    private func openMissingWindows() {
      let identifiers = items.wrappedValue.map { $0[keyPath: id] }
      WindowFocusBatch.run {
        for identifier in identifiers where windowTokens[identifier] == nil {
          openWindow(for: identifier)
        }
      }
    }

    private func openWindow(for identifier: Identifier) {
      guard let owner else { return }
      let token = owner.bindPresentation(
        StandaloneWindowStyle<Content>(),
        item: items[dynamicMember: \Data.[elementWith: identifier, at: id]],
        id: { [id] in $0[keyPath: id] },
        onDismiss: onDismiss.map { onDismiss in { onDismiss(identifier) } },
        onRunningEmpty: { [weak self] in self?.windowTokens[identifier] = nil },
        content: content
      )
      // NB: Cancelled already when there was no window to show for the element.
      if !token.isCancelled {
        windowTokens[identifier] = token
      }
    }

    /// Leaves the windows that are open to the user, who still removes an element by closing its
    /// window.
    private func stopFollowing() {
      let tokens = windowTokens.values
      windowTokens = [:]
      for token in tokens {
        token.cancel()
      }
      owner?.removeAppKitNavigationPresenter(self)
    }
  }

  extension RangeReplaceableCollection {
    /// The first element with the given identifier. Setting it to `nil` removes every element with
    /// that identifier.
    fileprivate subscript<Identifier: Hashable>(
      elementWith identifier: Identifier, at id: KeyPath<Element, Identifier>
    ) -> Element? {
      get { first { $0[keyPath: id] == identifier } }
      set {
        guard let newValue else {
          removeAll { $0[keyPath: id] == identifier }
          return
        }
        guard let index = firstIndex(where: { $0[keyPath: id] == identifier }) else { return }
        replaceSubrange(index..<self.index(after: index), with: CollectionOfOne(newValue))
      }
    }
  }

#endif

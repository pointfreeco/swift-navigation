#if canImport(AppKit) && !targetEnvironment(macCatalyst)
  import AppKit
  import AppKitNavigation
  import Testing

  /// A binding's token is `Sendable`, so whoever holds it may cancel it off the main thread — an
  /// actor, or a background object that outlives the control and lets go of the token last.
  @Suite struct OffMainThreadCancellationTests {
    @Test(
      "cancelling a binding's token off the main thread does not crash",
      arguments: BoundControl.allCases
    )
    func cancellingOffTheMainThread(_ boundControl: BoundControl) async {
      await #expect(processExitsWith: .success) { [boundControl] in
        let token = await MainActor.run { boundControl.makeBinding() }
        await Task.detached { token.cancel() }.value
        // NB: Lets whatever the cancellation leaves for the main thread run before the process
        //     exits.
        await MainActor.run {}
      }
    }
  }

  /// Cancels `token` on a thread of its own, holding the main thread until it is done, so that
  /// whatever the cancellation leaves for the main thread waits until the caller lets it run.
  @MainActor
  func cancelOnAnotherThread(_ token: ObserveToken) {
    let isCancelled = DispatchSemaphore(value: 0)
    Thread {
      token.cancel()
      isCancelled.signal()
    }
    .start()
    isCancelled.wait()
  }

  /// Lets the work queued on the main queue so far run.
  @MainActor
  func runMainQueue() async {
    await withCheckedContinuation { continuation in
      DispatchQueue.main.async {
        continuation.resume()
      }
    }
  }

  /// Waits until the main run loop has run out of work three times over.
  ///
  /// Tables settle their selection, and bindings look for a row they are missing, when the run
  /// loop is about to wait. How long that takes depends on what else is running, so a test that
  /// slept instead failed on a busy machine. Once is not enough: settling the selection gives the
  /// bindings work to do, and what they do may have to settle in turn.
  @MainActor
  func waitUntilMainRunLoopIsIdle() async {
    for _ in 0..<3 {
      await withCheckedContinuation { continuation in
        let observer = CFRunLoopObserverCreateWithHandler(
          nil, CFRunLoopActivity.beforeWaiting.rawValue, false, CFIndex.max
        ) { _, _ in
          continuation.resume()
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
      }
    }
  }

  /// A control whose binding takes apart something only the main thread may touch when its token
  /// is cancelled.
  enum BoundControl: String, CaseIterable, Codable, Sendable {
    case slider
    case progressIndicator
    case popUpButton
    case textView
    case tableView
    case tableViewContextMenu
    case tableViewFocus
    case outlineView
    case collectionView
    case savePanel
    case openPanel
    case window
    case windows
    case windowFocus

    /// The controls whose bindings are in place, kept alive so that the token is cancelled while
    /// its control is still around.
    @MainActor private static var boundControls: [NSObject] = []

    /// Binds a new control of this kind and returns the binding's token.
    @MainActor
    func makeBinding() -> ObserveToken {
      let control: NSObject
      let token: ObserveToken
      switch self {
      case .slider:
        @UIBinding var value: Float = 0
        let slider = NSSlider()
        token = slider.bind(value: $value)
        control = slider
      case .progressIndicator:
        @UIBinding var isAnimated = false
        let progressIndicator = NSProgressIndicator()
        token = progressIndicator.bind(isAnimated: $isAnimated)
        control = progressIndicator
      case .popUpButton:
        @UIBinding var choice = "first"
        let popUpButton = NSPopUpButton()
        popUpButton.addItems(withTitles: ["first", "second"])
        token = popUpButton.bind(selection: $choice, options: ["first", "second"])
        control = popUpButton
      case .textView:
        @UIBinding var text = ""
        let textView = NSTextView()
        token = textView.bind(text: $text)
        control = textView
      case .tableView:
        @UIBinding var selection: Int?
        let tableView = NSTableView()
        token = tableView.bind(
          selection: $selection, row: { _ in nil }, itemIdentifier: { _ in nil }
        )
        control = tableView
      case .tableViewContextMenu:
        let tableView = NSTableView()
        token = tableView.contextMenu(itemIdentifier: { $0 }, update: { _, _ in })
        control = tableView
      case .tableViewFocus:
        @UIBinding var isFocused = false
        let tableView = NSTableView()
        token = tableView.bind(focus: $isFocused)
        control = tableView
      case .outlineView:
        @UIBinding var expandedItems: Set<Int> = []
        let outlineView = NSOutlineView()
        token = outlineView.bind(expandedItems: $expandedItems, itemIdentifier: { _ in nil })
        control = outlineView
      case .collectionView:
        @UIBinding var selection: Set<Int> = []
        let collectionView = NSCollectionView()
        token = collectionView.bind(
          selection: $selection, indexPath: { _ in nil }, itemIdentifier: { _ in nil }
        )
        control = collectionView
      case .savePanel:
        @UIBinding var url: URL?
        let savePanel = NSSavePanel()
        token = savePanel.bind(url: $url)
        control = savePanel
      case .openPanel:
        @UIBinding var urls: [URL] = []
        let openPanel = NSOpenPanel()
        token = openPanel.bind(urls: $urls)
        control = openPanel
      case .window:
        @UIBinding var isPresented = true
        let owner = NSObject()
        token = owner.window(isPresented: $isPresented) { NSWindow() }
        control = owner
      case .windows:
        @UIBinding var identifiers = [1, 2]
        let owner = NSObject()
        token = owner.windows(items: $identifiers, id: \.self) { _ in NSWindow() }
        control = owner
      case .windowFocus:
        // NB: Still waiting for its window to be shown when the token is cancelled.
        @UIBinding var isFocused = true
        let window = NSWindow()
        token = window.bind(focus: $isFocused)
        control = window
      }
      Self.boundControls.append(control)
      return token
    }
  }
#endif

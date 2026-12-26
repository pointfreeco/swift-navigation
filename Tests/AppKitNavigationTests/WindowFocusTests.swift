#if canImport(AppKit) && !targetEnvironment(macCatalyst)
  import AppKit
  import AppKitNavigation
  import XCTest

  /// The focus of windows, bound with `bind(focus:equals:)` and `bind(focus:)`.
  ///
  /// The process that runs the tests is not the active app, so AppKit gives none of its windows the
  /// keyboard. ``KeyboardFocus`` stands in for that part: it decides which window is the key window
  /// and posts the notifications AppKit posts, with everything in the state AppKit has it in then.
  final class WindowFocusTests: XCTestCase {
    private enum Pane: Hashable {
      case library
      case activity
      case settings
    }

    override func setUp() {
      super.setUp()
      MainActor.assumeIsolated {
        _ = NSApplication.shared
      }
    }

    // MARK: - From the window to the state

    @MainActor
    func testTheStateFollowsTheKeyWindow() {
      let focus = KeyboardFocus()
      let library = makeWindow(focus)
      let activity = makeWindow(focus)
      let unbound = makeWindow(focus)
      @UIBinding var focusedPane: Pane?
      library.bind(focus: $focusedPane, equals: .library)
      activity.bind(focus: $focusedPane, equals: .activity)
      settle()
      XCTAssertNil(focusedPane)

      library.makeKeyAndOrderFront(nil)
      settle()
      XCTAssertEqual(focusedPane, .library)

      activity.makeKeyAndOrderFront(nil)
      settle()
      XCTAssertEqual(focusedPane, .activity)

      unbound.makeKeyAndOrderFront(nil)
      settle()
      XCTAssertNil(focusedPane, "A window that lost focus to one that is not bound is still named")
    }

    @MainActor
    func testLeavingTheAppClearsTheStateAndComingBackRestoresIt() {
      let focus = KeyboardFocus()
      let library = makeWindow(focus)
      @UIBinding var isFocused = false
      library.bind(focus: $isFocused)
      library.makeKeyAndOrderFront(nil)
      settle()
      XCTAssertTrue(isFocused)

      focus.deactivateApp()
      settle()
      XCTAssertFalse(isFocused)

      focus.activateApp()
      settle()
      XCTAssertTrue(isFocused)
    }

    @MainActor
    func testClosingTheWindowClearsTheState() {
      let focus = KeyboardFocus()
      let library = makeWindow(focus)
      @UIBinding var isFocused = false
      library.bind(focus: $isFocused)
      library.makeKeyAndOrderFront(nil)
      settle()
      XCTAssertTrue(isFocused)

      library.close()

      settle()
      XCTAssertFalse(isFocused)
    }

    @MainActor
    func testAWindowKeepsFocusWhileItsSheetHasTheKeyboard() {
      let focus = KeyboardFocus()
      let library = makeWindow(focus)
      let sheet = makeWindow(focus)
      let activity = makeWindow(focus)
      let model = FocusHistory<Pane>()
      @UIBindable var bindableModel = model
      library.bind(focus: $bindableModel.focused, equals: .library)
      activity.bind(focus: $bindableModel.focused, equals: .activity)
      library.makeKeyAndOrderFront(nil)
      library.beginSheet(sheet) { _ in }
      XCTAssertTrue(waitUntil { library.attachedSheet === sheet }, "The sheet never appeared")

      focus.makeKey(sheet)
      settle()
      XCTAssertEqual(
        model.history, [.library], "The sheet took the focus from its window, if only for a moment"
      )

      focus.makeKey(library)
      settle()
      XCTAssertEqual(
        model.history, [.library], "The window lost the focus as its sheet gave it back"
      )
      focus.makeKey(sheet)

      activity.makeKeyAndOrderFront(nil)
      settle()
      XCTAssertEqual(model.focused, .activity)

      library.endSheet(sheet)
      XCTAssertTrue(waitUntil { library.attachedSheet == nil })
    }

    @MainActor
    func testBindingAWindowThatHasFocusSetsTheState() {
      let focus = KeyboardFocus()
      let library = makeWindow(focus)
      library.makeKeyAndOrderFront(nil)
      @UIBinding var isFocused = false
      library.bind(focus: $isFocused)
      settle()
      XCTAssertTrue(isFocused, "The state does not know which window has the focus")
    }

    /// The state asked for another window before this one was bound, which is not to be forgotten.
    @MainActor
    func testBindingAWindowThatHasFocusLeavesAStateThatNamesAnotherAlone() {
      let focus = KeyboardFocus()
      let library = makeWindow(focus)
      let activity = makeWindow(focus)
      activity.orderFront(nil)
      library.makeKeyAndOrderFront(nil)
      @UIBinding var focusedPane: Pane? = .activity
      library.bind(focus: $focusedPane, equals: .library)
      settle()
      XCTAssertEqual(focusedPane, .activity)

      activity.bind(focus: $focusedPane, equals: .activity)
      settle()
      XCTAssertEqual(focus.keyWindow, activity)
      XCTAssertEqual(focusedPane, .activity)
    }

    // MARK: - From the state to the window

    @MainActor
    func testSettingTheStateBringsTheWindowToTheFront() {
      let focus = KeyboardFocus()
      let library = makeWindow(focus)
      let activity = makeWindow(focus)
      @UIBinding var focusedPane: Pane?
      library.bind(focus: $focusedPane, equals: .library)
      activity.bind(focus: $focusedPane, equals: .activity)
      library.makeKeyAndOrderFront(nil)
      activity.makeKeyAndOrderFront(nil)

      focusedPane = .library

      XCTAssertTrue(waitUntil { focus.keyWindow === library }, "The window never got the focus")
      settle()
      XCTAssertEqual(focusedPane, .library)
      XCTAssertEqual(focus.keyWindow, library)
    }

    @MainActor
    func testSettingTheStateRestoresAMinimizedWindow() {
      let focus = KeyboardFocus()
      let library = makeWindow(focus)
      @UIBinding var isFocused = false
      library.bind(focus: $isFocused)
      library.makeKeyAndOrderFront(nil)
      focus.makeKey(nil)
      library.miniaturize(nil)
      XCTAssertTrue(waitUntil { library.isMiniaturized }, "The window was never minimized")
      XCTAssertFalse(isFocused)

      isFocused = true

      XCTAssertTrue(waitUntil { !library.isMiniaturized && focus.keyWindow === library })
      XCTAssertTrue(isFocused)
    }

    @MainActor
    func testClearingTheStateLeavesTheWindowsAsTheyAre() {
      let focus = KeyboardFocus()
      let library = makeWindow(focus)
      @UIBinding var isFocused = false
      library.bind(focus: $isFocused)
      library.makeKeyAndOrderFront(nil)

      isFocused = false
      settle()

      XCTAssertEqual(focus.keyWindow, library)
      XCTAssertTrue(library.isVisible)
    }

    @MainActor
    func testAWindowReceivesFocusOnceItIsShown() {
      let focus = KeyboardFocus()
      let library = makeWindow(focus)
      let activity = makeWindow(focus)
      activity.makeKeyAndOrderFront(nil)
      @UIBinding var isFocused = true
      library.bind(focus: $isFocused)
      settle()
      XCTAssertFalse(library.isVisible, "Binding its focus opened a window")
      XCTAssertTrue(isFocused)

      library.orderFront(nil)

      XCTAssertTrue(waitUntil { focus.keyWindow === library }, "The window never got the focus")
      XCTAssertTrue(isFocused)
    }

    @MainActor
    func testARequestThatIsTakenBackIsForgotten() {
      let focus = KeyboardFocus()
      let library = makeWindow(focus)
      let activity = makeWindow(focus)
      activity.makeKeyAndOrderFront(nil)
      @UIBinding var isFocused = true
      library.bind(focus: $isFocused)
      isFocused = false
      settle()

      library.orderFront(nil)
      settle()

      XCTAssertEqual(focus.keyWindow, activity)
      XCTAssertFalse(isFocused)
    }

    // MARK: - While another app is active

    @MainActor
    func testAWindowBroughtForwardInTheBackgroundReceivesFocusWithTheApp() {
      let focus = KeyboardFocus()
      let library = makeWindow(focus)
      let activity = makeWindow(focus)
      @UIBinding var focusedPane: Pane?
      library.bind(focus: $focusedPane, equals: .library)
      activity.bind(focus: $focusedPane, equals: .activity)
      activity.makeKeyAndOrderFront(nil)
      library.makeKeyAndOrderFront(nil)
      focus.deactivateApp()
      settle()
      XCTAssertNil(focusedPane)

      focusedPane = .activity
      XCTAssertTrue(waitUntil { focus.frontWindow === activity }, "It never came to the front")
      XCTAssertEqual(focusedPane, .activity, "The request was dropped before the app was active")

      focus.activateApp()
      settle()
      XCTAssertEqual(focusedPane, .activity)
      XCTAssertEqual(focus.keyWindow, activity)
    }

    /// A hidden app has no window on screen, but its windows are still open.
    @MainActor
    func testAWindowAskedForWhileTheAppIsHiddenReceivesFocusWithTheApp() {
      let focus = KeyboardFocus()
      let library = makeWindow(focus)
      let activity = makeWindow(focus)
      let closed = makeWindow(focus)
      @UIBinding var focusedPane: Pane?
      library.bind(focus: $focusedPane, equals: .library)
      activity.bind(focus: $focusedPane, equals: .activity)
      closed.bind(focus: $focusedPane, equals: .settings)
      library.makeKeyAndOrderFront(nil)
      activity.makeKeyAndOrderFront(nil)
      focus.hideApp()
      settle()
      XCTAssertNil(focusedPane)

      focusedPane = .library
      settle()
      focus.activateApp()
      settle()
      XCTAssertEqual(focus.keyWindow, library, "The window that was asked for stayed in the back")
      XCTAssertEqual(focusedPane, .library)

      focus.hideApp()
      focusedPane = .settings
      settle()
      XCTAssertFalse(closed.isVisible, "Asking for its focus opened a window")
    }

    @MainActor
    func testChoosingAnotherWindowWhenComingBackDropsTheRequest() {
      let focus = KeyboardFocus()
      let library = makeWindow(focus)
      let unbound = makeWindow(focus)
      @UIBinding var isFocused = false
      library.bind(focus: $isFocused)
      library.makeKeyAndOrderFront(nil)
      unbound.makeKeyAndOrderFront(nil)
      focus.deactivateApp()
      isFocused = true
      XCTAssertTrue(waitUntil { focus.frontWindow === library }, "It never came to the front")

      focus.activateApp(clicking: unbound)

      settle()
      XCTAssertFalse(isFocused, "The state names a window that does not have the focus")
    }

    @MainActor
    func testClosingAWindowThatWaitsForTheAppDropsTheRequest() {
      let focus = KeyboardFocus()
      let library = makeWindow(focus)
      @UIBinding var isFocused = false
      library.bind(focus: $isFocused)
      library.orderFront(nil)
      focus.deactivateApp()
      isFocused = true
      XCTAssertTrue(waitUntil { focus.frontWindow === library }, "It never came to the front")

      library.close()

      settle()
      XCTAssertFalse(isFocused)
    }

    // MARK: - Together with 'windows(items:)'

    /// The way an app opens a window for an item, or brings the one it has to the front.
    @MainActor
    func testOpeningAnItemAgainBringsItsWindowToTheFront() {
      let focus = KeyboardFocus()
      let host = NSObject()
      @UIBinding var openPanes: [Pane] = []
      @UIBinding var focusedPane: Pane?
      func open(_ pane: Pane) {
        if !openPanes.contains(pane) {
          openPanes.append(pane)
        }
        focusedPane = pane
      }
      var windows: [Pane: NSWindow] = [:]
      host.windows(items: $openPanes, id: \.self) { pane in
        let window = self.makeWindow(focus)
        window.bind(focus: $focusedPane, equals: pane)
        windows[pane] = window
        return window
      }

      open(.library)
      XCTAssertTrue(waitUntil { windows[.library] != nil && focus.keyWindow === windows[.library] })
      open(.activity)
      settle()
      XCTAssertTrue(
        waitUntil { windows[.activity] != nil && focus.keyWindow === windows[.activity] }
      )
      XCTAssertEqual(focusedPane, .activity)
      open(.library)
      XCTAssertTrue(waitUntil { focus.keyWindow === windows[.library] }, "It stayed in the back")
      XCTAssertEqual(focusedPane, .library)

      focus.deactivateApp()
      open(.library)
      XCTAssertTrue(waitUntil { focus.frontWindow === windows[.library] })
      XCTAssertEqual(focusedPane, .library)
      XCTAssertEqual(windows.count, 2)
    }

    @MainActor
    func testOfSeveralWindowsOpenedTogetherTheOneTheStateNamesHasFocus() {
      for isAppActive in [true, false] {
        let focus = KeyboardFocus()
        if !isAppActive {
          focus.deactivateApp()
        }
        let host = NSObject()
        @UIBinding var openPanes: [Pane] = [.library, .activity, .settings]
        @UIBinding var focusedPane: Pane? = .activity
        var windows: [Pane: NSWindow] = [:]

        host.windows(items: $openPanes, id: \.self) { pane in
          let window = self.makeWindow(focus)
          window.bind(focus: $focusedPane, equals: pane)
          windows[pane] = window
          return window
        }
        settle()

        XCTAssertEqual(windows.values.filter(\.isVisible).count, 3)
        XCTAssertEqual(focusedPane, .activity, "app active: \(isAppActive)")
        XCTAssertEqual(focus.frontWindow, windows[.activity], "app active: \(isAppActive)")
        focus.activateApp()
        settle()
        XCTAssertEqual(focusedPane, .activity)
      }
    }

    @MainActor
    func testOfSeveralWindowsOpenedTogetherTheLastHasFocusWhenTheStateNamesNone() {
      let focus = KeyboardFocus()
      let host = NSObject()
      @UIBinding var openPanes: [Pane] = [.library, .activity]
      @UIBinding var focusedPane: Pane?
      host.windows(items: $openPanes, id: \.self) { pane in
        let window = self.makeWindow(focus)
        window.bind(focus: $focusedPane, equals: pane)
        return window
      }
      settle()

      XCTAssertEqual(focusedPane, .activity)
    }

    /// The state may ask for a window that is open in the same go as it opens another one.
    @MainActor
    func testOpeningAWindowDoesNotUndoARequestMadeTogetherWithIt() {
      for asksFirst in [true, false] {
        let focus = KeyboardFocus()
        let host = NSObject()
        @UIBinding var openPanes: [Pane] = [.library, .activity]
        @UIBinding var focusedPane: Pane?
        var windows: [Pane: NSWindow] = [:]
        host.windows(items: $openPanes, id: \.self) { pane in
          let window = self.makeWindow(focus)
          window.bind(focus: $focusedPane, equals: pane)
          windows[pane] = window
          return window
        }
        settle()
        XCTAssertEqual(focusedPane, .activity)

        if asksFirst { focusedPane = .library }
        openPanes.append(.settings)
        if !asksFirst { focusedPane = .library }
        XCTAssertTrue(waitUntil { windows[.settings]?.isVisible == true }, "It never opened")
        settle()

        XCTAssertEqual(focusedPane, .library, "asked before opening: \(asksFirst)")
        XCTAssertEqual(focus.keyWindow, windows[.library], "asked before opening: \(asksFirst)")
      }
    }

    /// Each window may well be shown through a binding of its own.
    @MainActor
    func testOfWindowsWithBindingsOfTheirOwnTheOneTheStateNamesHasFocus() {
      for isAppActive in [true, false] {
        let focus = KeyboardFocus()
        if !isAppActive {
          focus.deactivateApp()
        }
        let host = NSObject()
        let library = makeWindow(focus)
        let activity = makeWindow(focus)
        @UIBinding var isLibraryOpen = true
        @UIBinding var isActivityOpen = true
        @UIBinding var focusedPane: Pane? = .library
        host.window(isPresented: $isLibraryOpen) {
          library.bind(focus: $focusedPane, equals: .library)
          return library
        }
        host.window(isPresented: $isActivityOpen) {
          activity.bind(focus: $focusedPane, equals: .activity)
          return activity
        }
        settle()

        XCTAssertEqual(focusedPane, .library, "app active: \(isAppActive)")
        XCTAssertEqual(focus.frontWindow, library, "app active: \(isAppActive)")
        focus.activateApp()
        settle()
        XCTAssertEqual(focusedPane, .library, "app active: \(isAppActive)")
        XCTAssertEqual(focus.keyWindow, library, "app active: \(isAppActive)")
      }
    }

    /// What the binding writes comes back to it a moment later, by when the user may have moved on.
    @MainActor
    func testTheStateFollowingTheUserDoesNotBringAWindowBack() {
      let focus = KeyboardFocus()
      let library = makeWindow(focus)
      let activity = makeWindow(focus)
      @UIBinding var focusedPane: Pane?
      library.bind(focus: $focusedPane, equals: .library)
      activity.bind(focus: $focusedPane, equals: .activity)
      for _ in 0..<5 {
        library.makeKeyAndOrderFront(nil)
        activity.makeKeyAndOrderFront(nil)
        library.makeKeyAndOrderFront(nil)
        _ = waitUntil { focusedPane == .library }
        activity.makeKeyAndOrderFront(nil)
        settle()
        XCTAssertEqual(focus.keyWindow, activity, "The binding took the focus back")
        XCTAssertEqual(focusedPane, .activity)
      }
    }

    // MARK: - Lifetime

    @MainActor
    func testBindingAgainReplacesThePreviousBinding() {
      let focus = KeyboardFocus()
      let library = makeWindow(focus)
      @UIBinding var isFirstFocused = false
      @UIBinding var isSecondFocused = false
      library.bind(focus: $isFirstFocused)
      library.bind(focus: $isSecondFocused)

      library.makeKeyAndOrderFront(nil)
      settle()
      XCTAssertFalse(isFirstFocused)
      XCTAssertTrue(isSecondFocused)

      library.unbindFocus()
      focus.makeKey(nil)
      settle()
      XCTAssertTrue(isSecondFocused, "The state changed after its binding was removed")
    }

    @MainActor
    func testTheBindingDoesNotKeepItsWindowAlive() {
      weak var releasedWindow: NSWindow?
      @UIBinding var isFocused = true
      autoreleasepool {
        let window = NSWindow()
        window.isReleasedWhenClosed = false
        window.bind(focus: $isFocused)
        releasedWindow = window
      }

      XCTAssertTrue(waitUntil { releasedWindow == nil }, "The binding keeps the window alive")
    }

    /// Quitting takes the focus from every window, which is not the user leaving them.
    @MainActor
    func testQuittingLeavesTheStateAsItIs() {
      let focus = KeyboardFocus()
      let library = makeWindow(focus)
      @UIBinding var isFocused = false
      library.bind(focus: $isFocused)
      library.makeKeyAndOrderFront(nil)
      settle()

      NotificationCenter.default.post(
        name: NSApplication.willTerminateNotification, object: NSApplication.shared
      )
      library.close()

      settle()
      XCTAssertTrue(isFocused)
    }

    // MARK: - Support

    @MainActor
    private func makeWindow(_ focus: KeyboardFocus) -> NSWindow {
      let window = FocusableWindow(
        contentRect: NSRect(x: 0, y: 0, width: 240, height: 160),
        styleMask: [.titled, .closable, .miniaturizable],
        backing: .buffered,
        defer: false
      )
      window.isReleasedWhenClosed = false
      window.keyboardFocus = focus
      addTeardownBlock { @MainActor in
        window.close()
      }
      return window
    }
  }

  /// Records every value the focused window's state has had.
  @Observable
  private final class FocusHistory<Value> {
    var focused: Value? {
      didSet { history.append(focused) }
    }
    private(set) var history: [Value?] = []
  }

  /// Decides which window is the key window in place of AppKit.
  @MainActor
  private final class KeyboardFocus {
    private(set) weak var keyWindow: NSWindow?
    /// The window that knows it is the key window. The one that loses the focus is told before the
    /// one that gains it knows.
    fileprivate private(set) weak var informedKeyWindow: NSWindow?
    /// The window that is in front, which becomes the key window when the app becomes active.
    private(set) weak var frontWindow: NSWindow?
    private var isAppActive = true
    fileprivate private(set) var isAppHidden = false

    func bringForward(_ window: NSWindow) {
      // NB: Ordering a window of a hidden app in shows the app, without making it active.
      unhideApp()
      frontWindow = window
      if isAppActive {
        makeKey(window)
      }
    }

    func makeKey(_ window: NSWindow?) {
      let previousWindow = keyWindow
      guard previousWindow !== window else { return }
      keyWindow = window
      informedKeyWindow = nil
      if let previousWindow {
        NotificationCenter.default.post(
          name: NSWindow.didResignKeyNotification, object: previousWindow
        )
      }
      informedKeyWindow = window
      if let window {
        NotificationCenter.default.post(name: NSWindow.didBecomeKeyNotification, object: window)
      }
    }

    func deactivateApp() {
      isAppActive = false
      makeKey(nil)
    }

    func hideApp() {
      NotificationCenter.default.post(
        name: NSApplication.willHideNotification, object: NSApplication.shared
      )
      isAppHidden = true
      deactivateApp()
    }

    private func unhideApp() {
      guard isAppHidden else { return }
      isAppHidden = false
      NotificationCenter.default.post(
        name: NSApplication.didUnhideNotification, object: NSApplication.shared
      )
    }

    func activateApp(clicking window: NSWindow? = nil) {
      unhideApp()
      isAppActive = true
      if let window {
        frontWindow = window
      }
      makeKey(frontWindow)
    }

    func windowDidClose(_ window: NSWindow) {
      if frontWindow === window {
        frontWindow = nil
      }
      if keyWindow === window {
        makeKey(nil)
      }
    }
  }

  private final class FocusableWindow: NSWindow {
    var keyboardFocus: KeyboardFocus?

    override var isKeyWindow: Bool { keyboardFocus?.informedKeyWindow === self }

    override var isVisible: Bool { super.isVisible && keyboardFocus?.isAppHidden != true }

    override func makeKeyAndOrderFront(_ sender: Any?) {
      super.makeKeyAndOrderFront(sender)
      keyboardFocus?.bringForward(self)
    }

    override func close() {
      super.close()
      keyboardFocus?.windowDidClose(self)
    }
  }
#endif

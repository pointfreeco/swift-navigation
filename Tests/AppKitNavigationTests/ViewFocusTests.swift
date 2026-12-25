#if canImport(AppKit) && !targetEnvironment(macCatalyst)
  import AppKit
  import AppKitNavigation
  import Testing

  /// A view whose focus is bound writes to the binding when it becomes its window's first responder
  /// or stops being it, and takes or gives up focus when the binding changes.
  @MainActor
  @Suite struct ViewFocusTests {
    @Test("focusing a view writes its value", arguments: ViewKind.allCases)
    func focusingAViewWritesItsValue(_ viewKind: ViewKind) {
      let form = Form()
      let view = viewKind.makeView()
      form.add(view)
      @UIBinding var focus: Focus? = nil
      view.bind(focus: $focus, equals: .first)

      form.window.makeFirstResponder(view)

      #expect(focus == .first)
    }

    @Test("a view that loses focus writes nil back", arguments: ViewKind.allCases)
    func losingFocusWritesNilBack(_ viewKind: ViewKind) throws {
      let form = Form()
      let view = viewKind.makeView()
      form.add(view)
      @UIBinding var focus: Focus? = nil
      view.bind(focus: $focus, equals: .first)
      form.window.makeFirstResponder(view)
      try #require(focus == .first, "The view never reported gaining focus")

      form.window.makeFirstResponder(nil)

      #expect(focus == nil)
    }

    /// Both views report the move, in an order that depends on which was bound first, so focus goes
    /// there and back.
    @Test("moving focus between two bound views leaves the value of the one that has it")
    func movingFocusBetweenBoundViews() {
      let form = Form()
      let tableView = ViewKind.tableView.makeView()
      let textView = ViewKind.textView.makeView()
      form.add(tableView)
      form.add(textView)
      @UIBinding var focus: Focus? = nil
      tableView.bind(focus: $focus, equals: .first)
      textView.bind(focus: $focus, equals: .second)
      form.window.makeFirstResponder(tableView)

      form.window.makeFirstResponder(textView)
      #expect(focus == .second)

      form.window.makeFirstResponder(tableView)
      #expect(focus == .first)
    }

    @Test("setting the binding moves focus to the view", arguments: ViewKind.allCases)
    func settingTheBindingFocusesTheView(_ viewKind: ViewKind) async {
      let form = Form()
      let otherView = FocusableCustomView()
      let view = viewKind.makeView()
      form.add(otherView)
      form.add(view)
      @UIBinding var focus: Focus? = nil
      otherView.bind(focus: $focus, equals: .first)
      view.bind(focus: $focus, equals: .second)
      form.window.makeFirstResponder(otherView)

      focus = .second
      await runMainQueue()

      #expect(form.window.firstResponder === view)
      #expect(focus == .second)
    }

    @Test("setting the binding to nil takes focus away from the view", arguments: ViewKind.allCases)
    func settingTheBindingToNilRemovesFocus(_ viewKind: ViewKind) async throws {
      let form = Form()
      let view = viewKind.makeView()
      form.add(view)
      @UIBinding var focus: Focus? = nil
      view.bind(focus: $focus, equals: .first)
      form.window.makeFirstResponder(view)
      try #require(focus == .first, "The view never reported gaining focus")

      focus = nil
      await runMainQueue()

      #expect(form.window.firstResponder !== view)
    }

    @Test(
      "a view the binding already names gets focus once it is in a window",
      arguments: ViewKind.allCases
    )
    func viewGetsFocusOnceInAWindow(_ viewKind: ViewKind) async {
      let form = Form()
      let view = viewKind.makeView()
      @UIBinding var focus: Focus? = .first
      view.bind(focus: $focus, equals: .first)

      form.add(view)
      await runMainQueue()

      #expect(form.window.firstResponder === view)
      #expect(focus == .first)
    }

    /// The view is told about the window's first responder as it gets in, which is not the same as
    /// losing focus to it.
    @Test("getting into a window whose focus is elsewhere does not clear the binding")
    func enteringAWindowDoesNotClearTheBinding() {
      let form = Form()
      let otherView = FocusableCustomView()
      form.add(otherView)
      form.window.makeFirstResponder(otherView)
      let view = FocusableCustomView()
      @UIBinding var focus: Focus? = .first
      view.bind(focus: $focus, equals: .first)

      form.add(view)

      #expect(focus == .first)
    }

    @Test("getting into a window leaves focus alone when the binding names another view")
    func enteringAWindowLeavesFocusAlone() async {
      let form = Form()
      let otherView = FocusableCustomView()
      form.add(otherView)
      form.window.makeFirstResponder(otherView)
      let view = FocusableCustomView()
      @UIBinding var focus: Focus? = .second
      view.bind(focus: $focus, equals: .first)

      form.add(view)
      await runMainQueue()

      #expect(form.window.firstResponder === otherView)
      #expect(focus == .second)
    }

    @Test("a focused view that leaves its window writes nil back", arguments: ViewKind.allCases)
    func leavingTheWindowWritesNilBack(_ viewKind: ViewKind) throws {
      let form = Form()
      let view = viewKind.makeView()
      form.add(view)
      @UIBinding var focus: Focus? = nil
      view.bind(focus: $focus, equals: .first)
      form.window.makeFirstResponder(view)
      try #require(focus == .first, "The view never reported gaining focus")

      view.removeFromSuperview()

      #expect(focus == nil)
    }

    @Test("focus in a subview does not count as the view's own")
    func focusInASubviewDoesNotCount() {
      let form = Form()
      let containerView = FocusableCustomView()
      let subview = FocusableCustomView()
      containerView.addSubview(subview)
      form.add(containerView)
      @UIBinding var focus: Focus? = nil
      containerView.bind(focus: $focus, equals: .first)

      form.window.makeFirstResponder(subview)

      #expect(form.window.firstResponder === subview)
      #expect(focus == nil)
    }

    @Test("a Boolean binding follows focus, and moves it")
    func booleanBindingFollowsAndMovesFocus() async {
      let form = Form()
      let view = FocusableCustomView()
      form.add(view)
      @UIBinding var isFocused = false
      view.bind(focus: $isFocused)

      form.window.makeFirstResponder(view)
      #expect(isFocused)

      form.window.makeFirstResponder(nil)
      #expect(!isFocused)

      isFocused = true
      await runMainQueue()
      #expect(form.window.firstResponder === view)

      isFocused = false
      await runMainQueue()
      #expect(form.window.firstResponder !== view)
    }

    @Test("unbinding stops both writing back and following the binding")
    func unbindingStopsBothDirections() async {
      let form = Form()
      let view = FocusableCustomView()
      form.add(view)
      @UIBinding var focus: Focus? = nil
      view.bind(focus: $focus, equals: .first)

      view.unbindFocus()

      form.window.makeFirstResponder(view)
      #expect(focus == nil)

      form.window.makeFirstResponder(nil)
      focus = .first
      await runMainQueue()
      #expect(form.window.firstResponder !== view)
    }

    @Test("a view unbound right after getting into a window does not take focus")
    func unbindingDropsAPendingFocusRequest() async {
      let form = Form()
      let view = FocusableCustomView()
      @UIBinding var focus: Focus? = .first
      // NB: Held on to, so that unbinding is what stops the request rather than the token going
      //     away.
      let token = view.bind(focus: $focus, equals: .first)
      form.add(view)

      view.unbindFocus()
      await runMainQueue()

      #expect(form.window.firstResponder !== view)
      withExtendedLifetime(token) {}
    }

    @Test("binding a view's focus again replaces the previous binding")
    func bindingAgainReplacesThePreviousBinding() {
      let form = Form()
      let view = FocusableCustomView()
      form.add(view)
      @UIBinding var previousFocus: Focus? = nil
      @UIBinding var isFocused = false
      view.bind(focus: $previousFocus, equals: .first)

      view.bind(focus: $isFocused)
      form.window.makeFirstResponder(view)

      #expect(isFocused)
      #expect(previousFocus == nil)
    }

    @Test("cancelling the token off the main thread stops writing back")
    func cancellingOffTheMainThreadStopsWritingBack() async {
      let form = Form()
      let view = FocusableCustomView()
      form.add(view)
      @UIBinding var focus: Focus? = nil
      let token = view.bind(focus: $focus, equals: .first)

      cancelOnAnotherThread(token)
      await runMainQueue()
      form.window.makeFirstResponder(view)

      #expect(focus == nil)
    }

    @Test("a focus binding does not keep its view alive")
    func bindingDoesNotKeepTheViewAlive() async {
      let form = Form()
      let otherView = FocusableCustomView()
      form.add(otherView)
      @UIBinding var focus: Focus? = nil
      let focusBinding = $focus
      weak var releasedView: NSView?
      var token: ObserveToken?
      autoreleasepool {
        let view = FocusableCustomView()
        form.add(view)
        token = view.bind(focus: focusBinding, equals: .first)
        form.window.makeFirstResponder(view)
        view.removeFromSuperview()
        releasedView = view
      }
      await runMainQueue()

      #expect(releasedView == nil)

      // NB: The window outlives the view, and must not report to it any more.
      form.window.makeFirstResponder(otherView)
      #expect(focus == nil)
      withExtendedLifetime(token) {}
    }

    /// Runs in a process of its own: an observation left on a window that is gone would crash.
    @Test("a bound view outlives its window")
    func boundViewOutlivesItsWindow() async {
      await #expect(processExitsWith: .success) {
        await releaseWindowBeforeItsFocusedView()
      }
    }
  }

  /// Lets go of a window whose focused view is still around, then puts the view in another window.
  @MainActor
  private func releaseWindowBeforeItsFocusedView() async {
    let view = FocusableCustomView()
    @UIBinding var focus: Focus? = nil
    view.bind(focus: $focus, equals: .first)
    weak var releasedWindow: NSWindow?
    autoreleasepool {
      let form = Form()
      form.add(view)
      form.window.makeFirstResponder(view)
      releasedWindow = form.window
    }
    await runMainQueue()
    #expect(releasedWindow == nil, "The window has to go first for this to show anything")

    let nextForm = Form()
    nextForm.add(view)
    nextForm.window.makeFirstResponder(view)
    #expect(focus == .first)
    nextForm.window.makeFirstResponder(nil)
    #expect(focus == nil)
  }

  private enum Focus: Hashable {
    case first
    case second
  }

  /// The kinds of views whose focus is bound here. None is a text field, whose focus is its field
  /// editor's; see `TextFieldFocusTests`.
  enum ViewKind: String, CaseIterable, Sendable {
    case tableView
    case textView
    case customView

    @MainActor
    func makeView() -> NSView {
      switch self {
      case .tableView:
        // NB: A table without a column hands focus back to its window as soon as it gets it.
        let tableView = NSTableView()
        tableView.addTableColumn(NSTableColumn(identifier: NSUserInterfaceItemIdentifier("Column")))
        return tableView
      case .textView:
        return NSTextView()
      case .customView:
        return FocusableCustomView()
      }
    }
  }

  private final class FocusableCustomView: NSView {
    override var acceptsFirstResponder: Bool { true }
  }

  /// A window that is never shown.
  @MainActor
  private struct Form {
    let window: NSWindow

    init() {
      window = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 240, height: 96),
        styleMask: [.titled],
        backing: .buffered,
        defer: false
      )
      window.isReleasedWhenClosed = false
    }

    func add(_ view: NSView) {
      view.frame = NSRect(x: 20, y: 20, width: 200, height: 24)
      window.contentView?.addSubview(view)
    }
  }
#endif

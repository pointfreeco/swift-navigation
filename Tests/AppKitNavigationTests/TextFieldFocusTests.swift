#if canImport(AppKit) && !targetEnvironment(macCatalyst)
  import AppKit
  import AppKitNavigation
  import Testing

  @MainActor
  @Suite struct TextFieldFocusTests {
    enum Field: Hashable {
      case name
      case email
    }

    /// Clicking into a field, or tabbing to it, makes it first responder without changing any text.
    @Test("focusing a field reports it before anything is typed")
    func focusingAFieldReportsItBeforeTyping() {
      let form = Form()
      @UIBinding var focus: Field? = nil
      form.nameField.bind(focus: $focus, equals: .name)

      form.window.makeFirstResponder(form.nameField)

      #expect(focus == .name)
    }

    @Test("moving focus to another field writes nil back")
    func movingFocusAwayWritesNilBack() throws {
      let form = Form()
      @UIBinding var focus: Field? = nil
      form.nameField.bind(focus: $focus, equals: .name)
      form.window.makeFirstResponder(form.nameField)
      try #require(focus == .name, "The field never reported gaining focus")

      form.window.makeFirstResponder(form.emailField)

      #expect(focus == nil)
    }

    @Test("setting the binding focuses the field")
    func settingTheBindingFocusesTheField() async {
      let form = Form()
      @UIBinding var focus: Field? = nil
      form.nameField.bind(focus: $focus, equals: .name)

      focus = .name
      // NB: 'observe' applies the new value on a later turn of the main queue.
      await Task.yield()

      #expect(form.focusedField === form.nameField)
    }

    @Test("setting the binding to nil takes focus away from the field")
    func settingTheBindingToNilRemovesFocus() async {
      let form = Form()
      @UIBinding var focus: Field? = nil
      form.nameField.bind(focus: $focus, equals: .name)
      form.window.makeFirstResponder(form.nameField)
      focus = .name
      await Task.yield()

      focus = nil
      await Task.yield()

      #expect(form.focusedField == nil)
    }

    @Test("a field the binding already names gets focus once it is in a window")
    func fieldGetsFocusOnceInAWindow() async {
      let form = Form()
      let nicknameField = NSTextField(string: "")
      @UIBinding var focus: Field? = .name
      nicknameField.bind(focus: $focus, equals: .name)

      form.window.contentView?.addSubview(nicknameField)
      await runMainQueue()

      #expect(form.focusedField === nicknameField)
      #expect(focus == .name)
    }

    @Test("a focused field that leaves its window writes nil back")
    func leavingTheWindowWritesNilBack() throws {
      let form = Form()
      @UIBinding var focus: Field? = nil
      form.nameField.bind(focus: $focus, equals: .name)
      form.window.makeFirstResponder(form.nameField)
      try #require(focus == .name, "The field never reported gaining focus")

      form.nameField.removeFromSuperview()

      #expect(focus == nil)
    }

    @Test("unbinding a field's focus stops both writing back and following the binding")
    func unbindingStopsBothDirections() async {
      let form = Form()
      @UIBinding var focus: Field? = nil
      form.nameField.bind(focus: $focus, equals: .name)

      form.nameField.unbindFocus()

      form.window.makeFirstResponder(form.nameField)
      #expect(focus == nil)

      form.window.makeFirstResponder(form.emailField)
      focus = .name
      await runMainQueue()
      #expect(form.focusedField === form.emailField)
    }

    /// Two text fields in a window.
    @MainActor
    private struct Form {
      let window: NSWindow
      let nameField = NSTextField(string: "")
      let emailField = NSTextField(string: "")

      init() {
        window = NSWindow(
          contentRect: NSRect(x: 0, y: 0, width: 240, height: 96),
          styleMask: [.titled],
          backing: .buffered,
          defer: false
        )
        window.isReleasedWhenClosed = false
        nameField.frame = NSRect(x: 20, y: 56, width: 200, height: 24)
        emailField.frame = NSRect(x: 20, y: 20, width: 200, height: 24)
        window.contentView?.addSubview(nameField)
        window.contentView?.addSubview(emailField)
      }

      /// The text field being edited: the window's first responder is then the field editor,
      /// whose delegate is that text field.
      var focusedField: NSTextField? {
        (window.firstResponder as? NSTextView)?.delegate as? NSTextField
      }
    }
  }
#endif

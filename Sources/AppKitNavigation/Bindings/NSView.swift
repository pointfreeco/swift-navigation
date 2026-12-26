#if canImport(AppKit) && !targetEnvironment(macCatalyst)
public import AppKit
public import SwiftNavigation

extension NSView {
    /// Modifies this view by binding its focus state to the given state value.
    ///
    /// Use this method to cause the view to receive focus whenever the `binding` equals the
    /// `value`. Typically, you create an enumeration of views that may receive focus, bind an
    /// instance of this enumeration, and assign its cases to focusable views.
    ///
    /// The following example uses the cases of a `Field` enumeration to bind the focus state of two
    /// text fields. A sign-in button validates the fields and sets the bound `focusedField` value to
    /// any field that requires the user to correct a problem.
    ///
    /// ```swift
    /// final class LoginViewController: NSViewController {
    ///   enum Field {
    ///     case usernameField
    ///     case passwordField
    ///   }
    ///
    ///   @UIBinding private var username = ""
    ///   @UIBinding private var password = ""
    ///   @UIBinding private var focusedField: Field?
    ///
    ///   // ...
    ///
    ///   override func viewDidLoad() {
    ///     super.viewDidLoad()
    ///
    ///     let usernameTextField = NSTextField(text: $username)
    ///     usernameTextField.bind(focus: $focusedField, equals: .usernameField)
    ///
    ///     let passwordTextField = NSSecureTextField(text: $password)
    ///     passwordTextField.bind(focus: $focusedField, equals: .passwordField)
    ///
    ///     let signInButton = NSButton(title: "Sign In", target: nil, action: nil)
    ///     signInButton.addAction { [weak self] _ in
    ///       guard let self else { return }
    ///       if username.isEmpty {
    ///         focusedField = .usernameField
    ///       } else if password.isEmpty {
    ///         focusedField = .passwordField
    ///       } else {
    ///         handleLogin(username, password)
    ///       }
    ///     }
    ///
    ///     // ...
    ///   }
    /// }
    /// ```
    ///
    /// Any other view that can become first responder works the same way, such as the table and the
    /// text view of a window that shows a list next to an editor:
    ///
    /// ```swift
    /// notesTableView.bind(focus: $model.focus, equals: .notes)
    /// editorTextView.bind(focus: $model.focus, equals: .editor)
    /// ```
    ///
    /// A view has focus while it is its window's first responder itself; focus in one of its
    /// subviews does not count. A text field counts as focused while it is being edited, although
    /// the first responder is then the window's field editor. The view has to accept first-responder
    /// status: a view of your own overrides `acceptsFirstResponder` to return `true`.
    ///
    /// If the bound value already matches while the view is not in a window, the view receives focus
    /// once it gets into one. A focused view that leaves its window loses focus.
    ///
    /// To control focus using a Boolean, use the ``AppKit/NSView/bind(focus:)`` method instead.
    ///
    /// A view has one focus binding at a time: binding its focus again, with either method, replaces
    /// the previous binding.
    ///
    /// - Parameters:
    ///   - focus: The state binding to register. When focus moves to the view, the binding sets the
    ///     bound value to the corresponding match value. If a caller sets the state value
    ///     programmatically to the matching value, then focus moves to the view. When focus leaves
    ///     the view, the binding sets the bound value to `nil`. If a caller sets the value to `nil`,
    ///     the view loses focus.
    ///   - value: The value to match against when determining whether the binding should change.
    /// - Returns: A cancel token.
    @discardableResult
    public func bind<Value: Hashable>(
        focus: UIBinding<Value?>, equals value: Value
    ) -> ObserveToken {
        unbindFocus()
        let focusObserver = FocusObserver(
            view: self,
            onFocusChange: { hasFocus in
                // NB: Focus that moves from one bound view to another is reported by both, in
                //     either order. Only the view the binding still names may clear it, so that the
                //     view gaining focus has the last word.
                if hasFocus {
                    guard focus.wrappedValue != value else { return }
                    focus.wrappedValue = value
                } else {
                    guard focus.wrappedValue == value else { return }
                    focus.wrappedValue = nil
                }
            },
            onWindowEntry: { [weak self] in
                guard let self, focus.wrappedValue == value, !hasFocus else { return }
                window?.makeFirstResponder(self)
            }
        )
        let bindingToken = observe { [weak self] in
            guard let self else { return }
            switch (focus.wrappedValue, hasFocus) {
            case (value, false):
                // NB: The window hands out first-responder status; 'becomeFirstResponder()' only
                //     asks whether the view accepts it and is not meant to be called directly.
                window?.makeFirstResponder(self)
            case (nil, true):
                window?.makeFirstResponder(nil)
            default:
                break
            }
        }
        let token = ObserveToken {
            bindingToken.cancel()
            MainActor.runOnMainThread {
                focusObserver.invalidate()
            }
        }
        observationTokens[\NSView.hasFocus] = token
        return token
    }

    /// Binds this view's focus state to the given Boolean state value.
    ///
    /// Use this method to cause the view to receive focus whenever the `condition` value is `true`.
    /// You can use this method to observe the focus state of a view, or programmatically set and
    /// remove focus from the view.
    ///
    /// In the following example, a single text field accepts a user's desired `username`. The text
    /// field binds its focus state to the Boolean value `usernameFieldIsFocused`. A "Submit"
    /// button's action verifies whether the name is available. If the name is unavailable, the
    /// button sets `usernameFieldIsFocused` to `true`, which causes focus to return to the text
    /// field, so the user can enter a different name.
    ///
    /// ```swift
    /// final class SignUpViewController: NSViewController {
    ///   @UIBinding private var username = ""
    ///   @UIBinding private var usernameFieldIsFocused = false
    ///
    ///   // ...
    ///
    ///   override func viewDidLoad() {
    ///     super.viewDidLoad()
    ///
    ///     let textField = NSTextField(text: $username)
    ///     textField.bind(focus: $usernameFieldIsFocused)
    ///
    ///     let submitButton = NSButton(title: "Submit", target: nil, action: nil)
    ///     submitButton.addAction { [weak self] _ in
    ///       guard let self else { return }
    ///       if !isUserNameAvailable(username: username) {
    ///         usernameFieldIsFocused = true
    ///       }
    ///     }
    ///
    ///     // ...
    ///   }
    /// }
    /// ```
    ///
    /// Any other view that can become first responder works the same way, such as a table that takes
    /// the keyboard once a search is confirmed:
    ///
    /// ```swift
    /// resultsTableView.bind(focus: $model.isResultListFocused)
    /// ```
    ///
    /// To control focus by matching a value, use the ``AppKit/NSView/bind(focus:equals:)`` method
    /// instead, which also describes what counts as a view having focus.
    ///
    /// - Parameter condition: The focus state to bind. When focus moves to the view, the binding
    ///   sets the bound value to `true`. If a caller sets the value to `true` programmatically, then
    ///   focus moves to the view. When focus leaves the view, the binding sets the value to `false`.
    ///   If a caller sets the value to `false`, the view loses focus.
    /// - Returns: A cancel token.
    @discardableResult
    public func bind(focus condition: UIBinding<Bool>) -> ObserveToken {
        bind(focus: condition.toOptionalUnit, equals: Bool.Unit())
    }

    /// Removes the binding established with ``AppKit/NSView/bind(focus:equals:)`` or
    /// ``AppKit/NSView/bind(focus:)``.
    ///
    /// Focus stays where it is, and so does the bound value.
    public func unbindFocus() {
        removeBinding(to: \NSView.hasFocus)
    }

    /// Whether the view has focus, as far as a focus binding is concerned.
    fileprivate var hasFocus: Bool {
        // NB: While a text field is being edited, the first responder is the window's field editor
        //     rather than the text field.
        if let textField = self as? NSTextField {
            return textField.currentEditor() != nil
        }
        return window?.firstResponder === self
    }
}

/// Reports when a view gains or loses focus, and when it gets into a window, until invalidated.
@MainActor
private final class FocusObserver {
    private weak var view: NSView?
    private let onFocusChange: @MainActor (_ hasFocus: Bool) -> Void
    private let onWindowEntry: @MainActor () -> Void
    private var hadFocus: Bool
    // NB: Not a weak reference: a change may be reported while the window is being deallocated,
    //     and forming a weak reference to it then would crash.
    private var windowIdentifier: ObjectIdentifier?
    private var firstResponderObservation: NSKeyValueObservation?
    private var cancelEditingObservation: (@MainActor () -> Void)?

    /// - Parameters:
    ///   - view: The view to observe, which is not kept alive.
    ///   - onFocusChange: Called as soon as the view has gained or lost focus.
    ///   - onWindowEntry: Called on the next turn of the main queue after the view got into a
    ///     window, or moved to another one.
    init(
        view: NSView,
        onFocusChange: @escaping @MainActor (_ hasFocus: Bool) -> Void,
        onWindowEntry: @escaping @MainActor () -> Void
    ) {
        self.view = view
        self.onFocusChange = onFocusChange
        self.onWindowEntry = onWindowEntry
        hadFocus = view.hasFocus
        windowIdentifier = view.window.map { ObjectIdentifier($0) }
        if let textField = view as? NSTextField {
            cancelEditingObservation = textField.observeEditingFocus(onFocusChange)
        }
        // NB: Reports focus moving into and out of the view as well as the view getting into and out
        //     of a window.
        firstResponderObservation = view.observe(\.window?.firstResponder) { [weak self] _, _ in
            guard let self else { return }
            MainActor._assumeIsolated {
                self.windowOrFirstResponderDidChange()
            }
        }
    }

    func invalidate() {
        firstResponderObservation?.invalidate()
        firstResponderObservation = nil
        cancelEditingObservation?()
        cancelEditingObservation = nil
    }

    private func windowOrFirstResponderDidChange() {
        guard let view else { return }
        // NB: A text field's focus is reported by its field editor instead.
        if !(view is NSTextField) {
            // NB: Only a change counts. A view that gets into a window whose focus is elsewhere is
            //     reported here too, and has not lost anything.
            let hasFocus = view.hasFocus
            if hasFocus != hadFocus {
                hadFocus = hasFocus
                onFocusChange(hasFocus)
            }
        }
        let currentWindowIdentifier = view.window.map { ObjectIdentifier($0) }
        guard currentWindowIdentifier != windowIdentifier else { return }
        windowIdentifier = currentWindowIdentifier
        guard currentWindowIdentifier != nil else { return }
        // NB: AppKit is still moving the view into the window at this point, which is no time to
        //     move focus.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            MainActor._assumeIsolated {
                self.reportWindowEntry()
            }
        }
    }

    private func reportWindowEntry() {
        guard firstResponderObservation != nil else { return }
        onWindowEntry()
    }
}
#endif

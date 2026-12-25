#if canImport(AppKit) && !targetEnvironment(macCatalyst)
public import AppKit
import Combine
public import SwiftNavigation

extension NSTextField {
    /// Creates a new text field with the specified frame and registers the binding against its
    /// text.
    ///
    /// - Parameters:
    ///   - frame: The frame rectangle for the view, measured in points.
    ///   - text: The binding to read from for the current text, and write to when the text
    ///     changes.
    public convenience init(frame: CGRect = .zero, text: UIBinding<String>) {
        self.init(frame: frame)
        bind(text: text)
    }

    /// Creates a new text field with the specified frame and registers the binding against its
    /// text.
    ///
    /// - Parameters:
    ///   - frame: The frame rectangle for the view, measured in points.
    ///   - attributedText: The binding to read from for the current text, and write to when the
    ///     attributed text changes.
    public convenience init(frame: CGRect = .zero, attributedText: UIBinding<NSAttributedString>) {
        self.init(frame: frame)
        bind(attributedText: attributedText)
    }

    /// Establishes a two-way connection between a binding and the text field's current text.
    ///
    /// - Parameter text: The binding to read from for the current text, and write to when the text
    ///   changes.
    /// - Returns: A cancel token.
    @discardableResult
    public func bind(text: UIBinding<String>) -> ObserveToken {
        bind(text, to: \.stringValue)
    }

    /// Establishes a two-way connection between a binding and the text field's current text.
    ///
    /// - Parameter attributedText: The binding to read from for the current text, and write to when
    ///   the attributed text changes.
    /// - Returns: A cancel token.
    @discardableResult
    public func bind(attributedText: UIBinding<NSAttributedString>) -> ObserveToken {
        bind(attributedText, to: \.attributedStringValue)
    }

    /// Establishes a two-way connection between a binding and the text field's current selection.
    ///
    /// - Parameter selection: The binding to read from for the current selection, and write to when
    ///   the selected text range changes.
    /// - Returns: A cancel token.
    @discardableResult
    public func bind(selection: UIBinding<AppKitTextSelection?>) -> ObserveToken {
        // NB: Cancel the previous binding first, so its observers are gone before the new ones
        //     report anything.
        observationTokens[\NSTextField.selectedRange]?.cancel()

        let reportSelection: @MainActor (NSTextField) -> Void = { textField in
            // NB: Applying the binding below moves the selection, which is reported here again;
            //     writing back only what actually changed keeps that from going round forever.
            let textSelection = textField.textSelection
            if selection.wrappedValue != textSelection {
                selection.wrappedValue = textSelection
            }
        }
        // NB: The subscriptions are only cancelled from the token below, on the main actor, but
        //     'AnyCancellable' is not 'Sendable', so the token's closure has to capture them
        //     unchecked.
        nonisolated(unsafe) let editingChangedAction = NotificationCenter.default
            .publisher(for: NSTextField.textDidChangeNotification, object: self)
            .sink { [weak self] _ in
                guard let self else { return }
                MainActor._assumeIsolated { reportSelection(self) }
            }
        // NB: The field editor reports selection changes to its delegate, which is the text field
        //     being edited. AppKit implements that delegate method on text fields itself, so it
        //     must not be replaced; the notification the field editor posts alongside carries the
        //     same news. One field editor serves every field in a window, hence the delegate check.
        nonisolated(unsafe) let selectionChangedAction = NotificationCenter.default
            .publisher(for: NSTextView.didChangeSelectionNotification)
            .sink { [weak self] notification in
                guard
                    let self,
                    let fieldEditor = notification.object as? NSTextView,
                    fieldEditor.delegate === self
                else { return }
                MainActor._assumeIsolated { reportSelection(self) }
            }
        nonisolated(unsafe) let editingDidEndAction = NotificationCenter.default
            .publisher(for: NSTextField.textDidEndEditingNotification, object: self)
            .sink { _ in selection.wrappedValue = nil }
        let token = observe { [weak self] in
            guard let self else { return }
            textSelection = selection.wrappedValue
        }

        let observationToken = ObserveToken {
            editingChangedAction.cancel()
            selectionChangedAction.cancel()
            editingDidEndAction.cancel()
            token.cancel()
        }
        observationTokens[\NSTextField.selectedRange] = observationToken
        return observationToken
    }

    fileprivate var selectedRange: NSRange? {
        set {
            currentEditor()?.selectedRange = newValue ?? .init(location: 0, length: 0)
        }

        get {
            currentEditor()?.selectedRange
        }
    }

    // NB: The field editor counts in UTF-16 code units, which differ from 'Character' offsets as
    //     soon as the text holds an emoji or a combining mark, so every conversion goes through
    //     the string's UTF-16 view.
    fileprivate var textSelection: AppKitTextSelection? {
        get {
            guard let textRange = selectedRange else { return nil }
            let text = stringValue
            let utf16Count = text.utf16.count
            let lowerBound = String.Index(utf16Offset: min(textRange.location, utf16Count), in: text)
            let upperBound = String.Index(utf16Offset: min(NSMaxRange(textRange), utf16Count), in: text)
            return AppKitTextSelection(range: lowerBound ..< upperBound)
        }
        set {
            guard let selection = newValue?.range else {
                selectedRange = nil
                return
            }
            let text = stringValue
            let lowerBound = min(selection.lowerBound, text.endIndex)
            let upperBound = min(selection.upperBound, text.endIndex)
            selectedRange = NSRange(
                location: text.utf16.distance(from: text.startIndex, to: lowerBound),
                length: text.utf16.distance(from: lowerBound, to: upperBound)
            )
        }
    }

    /// Reports when the text field gains or loses focus, until the returned closure is called.
    ///
    /// ``AppKit/NSView/bind(focus:equals:)`` uses this for text fields: while one is being edited,
    /// the window's first responder is the field editor, so observing the first responder does not
    /// tell which field has focus.
    ///
    /// - Parameter onFocusChange: Called when the text field has gained or lost focus. A gain may be
    ///   reported more than once.
    /// - Returns: A closure that stops the reports.
    func observeEditingFocus(
        _ onFocusChange: @escaping @MainActor (_ hasFocus: Bool) -> Void
    ) -> @MainActor () -> Void {
        // NB: Gaining focus has no notification of its own. The begin-editing notification only
        //     arrives with the first change to the text, not when the field is clicked into or
        //     tabbed to. What does arrive at that moment is a selection change from the field
        //     editor, once it has been set up for this field: the field editor being first
        //     responder, with this field as its delegate, is what it means for the field to have
        //     focus. One field editor serves every field in a window, hence both checks.
        let focusGainedAction = NotificationCenter.default
            .publisher(for: NSTextView.didChangeSelectionNotification)
            .sink { [weak self] notification in
                MainActor._assumeIsolated {
                    guard
                        let self,
                        let fieldEditor = notification.object as? NSTextView,
                        fieldEditor.delegate === self,
                        fieldEditor.window?.firstResponder === fieldEditor
                    else { return }
                    onFocusChange(true)
                }
            }

        // NB: Unlike its begin counterpart, this is posted whenever focus leaves the field, edited
        //     or not.
        let editingDidEndAction = NotificationCenter.default
            .publisher(for: NSTextField.textDidEndEditingNotification, object: self)
            .sink { _ in
                MainActor._assumeIsolated { onFocusChange(false) }
            }

        return {
            focusGainedAction.cancel()
            editingDidEndAction.cancel()
        }
    }
}

/// Represents a selection of text.
///
/// Like SwiftUI's `TextSelection`, but for AppKit.
public struct AppKitTextSelection: Hashable, Sendable {
    public var range: Range<String.Index>

    public init(range: Range<String.Index>) {
        self.range = range
    }

    public init(insertionPoint: String.Index) {
        self.range = insertionPoint ..< insertionPoint
    }

    public var isInsertion: Bool {
        range.isEmpty
    }
}

#endif

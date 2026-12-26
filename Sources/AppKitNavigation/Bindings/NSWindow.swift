#if canImport(AppKit) && !targetEnvironment(macCatalyst)
public import AppKit
public import SwiftNavigation

extension NSWindow {
    /// Modifies this window by binding its focus state to the given state value.
    ///
    /// A window has focus while it is the key window, the one that receives the keyboard's input,
    /// or while a sheet attached to it is. Use this method to know which of several windows the
    /// user is working in, and to bring one of them to the front:
    ///
    /// ```swift
    /// @Observable final class Model {
    ///   enum Window: Hashable { case library, activity }
    ///   var focusedWindow: Window?
    /// }
    ///
    /// libraryWindow.bind(focus: $model.focusedWindow, equals: .library)
    /// activityWindow.bind(focus: $model.focusedWindow, equals: .activity)
    ///
    /// // Brings the activity window to the front.
    /// model.focusedWindow = .activity
    /// ```
    ///
    /// Setting the bound value to a window's value moves the window in front of the app's other
    /// windows and makes it the key window, restoring it first if it is minimized. It does not open
    /// a window that is closed: if the bound value already matches while the window is off screen,
    /// the window receives focus once it is shown. Together with
    /// ``ObjectiveC/NSObject/windows(items:onDismiss:content:)``, that lets a model open a window
    /// or bring it back to the front with the same two lines.
    ///
    /// While another app is active, no window of this app has focus, so the bound value is `nil`
    /// then, and matches again once the user comes back. A window brought to the front in the
    /// meantime shows a hidden app again, and receives focus when the app becomes active, unless the
    /// user chooses another window then. This method never activates the app: call `NSApplication.activate()` as well when
    /// a window should come up in front of other apps.
    ///
    /// Quitting the app leaves the bound value as it is. An app that saves its model has the same
    /// window in front the next time it is launched.
    ///
    /// To control focus using a Boolean, use the ``AppKit/NSWindow/bind(focus:)`` method instead.
    ///
    /// A window has one focus binding at a time: binding its focus again, with either method,
    /// replaces the previous binding.
    ///
    /// - Parameters:
    ///   - focus: The state binding to register. When the window receives focus, the binding sets
    ///     the bound value to the corresponding match value. If a caller sets the state value
    ///     programmatically to the matching value, then the window comes to the front. When the
    ///     window loses focus, the binding sets the bound value to `nil`. If a caller sets the value
    ///     to `nil`, the windows stay as they are.
    ///   - value: The value to match against when determining whether the binding should change.
    /// - Returns: A cancel token.
    @discardableResult
    public func bind<Value: Hashable>(
        focus: UIBinding<Value?>, equals value: Value
    ) -> ObserveToken {
        unbindFocus()
        let focusObserver = WindowFocusObserver(window: self) { hasFocus in
            // NB: Focus that moves from one bound window to another is reported by both. Only the
            //     window the binding still names may clear it, so that the window gaining focus has
            //     the last word.
            if hasFocus {
                guard focus.wrappedValue != value else { return }
                focus.wrappedValue = value
            } else {
                guard focus.wrappedValue == value else { return }
                focus.wrappedValue = nil
            }
        }
        if hasFocus, focus.wrappedValue == nil {
            // NB: Nothing is going to report focus the window already has. A state that names
            //     another window asks for that one, and is left alone.
            focus.wrappedValue = value
        }
        let bindingToken = observe {
            if focus.wrappedValue == value {
                focusObserver.requestFocus()
            } else {
                focusObserver.cancelRequest()
            }
        }
        let token = ObserveToken {
            bindingToken.cancel()
            MainActor.runOnMainThread {
                focusObserver.invalidate()
            }
        }
        observationTokens[\NSWindow.hasFocus] = token
        return token
    }

    /// Binds this window's focus state to the given Boolean state value.
    ///
    /// Use this method to know whether the user is working in the window, and to bring it to the
    /// front by setting the value to `true`:
    ///
    /// ```swift
    /// window.bind(focus: $model.isLibraryFocused)
    /// ```
    ///
    /// To control focus by matching a value, use the ``AppKit/NSWindow/bind(focus:equals:)`` method
    /// instead, which also describes what counts as a window having focus.
    ///
    /// - Parameter condition: The focus state to bind. When the window receives focus, the binding
    ///   sets the bound value to `true`. If a caller sets the value to `true` programmatically, then
    ///   the window comes to the front. When the window loses focus, the binding sets the value to
    ///   `false`. If a caller sets the value to `false`, the windows stay as they are.
    /// - Returns: A cancel token.
    @discardableResult
    public func bind(focus condition: UIBinding<Bool>) -> ObserveToken {
        bind(focus: condition.toOptionalUnit, equals: Bool.Unit())
    }

    /// Removes the binding established with ``AppKit/NSWindow/bind(focus:equals:)`` or
    /// ``AppKit/NSWindow/bind(focus:)``.
    ///
    /// Focus stays where it is, and so does the bound value.
    public func unbindFocus() {
        removeBinding(to: \NSWindow.hasFocus)
    }

    /// Whether the window has focus, as far as a focus binding is concerned.
    fileprivate var hasFocus: Bool {
        // NB: A window whose sheet comes up stops being the key window, and asked to become it
        //     again, hands the keyboard to the sheet. A popover leaves its window the key window.
        //     The app names the sheet its key window before the sheet knows it is, which is when
        //     the window reports that it no longer is.
        isKeyWindow || sheets.contains { $0.hasFocus || $0 === NSApplication.shared.keyWindow }
    }
}

/// Reports when a window gains or loses focus, and gives it focus when asked to, until invalidated.
@MainActor
private final class WindowFocusObserver {
    private weak var window: NSWindow?
    private let onFocusChange: @MainActor (_ hasFocus: Bool) -> Void
    private var hadFocus: Bool
    /// Cancels the wait for the window to be shown, while it was asked for and is off screen.
    private var cancelWait: (@MainActor () -> Void)?
    /// Whether the window was brought to the front without receiving focus, which it does once the
    /// app becomes active.
    private var isAwaitingFocus = false
    /// Whether the window was open when the user hid the app. The windows of a hidden app are off
    /// screen, the way closed ones are.
    private var isOpenInHiddenApp = false
    private var notificationObservers: [NotificationObserver] = []

    /// - Parameters:
    ///   - window: The window to observe, which is not kept alive.
    ///   - onFocusChange: Called as soon as the window has gained or lost focus, and when a window
    ///     that was asked for turns out not to receive it.
    init(window: NSWindow, onFocusChange: @escaping @MainActor (_ hasFocus: Bool) -> Void) {
        self.window = window
        self.onFocusChange = onFocusChange
        hadFocus = window.hasFocus
        // NB: Of any window, since the one that matters may be a sheet of this one.
        for name in [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification] {
            notificationObservers.append(
                NotificationObserver(name: name, object: nil) { [weak self] notification in
                    self?.keyWindowDidChange(
                        isGained: notification.name == NSWindow.didBecomeKeyNotification
                    )
                }
            )
        }
        notificationObservers.append(
            NotificationObserver(name: NSWindow.willCloseNotification, object: window) {
                [weak self] _ in
                self?.isOpenInHiddenApp = false
                self?.giveUpAwaitingFocus()
            }
        )
        notificationObservers.append(
            NotificationObserver(
                name: NSApplication.willHideNotification, object: NSApplication.shared
            ) { [weak self] _ in
                guard let self else { return }
                isOpenInHiddenApp = isWindowOpen
            }
        )
        notificationObservers.append(
            NotificationObserver(
                name: NSApplication.didUnhideNotification, object: NSApplication.shared
            ) { [weak self] _ in
                self?.isOpenInHiddenApp = false
            }
        )
        // NB: Quitting closes every window, which is not the user leaving them.
        notificationObservers.append(
            NotificationObserver(
                name: NSApplication.willTerminateNotification, object: NSApplication.shared
            ) { [weak self] _ in
                self?.invalidate()
            }
        )
    }

    func invalidate() {
        cancelRequest()
        for observer in notificationObservers {
            observer.invalidate()
        }
    }

    // MARK: - Asking for focus

    /// Brings the window to the front, or does so once it is shown.
    func requestFocus() {
        guard let window, !window.hasFocus, cancelWait == nil, !isAwaitingFocus else { return }
        if WindowFocusBatch.isRunning {
            WindowFocusBatch.deferReport(of: self)
        }
        guard !isWindowOpen else {
            bringWindowForward()
            return
        }
        cancelWait = RunLoopWait.until({ [weak self] in self?.isWindowOpen ?? true }) {
            [weak self] in
            self?.requestDeferredFocus()
        }
    }

    /// Forgets a request that is no longer wanted.
    func cancelRequest() {
        cancelWait?()
        cancelWait = nil
        isAwaitingFocus = false
    }

    /// Brings the window to the front if it was asked for before it was shown.
    func requestDeferredFocus() {
        guard cancelWait != nil, isWindowOpen else { return }
        cancelRequest()
        bringWindowForward()
    }

    private func bringWindowForward() {
        guard let window, !window.hasFocus else { return }
        window.makeKeyAndOrderFront(nil)
        isAwaitingFocus = !window.hasFocus
    }

    private var isWindowOpen: Bool {
        guard let window else { return false }
        return window.isVisible || window.isMiniaturized || isOpenInHiddenApp
    }

    // MARK: - Reporting focus

    private func keyWindowDidChange(isGained: Bool) {
        guard !WindowFocusBatch.isRunning else {
            WindowFocusBatch.deferReport(of: self)
            return
        }
        reportFocusChange()
        if isGained, !hadFocus {
            // NB: The app is active again, and the user chose another window.
            giveUpAwaitingFocus()
        }
    }

    /// Reports whether the window has focus, if that changed since the last report.
    func reportFocusChange() {
        guard let window else { return }
        let hasFocus = window.hasFocus
        guard hasFocus != hadFocus else { return }
        hadFocus = hasFocus
        if hasFocus {
            cancelRequest()
        }
        onFocusChange(hasFocus)
    }

    /// Reports that a window that was brought to the front will not receive focus after all.
    private func giveUpAwaitingFocus() {
        guard isAwaitingFocus else { return }
        isAwaitingFocus = false
        onFocusChange(false)
    }
}

/// Opens several windows as one change of focus.
///
/// Every window that opens becomes the key window, so each would report focus before the next one
/// takes it away, and the state that names one of them would end up naming the last. Bound windows
/// look at who has focus only once all of them are open, and the one the state names comes first.
@MainActor
enum WindowFocusBatch {
    private static var depth = 0
    private static var deferredObservers: [WindowFocusObserver] = []

    fileprivate static var isRunning: Bool { depth > 0 }

    /// Runs `openWindows`, which shows any number of windows.
    static func run(_ openWindows: () -> Void) {
        depth += 1
        openWindows()
        depth -= 1
        guard depth == 0 else { return }
        let observers = deferredObservers
        deferredObservers = []
        for observer in observers {
            observer.requestDeferredFocus()
        }
        for observer in observers {
            observer.reportFocusChange()
        }
    }

    /// Has `observer` look at who has focus once all the windows are open.
    fileprivate static func deferReport(of observer: WindowFocusObserver) {
        guard !deferredObservers.contains(where: { $0 === observer }) else { return }
        deferredObservers.append(observer)
    }
}
#endif

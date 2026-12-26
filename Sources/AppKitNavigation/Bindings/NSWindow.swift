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
    /// ``ObjectiveC/NSObject/windows(items:onDismiss:content:)-(_,_,(Data.Element)->Content)``,
    /// that lets a model open a window or bring it back to the front with the same two lines.
    ///
    /// A window that opens comes to the front, too. When a model opens windows and changes the bound
    /// value in one go, the window it names has the last word, whichever comes first. Setting the
    /// value it has already is no change, so a window that has focus does not keep it that way.
    ///
    /// While another app is active, no window of this app has focus, so the bound value is `nil`
    /// then, and matches again once the user comes back. A window brought to the front in the
    /// meantime shows a hidden app again, and receives focus when the app becomes active, unless
    /// the user chooses another window then. This method never activates the app: call
    /// `NSApplication.activate()` as well when a window should come up in front of other apps.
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
        let focusObserver = WindowFocusObserver(
            window: self,
            namesAnotherWindow: { focus.wrappedValue.map { $0 != value } ?? false }
        ) { hasFocus in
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
        isKeyWindow || sheets.contains { $0.hasFocus }
    }
}

/// Reports when a window gains or loses focus, and gives it focus when asked to, until invalidated.
@MainActor
private final class WindowFocusObserver {
    private weak var window: NSWindow?
    private let namesAnotherWindow: @MainActor () -> Bool
    private let onFocusChange: @MainActor (_ hasFocus: Bool) -> Void
    /// Whether the state named another window when this one's focus last changed.
    private var namedAnotherWindow = false
    /// Whether the window had focus when it was last looked at, which is what the state knows.
    private var hadFocus: Bool
    /// Whether the state asks for the window, which has not been brought to the front for it yet.
    private var isRequested = false
    /// Cancels the wait for the window to be shown, while it was asked for and is off screen.
    private var cancelWait: (@MainActor () -> Void)?
    /// Whether the window was brought to the front without receiving focus, which it does once the
    /// app becomes active.
    private var isAwaitingFocus = false
    private var hasAnotherWindowGainedFocus = false
    /// Whether the window was open when the user hid the app. The windows of a hidden app are off
    /// screen, the way closed ones are.
    private var isOpenInHiddenApp = false
    private var isInvalidated = false
    private var notificationObservers: [NotificationObserver] = []

    /// - Parameters:
    ///   - window: The window to observe, which is not kept alive.
    ///   - namesAnotherWindow: Whether the state asks for a window other than this one.
    ///   - onFocusChange: Called when the window has gained or lost focus, and when a window that was
    ///     asked for turns out not to receive it.
    init(
        window: NSWindow,
        namesAnotherWindow: @escaping @MainActor () -> Bool,
        onFocusChange: @escaping @MainActor (_ hasFocus: Bool) -> Void
    ) {
        self.window = window
        self.namesAnotherWindow = namesAnotherWindow
        self.onFocusChange = onFocusChange
        hadFocus = window.hasFocus
        // NB: Of any window, since the one that matters may be a sheet of this one.
        observe(NSWindow.didBecomeKeyNotification, of: nil) { observer, notification in
            if notification.object as? NSWindow !== observer.window {
                observer.hasAnotherWindowGainedFocus = true
            }
            WindowFocusUpdate.schedule(for: observer)
        }
        observe(NSWindow.didResignKeyNotification, of: nil) { observer, _ in
            WindowFocusUpdate.schedule(for: observer)
        }
        observe(NSWindow.willCloseNotification, of: window) { observer, _ in
            observer.windowWillClose()
        }
        observe(NSApplication.willHideNotification, of: NSApplication.shared) { observer, _ in
            observer.isOpenInHiddenApp = observer.isWindowOpen
        }
        observe(NSApplication.didUnhideNotification, of: NSApplication.shared) { observer, _ in
            observer.isOpenInHiddenApp = false
        }
        // NB: Quitting closes every window, which is not the user leaving them.
        observe(NSApplication.willTerminateNotification, of: NSApplication.shared) { observer, _ in
            observer.invalidate()
        }
    }

    private func observe(
        _ name: Notification.Name,
        of object: AnyObject?,
        _ handler: @escaping @MainActor (WindowFocusObserver, Notification) -> Void
    ) {
        notificationObservers.append(
            NotificationObserver(name: name, object: object) { [weak self] notification in
                guard let self else { return }
                handler(self, notification)
            }
        )
    }

    func invalidate() {
        isInvalidated = true
        cancelRequest()
        for observer in notificationObservers {
            observer.invalidate()
        }
    }

    /// Asks for the window to be brought to the front, now or once it is shown.
    func requestFocus() {
        // NB: Going by what the state knows rather than by who has focus now: when they differ, the
        //     user has moved on, and this is only the binding's own report coming back.
        guard !hadFocus else { return }
        isRequested = true
        WindowFocusUpdate.schedule(for: self)
    }

    /// Forgets a request that is no longer wanted.
    func cancelRequest() {
        isRequested = false
        isAwaitingFocus = false
        cancelWait?()
        cancelWait = nil
    }

    /// Remembers what the state asks for as an update is scheduled.
    func updateWillBeScheduled() {
        namedAnotherWindow = namesAnotherWindow()
    }

    /// Brings the window to the front if it is asked for, or waits until it is shown.
    func fulfillRequest() {
        guard isRequested, !isInvalidated, let window else { return }
        guard isWindowOpen else {
            waitUntilTheWindowIsOpen()
            return
        }
        cancelRequest()
        guard !window.hasFocus else { return }
        window.makeKeyAndOrderFront(nil)
        isAwaitingFocus = !window.hasFocus
        hasAnotherWindowGainedFocus = false
    }

    /// Reports whether the window has focus, if that is not what was last reported.
    func reportFocus() {
        guard !isInvalidated else { return }
        let hasFocus = window?.hasFocus ?? false
        if hasFocus, !hadFocus, !namedAnotherWindow, namesAnotherWindow() {
            // NB: The state came to ask for another window after this one received focus, and that
            //     request is still on its way. It is the later of the two, so it wins.
            WindowFocusUpdate.schedule(for: self)
            return
        }
        if hasFocus != hadFocus {
            hadFocus = hasFocus
            isAwaitingFocus = false
            onFocusChange(hasFocus)
        } else if isAwaitingFocus, hasAnotherWindowGainedFocus {
            // NB: The app is active again, and the user chose another window.
            isAwaitingFocus = false
            onFocusChange(false)
        }
        hasAnotherWindowGainedFocus = false
    }

    private func windowWillClose() {
        isOpenInHiddenApp = false
        // NB: Right away, since the window may be gone by the time the next update comes.
        guard hadFocus || isAwaitingFocus else { return }
        hadFocus = false
        isAwaitingFocus = false
        onFocusChange(false)
    }

    private func waitUntilTheWindowIsOpen() {
        guard cancelWait == nil else { return }
        cancelWait = RunLoopWait.until(
            { [weak self] in
                guard let self, window != nil else { return true }
                return isWindowOpen
            },
            then: { [weak self] in
                guard let self else { return }
                cancelWait = nil
                WindowFocusUpdate.schedule(for: self)
            }
        )
    }

    private var isWindowOpen: Bool {
        guard let window else { return false }
        return window.isVisible || window.isMiniaturized || isOpenInHiddenApp
    }
}

/// Looks at who has focus once everything that happens in one go has happened.
///
/// Every window that opens becomes the key window, and so does one the state asks for. A model that
/// opens windows and names the one to have focus does all of that at once, but it reaches the windows
/// one by one, in no particular order. Looked at in between, the last one to open would end up in
/// front, and in the state.
@MainActor
private enum WindowFocusUpdate {
    private static var observers: [WindowFocusObserver] = []

    static func schedule(for observer: WindowFocusObserver) {
        if observers.isEmpty {
            // NB: Behind the re-runs of 'observe' that are on the main queue already.
            DispatchQueue.main.async {
                MainActor._assumeIsolated(run)
            }
        }
        guard !observers.contains(where: { $0 === observer }) else { return }
        observer.updateWillBeScheduled()
        observers.append(observer)
    }

    private static func run() {
        let scheduledObservers = observers
        observers = []
        for observer in scheduledObservers {
            observer.fulfillRequest()
        }
        for observer in scheduledObservers {
            observer.reportFocus()
        }
    }
}
#endif

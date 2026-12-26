#if canImport(AppKit) && !targetEnvironment(macCatalyst)

public import AppKit

extension NSMenuItem: TargetActionProtocol, @unchecked @retroactive Sendable {}

// NB: A menu item is not isolated to the main actor, but bindings are.
@MainActor
extension NSMenuItem {
    /// Creates a menu item with the specified title whose checkmark follows a binding.
    ///
    /// - Parameters:
    ///   - title: The title of the menu item.
    ///   - isOn: The binding to read from for whether the menu item shows a checkmark, and write
    ///     to when the user chooses it.
    ///   - keyEquivalent: The key equivalent of the menu item.
    public convenience init(title: String, isOn: UIBinding<Bool>, keyEquivalent: String = "") {
        self.init(title: title, action: nil, keyEquivalent: keyEquivalent)
        bind(isOn: isOn)
    }

    /// Establishes a two-way connection between a binding and the menu item's checkmark.
    ///
    /// The menu item shows a checkmark while the bound value is `true`, and choosing it toggles
    /// the value.
    ///
    /// ```swift
    /// viewMenu.addItem(NSMenuItem(title: "Show Hidden Files", isOn: $model.showsHiddenFiles))
    /// ```
    ///
    /// - Parameter isOn: The binding to read from for whether the menu item shows a checkmark,
    ///   and write to when the user chooses it.
    /// - Returns: A cancel token.
    @discardableResult
    public func bind(isOn: UIBinding<Bool>) -> ObserveToken {
        // NB: Choosing a menu item sends its action without changing its state, so the action
        //     writes back the opposite of what the checkmark showed.
        establishBinding(
            isOn,
            to: \.appKitNavigationIsOn,
            of: self,
            through: createActionProxyIfNeeded(),
            valueAfterAction: { menuItem in !menuItem.appKitNavigationIsOn }
        ) { menuItem, isOn, _ in
            menuItem.appKitNavigationIsOn = isOn
        }
    }

    /// Creates a menu item with the specified title that shows a checkmark while a binding holds
    /// a value.
    ///
    /// Menu items that share a binding let the user pick one of several values:
    ///
    /// ```swift
    /// for order in SortOrder.allCases {
    ///   menu.addItem(NSMenuItem(title: order.title, isOn: $model.sortOrder, equals: order))
    /// }
    /// ```
    ///
    /// - Parameters:
    ///   - title: The title of the menu item.
    ///   - selection: The binding to read from for whether the menu item shows a checkmark, and
    ///     write to when the user chooses it.
    ///   - value: The value the menu item stands for.
    ///   - keyEquivalent: The key equivalent of the menu item.
    public convenience init<Value: Equatable>(
        title: String,
        isOn selection: UIBinding<Value>,
        equals value: Value,
        keyEquivalent: String = ""
    ) {
        self.init(title: title, action: nil, keyEquivalent: keyEquivalent)
        bind(isOn: selection, equals: value)
    }

    /// Establishes a two-way connection between the menu item's checkmark and whether a binding
    /// holds a value.
    ///
    /// The menu item shows a checkmark while the bound value equals `value`, and choosing it
    /// writes `value` to the binding. Choosing it again changes nothing, so of the menu items that
    /// share a binding, the user always picks one. To bind an optional value, use `nil` as the
    /// value of a menu item that stands for none.
    ///
    /// - Parameters:
    ///   - selection: The binding to read from for whether the menu item shows a checkmark, and
    ///     write to when the user chooses it.
    ///   - value: The value the menu item stands for.
    /// - Returns: A cancel token.
    @discardableResult
    public func bind<Value: Equatable>(
        isOn selection: UIBinding<Value>,
        equals value: Value
    ) -> ObserveToken {
        // NB: Choosing a menu item sends its action without changing its state, so whatever the
        //     checkmark showed, the action writes the menu item's value.
        establishBinding(
            selection[isEqualTo: KeyPathArgument(value)],
            to: \.appKitNavigationIsOn,
            of: self,
            through: createActionProxyIfNeeded(),
            valueAfterAction: { _ in true }
        ) { menuItem, isOn, _ in
            menuItem.appKitNavigationIsOn = isOn
        }
    }

    // NB: Exposed to Objective-C so the binding can observe it, and named after the library so
    //     that it can never replace a method AppKit has, or adds later, under the same selector.
    @objc var appKitNavigationIsOn: Bool {
        set { state = newValue ? .on : .off }
        get { state == .on }
    }
}

extension Equatable {
    /// Whether this equals a value. Setting it to `true` takes the value on; setting it to `false`
    /// changes nothing, since that names no other value to take.
    fileprivate subscript(isEqualTo value: KeyPathArgument<Self>) -> Bool {
        get { self == value.value }
        set {
            if newValue {
                self = value.value
            }
        }
    }
}

#endif

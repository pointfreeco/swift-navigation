#if canImport(AppKit) && !targetEnvironment(macCatalyst)
public import AppKit

extension NSStepper {
    /// Creates a new stepper with the specified frame and registers the binding against the value.
    ///
    /// - Parameters:
    ///   - frame: The frame rectangle for the view, measured in points.
    ///   - value: The binding to read from for the current value, and write to when the value
    ///     changes.
    public convenience init(frame: CGRect = .zero, value: UIBinding<Double>) {
        self.init(frame: frame)
        bind(value: value)
    }

    /// Creates a new stepper with the specified frame and registers the binding against the value.
    ///
    /// - Parameters:
    ///   - frame: The frame rectangle for the view, measured in points.
    ///   - value: The binding to read from for the current value, and write to when the value
    ///     changes.
    public convenience init(frame: CGRect = .zero, value: UIBinding<Int>) {
        self.init(frame: frame)
        bind(value: value)
    }

    /// Establishes a two-way connection between a binding and the stepper's current value.
    ///
    /// Binding the stepper again replaces the previous binding, also one to an `Int`.
    ///
    /// - Parameter value: The binding to read from for the current value, and write to when the
    ///   value changes.
    /// - Returns: A cancel token.
    @discardableResult
    public func bind(value: UIBinding<Double>) -> ObserveToken {
        // NB: Each number type is bound through a property of its own, and a binding only replaces
        //     the one to the same property.
        unbind(\.integerValue)
        return bind(value, to: \.doubleValue)
    }

    /// Establishes a two-way connection between a binding and the stepper's current value.
    ///
    /// Binding the stepper again replaces the previous binding, also one to a `Double`.
    ///
    /// - Parameter value: The binding to read from for the current value, and write to when the
    ///   value changes.
    /// - Returns: A cancel token.
    @discardableResult
    public func bind(value: UIBinding<Int>) -> ObserveToken {
        unbind(\.doubleValue)
        return bind(value, to: \.integerValue)
    }
}
#endif

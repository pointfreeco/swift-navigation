#if canImport(AppKit) && !targetEnvironment(macCatalyst)
public import AppKit
public import SwiftNavigation

extension NSProgressIndicator {
  /// Creates a new progress indicator with the specified frame and registers the binding against
  /// its animation state.
  ///
  /// - Parameters:
  ///   - frame: The frame rectangle for the view, measured in points.
  ///   - isAnimated: The binding to read from for whether the indicator should animate.
  public convenience init(frame: CGRect = .zero, isAnimated: UIBinding<Bool>) {
    self.init(frame: frame)
    bind(isAnimated: isAnimated)
  }

  /// Establishes a connection between a binding and the progress indicator's animation state.
  ///
  /// - Parameter isAnimated: The binding to read from for whether the indicator should animate.
  /// - Returns: A cancel token.
  @discardableResult
  public func bind(isAnimated: UIBinding<Bool>) -> ObserveToken {
    unbindIsAnimated()
    let token = observe { [weak self] in
      guard let self else { return }
      boundIsAnimated = isAnimated.wrappedValue
      updateAnimation()
    }
    // NB: The token has to be retained by the progress indicator itself. Returning a freshly
    //     created token would cancel the observation the moment the caller discarded it, which
    //     'bind' is marked '@discardableResult' to encourage.
    let observationToken = ObserveToken { token.cancel() }
    isAnimatedToken = observationToken
    return observationToken
  }

  /// Cancels the connection established by ``bind(isAnimated:)``.
  public func unbindIsAnimated() {
    isAnimatedToken?.cancel()
    isAnimatedToken = nil
    boundIsAnimated = nil
  }

  /// Shows the progress a closure returns, and follows it as it changes.
  ///
  /// The closure is read in an observation, so the progress indicator follows whatever it reads
  /// from an observable model. While it returns `nil`, the progress is indeterminate:
  ///
  /// ```swift
  /// progressIndicator.bind(value: { [unowned self] in model.fractionCompleted })
  /// ```
  ///
  /// The value counts in the progress indicator's own range, from `minValue` to `maxValue`, which
  /// is 0 to 100 unless you change it. An indeterminate progress indicator animates, unless
  /// ``bind(isAnimated:)`` is in place too, which then decides on its own.
  ///
  /// Progress only goes one way, from the model to the progress indicator, so this takes a
  /// closure rather than a binding, which a property the model computes could not provide.
  ///
  /// - Parameter value: A closure that returns the progress, or `nil` when it is indeterminate.
  /// - Returns: A cancel token.
  @discardableResult
  public func bind(value: @escaping () -> Double?) -> ObserveToken {
    unbindValue()
    let token = observe { [weak self] in
      guard let self else { return }
      let currentValue = value()
      isIndeterminate = currentValue == nil
      if let currentValue {
        doubleValue = currentValue
      }
      // NB: Also when 'bind(isAnimated:)' decides on the animation: AppKit stops it by itself when
      //     'isIndeterminate' changes.
      updateAnimation()
    }
    // NB: Retained by the progress indicator, for the reason given in 'bind(isAnimated:)'.
    let observationToken = ObserveToken { token.cancel() }
    valueToken = observationToken
    return observationToken
  }

  /// Cancels the connection established by ``bind(value:)``.
  public func unbindValue() {
    valueToken?.cancel()
    valueToken = nil
  }

  /// Starts or stops the animation: as ``bind(isAnimated:)`` has it, and otherwise for as long as
  /// the progress is indeterminate.
  private func updateAnimation() {
    if boundIsAnimated ?? isIndeterminate {
      startAnimation(nil)
    } else {
      stopAnimation(nil)
    }
  }

  /// The value ``bind(isAnimated:)`` applied last, while it is in place.
  private var boundIsAnimated: Bool? {
    get { objc_getAssociatedObject(self, Self.boundIsAnimatedKey) as? Bool }
    set {
      objc_setAssociatedObject(
        self, Self.boundIsAnimatedKey, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC
      )
    }
  }

  private static let boundIsAnimatedKey = malloc(1)!

  private var valueToken: ObserveToken? {
    get { objc_getAssociatedObject(self, Self.valueTokenKey) as? ObserveToken }
    set {
      objc_setAssociatedObject(
        self, Self.valueTokenKey, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC
      )
    }
  }

  private static let valueTokenKey = malloc(1)!

  private var isAnimatedToken: ObserveToken? {
    get { objc_getAssociatedObject(self, Self.isAnimatedTokenKey) as? ObserveToken }
    set {
      objc_setAssociatedObject(
        self, Self.isAnimatedTokenKey, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC
      )
    }
  }

  private static let isAnimatedTokenKey = malloc(1)!
}

#endif

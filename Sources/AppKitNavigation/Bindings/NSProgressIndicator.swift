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
    let boundAnimation = BoundAnimation()
    self.boundAnimation = boundAnimation
    let token = observe { [weak self] in
      guard let self else { return }
      boundAnimation.isAnimated = isAnimated.wrappedValue
      updateAnimation()
    }
    // NB: The token has to be retained by the progress indicator itself. Returning a freshly
    //     created token would cancel the observation the moment the caller discarded it, which
    //     'bind' is marked '@discardableResult' to encourage.
    let observationToken = ObserveToken { [weak self] in
      token.cancel()
      MainActor.runOnMainThread {
        // NB: Cancelled off the main thread, this may come after another binding took over.
        guard let self, self.boundAnimation === boundAnimation else { return }
        self.boundAnimation = nil
        if self.valueToken?.isCancelled == false {
          self.updateAnimation()
        }
      }
    }
    isAnimatedToken = observationToken
    return observationToken
  }

  /// Cancels the connection established by ``bind(isAnimated:)``.
  public func unbindIsAnimated() {
    isAnimatedToken?.cancel()
    isAnimatedToken = nil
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
    if boundAnimation?.isAnimated ?? isIndeterminate {
      startAnimation(nil)
    } else {
      stopAnimation(nil)
    }
  }

  /// The value ``bind(isAnimated:)`` applied last, while it is in place.
  private var boundAnimation: BoundAnimation? {
    get { objc_getAssociatedObject(self, Self.boundAnimationKey) as? BoundAnimation }
    set {
      objc_setAssociatedObject(
        self, Self.boundAnimationKey, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC
      )
    }
  }

  private static let boundAnimationKey = malloc(1)!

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

/// What one ``AppKit/NSProgressIndicator/bind(isAnimated:)`` has to say about the animation, told
/// apart from another's by identity.
@MainActor
private final class BoundAnimation {
  var isAnimated = false
}

#endif

#if canImport(AppKit) && !targetEnvironment(macCatalyst)
  import AppKitNavigation
  import XCTest

  final class NSProgressIndicatorTests: XCTestCase {
    /// Records animation requests instead of running them, so the binding can be observed without
    /// a window or a run loop.
    private final class SpyProgressIndicator: NSProgressIndicator {
      nonisolated(unsafe) var animationRequests: [Bool] = []

      override func startAnimation(_ sender: Any?) {
        animationRequests.append(true)
      }

      override func stopAnimation(_ sender: Any?) {
        animationRequests.append(false)
      }
    }

    /// The binding used to stop working as soon as the caller discarded the returned token: the
    /// token was freshly created and retained by nobody, so it deallocated at the end of the
    /// statement and cancelled the observation behind it.
    @MainActor
    func testKeepsObservingWhenTheTokenIsDiscarded() async {
      @UIBinding var isAnimated = false
      let progressIndicator = SpyProgressIndicator()

      progressIndicator.bind(isAnimated: $isAnimated)
      XCTAssertEqual(progressIndicator.animationRequests, [false])

      isAnimated = true
      await Task.yield()
      XCTAssertEqual(progressIndicator.animationRequests, [false, true])

      isAnimated = false
      await Task.yield()
      XCTAssertEqual(progressIndicator.animationRequests, [false, true, false])
    }

    @MainActor
    func testUnbindStopsObserving() async {
      @UIBinding var isAnimated = false
      let progressIndicator = SpyProgressIndicator()

      progressIndicator.bind(isAnimated: $isAnimated)
      progressIndicator.unbindIsAnimated()

      isAnimated = true
      await Task.yield()
      XCTAssertEqual(progressIndicator.animationRequests, [false])
    }

    @MainActor
    func testRebindingReplacesThePreviousBinding() async {
      @UIBinding var first = false
      @UIBinding var second = false
      let progressIndicator = SpyProgressIndicator()

      progressIndicator.bind(isAnimated: $first)
      progressIndicator.bind(isAnimated: $second)
      progressIndicator.animationRequests.removeAll()

      first = true
      await Task.yield()
      XCTAssertEqual(progressIndicator.animationRequests, [], "the replaced binding must be silent")

      second = true
      await Task.yield()
      XCTAssertEqual(progressIndicator.animationRequests, [true])
    }

    @MainActor
    func testShowsTheProgressTheClosureReturnsAndFollowsIt() async {
      @UIBinding var fractionCompleted: Double? = 25
      let progressIndicator = SpyProgressIndicator()

      progressIndicator.bind(value: { fractionCompleted })
      XCTAssertFalse(progressIndicator.isIndeterminate)
      XCTAssertEqual(progressIndicator.doubleValue, 25)

      fractionCompleted = 50
      await Task.yield()
      XCTAssertFalse(progressIndicator.isIndeterminate)
      XCTAssertEqual(progressIndicator.doubleValue, 50)
    }

    @MainActor
    func testProgressWithoutAValueIsIndeterminateAndAnimates() async {
      @UIBinding var fractionCompleted: Double? = nil
      let progressIndicator = SpyProgressIndicator()

      progressIndicator.bind(value: { fractionCompleted })
      XCTAssertTrue(progressIndicator.isIndeterminate)
      XCTAssertEqual(progressIndicator.animationRequests.last, true)

      fractionCompleted = 50
      await Task.yield()
      XCTAssertFalse(progressIndicator.isIndeterminate)
      XCTAssertEqual(progressIndicator.animationRequests.last, false)
    }

    /// AppKit stops the animation by itself whenever the progress indicator switches between
    /// determinate and indeterminate, so a binding that wants it animated has to have it started
    /// again.
    @MainActor
    func testProgressLeavesTheAnimationToItsOwnBinding() async {
      for isAnimated in [true, false] {
        @UIBinding var fractionCompleted: Double? = 50
        @UIBinding var isAnimatedBinding = isAnimated
        let progressIndicator = SpyProgressIndicator()
        progressIndicator.bind(isAnimated: $isAnimatedBinding)

        progressIndicator.bind(value: { fractionCompleted })
        XCTAssertEqual(progressIndicator.animationRequests.last, isAnimated)

        fractionCompleted = nil
        await Task.yield()
        XCTAssertTrue(progressIndicator.isIndeterminate)
        XCTAssertEqual(progressIndicator.animationRequests.last, isAnimated)
      }
    }

    @MainActor
    func testProgressDecidesOnTheAnimationOnceItsOwnBindingIsGone() {
      for cancelsTheToken in [true, false] {
        @UIBinding var isAnimated = false
        let progressIndicator = SpyProgressIndicator()
        let token = progressIndicator.bind(isAnimated: $isAnimated)
        progressIndicator.bind(value: { nil })
        XCTAssertEqual(progressIndicator.animationRequests.last, false)

        if cancelsTheToken {
          token.cancel()
        } else {
          progressIndicator.unbindIsAnimated()
        }

        XCTAssertEqual(progressIndicator.animationRequests.last, true)
      }
    }

    /// What a cancellation leaves for the main thread runs only after the next binding is in place.
    @MainActor
    func testAnimationBindingCancelledOffTheMainThreadLeavesTheNextOneAlone() async {
      @UIBinding var first = false
      @UIBinding var second = false
      let progressIndicator = SpyProgressIndicator()
      progressIndicator.bind(value: { nil })
      let token = progressIndicator.bind(isAnimated: $first)

      cancelOnAnotherThread(token)
      progressIndicator.bind(isAnimated: $second)
      await runMainQueue()

      XCTAssertEqual(progressIndicator.animationRequests.last, false)
    }

    @MainActor
    func testUnbindingTheValueStopsFollowingIt() async {
      @UIBinding var fractionCompleted: Double? = 25
      let progressIndicator = SpyProgressIndicator()
      progressIndicator.bind(value: { fractionCompleted })

      progressIndicator.unbindValue()
      fractionCompleted = 50
      await Task.yield()

      XCTAssertEqual(progressIndicator.doubleValue, 25)
    }
  }
#endif

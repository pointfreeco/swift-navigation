#if canImport(AppKit) && !targetEnvironment(macCatalyst)
  import AppKit
  import AppKitNavigation
  import Testing

  /// A gesture recognizer runs closure actions, next to a target-action pair of the app's own.
  @MainActor
  @Suite struct GestureRecognizerActionTests {
    init() {
      // NB: Actions are sent through 'NSApplication.sendAction(_:to:from:)', which silently does
      //     nothing when no application object exists yet.
      _ = NSApplication.shared
    }

    @Test("a recognized gesture runs the closure action and hands it the recognizer")
    func recognizedGestureRunsTheClosureAction() {
      let clickRecognizer = NSClickGestureRecognizer()
      var recognizers: [NSClickGestureRecognizer] = []
      clickRecognizer.addAction { recognizer in recognizers.append(recognizer) }

      recognizeGesture(of: clickRecognizer)

      #expect(recognizers == [clickRecognizer])
    }

    @Test("the target and action the app set first keep working next to a closure action")
    func existingTargetActionKeepsWorking() {
      let recipient = ActionRecipient()
      let clickRecognizer = NSClickGestureRecognizer(
        target: recipient, action: #selector(ActionRecipient.receiveAction(_:))
      )
      var closureCallCount = 0
      clickRecognizer.addAction { _ in closureCallCount += 1 }

      recognizeGesture(of: clickRecognizer)

      #expect(recipient.callCount == 1)
      #expect(closureCallCount == 1)
    }

    @Test("a removed closure action no longer runs")
    func removedClosureActionNoLongerRuns() {
      let clickRecognizer = NSClickGestureRecognizer()
      var closureCallCount = 0
      let identifier = clickRecognizer.addAction { _ in closureCallCount += 1 }

      clickRecognizer.removeAction(for: identifier)
      recognizeGesture(of: clickRecognizer)

      #expect(closureCallCount == 0)
    }

    /// What AppKit does once it has recognized the gesture: it sends the recognizer's action.
    private func recognizeGesture(of gestureRecognizer: NSGestureRecognizer) {
      guard let action = gestureRecognizer.action else { return }
      NSApplication.shared.sendAction(action, to: gestureRecognizer.target, from: gestureRecognizer)
    }

    private final class ActionRecipient: NSObject {
      private(set) var callCount = 0

      @objc func receiveAction(_ sender: Any?) {
        callCount += 1
      }
    }
  }
#endif

#if canImport(AppKit) && !targetEnvironment(macCatalyst)

  import Foundation

  extension MainActor {
    /// Runs `operation` on the main actor: right away when called on the main thread, and
    /// otherwise as soon as the main queue gets to it.
    ///
    /// A binding's token is `Sendable`, so whoever holds it may cancel it, or let go of it last,
    /// on any thread, while what cancelling takes apart — a control's observers, actions and
    /// proxies — is only the main thread's to touch. Taken apart late, it may meet a binding made
    /// since, which it has to leave in place.
    static func runOnMainThread(_ operation: @escaping @MainActor @Sendable () -> Void) {
      guard Thread.isMainThread else {
        DispatchQueue.main.async {
          MainActor._assumeIsolated(operation)
        }
        return
      }
      MainActor._assumeIsolated(operation)
    }
  }
#endif

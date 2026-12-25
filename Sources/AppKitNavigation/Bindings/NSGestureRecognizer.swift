#if canImport(AppKit) && !targetEnvironment(macCatalyst)

import AppKit

// NB: A continuous gesture recognizer sends its action for every change of its state, so closure
//     actions run when the gesture begins, each time it changes, and when it ends or is cancelled.
extension NSGestureRecognizer: TargetActionProtocol {}

#endif

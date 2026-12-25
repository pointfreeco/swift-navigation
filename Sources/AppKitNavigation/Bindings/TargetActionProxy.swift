#if canImport(AppKit) && !targetEnvironment(macCatalyst)

public import AppKit

/// A control that sends a second action, `doubleAction`, to its target for double clicks.
///
/// AppKit declares the property on each of these classes separately.
@MainActor
protocol DoubleActionSending: NSControl {
  var doubleAction: Selector? { get set }
}

extension DoubleActionSending {
  /// The double action the control was given, or `nil` if it has none of its own.
  ///
  /// A table or a browser without one reports its action instead, which is also what it sends for
  /// the second click. So ask only once the proxy has taken the action over: a double action the
  /// app set does not follow then, even if it was the same as the action.
  fileprivate var ownDoubleAction: Selector? {
    doubleAction == action ? nil : doubleAction
  }
}

extension NSTableView: DoubleActionSending {}
extension NSPathControl: DoubleActionSending {}
extension NSBrowser: DoubleActionSending {}

@MainActor
class TargetActionProxy: NSObject {
  typealias ActionClosure = (Any?) -> Void

  typealias ActionIdentifier = UUID

  private struct Action: Identifiable {
    let id = UUID()

    var closure: ActionClosure

    func invoke(_ sender: Any?) {
      closure(sender)
    }
  }

  private var bindingActions: [Action] = []

  private var actions: [Action] = []

  private struct DoubleAction: Identifiable {
    let id = UUID()

    /// Finds out what was double-clicked, and returns what to do about it.
    var prepare: () -> (() -> Void)?
  }

  private var doubleActions: [DoubleAction] = []

  // NB: Held weakly, as AppKit holds a control's target. The target is usually the view controller
  //     that owns the control, and the control owns this proxy, so a strong reference would keep
  //     all three alive.
  private weak var originTarget: AnyObject?

  private var originAction: Selector?

  /// The double action the control had of its own, once it has been taken over.
  private var originDoubleAction: Selector?

  /// Whether this proxy registered itself as an *additional* target to run its closures, rather
  /// than taking over the control's single `target` / `action` pair.
  ///
  /// AppKit has stored several target-action pairs per control since macOS 11, but the event that
  /// stands for "the control's action fired" — `primaryActionTriggered` — is only delivered from
  /// macOS 27 on. Below that, only tracking events are sent, which is not the same thing (a
  /// keyboard-driven button never tracks), so the proxy still has to take the pair over.
  ///
  /// No control event stands for a double click on any release, so adding a double action takes
  /// the pair over even when this is `true`. The pair then only passes the original action on.
  private let registersAsAdditionalTarget: Bool

  init(owner: any TargetActionProtocol) {
    if #available(macOS 27, *) {
      registersAsAdditionalTarget = owner is NSControl
    } else {
      registersAsAdditionalTarget = false
    }
    super.init()

    if #available(macOS 27, *), registersAsAdditionalTarget, let control = owner as? NSControl {
      // NB: Only 'primaryActionTriggered' stands for "the control sent its action". Measured on
      //     macOS 27.2, every 'sendAction(_:to:)' delivers it exactly once, for every control type
      //     — buttons, switches, steppers, segmented controls, sliders, text fields, date pickers,
      //     color wells and path controls alike — which is what target-action delivered before.
      //     'valueChanged' is no substitute and must not be added alongside it: a click delivers
      //     it on top of 'primaryActionTriggered' (registering both ran every closure twice), a
      //     stepper click delivers it twice, and 'sendAction(_:to:)' does not deliver it at all.
      //
      //     A text field's per-keystroke changes arrive through the notification below on every
      //     OS version, so text fields need nothing more.
      control.addTarget(self, action: #selector(invokeAction(_:)), for: [.primaryActionTriggered])
    } else {
      takeOverTargetAction(of: owner)
      // NB: The double action goes to the same target, which is this proxy from now on.
      if let control = owner as? any DoubleActionSending, control.ownDoubleAction != nil {
        takeOverDoubleAction(of: control)
      }
    }

    if let textField = owner as? NSTextField {
      NotificationCenter.default.addObserver(
        self,
        selector: #selector(controlTextDidChange(_:)),
        name: NSControl.textDidChangeNotification,
        object: textField
      )
    }
  }

  /// Takes the font manager's target-action pair over.
  ///
  /// The font manager cannot conform to ``TargetActionProtocol``, since its `action` is not
  /// optional, and it is no control, so it has no additional targets to register with on any OS
  /// version.
  init(fontManager: NSFontManager) {
    registersAsAdditionalTarget = false
    super.init()
    originTarget = fontManager.target
    originAction = fontManager.action
    fontManager.target = self
    fontManager.action = #selector(invokeAction(_:))
  }

  /// Makes this proxy the owner's target, and remembers the pair the owner had so that it can be
  /// passed on. Does nothing for the parts of the pair that are the proxy's already.
  private func takeOverTargetAction(of owner: any TargetActionProtocol) {
    let currentTarget = owner.target
    let currentAction = owner.action
    if currentTarget !== self {
      originTarget = currentTarget
      owner.target = self
    }
    if registersAsAdditionalTarget {
      // NB: The closures run for 'primaryActionTriggered' already, so the pair must not run them
      //     again, and an owner that had no action needs none.
      guard let currentAction, currentAction != #selector(forwardAction(_:)) else { return }
      originAction = currentAction
      owner.action = #selector(forwardAction(_:))
    } else if currentAction != #selector(invokeAction(_:)) {
      originAction = currentAction
      owner.action = #selector(invokeAction(_:))
    }
  }

  /// Makes the control send its double action to this proxy, and remembers the one it had. Comes
  /// after ``takeOverTargetAction(of:)``, which is what tells the two apart.
  private func takeOverDoubleAction(of control: some DoubleActionSending) {
    guard control.doubleAction != #selector(invokeDoubleAction(_:)) else { return }
    originDoubleAction = control.ownDoubleAction
    control.doubleAction = #selector(invokeDoubleAction(_:))
  }

  @objc func controlTextDidChange(_ obj: Notification) {
    bindingActions.forEach { $0.invoke(obj.object) }
    actions.forEach { $0.invoke(obj.object) }
  }

  @objc func invokeAction(_ sender: Any?) {
    // NB: When registered as an additional target, the control's own pair still delivers the
    //     original action, either directly or through 'forwardAction(_:)', so forwarding here
    //     would double up.
    if !registersAsAdditionalTarget {
      forward(originAction, from: sender)
    }
    bindingActions.forEach { $0.invoke(sender) }
    actions.forEach { $0.invoke(sender) }
  }

  /// Stands in for the original action of a control whose closures run through an additional
  /// target, once a double action has taken the control's pair over.
  @objc func forwardAction(_ sender: Any?) {
    forward(originAction, from: sender)
  }

  @objc func invokeDoubleAction(_ sender: Any?) {
    // NB: Before anything else gets to run: the app's own action, or an earlier closure, may well
    //     change what the control shows.
    let preparedDoubleActions = doubleActions.compactMap { $0.prepare() }
    if originDoubleAction != nil {
      forward(originDoubleAction, from: sender)
    } else if registersAsAdditionalTarget {
      // NB: A control without a double action sends its action for the second click too. It only
      //     has one now because it was taken over, so the second click still does what it did.
      forwardAction(sender)
    } else {
      invokeAction(sender)
    }
    preparedDoubleActions.forEach { $0() }
  }

  /// Sends one of the original actions to the original target.
  private func forward(_ originalAction: Selector?, from sender: Any?) {
    guard let originalAction else { return }
    // NB: A 'nil' original target is forwarded as 'nil': it means "up the responder chain", which
    //     is where 'sendAction(_:to:from:)' routes it. Menu items, controls wired to the first
    //     responder, and the font manager rely on that: unless an app changes it, the font
    //     manager's target is 'nil', and its 'changeFont:' travels up the chain to whichever text
    //     view is first responder.
    NSApplication.shared.sendAction(originalAction, to: originTarget, from: sender)
  }

  @discardableResult
  func addAction(_ actionClosure: @escaping ActionClosure) -> ActionIdentifier {
    let action = Action(closure: actionClosure)
    actions.append(action)
    return action.id
  }

  func removeAction(for id: ActionIdentifier) {
    actions.removeAll { $0.id == id }
  }

  func removeAllActions() {
    actions.removeAll()
  }

  /// Adds what to do when `control`, the owner of this proxy, sends its double action.
  ///
  /// - Parameters:
  ///   - control: The owner of this proxy.
  ///   - prepare: Called first, to find out what was double-clicked. Returns the closure to run
  ///     once the control's own actions have been sent, or `nil` if there is nothing to do.
  @discardableResult
  func addDoubleAction(
    on control: some DoubleActionSending, prepare: @escaping () -> (() -> Void)?
  ) -> ActionIdentifier {
    takeOverTargetAction(of: control)
    takeOverDoubleAction(of: control)
    let doubleAction = DoubleAction(prepare: prepare)
    doubleActions.append(doubleAction)
    return doubleAction.id
  }

  func removeDoubleAction(for id: ActionIdentifier) {
    doubleActions.removeAll { $0.id == id }
  }

  func removeAllDoubleActions() {
    doubleActions.removeAll()
  }

  @discardableResult
  func addBindingAction(_ bindingActionClosure: @escaping ActionClosure) -> ActionIdentifier {
    let bindingAction = Action(closure: bindingActionClosure)
    bindingActions.append(bindingAction)
    return bindingAction.id
  }

  func removeBindingAction(for id: ActionIdentifier) {
    bindingActions.removeAll { $0.id == id }
  }

  func removeAllBindingActions() {
    bindingActions.removeAll()
  }
}

/// AppKit enables a menu item or a toolbar item by asking its target. Once the proxy has taken the
/// item's target-action pair over, it is the one asked, so it answers the way the original pair
/// would have been answered.
extension TargetActionProxy: NSMenuItemValidation, NSToolbarItemValidation {
  func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
    validateOriginalAction(for: menuItem) { receiver in
      receiver.validateMenuItem?(menuItem)
    }
  }

  func validateToolbarItem(_ item: NSToolbarItem) -> Bool {
    validateOriginalAction(for: item) { receiver in
      receiver.validateToolbarItem?(item)
    }
  }

  private func validateOriginalAction(
    for item: any NSValidatedUserInterfaceItem,
    asking askReceiver: (AnyObject) -> Bool?
  ) -> Bool {
    // NB: An item that only runs closure actions has no one else to ask.
    guard let originAction else { return true }
    // NB: With no receiver for the original action, AppKit would have disabled the item.
    guard
      let receiver = NSApplication.shared.target(
        forAction: originAction, to: originTarget, from: item
      ) as AnyObject?
    else { return false }
    // NB: Looked up dynamically rather than through a protocol cast, since a receiver may
    //     implement these methods without declaring the protocols, as AppKit long allowed.
    if let answer = askReceiver(receiver) {
      return answer
    }
    return receiver.validateUserInterfaceItem?(item) ?? true
  }
}

#endif

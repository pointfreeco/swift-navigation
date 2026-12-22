import UIKitNavigation
import XCTest

final class PresentationTests: XCTestCase {
  @MainActor
  func testPresents_IsPresented() async throws {
    let vc = BasicViewController()
    try await setUp(controller: vc)

    await assertEventuallyNil(vc.presentedViewController)

    withUITransaction(\.uiKit.disablesAnimations, true) {
      vc.model.isPresented = true
    }
    await assertEventuallyNotNil(vc.presentedViewController)
    await assertEventuallyEqual(vc.isPresenting, true)

    withUITransaction(\.uiKit.disablesAnimations, true) {
      vc.model.isPresented = false
    }
    await assertEventuallyNil(vc.presentedViewController)
    await assertEventuallyEqual(vc.isPresenting, false)
  }

  @MainActor
  func testPresents_Item() async throws {
    let vc = BasicViewController()
    try await setUp(controller: vc)

    await assertEventuallyNil(vc.presentedViewController)

    withUITransaction(\.uiKit.disablesAnimations, true) {
      vc.model.presentedChild = Model()
    }
    await assertEventuallyNotNil(vc.presentedViewController)
    await assertEventuallyEqual(vc.isPresenting, true)

    withUITransaction(\.uiKit.disablesAnimations, true) {
      vc.model.presentedChild = nil
    }
    await assertEventuallyNil(vc.presentedViewController)
    await assertEventuallyEqual(vc.isPresenting, false)
  }

  @MainActor
  func testPresents_Dismissal() async throws {
    let vc = BasicViewController()
    try await setUp(controller: vc)

    await assertEventuallyNil(vc.presentedViewController)

    func runDismissalSteps() async throws {
      withUITransaction(\.uiKit.disablesAnimations, true) {
        vc.model.isPresented = true
      }
      await assertEventuallyNotNil(vc.presentedViewController)

      withUITransaction(\.uiKit.disablesAnimations, true) {
        vc.presentedViewController?.dismiss(animated: false)
      }
      await assertEventuallyNil(vc.presentedViewController)
      await assertEventuallyEqual(vc.model.isPresented, false)
      await assertEventuallyEqual(vc.isPresenting, false)
    }

    // Race condition exists in dismissal logic that seems to
    // only occur in tests. Run repeatedly to catch a single
    // failure since odds of a failure are about 30%
    for _ in 0..<100 {
      try await runDismissalSteps()
    }
  }

  @MainActor
  func testPresents_TraitDismissal() async throws {
    let vc = BasicViewController()
    try await setUp(controller: vc)

    await assertEventuallyNil(vc.presentedViewController)

    withUITransaction(\.uiKit.disablesAnimations, true) {
      vc.model.isPresented = true
    }
    await assertEventuallyNotNil(vc.presentedViewController)

    withUITransaction(\.uiKit.disablesAnimations, true) {
      vc.presentedViewController?.traitCollection.dismiss()
    }
    await assertEventuallyNil(vc.presentedViewController)
    await assertEventuallyEqual(vc.model.isPresented, false)
    await assertEventuallyEqual(vc.isPresenting, false)
  }

  @MainActor
  func testPresents_DeepLink() async throws {
    let vc = BasicViewController(model: Model(isPresented: true))
    try await setUp(controller: vc)

    await assertEventuallyNotNil(vc.presentedViewController)

    withUITransaction(\.uiKit.disablesAnimations, true) {
      vc.model.isPresented = false
    }
    await assertEventuallyNil(vc.presentedViewController)
  }

  @MainActor
  func testPresents_DeepLink_EarlyViewDidLoad() async throws {
    let vc = BasicViewController(model: Model(isPresented: true))
    try await setUp(controller: vc)

    await assertEventuallyNotNil(vc.presentedViewController)

    withUITransaction(\.uiKit.disablesAnimations, true) {
      vc.model.isPresented = false
    }
    await assertEventuallyNil(vc.presentedViewController)
  }

  @MainActor
  func testPresents_Nested_ParentItemChanges() async throws {
    let vc = BasicViewController(model: Model(presentedChild: Model()))
    try await setUp(controller: vc)

    await assertEventuallyNotNil(vc.presentedViewController)

    let firstPresented = try XCTUnwrap(vc.presentedViewController)

    withUITransaction(\.uiKit.disablesAnimations, true) {
      vc.model.presentedChild?.presentedChild = Model()
    }
    await assertEventuallyNotNil(vc.presentedViewController?.presentedViewController)

    withUITransaction(\.uiKit.disablesAnimations, true) {
      vc.model.presentedChild = Model()
    }
    await assertEventuallyNotEqual(firstPresented, vc.presentedViewController)
  }

  @MainActor
  func testPresents_ChangePresentedScreenInPresented() async throws {
    let vc = BasicViewController()
    try await setUp(controller: vc)

    await assertEventuallyNil(vc.presentedViewController)

    withUITransaction(\.uiKit.disablesAnimations, true) {
      vc.model.presentedChild = Model()
    }
    await assertEventuallyNotNil(vc.presentedViewController)

    withUITransaction(\.uiKit.disablesAnimations, true) {
      vc.model.presentedChild?.presentedChild = Model()
    }
    await assertEventuallyNotNil(vc.presentedViewController)

    try await Task.sleep(for: .seconds(0.5))
    withUITransaction(\.uiKit.disablesAnimations, true) {
      vc.model.presentedChild?.presentedChild = Model()
    }

    try await Task.sleep(for: .seconds(0.5))
    await assertEventuallyNotNil(vc.presentedViewController)
  }

  @MainActor
  func testPushViewController_IsPushed() async throws {
    let vc = BasicViewController()
    let nav = UINavigationController(rootViewController: vc)
    try await setUp(controller: nav)

    await assertEventuallyEqual(nav.viewControllers.count, 1)

    withUITransaction(\.uiKit.disablesAnimations, true) {
      vc.model.isPushed = true
    }
    await assertEventuallyEqual(nav.viewControllers.count, 2)

    withUITransaction(\.uiKit.disablesAnimations, true) {
      vc.model.isPushed = false
    }
    await assertEventuallyEqual(nav.viewControllers.count, 1)
  }

  @MainActor
  func testPushViewController_Item() async throws {
    let vc = BasicViewController()
    let nav = UINavigationController(rootViewController: vc)
    try await setUp(controller: nav)

    await assertEventuallyEqual(nav.viewControllers.count, 1)

    withUITransaction(\.uiKit.disablesAnimations, true) {
      vc.model.pushedChild = Model()
    }
    await assertEventuallyEqual(nav.viewControllers.count, 2)

    withUITransaction(\.uiKit.disablesAnimations, true) {
      vc.model.pushedChild = nil
    }
    await assertEventuallyEqual(nav.viewControllers.count, 1)
  }

  @MainActor
  func testPushViewController_Pop_Represent() async throws {
    let vc = BasicViewController()
    let nav = UINavigationController(rootViewController: vc)
    try await setUp(controller: nav)

    await assertEventuallyEqual(nav.viewControllers.count, 1)

    withUITransaction(\.uiKit.disablesAnimations, true) {
      vc.model.pushedChild = Model()
    }
    await assertEventuallyEqual(nav.viewControllers.count, 2)

    try await Task.sleep(for: .seconds(1))
    nav.popViewController(animated: false)
    await assertEventuallyEqual(nav.viewControllers.count, 1)
    await assertEventuallyNil(vc.model.pushedChild)

    try await Task.sleep(for: .seconds(1))
    withUITransaction(\.uiKit.disablesAnimations, true) {
      vc.model.pushedChild = Model()
    }
    await assertEventuallyEqual(nav.viewControllers.count, 2)
  }

  @MainActor
  func testPushViewController_Pop_RepresentImmediately() async throws {
    class Child: ViewController {
      var onPop: (() -> Void)?
      override func didMove(toParent parent: UIViewController?) {
        super.didMove(toParent: parent)
        if parent == nil { onPop?() }
      }
    }
    class VC: ViewController {
      @UIBindable var model = Model()
      var onFirstPop: (() -> Void)?
      override func viewDidLoad() {
        super.viewDidLoad()
        navigationDestination(isPresented: $model.isPushed) { [weak self] in
          let child = Child()
          child.onPop = self?.onFirstPop
          self?.onFirstPop = nil
          return child
        }
      }
    }
    let vc = VC()
    vc.onFirstPop = { [weak vc] in
      XCTAssertEqual(vc?.model.isPushed, false)
      vc?.model.isPushed = true
    }
    let nav = UINavigationController(rootViewController: vc)
    try await setUp(controller: nav)

    vc.model.isPushed = true
    await assertEventuallyEqual(nav.viewControllers.count, 2)
    try await Task.sleep(for: .seconds(1))

    let child = nav.viewControllers.last
    nav.popViewController(animated: true)
    try await Task.sleep(for: .seconds(1))
    XCTAssertEqual(nav.viewControllers.count, 2)
    XCTAssertNotIdentical(nav.viewControllers.last, child)
    XCTAssertEqual(vc.model.isPushed, true)

    vc.model.isPushed = false
    await assertEventuallyEqual(nav.viewControllers.count, 1)
  }

  @MainActor
  func testPushViewController_StateDismissal_RepresentWhilePopping() async throws {
    let vc = BasicViewController()
    let nav = UINavigationController(rootViewController: vc)
    try await setUp(controller: nav)

    vc.model.isPushed = true
    await assertEventuallyEqual(nav.viewControllers.count, 2)
    try await Task.sleep(for: .seconds(1))

    vc.model.isPushed = false
    try await Task.sleep(for: .seconds(0.2))
    vc.model.isPushed = true

    try await Task.sleep(for: .seconds(1))
    XCTAssertEqual(nav.viewControllers.count, 2)
    XCTAssertEqual(vc.model.isPushed, true)
  }

  @MainActor
  func testPushViewController_TraitDismissal() async throws {
    let vc = BasicViewController()
    let nav = UINavigationController(rootViewController: vc)
    try await setUp(controller: nav)

    await assertEventuallyEqual(nav.viewControllers.count, 1)

    withUITransaction(\.uiKit.disablesAnimations, true) {
      vc.model.isPushed = true
    }
    await assertEventuallyEqual(nav.viewControllers.count, 2)

    withUITransaction(\.uiKit.disablesAnimations, true) {
      nav.viewControllers.last?.traitCollection.dismiss()
    }
    await assertEventuallyEqual(nav.viewControllers.count, 1)
  }

  @MainActor
  func testPushViewController_DeepLink() async throws {
    let vc = BasicViewController(model: Model(isPushed: true))
    let nav = UINavigationController(rootViewController: vc)
    try await setUp(controller: nav)

    await assertEventuallyEqual(nav.viewControllers.count, 2)

    vc.model.isPushed = false
    await assertEventuallyEqual(nav.viewControllers.count, 1)
  }

  @MainActor
  func testPushViewController_DeepLink_MultipleScreens() async throws {
    let vc = BasicViewController(
      model: Model(pushedChild: Model(pushedChild: Model(pushedChild: Model())))
    )
    let nav = UINavigationController(rootViewController: vc)
    try await setUp(controller: nav)

    await assertEventuallyEqual(nav.viewControllers.count, 4)
  }

  @MainActor
  func testPushViewController_DeepLink_EarlyViewDidLoad() async throws {
    let vc = BasicViewController(model: Model(isPushed: true))
    let nav = UINavigationController(rootViewController: vc)
    try await setUp(controller: nav)

    await assertEventuallyEqual(nav.viewControllers.count, 2)

    vc.model.isPushed = false
    await assertEventuallyEqual(nav.viewControllers.count, 1)
  }

  @MainActor
  func testPushViewController_DismissMultipleScreens() async throws {
    let vc = BasicViewController()
    let nav = UINavigationController(rootViewController: vc)
    try await setUp(controller: nav)

    await assertEventuallyEqual(nav.viewControllers.count, 1)

    withUITransaction(\.uiKit.disablesAnimations, true) {
      vc.model.pushedChild = Model()
    }
    await assertEventuallyEqual(nav.viewControllers.count, 2)

    withUITransaction(\.uiKit.disablesAnimations, true) {
      vc.model.pushedChild?.pushedChild = Model()
    }
    await assertEventuallyEqual(nav.viewControllers.count, 3)

    withUITransaction(\.uiKit.disablesAnimations, true) {
      vc.model.pushedChild?.pushedChild?.pushedChild = Model()
    }
    await assertEventuallyEqual(nav.viewControllers.count, 4)

    withUITransaction(\.uiKit.disablesAnimations, true) {
      nav.viewControllers[1].traitCollection.dismiss()
    }
    await assertEventuallyEqual(nav.viewControllers.count, 1)
  }

  @MainActor
  func testPushViewController_ManualPop() async throws {
    // TODO: This test works in 18.2 but fails in 18.4+. Investigate.
    if #available(iOS 18.4, *) { return }
    let vc = BasicViewController(
      model: Model(pushedChild: Model(pushedChild: Model(pushedChild: Model())))
    )
    let nav = UINavigationController(rootViewController: vc)
    try await setUp(controller: nav)

    await assertEventuallyEqual(nav.viewControllers.count, 4)

    nav.popViewController(animated: false)
    await assertEventuallyEqual(nav.viewControllers.count, 3)
    await assertEventuallyNil(vc.model.pushedChild?.pushedChild?.pushedChild)
    await assertEventuallyNotNil(vc.model.pushedChild?.pushedChild)

    nav.popViewController(animated: false)
    await assertEventuallyEqual(nav.viewControllers.count, 2)
    await assertEventuallyNil(vc.model.pushedChild?.pushedChild)
    await assertEventuallyNotNil(vc.model.pushedChild)

    nav.popViewController(animated: false)
    await assertEventuallyEqual(nav.viewControllers.count, 1)
    await assertEventuallyNotNil(vc.model.pushedChild)
  }

  @MainActor
  func testPresent_RepresentOnIdentityChange() async throws {
    let vc = BasicViewController()
    try await setUp(controller: vc)

    await assertEventuallyNil(vc.presentedViewController)

    withUITransaction(\.uiKit.disablesAnimations, true) {
      vc.model.presentedChild = Model()
    }
    await assertEventuallyNotNil(vc.presentedViewController)

    withUITransaction(\.uiKit.disablesAnimations, true) {
      vc.model.presentedChild = Model()
    }
    await assertEventuallyEqual(
      (vc.presentedViewController as? BasicViewController)?.model.id,
      vc.model.presentedChild?.id
    )
  }

  @MainActor
  func testPushFireAndForget_PushStateDriven() async throws {
    let nav = UINavigationController(rootViewController: ViewController())
    try await setUp(controller: nav)
    await assertEventuallyEqual(nav.viewControllers.count, 1)

    let child = BasicViewController(model: Model())
    nav.pushViewController(child, animated: false)
    await assertEventuallyEqual(nav.viewControllers.count, 2)

    withUITransaction(\.uiKit.disablesAnimations, true) {
      child.model.isPushed = true
    }
    await assertEventuallyEqual(nav.viewControllers.count, 3)
    withUITransaction(\.uiKit.disablesAnimations, true) {
      nav.viewControllers[2].traitCollection.dismiss()
    }
    await assertEventuallyEqual(nav.viewControllers.count, 2)
  }

  @MainActor
  func testDismissMultiplePresentations() async throws {
    class VC: ViewController {
      @UIBinding var isPresented = false
      override func viewDidLoad() {
        super.viewDidLoad()
        present(isPresented: $isPresented) { VC() }
      }
    }

    let vc = VC()
    try await setUp(controller: vc)

    vc.isPresented = true
    await assertEventuallyNotNil(vc.presentedViewController)

    try XCTUnwrap(vc.presentedViewController as? VC).isPresented = true
    await assertEventuallyNotNil(vc.presentedViewController?.presentedViewController)

    vc.isPresented = false
    await assertEventuallyNil(vc.presentedViewController, timeout: 2)
  }

  @MainActor
  func testDismissLeafPresentationDirectly() async throws {
    class VC: ViewController {
      @UIBinding var isPresented = false
      override func viewDidLoad() {
        super.viewDidLoad()
        present(isPresented: $isPresented) { VC() }
      }
    }

    let vc = VC()
    try await setUp(controller: vc)

    vc.isPresented = true
    await assertEventuallyNotNil(vc.presentedViewController)

    try XCTUnwrap(vc.presentedViewController as? VC).isPresented = true
    await assertEventuallyNotNil(vc.presentedViewController?.presentedViewController)

    vc.presentedViewController?.presentedViewController?.dismiss(animated: false)
    try await Task.sleep(for: .seconds(0.5))
    await assertEventuallyNotNil(vc.presentedViewController, timeout: 2)
  }

  @MainActor func testDismissMiddlePresentation() async throws {
    class VC: ViewController {
      @UIBinding var isPresented = false
      override func viewDidLoad() {
        super.viewDidLoad()
        present(isPresented: $isPresented) { VC() }
      }
    }

    let vc = VC()
    try await setUp(controller: vc)

    vc.isPresented = true
    try await Task.sleep(for: .seconds(0.5))
    await assertEventuallyNotNil(vc.presentedViewController)

    try XCTUnwrap(vc.presentedViewController as? VC).isPresented = true
    try await Task.sleep(for: .seconds(0.5))
    await assertEventuallyNotNil(vc.presentedViewController?.presentedViewController)

    try XCTUnwrap(vc.presentedViewController?.presentedViewController as? VC).isPresented = true
    try await Task.sleep(for: .seconds(0.5))
    await assertEventuallyNotNil(vc.presentedViewController?.presentedViewController)

    try XCTUnwrap(vc.presentedViewController as? VC).isPresented = false
    try await Task.sleep(for: .seconds(0.5))
    await assertEventuallyNotNil(vc.presentedViewController as? VC)
    await assertEventuallyNil(vc.presentedViewController?.presentedViewController, timeout: 2)
  }

  @MainActor func testNestedPresentationParentDismissalDismissesChild() async throws {
    let nav = UINavigationController(rootViewController: ViewController())
    try await setUp(controller: nav)
    await assertEventuallyEqual(nav.viewControllers.count, 1)

    var child: BasicViewController? = BasicViewController(model: Model())
    nav.pushViewController(child!, animated: false)
    await assertEventuallyEqual(nav.viewControllers.count, 2)

    try await Task.sleep(for: .seconds(0.5))
    withUITransaction(\.uiKit.disablesAnimations, true) {
      child!.model.isPresented = true
    }
    try await Task.sleep(for: .seconds(0.5))

    await assertEventuallyNotNil(child!.presentedViewController)
    XCTAssertEqual(child!.presentedViewController, nav.presentedViewController)
    nav.popToRootViewController(animated: false)
    try await Task.sleep(for: .seconds(0.5))

    child = nil
    try await Task.sleep(for: .seconds(0.5))

    await assertEventuallyEqual(nav.viewControllers.count, 1)
    await assertEventuallyNil(nav.presentedViewController)
  }

  @MainActor func testAnimatedPopFromModallyNavigationController() async throws {
    class VC: ViewController {
      @UIBinding var presentedChild: Model?
      override func viewDidLoad() {
        super.viewDidLoad()
        present(item: $presentedChild) { model in
          let root = BasicViewController(model: model)
          return UINavigationController(rootViewController: root)
        }
      }
    }
    let vc = VC()
    try await setUp(controller: vc)

    vc.presentedChild = Model()
    await assertEventuallyNotNil(vc.presentedViewController)

    vc.presentedChild?.isPushed = true
    await assertEventuallyEqual(
      (vc.presentedViewController as? UINavigationController)?.viewControllers.count,
      2
    )

    try await Task.sleep(for: .seconds(0.3))
    vc.presentedChild?.isPushed = false
    await assertEventuallyEqual(
      (vc.presentedViewController as? UINavigationController)?.viewControllers.count,
      1
    )
    await assertEventuallyNotNil(vc.presentedChild)
  }

  @MainActor func testOnDismissCalledForInteractiveDismissal() async throws {
    let vc = BasicViewController()
    try await setUp(controller: vc)

    await assertEventuallyNil(vc.presentedViewController)

    withUITransaction(\.uiKit.disablesAnimations, true) {
      vc.model.isPresented = true
    }
    await assertEventuallyNotNil(vc.presentedViewController)
    await assertEventuallyEqual(vc.isPresenting, true)

    vc.presentedViewController!.dismiss(animated: false)
    await assertEventuallyNil(vc.presentedViewController)
    await assertEventuallyEqual(vc.isPresenting, false)
  }

  @Observable
  fileprivate final class Destinations: Identifiable {
    @CasePathable
    enum Destination {
      case presentedA
      case presentedB
    }
    var destination: Destination?
  }

  @MainActor func testOnDismissNotCalledForUnrelatedDismissal() async throws {
    class A: ViewController {}
    class B: ViewController {}
    class VC: ViewController {
      @UIBindable var model = Destinations()
      var onDismissA: (() -> Void)?
      var onDismissB: (() -> Void)?
      override func viewDidLoad() {
        super.viewDidLoad()
        present(isPresented: UIBinding($model.destination.presentedA)) { [weak self] in
          self?.onDismissA?()
        } content: {
          A()
        }
        present(isPresented: UIBinding($model.destination.presentedB)) { [weak self] in
          self?.onDismissB?()
        } content: {
          B()
        }
      }
    }
    let vc = VC()
    vc.onDismissB = { XCTFail() }
    try await setUp(controller: vc)

    await assertEventuallyNil(vc.presentedViewController)

    withUITransaction(\.uiKit.disablesAnimations, true) {
      vc.model.destination = .presentedA
    }
    await assertEventually(vc.presentedViewController is A)

    withUITransaction(\.uiKit.disablesAnimations, true) {
      vc.model.destination = .presentedB
    }
    await assertEventually(vc.presentedViewController is B)
    vc.onDismissB = nil
  }

  @MainActor
  func testPushViewController_ManualPopMultiple() async throws {
    let vc = BasicViewController(
      model: Model(pushedChild: Model(pushedChild: Model()))
    )
    let nav = UINavigationController(rootViewController: vc)
    try await setUp(controller: nav)

    await assertEventuallyEqual(nav.viewControllers.count, 3)

    nav.popToViewController(nav.viewControllers[0], animated: false)
    await assertEventuallyEqual(nav.viewControllers.count, 1)
    await assertEventuallyNil(vc.model.pushedChild)
  }

  @MainActor
  func testRepresentWhileDismissing_StillCallsOnDismiss() async throws {
    final class DismissCounter { var count = 0 }
    let counter = DismissCounter()

    final class VC: ViewController {
      @UIBinding var presentedChild: Model?
      let counter: DismissCounter
      init(counter: DismissCounter) {
        self.counter = counter
        super.init(nibName: nil, bundle: nil)
      }
      required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
      override func viewDidLoad() {
        super.viewDidLoad()
        present(item: $presentedChild) { [counter] in
          counter.count += 1
        } content: { _ in
          ViewController()
        }
      }
    }

    let vc = VC(counter: counter)
    try await setUp(controller: vc)

    vc.presentedChild = Model()
    await assertEventuallyNotNil(vc.presentedViewController)
    try await Task.sleep(for: .seconds(0.5))

    vc.presentedChild = Model()
    try await Task.sleep(for: .seconds(0.05))
    vc.presentedChild = Model()

    try await Task.sleep(for: .seconds(1))
    await assertEventuallyNotNil(vc.presentedViewController)

    XCTAssertEqual(counter.count, 2)
  }

  @MainActor
  func testRepresentImmediatelyAfterDismissal() async throws {
    class Child: ViewController {
      var onDisappear: (() -> Void)?
      override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        onDisappear?()
      }
    }
    class VC: ViewController {
      @UIBindable var model = Model()
      var onDismissCount = 0
      var onFirstDisappear: (() -> Void)?
      override func viewDidLoad() {
        super.viewDidLoad()
        present(isPresented: $model.isPresented) { [weak self] in
          self?.onDismissCount += 1
        } content: { [weak self] in
          let child = Child()
          child.onDisappear = self?.onFirstDisappear
          self?.onFirstDisappear = nil
          return child
        }
      }
    }
    let vc = VC()
    vc.onFirstDisappear = { [weak vc] in
      XCTAssertEqual(vc?.model.isPresented, false)
      vc?.model.isPresented = true
    }
    try await setUp(controller: vc)

    vc.model.isPresented = true
    await assertEventuallyNotNil(vc.presentedViewController)
    try await Task.sleep(for: .seconds(1))

    let child = vc.presentedViewController
    child?.dismiss(animated: true)
    try await Task.sleep(for: .seconds(1.5))
    XCTAssertNotNil(vc.presentedViewController)
    XCTAssertNotIdentical(vc.presentedViewController, child)
    XCTAssertEqual(vc.model.isPresented, true)
    XCTAssertEqual(vc.onDismissCount, 1)

    vc.model.isPresented = false
    await assertEventuallyNil(vc.presentedViewController)
    await assertEventuallyEqual(vc.onDismissCount, 2)
  }
}

@Observable
private final class Model: Identifiable {
  var isPresented: Bool
  var isPushed: Bool
  var presentedChild: Model?
  var pushedChild: Model?
  var text: String
  init(
    isPresented: Bool = false,
    isPushed: Bool = false,
    presentedChild: Model? = nil,
    pushedChild: Model? = nil,
    text: String = ""
  ) {
    self.isPresented = isPresented
    self.isPushed = isPushed
    self.presentedChild = presentedChild
    self.pushedChild = pushedChild
    self.text = text
  }
}

private class ViewController: UIViewController {
  override func viewDidLoad() {
    view.backgroundColor = .init(
      red: .random(in: 0...1),
      green: .random(in: 0...1),
      blue: .random(in: 0...1),
      alpha: 1
    )
    super.viewDidLoad()
  }
}

private class BasicViewController: UIViewController {
  @UIBindable var model: Model
  private(set) var isPresenting = false
  init(model: Model = Model()) {
    self.model = model
    super.init(nibName: nil, bundle: nil)
  }
  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }
  override func viewDidLoad() {
    view.backgroundColor = .init(
      red: .random(in: 0...1),
      green: .random(in: 0...1),
      blue: .random(in: 0...1),
      alpha: 1
    )
    super.viewDidLoad()
    present(isPresented: $model.isPresented) { [weak self] in
      self?.isPresenting = false
    } content: { [weak self] in
      self?.isPresenting = true
      return ViewController()
    }
    present(item: $model.presentedChild) { [weak self] in
      self?.isPresenting = false
    } content: { [weak self] model in
      self?.isPresenting = true
      return BasicViewController(model: model)
    }
    navigationDestination(isPresented: $model.isPushed) {
      ViewController()
    }
    navigationDestination(item: $model.pushedChild) { model in
      BasicViewController(model: model)
    }
  }
}

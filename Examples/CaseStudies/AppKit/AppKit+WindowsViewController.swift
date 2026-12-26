#if canImport(AppKit) && !targetEnvironment(macCatalyst)
import AppKit
import AppKitNavigation

class WindowsViewController: XiblessViewController<NSView>, AppKitCaseStudy {
  let caseStudyTitle = "Windows"
  let readMe = """
  A window of its own is open while its state says so. One is shown for a Boolean, the way a sheet \
  is; the others are shown for an array, with a window for each element. Close a window yourself, \
  and its state is cleared or its element leaves the array.

  Each fruit's window also binds its focus, so the state knows which one is in front. Open a fruit \
  that already has a window, and that window comes to the front instead of opening twice.
  """
  @UIBindable var model = Model()

  override func viewDidLoad() {
    super.viewDidLoad()

    let noteState = PresentationStateView()
    let fruitStates = Fruit.allCases.map { fruit in (fruit: fruit, view: PresentationStateView()) }
    let frontWindowLabel = makeValueLabel()

    addForm(
      [
        FormSection(
          "One window",
          rows: [
            FormRow(
              "Note",
              accessories: [
                noteState,
                makeButton("Open") { [weak self] in
                  self?.model.isNoteOpen = true
                },
                makeButton("Close") { [weak self] in
                  self?.model.isNoteOpen = false
                },
              ]
            ),
          ]
        ),
        FormSection(
          "A window for each fruit",
          rows: fruitStates.map { fruit, state in
            FormRow(
              fruit.title,
              accessories: [
                state,
                makeButton("Open") { [weak self] in
                  self?.model.open(fruit)
                },
                makeButton("Close") { [weak self] in
                  self?.model.openFruits.removeAll { $0 == fruit }
                },
              ]
            )
          } + [FormRow("Front window", accessories: [frontWindowLabel])]
        ),
      ],
      to: view
    )

    observe { [unowned self] in
      noteState.update(isPresented: model.isNoteOpen)
      for (fruit, state) in fruitStates {
        state.update(isPresented: model.openFruits.contains(fruit))
      }
      frontWindowLabel.stringValue = model.frontFruit?.title ?? "None of the fruits"
    }

    window(isPresented: $model.isNoteOpen) {
      makeWindow(
        title: "Note",
        message: "This window is open for as long as the state is 'true'.",
        buttons: []
      )
    }

    windows(items: $model.openFruits) { [unowned self] fruit in
      let windowController = FruitWindowController(
        fruit: fruit,
        openNext: { [weak self] in self?.model.open(fruit.next) },
        closeAll: { [weak self] in self?.model.openFruits = [] }
      )
      windowController.window?.bind(focus: $model.frontFruit, equals: fruit)
      return windowController
    }
  }

  @Observable
  class Model {
    var isNoteOpen = false
    var openFruits: [Fruit] = []
    var frontFruit: Fruit?

    /// Opens a window for `fruit`, or brings the one it has to the front.
    func open(_ fruit: Fruit) {
      if !openFruits.contains(fruit) {
        openFruits.append(fruit)
      }
      frontFruit = fruit
    }
  }

  enum Fruit: Int, CaseIterable, Identifiable {
    case apple
    case banana
    case cherry

    var id: Self { self }

    var title: String {
      switch self {
      case .apple: "Apple"
      case .banana: "Banana"
      case .cherry: "Cherry"
      }
    }

    var next: Self {
      Self(rawValue: rawValue + 1) ?? .apple
    }
  }

  /// A fruit's window, which can open the next fruit's and close all of them.
  final class FruitWindowController: NSWindowController {
    init(fruit: Fruit, openNext: @escaping () -> Void, closeAll: @escaping () -> Void) {
      let window = makeWindow(
        title: fruit.title,
        message: "\(fruit.title) is in the array for as long as this window is open.",
        buttons: [
          makeButton("Close All", action: closeAll),
          makeButton("Open \(fruit.next.title)", action: openNext),
        ]
      )
      super.init(window: window)
      // Next to each other, rather than on top of each other.
      let offset = CGFloat(fruit.rawValue + 1) * 40
      window.setFrameOrigin(
        NSPoint(x: window.frame.minX + offset, y: window.frame.minY - offset)
      )
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
      fatalError("init(coder:) has not been implemented")
    }
  }
}

#Preview {
  WindowsViewController()
}
#endif

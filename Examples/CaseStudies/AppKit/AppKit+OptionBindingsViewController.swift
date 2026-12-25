#if canImport(AppKit) && !targetEnvironment(macCatalyst)
import AppKit
import AppKitNavigation

class OptionBindingsViewController: XiblessViewController<NSView>, AppKitCaseStudy {
  let caseStudyTitle = "Options"
  let readMe = """
  Controls that pick one of several options bind to the option itself. The pop-up button, the \
  segmented control and the tabs all follow the same fruit, so picking a fruit in any of them \
  moves the other two.

  A segmented control that lets you pick any number of segments binds each segment to a Bool of \
  its own, and a menu item binds its checkmark to a Bool. Menu items can also share a binding, \
  each for a value of its own, which lets the user pick one of them.

  The tag pop-up makes its items from options that change: "New Tag…" adds a tag to the model, \
  and the pop-up grows an item for it. "New Tag…" is an item of the app's own, which the binding \
  leaves alone. The text view below it binds its text to a string.
  """
  @UIBindable var model = Model()
  private let tabViewController = NSTabViewController()

  override func viewDidLoad() {
    super.viewDidLoad()

    let popUpButton = NSPopUpButton(selection: $model.fruit, options: Fruit.allCases, title: \.title)
    let segmentedControl = NSSegmentedControl(
      selection: $model.fruit, options: Fruit.allCases, title: \.title
    )

    for fruit in Fruit.allCases {
      let tabViewItem = NSTabViewItem(viewController: FruitViewController(fruit: fruit))
      tabViewItem.label = fruit.title
      tabViewController.addTabViewItem(tabViewItem)
    }
    tabViewController.tabStyle = .segmentedControlOnTop
    // NB: Bound once the tabs are in place: the binding selects the tab of the current option.
    tabViewController.bind(selection: $model.fruit, options: Fruit.allCases)
    addChild(tabViewController)
    let tabView = tabViewController.view
    tabView.heightAnchor.constraint(equalToConstant: 110).isActive = true

    let styleControl = NSSegmentedControl(
      labels: ["Bold", "Italic", "Underline"], trackingMode: .selectAny, target: nil, action: nil
    )
    styleControl.bind(isSelected: $model.isBold, forSegment: 0)
    styleControl.bind(isSelected: $model.isItalic, forSegment: 1)
    styleControl.bind(isSelected: $model.isUnderlined, forSegment: 2)

    let viewOptionsButton = NSPopUpButton(frame: .zero, pullsDown: true)
    viewOptionsButton.addItem(withTitle: "View options")
    viewOptionsButton.menu?.addItem(NSMenuItem(title: "Show the grid", isOn: $model.showsGrid))
    viewOptionsButton.menu?.addItem(.separator())
    for fruit in Fruit.allCases {
      viewOptionsButton.menu?.addItem(
        NSMenuItem(title: fruit.title, isOn: $model.fruit, equals: fruit)
      )
    }

    let tagPopUpButton = NSPopUpButton(frame: .zero, pullsDown: false)
    tagPopUpButton.bind(
      selection: $model.tag,
      options: { [unowned self] in [nil] + model.tags.map(Optional.some) },
      title: { $0 ?? "No Tag" }
    )
    tagPopUpButton.menu?.addItem(.separator())
    let newTagItem = NSMenuItem(title: "New Tag…", action: #selector(newTag(_:)), keyEquivalent: "")
    newTagItem.target = self
    tagPopUpButton.menu?.addItem(newTagItem)

    let noteScrollView = NSTextView.scrollableTextView()
    noteScrollView.borderType = .noBorder
    noteScrollView.wantsLayer = true
    noteScrollView.layer?.cornerRadius = 6
    noteScrollView.layer?.masksToBounds = true
    noteScrollView.heightAnchor.constraint(equalToConstant: 80).isActive = true
    if let noteTextView = noteScrollView.documentView as? NSTextView {
      noteTextView.isRichText = false
      noteTextView.textContainerInset = NSSize(width: 4, height: 6)
      noteTextView.bind(text: $model.note)
    }

    let fruitLabel = makeValueLabel()
    let styleLabel = makeValueLabel()
    let gridLabel = makeValueLabel()
    let tagLabel = makeValueLabel()
    let noteLabel = makeValueLabel()

    addForm(
      [
        FormSection(
          "One of several options",
          footer: "The pop-up button, the segmented control and the tabs follow the same fruit.",
          rows: [
            FormRow("Pop-up button", accessories: [popUpButton]),
            FormRow("Segmented control", accessories: [segmentedControl]),
            FormRow(content: tabView),
          ]
        ),
        FormSection(
          "A Bool for each segment",
          rows: [FormRow("Style", accessories: [styleControl])]
        ),
        FormSection(
          "Menu checkmarks",
          footer: "The first menu item follows a Bool. The others follow the fruit, one for each.",
          rows: [FormRow("Grid and fruit", accessories: [viewOptionsButton])]
        ),
        FormSection(
          "Options that change",
          footer: "New Tag… adds a tag to the model, and the pop-up grows an item for it.",
          rows: [FormRow("Tag", accessories: [tagPopUpButton])]
        ),
        FormSection(
          "A text view's text",
          rows: [FormRow(content: noteScrollView)]
        ),
        FormSection(
          "Model",
          rows: [
            FormRow("Fruit", accessories: [fruitLabel]),
            FormRow("Style", accessories: [styleLabel]),
            FormRow("Grid", accessories: [gridLabel]),
            FormRow("Tag", accessories: [tagLabel]),
            FormRow("Note", accessories: [noteLabel]),
          ]
        ),
      ],
      to: view
    )

    observe { [unowned self] in
      let styles = [
        model.isBold ? "Bold" : nil,
        model.isItalic ? "Italic" : nil,
        model.isUnderlined ? "Underlined" : nil,
      ].compactMap(\.self)
      fruitLabel.stringValue = model.fruit.title
      styleLabel.stringValue = styles.isEmpty ? "Plain" : styles.joined(separator: ", ")
      gridLabel.stringValue = model.showsGrid ? "Shown" : "Hidden"
      tagLabel.stringValue = model.tag ?? "None"
      noteLabel.stringValue = "\(model.note.count) characters"
    }
  }

  @objc private func newTag(_ sender: Any?) {
    let tag = "Tag \(model.tags.count + 1)"
    model.tags.append(tag)
    model.tag = tag
  }

  @Observable
  class Model {
    var fruit = Fruit.banana
    var isBold = true
    var isItalic = false
    var isUnderlined = false
    var showsGrid = false
    var tags = ["Red", "Green"]
    var tag: String? = "Red"
    var note = "Type a note here."
  }

  enum Fruit: CaseIterable {
    case apple
    case banana
    case cherry

    var title: String {
      switch self {
      case .apple: "Apple"
      case .banana: "Banana"
      case .cherry: "Cherry"
      }
    }
  }
}

/// The content of one tab: the name of its fruit.
private class FruitViewController: XiblessViewController<NSView> {
  private let fruit: OptionBindingsViewController.Fruit

  init(fruit: OptionBindingsViewController.Fruit) {
    self.fruit = fruit
    super.init(nibName: nil, bundle: nil)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  override func viewDidLoad() {
    super.viewDidLoad()
    let label = NSTextField(labelWithString: "This tab is about the \(fruit.title.lowercased()).")
    label.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(label)
    NSLayoutConstraint.activate([
      label.centerXAnchor.constraint(equalTo: view.centerXAnchor),
      label.centerYAnchor.constraint(equalTo: view.centerYAnchor),
    ])
  }
}

#Preview {
  OptionBindingsViewController()
}
#endif

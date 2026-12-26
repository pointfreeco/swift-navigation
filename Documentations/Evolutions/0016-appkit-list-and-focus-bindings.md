# 0016 - AppKit 控件绑定第三批：列表的右键菜单、双击与多选，单选勾号，焦点，手势与数值

- **状态**: Implemented
- **作者**: JH
- **创建日期**: 2026-12-25
- **最后更新**: 2026-12-26
- **所属愿景**: 无
- **关联提案**: [0003](0003-appkit-common-control-bindings.md)、[0004](0004-appkit-table-selection-bindings.md)、[0009](0009-appkit-more-control-bindings.md)（前两批控件绑定与表格选中，本提案接着补）；[0012](0012-appkit-remove-shim.md)（不交换系统方法，本提案遵守）
- **实现分支 / PR**: `appkit-list-and-focus-bindings`，已合进 `main`
- **配套文档**: 无（用法在各方法的文档注释与 DocC 首页）
- **网页版**: 同目录同名的 `.html`

## 摘要

给 AppKitNavigation 补七类功能：表格与大纲的右键菜单、双击、多选；菜单项的单选勾号；任意视图的键盘焦点；手势识别器的闭包动作；滑块、步进器、进度条缺的数值类型。用到这些的 App 可以删掉对应的代理方法、`@objc` 方法和防回声标志位。顺带修一个现有的 bug：macOS 26 及更早系统上，库接管控件之后，App 自己设的双击动作会失效。除焦点绑定换了声明位置外都是新增，现有调用不用改。

## 动机

2026-12-25 搜了依赖本库的 11 个项目（XCOrganizer、PrivateSymbols、SymbolViewer、MacKedUpdater、Kelpie、HerdrSidecar、LaunchpadAwakener、MassKillGuard、Machina 各应用、swift-disassembler、ReverseEngineeringToolbox），下面这些还在手写：

| 手写的代码 | 处数 | 例子 |
|---|---|---|
| 右键菜单先判断点的是哪几行，还要分辨是鼠标还是键盘唤出 | 19 个文件里有这段判断 | `Machina/…/PlugInKitHub/Library/RecordListViewController.swift:223` |
| 菜单项 `item.state = 当前值 == 这一项 ? .on : .off`，再写一个动作改模型 | 约 20 处 | `Machina/…/CrashInspector/Reports/GroupListViewController.swift:266` |
| 表格 `doubleAction` 加一个 `@objc` 方法，里面判断 `clickedRow >= 0` 再查条目 | 12 个文件 | `LaunchpadAwakenerAppUI/Organizer/OrganizerItemsViewController.swift:62` |
| 表格多选与模型互相同步，用 `isMatchingSelection` 一类的标志位挡回声 | 2 个 App | 同上 `:141`；`CrashInspector/Reports/GroupListViewController.swift:127` |
| `makeFirstResponder` 把焦点交给表格或文本视图，用户移走焦点时模型不知道 | 约 10 处 | `XcodeEdgePanelProjectListViewController.swift:278` |
| 手势识别器的 `@objc` 动作方法 | 4 处 | `HerdrSidecar/Sidecar/SidecarStripViewController.swift:55` |
| 进度条按有没有进度值切换不确定状态 | 1 处 | `MacKedUpdater/Main/MainViewController.swift:271` |

另外，`NSSlider.bind(value:)` 只收 `Float`，而模型里多半是 `Double`；`NSStepper.bind(value:)` 只收 `Double`，而步进器多半配 `Int`（本仓库的示例也要靠 `quantity.asDouble` 转一道，`Examples/CaseStudies/AppKit/AppKit+EnumControlsViewController.swift:73`）。

## 前期调研

- **现有机制**：
  - 控件的绑定经 `establishBinding`（`Sources/AppKitNavigation/Bindings/TargetActionProtocol.swift:113`）把 target/action、KVO（键值观察）和 `observe` 三条路接起来。
  - 闭包动作与绑定共用 `TargetActionProxy`。macOS 27 上它把自己登记成控件的附加 target，27 以下接管控件的 `target` / `action`，再转发给原来那一对。
  - 表格的单选绑定（`Bindings/NSTableView.swift`）靠选中变化的通知写回，绑定里的标识暂时没有行时，每轮 run loop 再查一次。
  - `NSTextField.bind(focus:equals:)`（`Bindings/NSTextField.swift:213`）靠字段编辑器的选区通知和结束编辑通知得知焦点变化。字段编辑器指整个窗口共用、替文本框接收输入的那个文本视图。
- **RxAppKit 里有、这次采用的**：双击事件（`HasDoubleAction`）、菜单项的单选勾号（`itemSelectedOnState`）、手势识别器遵循 target/action 协议、步进器的 `integerValue`、进度条的进度值。
- **RxAppKit 里有、不搬的**：见非目标。它的鼠标与键盘事件、`viewDidLoad` 等靠 `methodInvoked` 在运行时替换系统方法实现，与 0012 的决定冲突。
- **SwiftUI 的先例**（取自 macOS 27.2 SDK 的 `SwiftUI.swiftinterface`）：
  - `contextMenu(forSelectionType:menu:primaryAction:)`：菜单闭包收到这次操作针对的那组条目，点在空白处时是空集。
  - `focused(_:equals:)` 与 `focused(_:)`：对任何视图都能用。
  - `ProgressView(value: V?, total:)`：值为 `nil` 表示进度不确定。
- **AppKitPlus**：公开接口里没有右键菜单、双击或焦点绑定，不重复。
- **小实验：不占用 App 的 target，能不能得知表格被双击** —— 做法：独立小程序向表格投递真实点击，在 macOS 27.2.1 本机和 macOS 26.6.2 虚拟机上各跑一遍。
  - 结论：两个系统一致。设了 `doubleAction` 时，第一下发 `action`，第二下发 `doubleAction`；没设时两下都发 `action`。点表头、空白处也发 `doubleAction`，这时 `clickedRow` 是 -1。
  - macOS 27 的控件事件里没有代表双击的：`primaryActionTriggered` 每一下都发，`trackingRepeated` 对表格一次都没发。
  - 证据：`./probe` 两边退出码 0；`routed doubleAction: receiver AppTarget, clickedRow 1, event 2 clicks 2`。
- **小实验：把 `doubleAction` 指向挂在 `NSObject` 上的方法，就不必接管 target，行不行** —— 结论：不行。target 是不继承 `NSObject` 的 Swift 类时，双击直接崩溃。证据：`Unrecognized selector -[probe.PlainSwiftTarget probeDoubleAction:]`，两边退出码都是 134。
- **小实验：现在的接管会不会丢掉 App 的双击** —— 结论：会。target 换成不认识该动作的代理以后，双击静默失效，不报错。证据：对照组打印 `app doubleAction`，接管后只剩 `proxy action, clicks 1`。macOS 27 上库不接管控件，所以只影响 14 到 26。
- **小实验：右键菜单怎么知道针对哪几行** —— 结论：在 `menuNeedsUpdate` 里读 `clickedRow` 就够。右键点行时是那一行，点空白处是 -1，不改变选区；用 `showContextMenuForSelection(_:)` 唤出时，它是选区里的一行。菜单为空时 AppKit 不显示菜单。没验证的：macOS 15 上从键盘唤出时 `clickedRow` 的取值，模拟的 Control-Return 按键没能唤出菜单。
- **小实验：任意视图的焦点能不能观察** —— 结论：能。对视图观察 `\.window?.firstResponder`，焦点移入、移出、视图加进窗口、移出窗口都会通知，两个系统一致。头文件写明 `NSWindow.firstResponder` 支持 KVO（`NSWindow.h:388`）。
- **小实验：diffable 数据源会不会反过来持有表格** —— 结论：`NSTableViewDiffableDataSource` 不会，所以把 `dataSource.itemIdentifier(forRow:)` 直接传给绑定不会循环引用。证据：只留数据源时，表格已经释放。
- **小实验：表格没设过 `doubleAction` 时，读它得到什么** —— 结论：表格、大纲、浏览器返回的是 `action`，路径控件返回 `nil`，两个系统一致。所以判断「App 有没有自己的双击动作」要拿它和 `action` 比，而且要在换掉 `action` 之前比。
- **小实验：表格更新快照后选区怎样变** —— 结论：`apply(_:animatingDifferences: false)` 会把 AppKit 自带 diffable 数据源的表格选区整个清空，哪怕行一个没变，而且不发通知、不触发 KVO；带动画时选区跟着条目走，选中的行被删掉会发通知。0004 里「应用快照时表格自己会让选中跟着条目走」只对带动画的成立。
- **小实验：不允许空选区的表格，应用不带动画的快照后怎样** —— 结论：AppKit 清空选区后，在 `apply` 返回之前就改选第一行，并照常发出选中变化的通知。
- **小实验：按住鼠标期间表格与 run loop 是什么状态** —— 结论：macOS 26 在按下时就改了选区，两个系统在拖选途中也逐行改，但都要到松开才发通知；从按下到松开，两个系统的 run loop 都处在事件跟踪模式。
- 以上实验都是一次性小程序，没有进仓库、没有分支。

## 提议方案

**列表的右键菜单**：`NSTableView.contextMenu(itemIdentifier:update:)`，大纲继承同一个方法。菜单每次打开前，库先清空它，再把菜单和这次针对的标识交给闭包，由闭包加菜单项。针对哪几行，规则与 Finder 相同：

- 右键点在选区内的行上：整个选区，按行的顺序。
- 点在选区外的行上：只有那一行。选区不变；想先选中它的 App，在闭包里改模型的选中。
- 点在空白处：空数组。闭包可以照样加菜单项（例如「新建」），什么都不加就不弹菜单。
- 从键盘唤出：整个选区。

**列表的双击**：`NSTableView.addDoubleAction(…)`，与现有的 `addAction` 对应，返回可以移除它的标识。只在双击落在某一行上时调用闭包，表头和空白处不算。带 `itemIdentifier:` 的版本直接交出条目。加闭包不改变表格原来对双击的反应：有 `doubleAction` 的照常触发它，没有的照旧两下都触发 `action`。

**双击动作的接管**：`TargetActionProxy` 学会 `doubleAction`。

- 27 以下，代理接管控件时，把 App 已经设好的 `doubleAction` 一并接过来转发。这就修了现有的 bug，对表格、路径控件、浏览器都生效。
- 27 及以上，平时不接管；第一次在表格上加双击闭包时才接管这张表格的 target，因为系统没有双击的控件事件。
- 于是「先设 `target` / `doubleAction`，再加双击闭包」这条顺序规则，对用到双击闭包的表格在所有系统上都成立。其他控件在 27 上仍然没有顺序要求。

**表格与大纲的多选**：`bind(selection:…)` 加一组绑定 `Set` 的重载，数据源版本覆盖 AppKit 自带的和 AppKitPlus 的两种。

- 表格是实情：用户改了选区，写回的就是当前选中的行；选中的行被删掉、被筛掉、被折叠隐藏时，它们的标识从集合里移走。这样「删除所选」不会动到看不见的条目，也与单选绑定写回 `nil` 的规则一致。
- 模型写进来的标识暂时没有行时留在集合里，等行出现再选上，与单选绑定相同。
- 不带动画的快照会悄悄清空选区，绑定察觉后按集合重新选上，已经没有行的标识照上一条移走。单选绑定同样重新选上，但条目已经不在时模型保留原值，与它现在的行为相同。
- 表格要由 App 打开 `allowsMultipleSelection`。
- 不允许空选区（`allowsEmptySelection = false`）的表格是例外：选区被清空时 AppKit 当场改选第一行并发通知，与 App 自己选中无从区分，绑定会跟着变成第一项。单选绑定一直如此，文档注释里写明，建议这类表格用带动画的快照。

**菜单项的单选勾号**：`NSMenuItem.bind(isOn:equals:)` 与 `NSMenuItem(title:isOn:equals:keyEquivalent:)`。绑定的值等于这一项的值时打勾，选中它就把值写进模型；再选一次已经打勾的项，值不变。做在单个菜单项上，所以右键菜单、下拉按钮、主菜单都能用，一个菜单里也能放几组。

**任意视图的键盘焦点**：`bind(focus:equals:)` 与 `bind(focus:)` 从 `NSTextField` 移到 `NSView`，另加 `unbindFocus()`。

- 视图自己是窗口的第一响应者就算有焦点；它的子视图有焦点不算。
- 文本框照旧用字段编辑器的通知判断，行为不变。
- 模型已经要求某个视图有焦点、而它还没进窗口时，等它进了窗口再给焦点。文本框以前在这种情况下什么都不做，现在同样补上。
- 视图离开窗口算失去焦点，写回 `nil` 或 `false`。

**手势识别器**：`NSGestureRecognizer` 遵循 `TargetActionProtocol`，于是有 `addAction`、`removeAction(for:)`、`removeAllActions()`。连续手势在开始、变化、结束时都会调用闭包，由闭包看 `state`。

**数值补缺**：

- `NSSlider` 加 `Double` 的绑定与构造器，`NSStepper` 加 `Int` 的。同一个控件换一种数值类型再绑定，会替换掉之前的那一个。
- `NSProgressIndicator.bind(value:)` 收一个闭包，返回 `nil` 时切到不确定状态并播放动画，返回数值时显示进度，取值范围是控件自己的 `minValue` 到 `maxValue`。用闭包而不用 `UIBinding`，因为进度是单向的，模型里常常是只读属性，做不成 `UIBinding`。同时用了 `bind(isAnimated:)` 时，动画开关归它管。

没有询问就采用的假设：

- 右键菜单的闭包收到菜单对象本身，而不是返回一组菜单项：现有的手写代码都是往 `menu` 里加，还要能设 `autoenablesItems`。
- 双击和右键菜单只提供查找函数的版本，不逐一为三种数据源加简写；直接传 `dataSource.itemIdentifier(forRow:)` 即可。
- 下游 App 改用新接口不在这一批。

### 非目标

- **由状态打开和关闭独立窗口**：用户决定另起一份提案，它要另定窗口由谁持有、重复打开与窗口恢复的规则。
- **鼠标、键盘与视图生命周期事件**：要在运行时替换系统方法，与 0012 冲突。
- **应用、窗口、菜单的系统通知**：`NotificationCenter` 自己就有异步序列，包一层没有收益。
- **表格、大纲、集合视图的数据源**：AppKit 与 AppKitPlus 的 diffable 数据源已经覆盖。
- **`NSComboBox`、`NSBrowser`、`NSPageController`、单选按钮**：11 个项目里都没有用到。
- **滚动位置与缩放**：下游只想在滚动时收到通知，没有一处要把位置存进模型。
- **在列表上按 Return 触发双击动作**：AppKit 不提供这个动作，要子类化表格或替换 `keyDown(with:)`。
- **集合视图的右键菜单与双击**：`NSCollectionView` 没有 `clickedRow`，要另做命中判断，目前只有一处会用到。

## 改动地图

| 文件 / 类型 | 动作 | 改什么 | 为什么 | 步骤 |
|---|---|---|---|---|
| `Sources/AppKitNavigation/Bindings/NSSlider.swift` · `NSSlider` | 修改 | 加 `Double` 的 `bind(value:)` 与构造器；两种类型互相替换 | 模型多用 `Double` | 1 |
| `Sources/AppKitNavigation/Bindings/NSStepper.swift` · `NSStepper` | 修改 | 加 `Int` 的 `bind(value:)` 与构造器；两种类型互相替换 | 步进器多配整数 | 1 |
| `Sources/AppKitNavigation/Bindings/NSProgressIndicator.swift` · `NSProgressIndicator` | 修改 | 加 `bind(value:)`、`unbindValue()` | 显示确定与不确定的进度 | 1 |
| `Sources/AppKitNavigation/Bindings/NSMenuItem.swift` · `NSMenuItem` | 修改 | 加 `bind(isOn:equals:)` 与构造器 | 单选勾号 | 2 |
| `Sources/AppKitNavigation/Bindings/NSGestureRecognizer.swift` | 新增 | 遵循 `TargetActionProtocol` | 闭包动作 | 3 |
| `Sources/AppKitNavigation/Bindings/TargetActionProtocol.swift` · `TargetActionProtocol` | 修改 | 文档注释写明遵循它的类型 | 注释只写了 `NSControl, NSMenuItem...` | 3 |
| `Sources/AppKitNavigation/Bindings/TargetActionProxy.swift` · `TargetActionProxy` | 修改 | 接管并转发 `doubleAction`；27 上按需接管；存双击闭包 | 修 bug，并支撑双击 | 4 |
| 同上 · `DoubleActionSending` | 新增 | internal 协议，`NSTableView`、`NSPathControl`、`NSBrowser` 遵循 | 三种控件的 `doubleAction` 没有共同的声明 | 4 |
| `Sources/AppKitNavigation/Bindings/NSTableViewDoubleAction.swift` | 新增 | `addDoubleAction` 两个重载、`removeDoubleAction(for:)`、`removeAllDoubleActions()` | 双击 | 4 |
| `Sources/AppKitNavigation/Bindings/NSTableView.swift` · `NSTableView` | 修改 | 加两个 `Set` 重载，单选改走同一个实现 | 多选 | 5 |
| 同上 · `RowSelectionSynchronizer` | 新增 | 私有类，管选中、写回、等行出现、察觉选区被清空；取代 `RowWait` | 单选与多选共用 | 5 |
| `Sources/AppKitNavigation/Internal/RunLoopWait.swift` · `RunLoopWait` | 修改 | 加 `onEachTurn(_:)`，每轮 run loop 在画面提交之前调用一次 | 察觉没有任何通知的变化 | 5 |
| `Sources/AppKitNavigation/Bindings/AppKitPlusDataSources.swift` | 修改 | 表格、大纲各加一个 `Set` 重载 | AppKitPlus 数据源的多选 | 5 |
| `Sources/AppKitNavigation/Bindings/NSTableViewContextMenu.swift` | 新增 | `contextMenu(itemIdentifier:update:)`、`removeContextMenu()`，私有的 `ContextMenuPresenter` | 右键菜单 | 6 |
| `Sources/AppKitNavigation/Bindings/NSView.swift` · `NSView` | 新增 | `bind(focus:equals:)`、`bind(focus:)`、`unbindFocus()` | 任意视图的焦点 | 7 |
| `Sources/AppKitNavigation/Bindings/NSTextField.swift` · `NSTextField` | 修改 | 公开的 `bind(focus:…)` 移走，通知那一段留作 internal 的观察方法 | 子类扩展不能重新声明父类扩展里的同名方法 | 7 |
| `Tests/AppKitNavigationTests/ControlBindingRoundTripTests.swift` | 修改 | 滑块、步进器的测试 | 覆盖步骤 1 | 1 |
| `Tests/AppKitNavigationTests/CommonControlBindingTests.swift` | 修改 | 菜单项单选的测试 | 覆盖步骤 2 | 2 |
| `Tests/AppKitNavigationTests/NSProgressIndicatorTests.swift` | 修改 | 进度值的测试 | 覆盖步骤 1 | 1 |
| `Tests/AppKitNavigationTests/GestureRecognizerActionTests.swift` | 新增 | 手势闭包的测试 | 覆盖步骤 3 | 3 |
| `Tests/AppKitNavigationTests/TargetActionTests.swift` | 修改 | App 的 `doubleAction` 不丢的回归测试（XCTest，拷进虚拟机也能跑） | bug 只在 26 及以下出现 | 4 |
| `Tests/AppKitNavigationTests/TableDoubleActionTests.swift` | 新增 | 双击闭包的测试 | 覆盖步骤 4 | 4 |
| `Tests/AppKitNavigationTests/TableSelectionBindingTests.swift`、`AppKitPlusDataSourceBindingTests.swift` | 修改 | 多选的测试 | 覆盖步骤 5 | 5 |
| `Tests/AppKitNavigationTests/TableSelectionTrackingTests.swift` | 新增 | 按住鼠标与手势期间不改动选区的测试 | 覆盖步骤 5 | 5 |
| `Tests/AppKitNavigationTests/TableContextMenuTests.swift` | 新增 | 右键菜单的测试 | 覆盖步骤 6 | 6 |
| `Tests/AppKitNavigationTests/OffMainThreadCancellationTests.swift` | 修改 | 加右键菜单与焦点两种绑定 | 它们的 token 也可能在后台线程取消 | 6、7 |
| `Tests/AppKitNavigationTests/ViewFocusTests.swift` | 新增 | 表格、文本视图、自定义视图的焦点测试 | 覆盖步骤 7 | 7 |
| `Tests/AppKitNavigationTests/TextFieldFocusTests.swift` | 修改 | 加「进窗口后再给焦点」一条 | 文本框的新行为 | 7 |
| `Examples/CaseStudies/AppKit/AppKit+NSControlBindingsViewController.swift` | 修改 | 滑块改 `Double`、步进器改 `Int`，加进度条与点击手势两行 | 演示步骤 1、3 | 8 |
| `Examples/CaseStudies/AppKit/AppKit+EnumControlsViewController.swift` | 修改 | 去掉 `asDouble` 转换 | 步进器能直接绑 `Int` | 8 |
| `Examples/CaseStudies/AppKit/AppKit+OptionBindingsViewController.swift` | 修改 | 「View options」菜单里加三个水果单选项 | 演示步骤 2 | 8 |
| `Examples/CaseStudies/AppKit/AppKit+TableSelectionViewController.swift` | 修改 | 行星表格改成多选，加右键菜单、双击和「Last opened」一行 | 演示步骤 4 至 6 | 8 |
| `Examples/CaseStudies/AppKit/AppKit+FocusViewController.swift` | 修改 | 「Bio」换成文本视图 | 演示步骤 7 | 8 |
| `Sources/AppKitNavigation/Documentation.docc/AppKitNavigation.md` | 修改 | 「Binding controls to state」一组登记 `NSGestureRecognizer`、`NSView` | 新接口要能从首页找到 | 8 |
| `swift-navigation-bindings` skill（iCloud 的 `AgentInstructions/Global/Skills/`） | 修改 | 绑定清单、顺序规则、常见错误表 | 写 App 的 agent 靠它选接口 | 8 |

## 架构图

改了什么：

```text
AppKitNavigation/Bindings
  TargetActionProtocol            NSControl, NSMenuItem, NSToolbarItem, NSColorPanel
+                                 NSGestureRecognizer
  establishBinding                target-action + KVO + observe
    ~ NSSlider                    Float  + Double
    ~ NSStepper                   Double + Int
    ~ NSMenuItem                  isOn   + isOn:equals:
  TargetActionProxy
~   owner.target / action         taken over below macOS 27
+   owner.doubleAction            taken over with them; on 27 only once a double action is added
+   doubleActions                 closures of NSTableView.addDoubleAction
  NSTableView                     inherited by NSOutlineView
+   RowSelectionSynchronizer      one implementation behind both selections
      bind(selection: Item?)
+     bind(selection: Set<Item>)
+   addDoubleAction               -> TargetActionProxy
+   contextMenu                   -> ContextMenuPresenter : NSMenuDelegate
+ NSView
+   bind(focus:)                  KVO on window?.firstResponder
- NSTextField.bind(focus:)        moved to NSView, keeps its field editor notifications
~ NSProgressIndicator             isAnimated + value
```

右键菜单与双击的调用链：

```text
right click / keyboard                      double click on a row
        |                                           |
   NSTableView.menu                          NSTableView.doubleAction
        | menuNeedsUpdate                           | invokeDoubleAction(_:)
   ContextMenuPresenter                      TargetActionProxy
        | clickedRow, selectedRowIndexes            |-- the app's own doubleAction, to its target
        | menu.removeAllItems()                     |
        | itemIdentifier(row) for each row          | clickedRow >= 0, itemIdentifier(row)
        v                                           v
   update(menu, identifiers)                 action(item)
```

## 界面原型图

库本身没有界面，改的是示例 App 的四个页面。页面由 `FormSection` / `FormRow` 排成系统设置的样子，下面只画变动的分组，没画的分组不变。

```text
┌─ ~ NSControlBindingsViewController : NSViewController ─────────┐
│ FormSection "Controls"                                         │
│ ┌────────────────────────────────────────────────────────────┐ │
│ │ ~ Slider           [ slider : NSSlider  $model.sliderValue ]│ │
│ │ ~ Stepper          5 [ stepper : NSStepper  Int            ]│ │
│ │ + Progress         [ progressIndicator : NSProgressIndicator]│ │
│ │ + Click gesture    0 clicks  [ clickArea : NSBox           ]│ │
│ └────────────────────────────────────────────────────────────┘ │
└────────────────────────────────────────────────────────────────┘

┌─ ~ TableSelectionViewController : NSViewController ────────────┐
│ FormSection "Table"                                            │
│ ┌────────────────────────────────────────────────────────────┐ │
│ │ ~ tableView : NSTableView   dataSource: tableDataSource     │ │
│ │   Mercury                                                   │ │
│ │   Venus     <- right click  ┌ + NSMenu ────────┐            │ │
│ │   Earth                     │ Open 2 Planets   │            │ │
│ │   Mars                      │ Deselect         │            │ │
│ │   Jupiter                   └──────────────────┘            │ │
│ ├────────────────────────────────────────────────────────────┤ │
│ │ ~ Selection     Venus, Earth  [Select the Inner Planets]    │ │
│ │                               [Clear]                       │ │
│ │ + Last opened   Venus                                       │ │
│ └────────────────────────────────────────────────────────────┘ │
└────────────────────────────────────────────────────────────────┘

┌─ ~ OptionBindingsViewController ─┐ ┌─ ~ FocusViewController ──────────┐
│ FormSection "Menu checkmarks"    │ │ FormSection "Account"            │
│   Grid   [View options v]        │ │   Username  [ NSTextField       ]│
│          ┌──────────────────┐    │ │   Email     [ NSTextField       ]│
│          │ v Show the grid  │    │ │   Password  [ NSSecureTextField ]│
│          │ ──────────────── │    │ │ ~ Bio       ┌ + bioTextView ───┐ │
│          │ +   Apple        │    │ │             │ : NSTextView     │ │
│          │ + v Banana       │    │ │             │ in NSScrollView  │ │
│          │ +   Cherry       │    │ │             └──────────────────┘ │
│          └──────────────────┘    │ │                                  │
└──────────────────────────────────┘ └──────────────────────────────────┘
```

```text
  NSControlBindingsViewController : NSViewController
    FormSection "Controls"
~     slider : NSSlider                          value: Model.sliderValue (Double)
~     stepper : NSStepper                        value: Model.stepperValue (Int)
+     progressIndicator : NSProgressIndicator    value: Model.sliderValue
+     clickCountLabel : NSTextField              value: Model.clickCount
+     clickArea : NSBox                          NSClickGestureRecognizer.addAction -> Model.clickCount
  TableSelectionViewController : NSViewController
    FormSection "Table"
~     tableView : NSTableView                    dataSource: tableDataSource (diffable)
                                                 selection: Model.selectedPlanets (Set)
+       NSMenu                                   contextMenu(itemIdentifier:update:)
+                                                addDoubleAction -> Model.lastOpenedPlanet
+     lastOpenedLabel : NSTextField              value: Model.lastOpenedPlanet
  OptionBindingsViewController : NSViewController
    viewOptionsButton : NSPopUpButton
      NSMenuItem "Show the grid"                 isOn: Model.showsGrid
+     NSMenuItem per Fruit                       isOn: Model.fruit, equals: fruit
  FocusViewController : NSViewController
    FormSection "Account"
-     bioTextField : NSTextField
+     NSScrollView
+       bioTextView : NSTextView                 text: Model.bio, focus: Model.focus == .bio
```

## 详细设计

公开接口（文档注释从略）。这些签名的形状已在独立小程序里用 Swift 6 模式编译过，重载没有歧义：

```swift
extension NSSlider {
  public convenience init(frame: CGRect = .zero, value: UIBinding<Double>)
  @discardableResult public func bind(value: UIBinding<Double>) -> ObserveToken
}

extension NSStepper {
  public convenience init(frame: CGRect = .zero, value: UIBinding<Int>)
  @discardableResult public func bind(value: UIBinding<Int>) -> ObserveToken
}

extension NSProgressIndicator {
  @discardableResult public func bind(value: @escaping () -> Double?) -> ObserveToken
  public func unbindValue()
}

@MainActor extension NSMenuItem {
  public convenience init<Value: Equatable>(
    title: String, isOn selection: UIBinding<Value>, equals value: Value, keyEquivalent: String = ""
  )
  @discardableResult
  public func bind<Value: Equatable>(isOn selection: UIBinding<Value>, equals value: Value) -> ObserveToken
}

extension NSGestureRecognizer: TargetActionProtocol {}

extension NSTableView {
  // Selection of several rows
  @discardableResult
  public func bind<ItemIdentifier: Hashable>(
    selection: UIBinding<Set<ItemIdentifier>>,
    row: @escaping (ItemIdentifier) -> Int?,
    itemIdentifier: @escaping (Int) -> ItemIdentifier?
  ) -> ObserveToken
  @discardableResult
  public func bind<SectionIdentifier, ItemIdentifier>(
    selection: UIBinding<Set<ItemIdentifier>>,
    dataSource: NSTableViewDiffableDataSource<SectionIdentifier, ItemIdentifier>
  ) -> ObserveToken

  // Double clicks
  @discardableResult
  public func addDoubleAction(_ action: @escaping (_ row: Int) -> Void) -> UUID
  @discardableResult
  public func addDoubleAction<ItemIdentifier>(
    itemIdentifier: @escaping (_ row: Int) -> ItemIdentifier?,
    _ action: @escaping (ItemIdentifier) -> Void
  ) -> UUID
  public func removeDoubleAction(for id: UUID)
  public func removeAllDoubleActions()

  // Context menu
  @discardableResult
  public func contextMenu<ItemIdentifier>(
    itemIdentifier: @escaping (_ row: Int) -> ItemIdentifier?,
    update: @escaping (_ menu: NSMenu, _ identifiers: [ItemIdentifier]) -> Void
  ) -> ObserveToken
  public func removeContextMenu()
}

extension NSView {
  @discardableResult
  public func bind<Value: Hashable>(focus: UIBinding<Value?>, equals value: Value) -> ObserveToken
  @discardableResult
  public func bind(focus condition: UIBinding<Bool>) -> ObserveToken
  public func unbindFocus()
}
```

AppKitPlus 的两个 `Set` 重载与现有的单选重载同形，只把 `UIBinding<ItemIdentifier?>` 换成 `UIBinding<Set<ItemIdentifier>>`。

调用点：

```swift
tableView.bind(selection: $model.selectedItems, dataSource: dataSource)
tableView.addDoubleAction(itemIdentifier: dataSource.itemIdentifier(forRow:)) { [unowned self] item in
  model.open([item])
}
tableView.contextMenu(itemIdentifier: dataSource.itemIdentifier(forRow:)) { [unowned self] menu, items in
  guard !items.isEmpty else { return }
  let openItem = NSMenuItem(title: "Open", action: nil, keyEquivalent: "")
  openItem.addAction { [unowned self] _ in model.open(items) }
  menu.addItem(openItem)
}

for order in SortOrder.allCases {
  menu.addItem(NSMenuItem(title: order.title, isOn: $model.sortOrder, equals: order))
}

outlineView.bind(focus: $model.focus, equals: .sidebar)

let clickRecognizer = NSClickGestureRecognizer()
clickRecognizer.addAction { [unowned self] _ in model.expand() }

progressIndicator.bind(value: { [unowned self] in model.fractionCompleted })
```

### `TargetActionProxy` 接管双击

```swift
/// A control that sends a second action for double clicks.
@MainActor
protocol DoubleActionSending: NSControl {
  var doubleAction: Selector? { get set }
}
extension NSTableView: DoubleActionSending {}
extension NSPathControl: DoubleActionSending {}
extension NSBrowser: DoubleActionSending {}
```

- 先换掉 `action` 再读 `doubleAction`：跟着变的，说明 App 没有自己的双击动作；没变的就是 App 显式设的，哪怕它原来和 `action` 相同。
- 27 以下，`init(owner:)` 接管 `target` / `action` 时，若控件是 `DoubleActionSending` 且有自己的双击动作，记下它并换成 `invokeDoubleAction(_:)`。原来没有就保持没有，第二下点击继续发 `action`，与现在一样。
- `addDoubleAction(on:)`：还没接管 target 就先接管，再确保 `doubleAction` 指向 `invokeDoubleAction(_:)`。27 上接管后，原来的 `action` 换成只做转发的 `forwardAction(_:)`：闭包动作和绑定在 27 上已经由 `primaryActionTriggered` 触发，不能再跑一次。原来没有 `action` 就不设。
- 代理弱引用原来的 target，与 AppKit 自己一致。target 多半是持有表格的视图控制器，强引用会让它、表格和代理互相留住。
- `invokeDoubleAction(_:)`：先把 App 的 `doubleAction` 发给原来的 target（为 `nil` 时照旧沿响应链找），没有的就照 `action` 处理第二下点击，再依次调用闭包。
- 被双击的行与条目在做任何事之前先查好，App 的双击动作或前面的闭包删了行，后面的闭包拿到的仍是用户双击的那一项。`clickedRow` 小于 0 就不调用。

### 多选的选中同步

`RowSelectionSynchronizer` 是私有类，单选与多选共用：单选把可选值读成至多一个元素的集合，写回时取 `selectedRow`（表格允许多选时它是最后选中的那一行，与以前相同）。它记着上次与绑定一致时选中了哪些标识、哪些行。

- **模型变化**：找到每个标识的行，一次 `selectRowIndexes` 选上，期间挡住回声。查到的行号超出表格当前行数的，当作还没有行，因为模型可能比表格先更新。
- **失去行的标识**：原来选中、现在查不到行的，多选时从集合移走；从没有过行的，继续等。
- **选中变化的通知**：写回当前选中各行的标识。变化只是因为有行没了时（剩下的正好是原来选中、现在还有行的那些），还在等行的标识继续留着；模型这时已经换了新值、绑定还没来得及应用的，不写回，免得旧选区的消失盖掉新选择。
- **每轮 run loop 空闲前检查一次**：选区从有变空、又没有通知，就是被悄悄清空了，重新选上；还有标识没有行时，看有没有哪个出现了行。鼠标正按在这张表格上、或表格的手势正在进行时，不管是这个检查还是模型变化都先不动选区，等用户松手后再对一次，因为表格这时已经改了选区、还没通知。鼠标按在别处的（比如拖滑块带动选中）不受影响。检查排在画面提交之前，选区不会闪一下。平时只看一次选区空不空，与弹出期间每轮检查的现有取舍相同（见已裁决清单）。

### 右键菜单

`ContextMenuPresenter` 是私有的 `NSObject`，挂在表格的关联对象上，兼任菜单的 `delegate`。`contextMenu` 新建一个 `NSMenu` 设给 `tableView.menu`；`removeContextMenu()` 或取消返回的 token 时，表格的菜单仍是它建的那个才清掉，App 后来换上的不动。

```swift
private var rowsForContextMenu: IndexSet {
  if NSApplication.shared.currentEvent?.type == .keyDown {
    return selectedRowIndexes
  }
  guard clickedRow >= 0 else { return [] }
  return selectedRowIndexes.contains(clickedRow)
    ? selectedRowIndexes : IndexSet(integer: clickedRow)
}
```

键盘那个判断留给没验证过的 macOS 15；在 26 和 27 上，只看 `clickedRow` 就已经得到选区。

### 焦点

- 对视图观察 `\.window?.firstResponder`，记住上一次是否有焦点。由无到有写入匹配的值；由有到无、且绑定仍是这个值时，写回 `nil`。只看变化，所以视图刚进窗口、焦点在别处时不会误写。
- 发现换了窗口、绑定正等着这个视图时，下一轮主队列再调用 `makeFirstResponder(_:)`，不在 AppKit 搬动视图的中途改焦点。
- `self` 是 `NSTextField` 时，「有没有焦点」仍由字段编辑器的选区通知和结束编辑通知得知，KVO 只用来发现换了窗口。

## 影响

### 源码兼容性（source compatibility）

纯新增，除一处换了声明位置：`bind(focus:)`、`bind(focus:equals:)` 从 `NSTextField` 的扩展移到 `NSView` 的扩展。`textField.bind(focus:…)` 的写法照旧能编；只有用方法引用写出 `NSTextField.bind(focus:)` 全名的代码需要改，搜过 11 个下游项目，没有这种写法。

行为上有四处变化：

- 文本框绑定焦点时还不在窗口里、模型又已经要求它有焦点的，进窗口后会得到焦点；以前不会。
- macOS 14 到 26 上，库接管过的表格、路径控件、浏览器，App 先设好的 `doubleAction` 会恢复触发。
- 库接管过的控件、菜单项、工具栏项与字体、颜色面板，不再留住 App 设的 target；target 释放后，动作沿响应链走，与 AppKit 原本的行为一致。
- 单选绑定的表格，应用不带动画的快照之后，选中的行会恢复；以前选区变空、模型还留着旧值。

### 下游影响

本仓库内受影响的是 `AppKitNavigation` 与它的测试、示例 App；与上游共用的 `SwiftNavigation`、`SwiftUINavigation`、`UIKitNavigation` 不动。下游项目不改也能继续用，改用新接口要等 fork 发布下一个版本。

### 文档与示例

发版说明各写一句：新增的七类功能、双击动作的修复、「用到双击闭包的表格要先设 `target`」。

## 落地步骤

1. **数值补缺** —— `NSSlider.swift`、`NSStepper.swift`、`NSProgressIndicator.swift` 与测试
   - 行为：滑块与 `Double` 双向同步
   - 行为：步进器与 `Int` 双向同步
   - 行为：同一个控件换一种数值类型重新绑定后，旧的绑定不再写回
   - 行为：进度闭包返回数值时，进度条显示它并退出不确定状态
   - 行为：进度闭包返回 `nil` 时，进度条切到不确定状态并播放动画
   - 行为：同时绑定了 `isAnimated` 时，动画开关归它管，进度切换确定与不确定之后也不变
   - 行为：闭包读到的模型变化后，进度条跟着变；`unbindValue()` 之后不再变
2. **菜单项的单选勾号** —— `NSMenuItem.swift` 与测试
   - 行为：只有等于绑定值的那一项打勾
   - 行为：选中另一项写入它的值，勾号移过去
   - 行为：选中已经打勾的项，值不变
   - 行为：绑定可选值时，用 `nil` 作为一项的值也能打勾
3. **手势识别器** —— `NSGestureRecognizer.swift`、`TargetActionProtocol.swift` 的注释与测试
   - 行为：识别器触发时运行闭包，并交出它自己
   - 行为：App 先设好的 target 与 action 照常触发，且只触发一次
   - 行为：移除闭包后不再运行
4. **双击** —— `TargetActionProxy.swift`、`NSTableViewDoubleAction.swift` 与测试
   - 行为：macOS 26 上，App 设了 `doubleAction` 的表格加了闭包动作后，双击仍然触发它（先在虚拟机里看到失败，再修）
   - 行为：`doubleAction` 与 `action` 设成同一个方法时，双击也照常触发
   - 行为：路径控件绑定 `url` 之后，App 的 `doubleAction` 仍然触发
   - 行为：双击一行，闭包收到这一行，或它的条目
   - 行为：双击表头或空白处，闭包不运行，App 的 `doubleAction` 照常触发
   - 行为：App 的 `action` 在加了双击闭包之后，每次点击仍然触发一次
   - 行为：没有自己的 `doubleAction` 的表格，加了双击闭包之后，两下点击仍然都触发 `action`
   - 行为：`addAction` 的闭包在加了双击闭包之后，每次动作仍只运行一次
   - 行为：前面的闭包删掉了被双击的条目，后面的闭包仍收到它
   - 行为：移除双击闭包后不再运行
5. **多选** —— `NSTableView.swift`、`AppKitPlusDataSources.swift` 与测试
   - 行为：表格的多个选中行与集合双向同步
   - 行为：绑定自己选行时不写回
   - 行为：选中的行被移除后，它的标识从集合里移走，其余的留下，快照带不带动画都一样
   - 行为：不带动画的快照之后，还在的选中行恢复选中，单选也一样
   - 行为：按住鼠标点击或拖选期间，绑定不改动选区，列表在后台刷新时也一样
   - 行为：拖动别的控件带动选中时，表格实时跟随
   - 行为：模型刚选了新条目、旧的选中行就消失时，新选择保留
   - 行为：大纲折叠父项后，被隐藏的选中项从集合里移走
   - 行为：还没有行的标识留在集合里，行出现后选上
   - 行为：用户在等待期间改了选区，以用户的选区为准
   - 行为：单选绑定现有的测试全部照旧通过
   - 行为：AppKitPlus 的表格与大纲数据源各通过一遍双向同步
6. **右键菜单** —— `NSTableViewContextMenu.swift` 与测试
   - 行为：点在选区内的行上，闭包按行的顺序收到整个选区
   - 行为：点在选区外的行上，闭包只收到那一行，选区不变
   - 行为：点在空白处，闭包收到空数组
   - 行为：每次打开前菜单都是空的，上一次的菜单项不残留
   - 行为：移除后表格没有菜单；App 后来换上的菜单不受影响
   - 行为：表格释放后，菜单与闭包一起释放
7. **焦点** —— `NSView.swift`、`NSTextField.swift` 与测试
   - 行为：表格、文本视图、自定义视图得到焦点时写入对应的值，失去时写回 `nil`
   - 行为：焦点从一个绑定的视图移到另一个，模型最后是后者的值
   - 行为：模型改成某个视图的值，焦点移过去；改成 `nil`，焦点离开
   - 行为：模型先要求焦点、视图后进窗口，进窗口后得到焦点，文本框也一样
   - 行为：视图移出窗口写回 `nil`
   - 行为：窗口先于视图释放时不崩溃
   - 行为：文本框现有的焦点测试全部照旧通过
8. **示例、文档与 skill** —— 五个示例文件、DocC 首页、`swift-navigation-bindings` skill
   - 行为：CaseStudies 的 macOS 版编译通过，四个页面出现原型图里的内容
   - 行为：生成 DocC 没有新的警告
   - 行为：默认 trait 与打开 `AppKitPlus` trait 各跑一遍 AppKit 的全部测试

## 实测结果

| 检查 | 结果 |
|---|---|
| macOS 27.2.1 上的全部 AppKit 测试（`swift test --filter AppKitNavigationTests`） | 通过：默认 trait 152 条 Swift Testing、99 条 XCTest；打开 `AppKitPlus` trait 157 条、121 条。各有 2 条已知问题，合入前就有 |
| macOS 26.6.2 虚拟机 | 通过：Swift Testing 133 条，XCTest 25 条（双击与动作、进度条、按住鼠标期间的选区）。双击与选区这两类的回归测试在旧代码上都失败过 |
| 真实点击的小 App：慢点击、拖选、⌘ 点击、双击、边拖滑块边刷新列表 | 两个系统各连跑 3 次全部正确。修复前 macOS 26 错 4 项，27 错 1 项 |
| CaseStudies 的 macOS 版 | 编译通过 |
| 生成 DocC | 新接口没有新的警告 |

没做的验证：

- 示例页面没有人工点过：交互式操作要用户另外提出。
- macOS 14、15 没有跑过：没有这两个系统的环境。

## 后续项

- **由状态打开和关闭独立窗口**：另起一份提案，排在本提案之后。
- **下游 App 改用新接口**：等 fork 发版后逐个项目做，每个项目先列清单。
- **macOS 15 上从键盘唤出右键菜单**：没有这个系统的环境，代码里留了判断，没有实测。

## 决策日志

| 日期 | 变更 | 说明 |
|------|------|------|
| 2026-12-25 | Created as Draft | 用户要给 AppKitNavigation 多加几种绑定和功能，以 RxAppKit 为参考；对照 RxAppKit 与 11 个下游项目后，按手写最多的排出七类 |
| 2026-12-25 | 可选工序：用了做小实验，没用独立方案对比、带验收 | 用户选定。新绑定沿用现有写法，设计分歧不大；每种绑定先写测试，测试通过即验收 |
| 2026-12-25 | 七类放在一份提案里全做；由状态打开独立窗口另起提案 | 用户选定。每类都能独立成步；独立窗口要另定持有与恢复的规则 |
| 2026-12-25 | 双击沿用接管 target 再转发的做法 | 否了「把 `doubleAction` 指向挂在 `NSObject` 上的方法」：target 是不继承 `NSObject` 的类时会崩溃。也否了「在 27 上看 `primaryActionTriggered` 的点击次数」：要依赖 `currentEvent`，而 Apple 不保证它是触发动作的那个事件 |
| 2026-12-25 | 顺带修复库接管控件后 App 的 `doubleAction` 失效 | 小实验里发现，影响 macOS 14 到 26；修法与双击功能是同一段代码 |
| 2026-12-25 | 多选以表格为准，看不见的行不留在集合里 | 与单选绑定写回 `nil` 的规则一致，避免对看不见的条目执行删除之类的命令。没有照集合视图的做法：集合视图从不报告这类变化，只能把标识留下 |
| 2026-12-25 | 进度条收闭包，不收 `UIBinding` | 进度是单向的，MacKedUpdater 里就是只读属性，做不成 `UIBinding` |
| 2026-12-25 | 单选勾号做在菜单项上，不做整个菜单的选项生成 | 一个菜单里常有几组选项和别的命令，做在单项上才能自由组合；选项随模型变化的菜单目前没有用例 |
| 2026-12-25 | Accepted | 用户批准，开始实现。可选工序：步骤 3 至 7 几步同时做，其余步骤在当前会话里做，不带验收 |
| 2026-12-25 | 代理改为弱引用 App 的 target | 实现双击时发现强引用会形成环：视图控制器持有表格，表格持有代理，代理又留住视图控制器；macOS 27 上加双击闭包会新引入这个泄漏，27 以下则一直都在 |
| 2026-12-25 | `contextMenu` 的标识类型不要求 `Hashable` | 实现里用不到，去掉约束更通用 |
| 2026-12-25 | 加了双击闭包的表格，没有自己的 `doubleAction` 时第二下点击照旧触发 `action` | 测试发现这类表格读 `doubleAction` 得到的是 `action`，原写法会把代理自己的方法发给 App 而崩溃；改成照旧触发后，加闭包不改变表格原来的任何反应，移除时也不必特殊处理 |
| 2026-12-25 | 绑定每轮 run loop 检查一次选区，被悄悄清空就重新选上 | 不带动画的快照清空选区时没有任何信号，不检查就做不到「删掉的行移出集合」。单选一并受益，但条目不在时保留原值，不改现有 App 的模型 |
| 2026-12-25 | 测试改为等 run loop 空闲，不再固定睡 100 毫秒 | 机器忙时 100 毫秒内主线程没有空闲过，原有的两条测试也会失败 |
| 2026-12-26 | 按鼠标按下的位置判断用户是不是正在选 | 否了「比较选区差异」：App 自己改的选区也会被当成用户在选。鼠标按在别处时，比如拖滑块带动选中，表格照常跟随 |
| 2026-12-26 | 不允许空选区的表格不特殊处理 | AppKit 清空选区后自己改选第一行，与 App 主动选中无从区分；写进文档注释与已裁决清单 |
| 2026-12-26 | 实现完成，待用户看过后收尾 | 用法写在各方法的文档注释与 DocC 首页，不另写使用指南与实现说明；没有新术语 |
| 2026-12-26 | Implemented | 用户看过后验收，合进 `main` 并推送，取号 0016 |

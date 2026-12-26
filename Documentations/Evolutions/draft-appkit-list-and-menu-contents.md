# Draft - 列表与菜单的内容跟着模型走，补上启用状态、转圈与存取面板

- **状态**: Accepted
- **作者**: JH
- **创建日期**: 2026-12-26
- **最后更新**: 2026-12-26
- **所属愿景**: 无
- **关联提案**: [0004](0004-appkit-table-selection-bindings.md)、[0009](0009-appkit-more-control-bindings.md)、[0016](0016-appkit-list-and-focus-bindings.md)（选中、展开与右键菜单的绑定，本提案与它们配合）；[0011](0011-appkit-stack-navigation.md)（`AppKitPlus` trait，大纲的部分靠它）；[0017](0017-appkit-standalone-windows.md)（排在它之后）
- **实现分支 / PR**: `appkit-list-and-menu-contents`
- **配套文档**: 待定
- **网页版**: 同目录同名的 `.html`

## 摘要

给 AppKitNavigation 补四块：表格、大纲、集合视图的内容跟着模型走；菜单的内容跟着模型走，打开着也更新；菜单项和工具栏项能不能点由模型决定；转圈接受只读状态，存取面板选完直接回调。App 可以删掉手写的快照比对、刷新行、菜单代理和校验方法。顺带修一个现有的 bug：给带动作的菜单项加闭包后，App 的校验方法认不出是哪个动作。都是新增，现有调用不用改。

## 动机

2026-12-26 搜了依赖本库的 11 个项目（RuntimeViewer 用 RxSwift，不计）。前两批绑定落地后，剩下最多的是这些：

| 手写的代码 | 文件数 | 例子 |
|---|---|---|
| 建一份快照、只有一个分区、应用到数据源 | 46 | `Machina/…/PlugInKitHub/Library/RecordListViewController.swift:115` |
| 标识没变、内容变了的行，自己找出来再刷新 | 33 | 同上 `:117`、`:131`；`MachXPCInspector/Calls/CallListViewController.swift:277` |
| 菜单代理在每次打开前重填菜单（不算列表的右键菜单） | 16 | `MassKillGuard/StatusItem/StatusItemController.swift:59`；`Machina/Opening/OpenRecentMenuController.swift:14` |
| 校验菜单项、工具栏项能不能点 | 20 | `Machina/…/LogInspector/Main/LogWindowController.swift:280` |
| 其中还要在模型变化时手动催工具栏重新校验 | 9 | 同上 `:51` |
| 只读状态决定转不转圈，手写 `startAnimation` / `stopAnimation` | 19 | `MacKedUpdater/Main/MainViewController.swift:285` |
| 存取面板的回调里判断 `.OK`、取出路径 | 21 | `MacKedUpdater/Main/MainViewController.swift:304`、`:318` |

列表这一块不只是啰嗦，还容易写错：

- 46 个里有 40 处用 `animatingDifferences: false`。它对 AppKit 的数据源等于整表重载：选中没了，正在编辑的文字没了，每个单元格重建（见小实验）。各文件因此再手写一遍「把选中选回去」，外加防回声的标志位。
- 在 `observe {}` 里应用快照，单元格读过的状态也会被订阅进去。XCOrganizer 的两处注释专门绕开这一点（`XcodeEdgePanelProjectListViewController.swift`）。

菜单项和工具栏项有一个现在做不到的：用 `addAction` 加了闭包之后，系统来问能不能点，库的代理一律答「能」。App 在 `observe {}` 里设的 `isEnabled = false`，下一次校验就被改回去。12 个文件因此关掉了 `autoenablesItems`，2 个关掉了工具栏的 `autovalidates`。

## 前期调研

- **现有机制**：
  - 表格的选中绑定（`Sources/AppKitNavigation/Bindings/NSTableView.swift`）靠选中变化的通知写回，每轮 run loop 再比对一次。单选时，条目被整表重载去掉后，标识留在绑定里；多选时从集合里移走。
  - 大纲的展开绑定（`Bindings/NSOutlineView.swift:34`）要求新条目在快照里带上自己的展开状态。
  - `TargetActionProxy`（`Bindings/TargetActionProxy.swift:269`）替菜单项和工具栏项回答校验，再转问原来的接收者。它把动作换成了自己的，却原样把这个项递给接收者，所以接收者读 `item.action` 得到的是代理的动作，`switch item.action` 全部落空。
  - 面板的选择在 `appKitNavigationWriteConfirmedChoice()`（`Bindings/NSSaveOpenPanel.swift:116`）里写回，库弹出的 sheet 与 modal 都经过它。
- **`observe {}` 里没法只订阅一半**：`withObservationTracking` 的嵌套会把内层的访问并进外层，所以「读模型」和「更新列表」要分开，更新那一步得放在跟踪之外。
- **AppKitPlus**：
  - `NSTableView.reconfigureRows(at:)` 在原单元格上刷新行，0.24.0 起有；目前 trait 的版本下限是 0.21.0。
  - 它的大纲数据源「不带动画」时做的是不带动画的差异更新；「带动画」时，动画结束后会把整个大纲重载一次。
- **SwiftUI 的先例**：`List(data) { row in }` 把数据和每行的内容一次给全，选中的条目从数据里消失后仍留在 `selection` 里；`fileImporter(isPresented:onCompletion:)` 选完直接回调。
- **下游没有用到的**：表格的分区标题（`sectionHeaderViewProvider`）没有一处；集合视图的 diffable 数据源只有 PrivateSymbols 一处。
- **小实验**（`/tmp/spikes/ListsAndMenus`，一次性程序；macOS 26.6.2 虚拟机与 macOS 27.2.1 上结论相同，另有说明的除外）：
  - **小实验：AppKit 表格怎样更新才不丢东西** —— 做法：200 行的表格，选中一行、正在编辑另一行，再应用快照；结论：`animatingDifferences: false` 丢选中、丢编辑、重建所有单元格，哪怕快照一样；放在时长为 0 的动画里用 `animatingDifferences: true`，三样都在，也看不到动画；证据：`Table` 场景 1 到 5。
  - **小实验：差异更新会不会更慢** —— 结论：不会，除非整个打乱。5000 行里加一行 5 毫秒对 11 毫秒，筛到 50 行 9 对 9，整个倒过来 30 对 12；证据：`Table` 的 `timing` 几行。
  - **小实验：刷新一行内容用哪个办法** —— 结论：`reloadData(forRowIndexes:columnIndexes:)` 沿用原单元格、不动选中，只结束这一行自己的编辑，自动行高会重新量；快照的 `reloadItems` 会换掉单元格。AppKitPlus 的 `reconfigureRows(at:)` 连编辑也留着；证据：`Table` 场景 7 到 9，`Heights`，`Outline` 场景 7。
  - **小实验：集合视图** —— 结论：与表格一样，时长为 0 的差异更新什么都不丢；刷新内容只有 `reloadItems`，会换掉单元格并丢掉它的选中；证据：`Collection` 场景 1 到 5。
  - **小实验：AppKitPlus 的大纲** —— 结论：与 AppKit 相反，「不带动画」保住选中、编辑、单元格和展开状态，「带动画」在动画结束时全丢；5000 项的标识与层级比对共 3 毫秒；证据：`Outline` 场景 1 到 13（0.29.0）。
  - **小实验：由代理填的菜单，快捷键管不管用** —— 结论：按键时系统不会来填。从没填过的菜单，快捷键在 26 上不起作用；填过一次就能用，但用的是上次填的内容；证据：`Keys`。
  - **小实验：菜单打开着时换掉全部菜单项** —— 结论：可以，菜单当场变高变矮，主队列在菜单打开时照常运行；证据：`Open`、`Menu`，菜单窗口高度 232 变 352。
  - **小实验：选中菜单项的同时，它被换掉会怎样** —— 结论：动作照样送达，先 `menuDidClose` 再发动作；放到下一轮主队列再换，动作已经发完；证据：`Choose` 前三行。
  - **小实验：菜单的代理被 App 换掉能不能察觉** —— 结论：能，`NSMenu.delegate` 支持 KVO（键值观察）；证据：`Choose`。
  - **小实验：校验时暂时换回原来的动作** —— 结论：可行，没有重入，App 在校验里改的标题和勾号都留着；证据：`Choose`，`saw ["copy:"], reentered 0`。
  - **小实验：各种项的 `isEnabled` 会不会被校验改回去** —— 结论：有目标的菜单项、图标按钮式的工具栏项会；带子菜单的菜单项、用自定义视图的工具栏项、`NSMenuToolbarItem` 不会。工具栏分组整组设 `isEnabled` 就够，校验不改它；证据：`Menu`、`Choose` 后半段。

## 提议方案

### 列表的内容

`bind(items:section:dataSource:)` 收一个返回数组的闭包和现成的 diffable 数据源，列表从此跟着闭包读到的状态走：

- 元素要有标识、能比较相等。标识决定有哪些行、什么顺序；标识没变而元素变了，只刷新那一行。
- 选中、正在编辑的文字、滚动位置和没变的单元格都不动。
- 默认看不到动画。`withAppKitAnimation` 里的改动带动画；`animatingDifferences: true` 让第一次之后的每次都带。
- 只跟随闭包自己读的状态，单元格读了什么不算。
- 标识重复时报出来，只留第一个。
- 绑定管着数据源的全部内容，App 不要再自己应用快照。拖动排序照旧用数据源自己的回调改模型。

表格（AppKit 自带的与 AppKitPlus 可拖动排序的数据源）和集合视图都有，各有按 `Identifiable` 和按 `id:` 两种写法。数据源的条目就是整个值时，用 `id: \.self`。

**单元格直接拿到元素**：数据源各多一个构造器，把 `items` 和单元格闭包一起收下，闭包收到的是元素而不是标识。App 不用再存一份「标识到内容」的字典。

**大纲**（`AppKitPlus` trait）：`bind(snapshot:content:dataSource:)`。`snapshot` 闭包返回整棵树，`content` 返回某个条目显示的内容，内容变了就刷新那一行。用快照而不用「子节点的 key path」，因为下游的树每层类型都不一样。

展开状态按下面的顺序定，用户自己折叠的不会被下一次更新打开：

1. 用了 `bind(expandedItems:)` 的，以它为准，快照里不用再标。
2. 新条目照快照里标的。
3. 老条目，闭包给它标的展开与上次不同了，照新的；没变就保持大纲现在的样子。

**与选中绑定配合**：绑定自己更新列表时去掉了选中的行，不当成用户取消选中。单选时标识留在模型里，行回来再选上；多选时从集合里移走。这与现在整表重载时的规则相同。不允许空选区的表格例外，它会改选别的行，照旧写回。

**模型选中的行滚到看得见的地方**：选中绑定加一个默认关闭的参数 `scrollsToSelection`。打开后，模型换了选中、或者选中的条目刚有了行，就滚过去；用户自己点的、更新之后恢复的，不滚。11 个文件在选中之后紧接着手写这一句。

### 菜单的内容

`NSMenu(title:update:)` 与 `bindItems(update:)` 收一个往菜单里加项的闭包，与列表的右键菜单是同一种写法：

- 绑定时就填好一次，这样快捷键从一开始就有效。
- 闭包读过的状态变了就重填，菜单打开着也一样。
- 每次打开前再填一次，给那些观察不到的内容，例如「2 分钟前」、磁盘上有没有某个文件。
- App 已有的代理继续收到其余回调（打开、关闭、高亮）；之后再设代理也行。

重填会丢掉当前的高亮，所以变得很快的文字（计时、进度）不要在闭包里读，改在那一项自己的 `observe {}` 里更新标题。

另加 `NSMenuItem(title:keyEquivalent:handler:)`，一行建出带闭包动作的菜单项；现在要三行。

### 能不能点

`NSMenuItem.bind(isEnabled:)` 与 `NSToolbarItem.bind(isEnabled:)` 收一个返回 `Bool` 的闭包：

- 返回 `false` 就停用，状态一变立刻生效，不用等系统下一次校验，也不用关掉自动校验。
- 返回 `true` 时，原来有目标和动作的项照旧问原来的接收者，两边都同意才能点。
- 带子菜单的项、自定义视图的工具栏项、工具栏分组都能用。
- 与现有规则相同：先设 `target`、`action`，再绑定。

**顺带修的 bug**：库替菜单项和工具栏项转问校验时，先把项的动作和目标暂时换回原来的，问完再换回来。这样 App 的 `switch item.action` 才认得出来。

### 两处小补缺

- `NSProgressIndicator.bind(isAnimated:)` 多收一个返回 `Bool` 的闭包，与现有的 `bind(value:)` 同形；只读的计算属性也能用。
- `NSOpenPanel(onChooseURLs:)` 与 `NSSavePanel(onChooseURL:)`：用户确认后收到选中的路径，取消就不调用。时机与现有的 `NSOpenPanel(urls:)` 相同，在 `onDismiss` 之前，用于库弹出的 sheet 与 modal。

没有询问就采用的假设：

- 列表的闭包是单向的，不收 `UIBinding`：下游的列表内容几乎都是算出来的只读属性。
- 菜单没打开时也跟着状态重填，否则快捷键用的是上次打开时的内容。
- `AppKitPlus` trait 的版本下限从 0.21.0 提到 0.24.0，为了原地刷新行；只影响开了这个 trait 的使用方。

### 非目标

- **表格和集合视图的多个分区**：下游没有用到分区标题；真有需要时照大纲加一个收快照的重载。
- **没有 diffable 数据源的大纲**：AppKit 自己没有，下游都用 AppKitPlus 的。
- **更新完成后的回调**：只有五处要在更新后算高度、跟着末尾滚动，它们都另有自己的一套逻辑。
- **`NSControl.bind(isEnabled:)`**：`observe { button.isEnabled = model.canSave }` 一行就够，系统不会改回去。
- **主菜单里沿响应链分发的命令**：接收者是当前窗口，要由窗口自己回答能不能点，`validateUserInterfaceItem(_:)` 正合适。
- **催工具栏重新校验**：`observe { toolbar.validateVisibleItems() }` 就会订阅校验方法读到的状态，一行解决，写进文档即可。
- **列表的空状态画面**：AppKitPlus 的 `contentUnavailableConfiguration` 配一个 `observe {}` 就够。
- **列表右键菜单打开着时更新**：它只在打开的那一刻知道针对哪几行。

## 改动地图

| 文件 / 类型 | 动作 | 改什么 | 为什么 | 步骤 |
|---|---|---|---|---|
| `Sources/AppKitNavigation/Internal/ObservedRead.swift` · `observeRead(_:apply:)` | 新增 | 只订阅「读」的那一半，结果交给「做」的那一半 | 单元格读的状态不该触发列表更新 | 1 |
| `Sources/AppKitNavigation/Internal/ListContentUpdater.swift` · `ListContentUpdater` | 新增 | 比对标识与内容，决定应用快照还是只刷新行；存着各标识对应的元素 | 表格、集合视图、大纲共用 | 1 |
| `Sources/AppKitNavigation/Bindings/NSTableViewItems.swift` · `NSTableView` | 新增 | `bind(items:…)` 两个重载、`unbindItems()` | 主功能 | 1 |
| 同上 · `NSTableViewDiffableDataSource` | 新增 | 带 `items:` 的构造器 | 单元格直接拿到元素 | 1 |
| `Sources/AppKitNavigation/Bindings/NSTableView.swift` · `NSTableView`、`RowSelectionSynchronizer` | 修改 | 库更新列表时去掉的行不当成用户取消选中；四个 `bind(selection:…)` 加 `scrollsToSelection` | 与列表内容的绑定配合 | 1 |
| `Sources/AppKitNavigation/Bindings/NSCollectionViewItems.swift` · `NSCollectionView`、`NSCollectionViewDiffableDataSource` | 新增 | `bind(items:…)` 两个重载、`unbindItems()`、带 `items:` 的构造器；刷新后把选中补回来 | 集合视图 | 2 |
| `Sources/AppKitNavigation/Bindings/AppKitPlusDataSources.swift` · `NSTableView`、`NSTableViewDiffableReorderableDataSource` | 修改 | 可拖动排序的数据源也有 `bind(items:…)` 与构造器 | 同上 | 3 |
| 同上 · `NSOutlineView` | 修改 | `bind(snapshot:content:dataSource:)`、不带 `content` 的重载；四个选中重载加 `scrollsToSelection` | 大纲 | 3 |
| `Sources/AppKitNavigation/Bindings/NSOutlineView.swift` · `NSOutlineView` | 修改 | 记下展开绑定当前的集合，供快照绑定读取 | 两个绑定一起用时不用在快照里再标 | 3 |
| `Package.swift`、`SwiftNavigation.xcworkspace` 的锁定文件 | 修改 | AppKitPlus-Release 下限提到 0.24.0，示例锁定的版本一起升 | `reconfigureRows(at:)` | 3 |
| `Sources/AppKitNavigation/Bindings/NSMenu.swift` · `NSMenu`、`MenuItemsPresenter` | 新增 | `init(title:update:)`、`bindItems(update:)`、`unbindItems()`；代理转发给 App 的代理 | 菜单内容 | 4 |
| `Sources/AppKitNavigation/Bindings/NSMenuItem.swift` · `NSMenuItem` | 修改 | `init(title:keyEquivalent:handler:)`；`bind(isEnabled:)`、`unbindIsEnabled()` | 一行建菜单项；能不能点 | 4、5 |
| `Sources/AppKitNavigation/Bindings/NSToolbarItem.swift` · `NSToolbarItem` | 修改 | `bind(isEnabled:)`、`unbindIsEnabled()` | 能不能点 | 5 |
| `Sources/AppKitNavigation/Internal/EnabledCondition.swift` · `EnabledCondition` | 新增 | 挂在项上的条件，代理校验时读它 | 菜单项与工具栏项共用 | 5 |
| `Sources/AppKitNavigation/Bindings/TargetActionProxy.swift` · `TargetActionProxy` | 修改 | 校验先看 `EnabledCondition`；转问时暂时换回原来的动作与目标 | 能不能点；修 bug | 5 |
| `Sources/AppKitNavigation/Bindings/NSProgressIndicator.swift` · `NSProgressIndicator` | 修改 | `bind(isAnimated:)` 收闭包的重载 | 只读状态 | 6 |
| `Sources/AppKitNavigation/Bindings/NSSaveOpenPanel.swift` · `NSSavePanel`、`NSOpenPanel` | 修改 | `init(onChooseURL:)`、`init(onChooseURLs:)` | 选完直接回调 | 6 |
| `Tests/AppKitNavigationTests/TableItemsBindingTests.swift`、`TableSelectionBindingTests.swift` | 新增、修改 | 列表内容；与选中配合、滚到选中的行 | 覆盖步骤 1 | 1 |
| `Tests/AppKitNavigationTests/CollectionViewItemsBindingTests.swift` | 新增 | 集合视图的内容 | 覆盖步骤 2 | 2 |
| `Tests/AppKitNavigationTests/AppKitPlusDataSourceBindingTests.swift` | 修改 | 可拖动排序的表格、大纲的快照与展开 | 覆盖步骤 3 | 3 |
| `Tests/AppKitNavigationTests/MenuItemsBindingTests.swift` | 新增 | 菜单内容、代理转发、快捷键 | 覆盖步骤 4 | 4 |
| `Tests/AppKitNavigationTests/ItemValidationTests.swift` | 修改 | 能不能点；转问时动作是原来的 | 覆盖步骤 5 | 5 |
| `Tests/AppKitNavigationTests/NSProgressIndicatorTests.swift`、`PanelBindingTests.swift`、`OffMainThreadCancellationTests.swift` | 修改 | 两处补缺；新绑定在后台线程取消不崩溃 | 覆盖步骤 6 与各绑定的共同保证 | 1–6 |
| `Examples/CaseStudies/AppKit/AppKit+ListsViewController.swift` · `ListsViewController` | 新增 | 「Lists」示例页 | 演示列表 | 7 |
| `Examples/CaseStudies/AppKit/AppKit+MenusViewController.swift` · `MenusViewController` | 新增 | 「Menus and commands」示例页 | 演示其余三块 | 7 |
| `Examples/CaseStudies/AppKit/AppKitCaseStudies.swift`、`Examples/Examples.xcodeproj` | 修改 | 在「AppKit · Bindings」登记两页 | 出现在侧边栏 | 7 |
| `Sources/AppKitNavigation/Documentation.docc/AppKitNavigation.md` | 修改 | 概述加列表与菜单一段，登记 `NSMenu`、三个数据源；写明工具栏怎样跟着校验走 | 新接口要能从首页找到 | 7 |
| 引用 `bind(selection:…)` 的文档链接 | 修改 | 方法名多了 `scrollsToSelection:`，链接跟着改 | 否则 DocC 报断链 | 1、3 |
| `swift-navigation-bindings` skill（iCloud 的 `AgentInstructions/Global/Skills/`） | 修改 | 加列表、菜单、启用状态几节，常见错误表加几行 | 写 App 的 agent 靠它选接口 | 7 |

## 架构图

改了什么：

```text
AppKitNavigation
  Bindings/
+   NSTableViewItems.swift
+     NSTableView.bind(items:section:dataSource:) / unbindItems()
+     NSTableViewDiffableDataSource.init(tableView:items:section:cellProvider:)
+   NSCollectionViewItems.swift
+     NSCollectionView.bind(items:section:dataSource:) / unbindItems()
+     NSCollectionViewDiffableDataSource.init(collectionView:items:section:itemProvider:)
    AppKitPlusDataSources.swift          #if AppKitPlus
+     NSTableView.bind(items:section:dataSource:)      reorderable data source
+     NSOutlineView.bind(snapshot:content:dataSource:)
    NSTableView.swift
~     bind(selection:...)                scrollsToSelection
~     RowSelectionSynchronizer           tells the library's updates from the user
    NSOutlineView.swift
~     bind(expandedItems:...)            readable by bind(snapshot:)
+   NSMenu.swift
+     NSMenu.init(title:update:) / bindItems(update:) / unbindItems()
+     MenuItemsPresenter : NSMenuDelegate
    NSMenuItem.swift
+     init(title:keyEquivalent:handler:) / bind(isEnabled:)
    NSToolbarItem.swift
+     bind(isEnabled:)
    TargetActionProxy.swift
~     validateMenuItem / validateToolbarItem
    NSProgressIndicator.swift
+     bind(isAnimated: () -> Bool)
    NSSaveOpenPanel.swift
+     init(onChooseURL:) / init(onChooseURLs:)
  Internal/
+   ObservedRead.swift                   observeRead(_:apply:)
+   ListContentUpdater.swift             used by table, collection and outline
+   EnabledCondition.swift               used by menu and toolbar items
```

模型变化之后，列表怎样更新：

```text
model.rows changes
  -> observeRead
       read  (tracked)      items() -> [Row]
       apply (not tracked)
         -> ListContentUpdater
              identifiers differ from dataSource.snapshot()?
                yes -> apply the snapshot
                       first time       reload
                       otherwise        differences, zero duration
                       with animation   differences, animated
              same identifier, other value?
                yes -> refresh that row
                       AppKit table       reloadData(forRowIndexes:)
                       AppKitPlus         reconfigureRows(at:)
                       collection view    reloadItems + select again
         -> RowSelectionSynchronizer      rows it lost are not the user's doing
```

系统来问一个项能不能点：

```text
NSMenu / NSToolbar validation
  -> TargetActionProxy.validate...(item)
+      EnabledCondition of the item says no  -> false
+      put the original action and target back
       ask the original receiver
+      put the proxy's action and target back

observable state read by bind(isEnabled:) changes
+  -> item.isEnabled is set at once
```

## 界面原型图

只有两个示例页是新界面。

```text
┌─ + ListsViewController : XiblessViewController<NSView> ───────────────┐
│ Table                                                                 │
│ ┌ + FormSection ────────────────────────────────────────────────────┐ │
│ │ ┌ NSScrollView > tableView : NSTableView ───────────────────────┐ │ │
│ │ │ Apples                                                     3  │ │ │
│ │ │ Bananas                                                    7  │ │ │
│ │ └───────────────────────────────────────────────────────────────┘ │ │
│ │ + FormRow  Rows     [Add] [Remove First] [Shuffle]                │ │
│ │ + FormRow  Contents [Add One of Each]                             │ │
│ │ + FormRow  Animate  [animatesSwitch : NSSwitch]                   │ │
│ │ + FormRow  Selection [selectionLabel] [Select the Last]           │ │
│ └───────────────────────────────────────────────────────────────────┘ │
│ Outline                                                               │
│ ┌ + FormSection ────────────────────────────────────────────────────┐ │
│ │ ┌ NSScrollView > outlineView : NSOutlineView ───────────────────┐ │ │
│ │ │ v Shopping list                                            2  │ │ │
│ │ │     Apples                                                    │ │ │
│ │ │ > Done                                                     0  │ │ │
│ │ └───────────────────────────────────────────────────────────────┘ │ │
│ │ + FormRow  Items    [Add] [Move to Done]                          │ │
│ └───────────────────────────────────────────────────────────────────┘ │
└───────────────────────────────────────────────────────────────────────┘
┌─ + MenusViewController : XiblessViewController<NSView> ───────────────┐
│ Menu                                                                  │
│ ┌ + FormSection ────────────────────────────────────────────────────┐ │
│ │ + FormRow  Recent documents [recentButton : NSPopUpButton]        │ │
│ │ + FormRow  Last opened      [lastOpenedLabel]                     │ │
│ │ + FormRow  Model            [Add a Document] [Add One in 2 s]     │ │
│ └───────────────────────────────────────────────────────────────────┘ │
│ Commands                                                              │
│ ┌ + FormSection ────────────────────────────────────────────────────┐ │
│ │ + FormRow  Can save         [canSaveSwitch : NSSwitch]            │ │
│ │ + FormRow  Commands         [commandsButton : NSPopUpButton]      │ │
│ │ + FormRow  Busy             [busyIndicator] [Work for 2 s]        │ │
│ │ + FormRow  Files            [filesLabel] [Choose Files...]        │ │
│ └───────────────────────────────────────────────────────────────────┘ │
└───────────────────────────────────────────────────────────────────────┘
```

```text
+ ListsViewController : XiblessViewController<NSView>
+   FormSection "Table"
+     NSScrollView
+       tableView : NSTableView          dataSource: NSTableViewDiffableDataSource(items: model.fruits)
+     FormRow "Rows"
+       NSButton "Add" / "Remove First" / "Shuffle"     change model.fruits
+     FormRow "Contents"
+       NSButton "Add One of Each"       changes the counts, not the identifiers
+     FormRow "Animate"
+       animatesSwitch : NSSwitch        value: model.animatesChanges
+     FormRow "Selection"
+       selectionLabel : NSTextField     value: model.selectedFruitID
+       NSButton "Select the Last"       sets model.selectedFruitID, scrolls to it
+   FormSection "Outline"
+     NSScrollView
+       outlineView : NSOutlineView      dataSource: NSOutlineViewDiffableDataSource, bind(snapshot:content:)
+     FormRow "Items"
+       NSButton "Add" / "Move to Done"  change model.groups
+ MenusViewController : XiblessViewController<NSView>
+   FormSection "Menu"
+     FormRow "Recent documents"
+       recentButton : NSPopUpButton     menu: NSMenu(update:) from model.recentDocuments
+     FormRow "Last opened"
+       lastOpenedLabel : NSTextField    value: model.lastOpenedDocument
+     FormRow "Model"
+       NSButton "Add a Document" / "Add One in 2 s"    change model.recentDocuments
+   FormSection "Commands"
+     FormRow "Can save"
+       canSaveSwitch : NSSwitch         value: model.canSave
+     FormRow "Commands"
+       commandsButton : NSPopUpButton   its "Save" item: bind(isEnabled: model.canSave)
+     FormRow "Busy"
+       busyIndicator : NSProgressIndicator   bind(isAnimated: model.isBusy)
+     FormRow "Files"
+       filesLabel : NSTextField         value: model.chosenFiles
+       NSButton "Choose Files..."       sheet(isPresented:) with NSOpenPanel(onChooseURLs:)
```

## 详细设计

### 公开接口

```swift
extension NSTableView {
  @discardableResult
  public func bind<SectionIdentifier, Items: Collection>(
    items: @escaping () -> Items,
    section: SectionIdentifier,
    dataSource: NSTableViewDiffableDataSource<SectionIdentifier, Items.Element.ID>,
    animatingDifferences: Bool = false
  ) -> ObserveToken where Items.Element: Identifiable & Equatable

  @discardableResult
  public func bind<SectionIdentifier, Items: Collection, ItemIdentifier>(
    items: @escaping () -> Items,
    id: KeyPath<Items.Element, ItemIdentifier>,
    section: SectionIdentifier,
    dataSource: NSTableViewDiffableDataSource<SectionIdentifier, ItemIdentifier>,
    animatingDifferences: Bool = false
  ) -> ObserveToken where Items.Element: Equatable

  public func unbindItems()
}

extension NSTableViewDiffableDataSource {
  public convenience init<Items: Collection>(
    tableView: NSTableView,
    items: @escaping () -> Items,
    section: SectionIdentifierType,
    animatingDifferences: Bool = false,
    cellProvider: @escaping (
      _ tableView: NSTableView, _ tableColumn: NSTableColumn, _ row: Int, _ item: Items.Element
    ) -> NSView
  ) where Items.Element: Identifiable & Equatable, Items.Element.ID == ItemIdentifierType
}

// NSCollectionView and NSCollectionViewDiffableDataSource: the same, with `itemProvider:`.
// With the AppKitPlus trait, NSTableViewDiffableReorderableDataSource: the same.

// With the AppKitPlus trait:
extension NSOutlineView {
  @discardableResult
  public func bind<ItemIdentifier: Hashable & Sendable, Content: Equatable>(
    snapshot: @escaping () -> NSDiffableDataSourceSectionSnapshot<ItemIdentifier>,
    content: @escaping (ItemIdentifier) -> Content,
    dataSource: NSOutlineViewDiffableDataSource<ItemIdentifier>,
    animatingDifferences: Bool = false
  ) -> ObserveToken

  // The same without `content:`, for items that never change what they show.
}

extension NSMenu {
  public convenience init(title: String = "", update: @escaping (_ menu: NSMenu) -> Void)
  @discardableResult
  public func bindItems(update: @escaping (_ menu: NSMenu) -> Void) -> ObserveToken
  public func unbindItems()
}

extension NSMenuItem {
  public convenience init(
    title: String, keyEquivalent: String = "", handler: @escaping (_ menuItem: NSMenuItem) -> Void
  )
  @discardableResult
  public func bind(isEnabled: @escaping () -> Bool) -> ObserveToken
  public func unbindIsEnabled()
}

extension NSToolbarItem {
  @discardableResult
  public func bind(isEnabled: @escaping () -> Bool) -> ObserveToken
  public func unbindIsEnabled()
}

extension NSProgressIndicator {
  @discardableResult
  public func bind(isAnimated: @escaping () -> Bool) -> ObserveToken
}

extension NSSavePanel {
  public convenience init(onChooseURL: @escaping (_ url: URL) -> Void)
}

extension NSOpenPanel {
  public convenience init(onChooseURLs: @escaping (_ urls: [URL]) -> Void)
}
```

所有 `bind(selection:…)`（表格与大纲的八个重载）在末尾加 `scrollsToSelection: Bool = false`。

调用处，以 PlugInKitHub 的列表为例，现在约 40 行的比对、应用、刷新和选回去，变成：

```swift
dataSource = NSTableViewDiffableDataSource(
  tableView: tableView,
  items: { [unowned self] in viewModel.rows },
  section: 0
) { [unowned self] tableView, column, row, item in
  makeCell(for: item, in: tableView)
}
tableView.bind(
  selection: $viewModel.selection, dataSource: dataSource, scrollsToSelection: true
)
```

大纲与菜单：

```swift
outlineView.bind(
  snapshot: { [unowned self] in
    var snapshot = NSDiffableDataSourceSectionSnapshot<Item>()
    for section in viewModel.sections {
      snapshot.append([.section(section.source)])
      snapshot.append(section.rows.map { .job($0.id) }, to: .section(section.source))
    }
    return snapshot
  },
  content: { [unowned self] item in viewModel.content(of: item) },
  dataSource: dataSource
)

statusItem.menu = NSMenu { [unowned self] menu in
  for event in guardModel.recentEvents {
    menu.addItem(NSMenuItem(title: event.shortCommand) { [unowned self] _ in show(event) })
  }
  let resetItem = NSMenuItem(title: "Reset") { [unowned self] _ in guardModel.reset() }
  resetItem.bind(isEnabled: { [unowned self] in guardModel.canReset })
  menu.addItem(resetItem)
}
```

### 只订阅读的那一半

```swift
/// Calls `apply` with what `read` returns, now and each time observable state that `read` accessed
/// has changed. What `apply` accesses is not observed.
@MainActor
func observeRead<Value>(
  _ read: @escaping @MainActor () -> Value,
  apply: @escaping @MainActor (_ value: Value, _ transaction: UITransaction) -> Void
) -> ObserveToken
```

跟踪用 `withPerceptionTracking`（关掉 `Perception` trait 时用 `withObservationTracking`），变化后与 `observe` 一样在主队列上带着当时的 `UITransaction` 重跑。它不往宿主上挂 token，由各绑定自己存；菜单每次打开都重新订阅，不会越积越多。

### 应用快照的三种走法

| 数据源 | 第一次 | 看不到动画 | 带动画 |
|---|---|---|---|
| AppKit 的表格、集合视图，AppKitPlus 的表格 | `animatingDifferences: false` | `true`，放在时长为 0、不允许隐式动画的 `NSAnimationContext` 里 | `true` |
| AppKitPlus 的大纲 | `false` | `false` | `true` |

- 「第一次」指数据源还是空的。
- 该不该应用，拿新标识与 `dataSource.snapshot()` 比，不与自己上次给的比：用户拖动排序之后，数据源可能已经是新顺序了。大纲比标识、层级和展开的集合。
- 带动画：这次改动的 `UITransaction` 有动画，或者 `animatingDifferences` 为真而事务没有禁用动画。
- 先应用快照，再按新的行号刷新内容变了的行。委托实现了 `tableView(_:heightOfRow:)` 时，另外通知行高变了；自动行高由 AppKit 自己重新量。
- AppKitPlus 的行用 `reconfigureRows(at:)` 刷新，它要求同一个条目始终用同一种单元格；换种类就要换标识，写进文档。

### 选中绑定怎样分辨是谁改的

列表绑定更新期间在表格上立一个标记。`RowSelectionSynchronizer` 收到选中变化时，标记立着且表格允许空选区，就不写回，只登记「下一轮 run loop 重新比对」，走现在整表重载后的同一条路。

`scrollsToSelection`：重新选中时，拿这次选中的标识减去之前已经选中的，有多出来的才滚到第一个。用户点选时标识已经记下，恢复选中时标识没有变，两种都不会滚。

### 菜单

`MenuItemsPresenter` 是菜单的代理，由 token 持有，token 挂在菜单上。

- 填一次：清空菜单，在 `observeRead` 的「读」里调用闭包。状态变化、`menuNeedsUpdate(_:)` 都走这里，后者先取消上一次的订阅。
- 状态变化的重填总在主队列上，晚于选中项的动作。
- App 原来的代理弱引用着，其余消息照 `CollectionViewDelegateProxy` 的办法转发；用 KVO 看 `delegate`，App 换了新代理就把它接过来放到后面。App 的代理自己也实现 `menuNeedsUpdate(_:)` 时，先调用它，再填。

### 能不能点

`EnabledCondition` 挂在项上，存着闭包。`bind(isEnabled:)` 做两件事：

- 在 `observe` 里把结果设给 `isEnabled`，状态一变界面就变。
- 项已经有动作、又没有子菜单时，装上 `TargetActionProxy`，系统来校验时先看条件。还没有动作的，等 `addAction` 装上代理后一样会看。

转问原来的接收者时，暂时把 `action`、`target` 换回原来的；`NSMenuItem` 与 `NSToolbarItem` 都这样做。

## 影响

### 源码兼容性（source compatibility）

纯新增，现有调用点不用改。两点例外情况：

- 把 `tableView.bind(selection:row:itemIdentifier:)` 当函数值引用、不直接调用的，因为多了一个参数要改；下游没有这种用法。
- 开了 `AppKitPlus` trait 的使用方，AppKitPlus-Release 至少要 0.24.0。

校验的修复会改变行为：给已有动作的菜单项或工具栏项加过闭包的 App，它的校验方法现在能认出原来的动作，该停用的会停用。

### 下游影响

- 本仓库：`AppKitNavigation`、它的测试和 macOS 示例。
- 下游 App 改用新接口等 fork 发版后逐个项目做。

### 文档与示例

发版说明要写：列表、菜单的内容跟随模型；菜单项与工具栏项的启用状态；`AppKitPlus` trait 的最低版本提高；校验方法能认出原来的动作。

## 落地步骤

1. **表格的内容** —— `ObservedRead.swift`、`ListContentUpdater.swift`、`NSTableViewItems.swift`、`NSTableView.swift` 与测试
   - 行为：
     - 绑定时立刻显示现有的元素；增、删、移动之后行跟着变。
     - 增删别的行时，选中、正在编辑的文字和没变的单元格都不动。
     - 标识没变、元素变了，只重新配置那一行，单元格还是原来那个。
     - 元素没变时，不应用快照，也不刷新行。
     - 单元格读到的状态变了，不会让 `items` 闭包重跑。
     - `withAppKitAnimation` 里的改动带动画，其余没有；`animatingDifferences: true` 时第一次仍没有。
     - 标识重复时报出来，只留第一个。
     - 委托给出的行高，在那一行内容变化后重新量。
     - 用 `items:` 构造的数据源，单元格闭包收到最新的元素。
     - 单选的行被筛掉，模型保留标识，行回来后再选上；多选的从集合里移走。
     - 不允许空选区的表格，选中的行没了就写回改选的那一行。
     - `scrollsToSelection` 打开时，模型选中的行滚进可见范围，晚些才出现的行也一样；用户点选、更新后恢复选中都不滚。
     - 再绑一次换掉前一个；`unbindItems()` 之后不再跟随；后台线程取消 token 不崩溃；表格与数据源能释放。
2. **集合视图的内容** —— `NSCollectionViewItems.swift` 与测试
   - 行为：
     - 与步骤 1 的增、删、移动、内容变化、动画、重复标识相同。
     - 内容变了的项如果选中着，刷新后仍选中，外观也是选中的；没有选中绑定时也一样。
3. **AppKitPlus 的表格与大纲** —— `AppKitPlusDataSources.swift`、`NSOutlineView.swift`、`Package.swift`、锁定文件与测试
   - 行为：
     - 可拖动排序的数据源与步骤 1 相同；用户拖动排序、模型跟着改之后，不重复应用快照。
     - 大纲的增、删、移动不影响选中、编辑和展开。
     - 用户折叠的组，下一次更新后仍折叠；新的组照快照里标的展开。
     - 闭包给某个组标的展开变了，大纲跟着变。
     - 与 `bind(expandedItems:)` 一起用时以它为准，新的组不用在快照里标。
     - `content` 变了的条目原地刷新，正在编辑的文字留着；折叠着的组里的条目变了也不出错。
4. **菜单的内容** —— `NSMenu.swift`、`NSMenuItem.swift` 的构造器与测试
   - 行为：
     - 绑定时就填好，快捷键马上能用。
     - 状态变了菜单跟着变，打开着也一样；打开前再填一次。
     - 选中一项的同时状态变了，动作照样送达。
     - App 原有的代理收到打开、关闭和高亮；后设的代理也收到，菜单照常更新。
     - 闭包里建的菜单项，按标题、快捷键和动作工作。
     - `unbindItems()` 之后菜单项留着、不再更新，代理还给 App；菜单能释放。
5. **能不能点** —— `EnabledCondition.swift`、`NSMenuItem.swift`、`NSToolbarItem.swift`、`TargetActionProxy.swift` 与测试
   - 行为：
     - 条件变了，项立刻变；自动校验之后仍是这个结果。
     - 只有闭包动作的项，条件为假时停用；先绑条件还是先加动作都一样。
     - 有原来的接收者时，两边都同意才能点。
     - 带子菜单的项停用后仍有子菜单；自定义视图的工具栏项停用时控件也停用；工具栏分组整组停用。
     - App 的校验方法读到的 `action`、`target` 是原来的，在里面改的标题与勾号留着。
     - 取消绑定后，能不能点由原来的接收者决定。
6. **转圈与存取面板** —— `NSProgressIndicator.swift`、`NSSaveOpenPanel.swift` 与测试
   - 行为：
     - 闭包的结果变了，转圈开始或停止；与 `bind(value:)` 一起用时，转不转由它决定。
     - 用户确认后收到选中的路径，早于 `onDismiss`；取消时不调用；与 `urls:` 绑定可以同时用。
7. **示例与文档** —— 两个示例页、DocC 首页、skill
   - 行为：示例能编译；新接口在 DocC 首页能找到，生成时没有新的警告。
8. **整体验证** —— macOS 27 与 26.6 上跑全部 AppKit 测试（默认与 `AppKitPlus` 两种配置）；真实开关菜单、更新列表的小程序在两个系统上各跑一遍

## 实测结果

实现后填写。

## 后续项

- **下游 App 改用新接口**：等 fork 发版后逐个项目做，先列清单。Machina 的各个列表最合适。
- **AppKitPlus 的大纲带动画更新后整个重载**：选中与编辑因此丢失，应在 AppKitPlus 里修；本库的选中绑定会把选中补回来，编辑补不回来。

## 决策日志

| 日期 | 变更 | 说明 |
|------|------|------|
| 2026-12-26 | Created as Draft | 用户要继续给 AppKitNavigation 加功能；计划内的后续项都要等发版，于是重新统计下游还在手写什么，排出四块 |
| 2026-12-26 | 范围 | 用户选择四块放在一份提案里做，没有采用「先单独做列表」 |
| 2026-12-26 | 可选工序 | 用了做小实验，没用独立方案对比、带验收 |
| 2026-12-26 | 列表用差异更新，不用整表重载 | 小实验：整表重载会丢选中、编辑和单元格，差异更新不丢，也不更慢 |
| 2026-12-26 | 0016 的非目标「列表的数据源」不冲突 | 那里否掉的是自己做数据源，这里是把模型接到现成的数据源上 |
| 2026-12-26 | 菜单关着时也跟随状态 | 小实验：系统不会为快捷键来填菜单，关着不更新，快捷键就会用旧内容 |
| 2026-12-26 | 大纲收快照，不收「子节点的 key path」 | 下游的树每层类型不同，用 key path 要先包一层统一的节点 |
| 2026-12-26 | Accepted | 用户批准，开始实现；没用几步同时做、每步交给 subagent |

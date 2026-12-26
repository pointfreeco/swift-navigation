# 代码库体检 2026-12-05

- **分支与提交**: `main` @ `2842089d`（工作树另有未跟踪的 `Scripts/`，不是源码，不影响审查）
- **范围**: 首次体检。改动集取近 30 天（自 `8602608d` 起，91 个源码与测试文件），覆盖整个 AppKitNavigation、AppKit 案例与 AppKit 测试；轮转深审 SwiftNavigation；全仓机械扫描
- **降级**: 没装 `jscpd`、`pmd`、`periphery`，重复与死代码全靠人工判断；项目没有 `.swiftlint.yml`，没跑 swiftlint；`Tests/AppKitNavigationTests` 只看了测试支撑文件；补漏一轮由主线程做（子 agent 预算已满），没找到新问题
- **对照已裁决清单**: 跳过 3 条已写进 DocC 的有意行为（组字期间跳过外部修改、标签页须先于绑定添加、多选集合视图的单选绑定取第一个），以及清单里「暂缓：弹出与 push 的结束检测写了两套」

## 总评

fork 自有的 AppKitNavigation 整体结构清楚：弹出生命周期收进 `BindingPresenter` 一层，控件绑定大多走共用的 `establishBinding`，规则检查式在近 30 天新增的代码上零违规（缩写类规则除外）。严重问题集中在 11 月 9 日加入的 AppKitPlus 栈式导航：把读到的 `delegate` 设回去会无限递归崩溃，路径栈里夹着 `navigationDestination` 推入的页面时 pop 错页。其次是两处绑定写回与文档不符、一处每次弹出调用都留一个 presenter 的泄漏。SwiftNavigation 里确认的问题都在上游代码里，按既有原则不在 fork 修。最该先处理的是第 1、2 条。

## 严重 bug

### 1. 把读到的 `delegate` 设回 `NavigationStackController` 会无限递归崩溃

- **位置**: `Sources/AppKitNavigation/Navigation/NavigationStackController.swift:48-55`（setter），`:247-248`（`PathDelegate.responds(to:)`）
- **判定**: CONFIRMED
- **失败场景**: getter 返回的是内部代理 `pathDelegate`，setter 不排除它。App 按「先存旧 delegate、换上自己的、再还原」的写法执行 `let old = stack.delegate; …; stack.delegate = old` → `pathDelegate.base` 指向它自己 → 之后 `responds(to:)` 和 `didShow` 里的转发无限递归，栈溢出崩溃。
- **能复现吗**: 能，只要开启 AppKitPlus trait 并把读到的 `delegate` 赋回去。
- **新的还是旧的**: 引入于 `535bcaa2`（2026-11-09，feat(appkit): add a path-driven NavigationStackController on top of AppKitPlus），在 `main` 上。
- **值不值得修**: 修。后果是崩溃，修法只是在 setter 里跳过 `newValue === pathDelegate`。
- **以前修过吗**: 没有。同批的 `CollectionViewDelegateProxy` 有对应的守卫（`!== delegateProxy`），这里属于漏掉。
- **同类实例**: 全仓没有别的 delegate 代理 setter。

### 2. 路径栈里夹着 `navigationDestination` 推入的页面时，pop 掉的是错的那页，path 与栈从此对不上

- **位置**: `Sources/AppKitNavigation/Navigation/NavigationStackController.swift:123`、`:134-140`、`:150`
- **判定**: CONFIRMED
- **失败场景**: 差分只看带 `navigationID` 的视图控制器，下标却按「除 root 外每页都有 `navigationID`」来用。经 `navigationDestination(isPresented:)` / `(item:)` 推入的页面没有 `navigationID`。栈为 [root, a（路径）, d（destination）] 时执行 `path.removeLast()` → `popViewController` 弹掉 d 而不是 a；`didShow` 里的修正条件 `oldPath.count > newPath.count` 不成立，不会自愈，结果 path 为空、栈仍是 [root, a]。`popToViewController(viewControllers[first])` 的下标同样会偏。
- **能复现吗**: 能，同一个栈里混用路径与 `navigationDestination` 即可。文档把两者并列介绍，没有禁止混用。
- **新的还是旧的**: 引入于 `535bcaa2`（2026-11-09），从上游 UIKit 版整段移植而来，在 `main` 上。
- **值不值得修**: 修。混用两种导航是自然的用法，后果是导航状态与界面长期不一致。修法：差分与下标都基于整个栈来算，或在映射下标时跳过没有 `navigationID` 的页面。
- **以前修过吗**: 没有。上游 issue 里没搜到相关报告。
- **同类实例**: `Sources/UIKitNavigation/Navigation/NavigationStackController.swift:89` 是同样的写法（上游代码，未复核，按既有原则不在 fork 改）。

### 3. 集合视图多选写回时，暂时不在数据源里的标识符被删掉

- **位置**: `Sources/AppKitNavigation/Bindings/NSCollectionView.swift:149-151`，对照文档 `:13-14`
- **判定**: CONFIRMED
- **失败场景**: 文档承诺「没有 index path 的标识符留在绑定里」，写回却只用当前存在的 index path 重建集合并整体覆盖。模型选中 {A, B}，B 被筛选掉，用户 ⌘ 点 C → 绑定变成 {A, C}，B 的选中永久丢失。
- **能复现吗**: 能，带筛选或分页的集合视图都会走到。
- **新的还是旧的**: 引入于 `659c644c`（2026-11-09，feat(appkit): bind a collection view's selection through a forwarding delegate proxy），在 `main` 上。
- **值不值得修**: 修。代码与自己的文档矛盾，丢的是用户的选择。修法：写回时保留旧值里没有 index path 的标识符，再并上当前选中的。
- **以前修过吗**: 没有，这段从引入起没改过。
- **同类实例**: 大纲的展开状态绑定按单个 insert / remove 增量写回，没有这个问题；表格单选在选中行消失时写 `nil` 是文档写明的行为。

### 4. 表格与大纲的选中绑定：先设选中、后 apply 快照时，行出现了也不补选

- **位置**: `Sources/AppKitNavigation/Bindings/NSTableView.swift:48`（大纲共用这份绑定）
- **判定**: CONFIRMED
- **失败场景**: 先设 `model.selected = X`，之后才 apply 含 X 的 diffable 快照（或 X 所在组还没展开）→ 绑定时 `row(X)` 找不到行，表格不选；diffable data source 不可观察，之后不会再匹配 → 模型是 X，表格一直没有选中。集合视图用 `itemWillDisplay` 补选了，表格与大纲没有对应机制。
- **能复现吗**: 能，数据异步加载、先恢复选中再填数据时就会走到。
- **新的还是旧的**: 引入于 `71de0181`（2026-11-05，feat(appkit): bind a table's or an outline's selected row to an identifier），在 `main` 上。
- **值不值得修**: 建议修，至少要补文档。文档给了「在可观察模型里查行」的变通，但只适用于自定义 `row` 的重载，`dataSource:` 重载没有这条路；「快照会保住选中」一句又容易让人以为快照也能补选。
- **以前修过吗**: 没有。
- **同类实例**: 无其他。

### 5. 每次调用 `sheet` / `modal` / `popover` / `present` 都在宿主上留一个 presenter，取消后也不释放

- **位置**: `Sources/AppKitNavigation/Navigation/BindingPresenter.swift:282-285`
- **判定**: CONFIRMED
- **失败场景**: 每次 `bindPresentation` 都把新的 `BindingPresenter` 追加进宿主的关联数组，全仓没有移除的地方，token 取消只停掉观察。在复用的 cell view 上每次配置都调 `popover(isPresented:)`，或在 `viewWillAppear` 里调 `sheet(...)` → presenter 连同它捕获的 binding、模型与 content 闭包无界累积，直到宿主释放。
- **能复现吗**: 能，重复调用即可。
- **新的还是旧的**: 引入于 `d389a94a`（2026-11-06，feat(appkit): run modals through one presentation lifecycle），在 `main` 上。旧的交换方法实现没有这个数组。
- **值不值得修**: 修。泄漏会留住模型，常见写法就会触发。修法：token 取消且阶段回到 `.idle` 时把 presenter 从数组里移除。
- **以前修过吗**: 没有。
- **同类实例**: `Sources/SwiftNavigation/NSObject+Observe.swift:139` 是同一个模式，见第 6 条。

### 6. `NSObject.observe` 的 token 数组只增不减（上游代码）

- **位置**: `Sources/SwiftNavigation/NSObject+Observe.swift:139`
- **判定**: CONFIRMED
- **失败场景**: 每次 `observe` 都把 token 追加进宿主的关联数组，取消后不移除。AppKitNavigation 的每次 `bind(...)` 都经 `establishBinding` 调 `owner.observe`（`TargetActionProtocol.swift:125`），控件反复重绑时每次多留一个已取消的 token。
- **能复现吗**: 能。每个泄漏的 token 是个小对象（`onCancel` 为空，`apply` 闭包在下一次变化时被丢掉），不会留住视图或模型。
- **新的还是旧的**: 上游代码，引入于 `ef8a5223`（2024-08-01，UIKitNavigation (#167)）。
- **值不值得修**: 建议不在 fork 修：每次只漏一个小对象，且 fork 保持与上游代码一致。
- **以前修过吗**: 没有，上游 issue 里没搜到相关报告。

### 7. `TextState` 插值了 `Image` 等非 `CVarArg` 的值时，比较、哈希或转成字符串就崩溃（上游代码）

- **位置**: `Sources/SwiftNavigation/TextState.swift:718`（另有 `:713`）
- **判定**: CONFIRMED
- **失败场景**: `TextState("Tap \(Image(systemName: "star"))")` 之后做 `==`、`hash` 或 `String(state:)`：没有 formatter 的插值参数被 `as! any CVarArg` 强转 → 崩溃。AppKitNavigation 的 `NSAlert(state:)` 走 `String(state:)`（`NSAlert.swift:15,16,35`），弹这样的 alert 就会崩。
- **能复现吗**: 能。SDK 里有 `appendInterpolation(_ image: Image)`。
- **新的还是旧的**: 上游代码，最早见于 `640d92c9`（2023-10-03）。
- **值不值得修**: 建议不在 fork 修（上游代码）；在 alert 文案里插图片的人不多。要不要向上游报告由你定。
- **以前修过吗**: 没有，上游 issue 里没搜到。

### 8. 全局 `observe { @MainActor in … }` 在非主线程调用时，首次运行跑在调用方的上下文里（上游代码）

- **位置**: `Sources/SwiftNavigation/Observe.swift:77-85`
- **判定**: CONFIRMED
- **失败场景**: 在非隔离的 async 函数或别的 actor 里写 `observe { @MainActor in view.x = … }` → 首次运行同步发生在调用方的执行器上，在主线程以外动界面。
- **能复现吗**: 能。fork 加的注释（`:69-70`）已写明这个缺口。AppKitNavigation 走 `@MainActor` 的 `NSObject.observe`，不受影响。
- **新的还是旧的**: 上游行为；已裁决的只是 Xcode 26.6 上的编译警告，不是这个运行时行为。
- **值不值得修**: 建议不修：已写进注释，fork 的调用路径不受影响。
- **以前修过吗**: fork 在提案 0008 里加了说明，没改行为。

### 9. `UIBinding<AnyHashable>` 写入底层类型不同的值时崩溃（上游代码）

- **位置**: `Sources/SwiftNavigation/UIBinding.swift:678`
- **判定**: CONFIRMED
- **失败场景**: `UIBinding<AnyHashable>(int8Binding).wrappedValue = AnyHashable(1)` → `as! Int8` 失败，崩溃。
- **能复现吗**: 能，但属于误用；仓库里没有调用点。
- **新的还是旧的**: 上游代码，引入于 `ef8a5223`（2024-08-01）。
- **值不值得修**: 建议不修：与 SwiftUI `Binding<AnyHashable>` 的约定一致。
- **以前修过吗**: 没有。

### 待确认

### 10. 在后台线程释放或取消绑定返回的 token 时会 trap

- **位置**: `Sources/SwiftNavigation/Observe.swift:244-249`（`cancel()` 在锁内同步调 `onCancel`）；AppKitNavigation 的 `onCancel` 里直接 `MainActor._assumeIsolated`：`Bindings/NSTableView.swift:68-72`、`NSPopUpButton.swift:241-245`、`NSTextView.swift:50-56`、`NSOutlineView.swift:79-85`、`TargetActionProtocol.swift:155-157`
- **判定**: PLAUSIBLE（后果是崩溃）
- **失败场景**: `ObserveToken` 是 `Sendable`。调用方把绑定返回的 token 存进 actor 或后台对象，控件先释放，token 最后在后台线程释放或被取消 → `onCancel` 在后台执行 `MainActor._assumeIsolated` → trap。
- **能复现吗**: 机制存在；还缺一条测试：在后台 `Task` 里释放控件已释放的 token，看是否 trap。
- **新的还是旧的**: `onCancel` 里的写法随各绑定在 2026-11-05 至 11-09 引入；`cancel()` 的同步调用是上游代码。
- **值不值得修**: 待确认。证实后在 fork 自有的 `onCancel` 里改为「不在主线程就派发到主线程」即可，不用动上游。
- **以前修过吗**: 没有。

### 11. 跨线程读写同一个 `UIBinding` 有数据竞争（上游代码）

- **位置**: `Sources/SwiftNavigation/UIBinding.swift:626-638`（`_UIBindingFromOptional` 的 getter 无锁写 `value`），`:529-531`
- **判定**: PLAUSIBLE（可能读到撕裂值或崩溃）
- **失败场景**: 两个线程同时读 `UIBinding(optionalBinding)!` 的 `wrappedValue` → 并发写同一份存储。
- **值不值得修**: 建议不修：上游代码，AppKitNavigation 全在主线程使用。要证实可在 TSan（Thread Sanitizer，线程竞争检测）下跑并发读。

### 12. `TextState` 依赖 SwiftUI 私有的 `FormatArgument` 布局（上游代码）

- **位置**: `Sources/SwiftNavigation/TextState.swift:713-716`
- **判定**: PLAUSIBLE（布局变化就崩溃）
- **失败场景**: `LocalizedStringKey` 本身是 `@frozen`，前两个字段安全；但 `FormatArgument` 不冻结，`as! (Any, Formatter?)` 与 `children[1]` 依赖它的私有布局，系统改了就崩。代码已经在为两种布局分支。
- **值不值得修**: 建议不修，系统大版本升级后留意即可。

## 规则

规则来源：全局 agent 指令（`CLAUDE.md` / `AGENTS.md`）「编码风格」的「任何缩写都不允许」（`ID`、`info`、`temp` 不算例外）、日志用 FrameworkToolbox 的宏；「语言设置」的代码与注释用英文；提案 0012 的「不交换系统方法」。项目没有自己的 `CLAUDE.md` / `AGENTS.md`。

### 新增违规（近 30 天）

| 规则 | 位置 | 说明 |
|------|------|------|
| 不缩写（`ID`） | `Sources/AppKitNavigation/Navigation/NavigationStackController.swift:438` 等 18 处 | 属性与局部变量 `navigationID`，沿用了上游 UIKit 版的命名，2026-11-09 |
| 不缩写（`ID`） | `Sources/AppKitNavigation/Bindings/TargetActionProtocol.swift:112`、`:154-156` | 局部常量 `actionID`，2026-11-05 |
| 不缩写（`lhs` / `rhs`） | `NavigationStackController.swift:228`、`Internal/KeyPathArgument.swift:18` | `==` 的参数名，2026-11-09 与 11-05 |
| 不缩写（`Info`） | `Examples/CaseStudies/AppKit/AppKit+PresentationGalleryViewController.swift:20`、`:349-362` | 类型 `InfoToolbarDelegate` 与属性 `infoItem`，2026-11-08 |

### 存量计数

首次体检，没有上轮数据。按模块的计数见账本的「规则检查式」一节；fork 自有模块里的存量只有 `TargetActionProxy.swift:89` 的参数名 `obj`（2025-02-04），其余命中都在上游代码与上游案例里。

## 代码异味与层次

### 1. `NSTextField` 仍用 Combine 收通知，其余绑定都用 `NotificationObserver`

- **位置**: `Sources/AppKitNavigation/Bindings/NSTextField.swift:73`、`:83`、`:93`、`:221`、`:238`
- **问题**: 全仓只有这个文件还 `import Combine`，用 `publisher(for:).sink` 加 5 处 `nonisolated(unsafe)` 与 `MainActor._assumeIsolated`。`Internal/NotificationObserver.swift` 正是为「闭包不必 Sendable」写的，另外 6 处都用它。
- **代价**: 两套机制的取消方式不同，以后改一套容易漏另一套。
- **更简单的形状**: 改用 `NotificationObserver`；它的 `object` 参数要改成可选，因为选区通知不带 object 监听。
- **四问**: 证据见上；Combine 写法 2026-11-04 引入，`NotificationObserver` 晚一天才有，属于没回头统一；合并后行为不变；不是刻意保留。

### 2. 「同一属性只留一个绑定」的 token 有四种存法

- **位置**: `Bindings/NSProgressIndicator.swift:46`、`NSOutlineView.swift:104-107`、`NSTextField.swift:316-317` 各开一个关联对象 key；`NSSaveOpenPanel.swift:47-48`、`:92-93` 逐字重写了 `removeBinding(to:)`
- **问题**: `TargetActionProtocol.swift:162-193` 已有通用的 `observationTokens[keyPath]` 与 `removeBinding(to:)`。
- **代价**: 「重绑先取消旧 token」的规则有 4 份写法，改替换语义要逐处同步，漏一处就会同一属性挂两个绑定。
- **更简单的形状**: 都存进 `observationTokens[\Type.property]`，没有合适属性的照 `NSTextField` 选区绑定的做法用一个 fileprivate key path 当键。顺带可以把 4 处相同的收尾（取消 token 再 `invalidate` 通知观察者）抽成一个 helper。
- **四问**: 证据见上；最早 2024-10-11，最近 2026-11-06；合并后行为不变；不是刻意保留。

### 3. `PushActionBox` 与 `DismissActionBox` 复制了一份，还多余地标了 `@unchecked Sendable`

- **位置**: `Sources/AppKitNavigation/Navigation/Push.swift:73`、`Navigation/Dismiss.swift:66`
- **问题**: 两个类、两个 `NSTraitDefinition`、两组 `NSMutableTraits` 访问器只差类型名。两个类都是 final、只有不可变的 Sendable 属性，本可以由编译器检查 `Sendable`。
- **代价**: 再加一种 trait 动作还得复制一份；`@unchecked` 让编译器失去检查。
- **更简单的形状**: 一个泛型 `TraitActionBox<Action: Sendable>: NSObject, Sendable`。
- **四问**: 证据见上；2026-11-09 引入；合并后行为不变；不是刻意保留。

## 重复代码

除上面异味第 1、2 条里「已有共享实现又写了一份」的两处外，没有达到约 20 行门槛的重复。`index == -1` 的 `reportIssue` 文案（4 处）与通知观察者的收尾（4 处）确实重复，但每处不到 20 行，没有单列。

## 死代码

| 位置 | 判定依据 | 引入 | 建议 |
|------|----------|------|------|
| `Sources/AppKitNavigation/Bindings/TargetActionProxy.swift:136` `removeAllBindingActions()` | internal、无 `@objc`，`rg -n removeAllBindingActions .` 只命中定义 | 2025-02-04 | 删 |
| `Sources/AppKitNavigation/Bindings/NSControl.swift:8` 空的 `extension NSControl {}` | 读文件确认 | 2025-10-08 | 删 |
| AppKitNavigation 自有文件里恒为真的版本判断：`Popover.swift:221,433`、`NavigationDestination.swift:27,59,84,112,143`、`NavigationStackController.swift:30,329,336,372`、`NSAlert.swift:41,49`、`NSCollectionView.swift:88,111`、`NSTableView.swift:95` 及其上方说「6.2 及更早清单支持旧系统」的过时注释 | 能编 AppKitNavigation 的两份清单下限都是 macOS 14；6.0 / 6.1 清单的工具链已编不过它（已裁决） | 2024-08 至 2026-11 | 删；提案 0014 已把这件事列为后续项 |
| `Examples/CaseStudies/WiFiFeature/WiFiSettingsFeature/AppKit+WiFiSettingsViewController.swift:427,433` 的 `NSImageView.init(systemSymbolName:variableValue:)`、`NSButton.init(systemSymbolName:)` | `rg -n systemSymbolName Examples` 只命中定义与系统构造器 | 2024-08-18 | 删 |
| `Sources/AppKitNavigation/UITransaction.swift:84-90` 两个没用的 private enum key | `rg` 只命中定义 | 2024-08-27 | 不删：文件与上游共用，删了增加合并冲突 |
| `Sources/AppKitNavigation/AppKitAnimation.swift:56` 恒为真的 `#if swift(>=6)` | 所有清单 tools 版本都不低于 6.0；其后的 `fatalError()` 语法上要保留 | 2024-08-27 | 不删：文件与上游共用 |

## 建议不修（用户确认后登记进已裁决清单）

| 发现 | 理由 | 重新判断的条件 |
|------|------|---------------|
| 严重 bug 6：`NSObject.observe` 的 token 数组只增不减 | 上游代码；每次只漏一个小对象，不留住视图或模型 | 实测内存随重绑明显上涨，或上游修了 |
| 严重 bug 7：`TextState` 插值 `Image` 时崩溃 | 上游代码；在 alert 文案里插图片的人不多 | fork 的用户撞上，或决定向上游报告 |
| 严重 bug 8：全局 `observe` 首次运行在调用方上下文 | 上游行为，fork 已在注释里写明；fork 的调用路径不受影响 | 有调用方在非主线程用全局 `observe` 动界面 |
| 严重 bug 9：`UIBinding<AnyHashable>` 写入错误类型时崩溃 | 误用才会触发，与 SwiftUI 约定一致 | 无 |
| 待确认 11、12：`UIBinding` 跨线程竞争、`TextState` 依赖私有布局 | 上游代码；fork 只在主线程用，布局问题代码已在分支处理 | 系统大版本升级后 `TextState` 出现崩溃时 |
| 死代码：`UITransaction.swift` 两个 key、`AppKitAnimation.swift` 的 `#if swift(>=6)` | 文件与上游共用，删了增加合并冲突 | 不再跟上游合并时 |

## 没过门槛的存疑项

以下三条机制真实，但触发条件不确定、后果只是流程出错，没进上面的清单；写一条测试就能定：

- `Navigation/NavigationDestination.swift:232`：pop 动画期间把 binding 置空，push 的结束等待可能永不结束；若 `content` 返回缓存的同一个视图控制器，下次 push 会被立刻弹掉。
- `Bindings/NSSplitViewItem.swift:34`：动画折叠中先置 `true` 再置 `false`，动画结束时的 KVO 可能把 `true` 写回。
- `Sources/SwiftNavigation/UIBinding.swift:535-540`（上游）：弱引用 root 释放后地址被复用，两个 binding 可能被判为相等，只影响 UIKitNavigation。

## 处理结果

用户决定修第 1 至 5 条，第 6 至 9 条登记进[已裁决清单](../../Internal/ReviewDecisions.md)，不修。5 条修复在 `appkit-audit-fixes` 分支上，各带修复前失败、修复后通过的回归测试：

- 第 1、2 条：`NavigationStackControllerTests` 新增 3 条测试。
- 第 3 条：`CollectionViewSelectionBindingTests` 新增 2 条测试。修的时候发现同类问题的另一种情形：不带动画的 apply 会整表重载、清空选中，此后用户再改选中，屏幕外的已选项也会丢。现在只要有一项显示出来，就把绑定的全部选中补回去。
- 第 4 条：`TableSelectionBindingTests` 新增 3 条测试。绑定的标识符还没有行时，每轮 run loop 查一次，行出现就选中；另有一条测试确认这次等待不会留住表格。
- 第 5 条：`SheetPresentationTests` 新增 3 条测试。顺带修了相邻问题：等待锚点上屏时取消 token，内容以前仍会弹出。

2026-12-17 补做待确认第 10 条：新增的 `OffMainThreadCancellationTests` 在子进程里从后台线程取消 8 种绑定的 token，修复前全部以 `SIGTRAP` 崩溃，判定改为 CONFIRMED。修法是取消时不在主线程就把拆除派发到主线程，`BindingPresenter` 原有的同样写法一并改用共用的 helper。延后拆除可能碰上此间新建的绑定，因此另修两处，各带测试：存取面板只清空自己存入的那个绑定（`PanelBindingTests` 新增 2 条）；集合视图装新代理前先拿掉还没拆的旧代理，否则 App 的 delegate 会挂在一个没人持有的代理后面（`CollectionViewSelectionBindingTests` 新增 1 条）。上游 `UIKitNavigation` 的 `UIControl`、`UITextField` 绑定有同样的写法，按用户决定登记进已裁决清单，不修。

## 下一轮

- 改动集：自 `2842089d` 起的提交，包括上面这批修复。
- 轮转：`Tests/AppKitNavigationTests`（fork 自有，本轮只看了测试支撑文件）、`Sources/UIKitNavigation`、`Sources/SwiftUINavigation`、`Sources/SwiftNavigationMacros`。
- 本轮没覆盖：上游的 UIKit、SwiftUI、宏模块与上游案例，只做了机械扫描。

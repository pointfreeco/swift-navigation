# 0017 - 由状态打开和关闭独立窗口

- **状态**: Implemented
- **作者**: JH
- **创建日期**: 2026-12-26
- **最后更新**: 2026-12-26
- **所属愿景**: 无
- **关联提案**: [0005](0005-appkit-presentation-redesign.md)（弹出 API 的生命周期层，本提案直接复用）；[0015](0015-appkit-window-backed-content-marker.md)（内容协议只当标记，本提案照做）；[0016](0016-appkit-list-and-focus-bindings.md)（本提案是它的后续项，焦点绑定的写法也沿用它）
- **实现分支 / PR**: `appkit-standalone-windows`，已合进 `main`
- **配套文档**: 无（用法写在各方法的文档注释与 DocC 首页）
- **网页版**: 同目录同名的 `.html`

## 摘要

给 AppKitNavigation 补上独立窗口：一个状态对应一个窗口，数组里每一项各开一个窗口，窗口是不是在最前也能绑定。模型里有值窗口就开着，值没了窗口就关，用户关窗时值自动清掉。App 可以删掉自己存窗口控制器、监听关闭通知、按标识查字典的代码。顺带修两个 bug：用 `modal`、`modalSession` 弹出普通窗口，用户关窗后 App 会崩溃；窗口关了或 sheet 收了，里面 popover 的状态还说开着。都是新增，现有调用不用改。

## 动机

2026-12-26 搜了依赖本库的项目，独立窗口全靠手写，模型不知道哪个窗口开着：

| 手写的代码 | 例子 |
|---|---|
| 一项一个窗口：按标识存字典，开过就提到最前，没开过就新建 | XCOrganizer `XcodeActions/CommandLineLogWindowController.swift:128-147`（每个项目一个日志窗口） |
| 同上，另外监听关闭通知，把字典里的那一项删掉 | RuntimeViewer `Main/MainCoordinator.swift:212-230` 与 `NamingWordCloud/NamingWordCloudCoordinator.swift:40-68`（每个镜像一个词云窗口） |
| 用数组存住窗口控制器，关窗时按对象身份移除 | swift-disassembler 的 `PreviewApplicationDelegate.swift:9、49-52` |
| 单个窗口：可选属性存控制器，第一次打开时建，以后再显示 | XCOrganizer `Settings/SettingsWindow.swift:16、69`；LaunchpadAwakener `ApplicationDelegate.swift:36、53`；Machina 的 9 个应用 |

两个后果：

- 菜单项的勾号、按钮标题这类「窗口开着没有」的界面，没有状态可绑，只能各自再监听一遍通知。
- 已经开着时再点「打开」，这些 App 都会把窗口提到最前。只绑定开和关做不到：值没有变，什么都不会发生。

库里最接近的是 `modalSession`，但它会挡住 App 其余窗口的输入，不能当普通窗口用。

另有一个现有的 bug：在 `modal` 或 `modalSession` 的闭包里返回一个新建的 `NSWindow`，用户点关闭按钮后 App 会崩溃。这种窗口的 `isReleasedWhenClosed` 默认是 `true`，关闭时 AppKit 会多释放它一次（见下面第一个小实验）。库的文档没提要关掉它，库自己的测试和示例都关掉了，所以一直没有发现。小实验复现的是不经过库的窗口；经过库的情形由回归测试确认，旧代码上会失败。

## 前期调研

- **现有机制**：
  - `BindingPresenter`（`Sources/AppKitNavigation/Navigation/BindingPresenter.swift:58`）管一次弹出的全过程：强持有内容、换标识时先关旧的再开新的、`onDismiss` 恰好一次、宿主释放时收起内容。各种弹出方式只实现 `PresentationStyle` 的「怎么显示、怎么关」。独立窗口加一种方式即可。
  - `ModalSessionStyle`（`Navigation/Modal.swift:328`）已经在用 `willCloseNotification` 判断窗口关闭，再等它下屏才算结束。
  - `BindingPresenter` 一次只管一个值。它跟随的绑定变成空值后仍挂在宿主上，等下一个值；一项一个窗口时，每项各有一个，关掉的要能离开宿主。
  - `NavigationStackController` 的路径绑定（`Navigation/NavigationStackController.swift:68`）接受 `RandomAccessCollection & RangeReplaceableCollection`，集合类的参数照它写。
  - `NSView.bind(focus:equals:)`（`Bindings/NSView.swift:81`）是本库里「谁有焦点」的写法。
- **AppKit 的事实**（macOS 27.2 SDK 头文件）：
  - `NSWindow.windowController` 是弱引用（`NSWindow.h:576`）。闭包只返回窗口的话，控制器没人持有。
  - 有标题栏的窗口默认 `isRestorable`，但没有 `restorationClass` 就不会被系统重建（`NSWindowRestoration.h:55-61`）。
- **前人怎么做的**：
  - SwiftUI 的 `WindowGroup(for:)` 一个值一个窗口，`openWindow(value:)` 遇到已经开着的就提到最前；`Window` 是全局唯一的窗口。两者都不提供「哪些窗口开着」的绑定。
  - RxAppKit 只有窗口的几个通知事件，没有开关窗口的接口。
- **小实验**（`/tmp/spikes/StandaloneWindow`，一次性程序；macOS 26.6.2 虚拟机与 macOS 27.2.1 上结论相同，只在一处跑过的另外注明）：
  - **小实验：窗口保留默认的 `isReleasedWhenClosed`，关掉会怎样** —— 做法：新建窗口、显示、`close()`、放掉引用；结论：窗口被多释放一次，App 迟早崩溃，窗口交给 `NSWindowController` 管时不会；证据：`WindowProbe release` → `default isReleasedWhenClosed: true`，退出码 139；`WindowProbe releaseController` → 关了再开再关，退出码 0；`Facts` → 自己还持有一份的窗口关掉后已经不在了。
  - **小实验：App 退出时窗口发不发关闭通知** —— 做法：开三个窗口，其中一个最小化，再 `terminate`；结论：先发 `willTerminate`，再给每个窗口各发一次 `willClose`。不区分的话，退出时会把「哪些窗口开着」清空，App 就没法靠模型在下次启动时恢复；证据：`WindowProbe terminate`、`WindowProbe more` 的通知顺序。
  - **小实验：窗口的焦点变化能不能得知** —— 做法：切换窗口、挂 sheet、弹 popover、最小化、切到后台；结论：前台时每次变化都有 `didResignKey` 与 `didBecomeKey`，前一个窗口先收到；切到后台时也发 `didResignKey`。挂上 sheet 后父窗口不再是 key，弹 popover 时仍是。对带 sheet 的窗口调用 `makeKeyAndOrderFront`，键盘交给它的 sheet；对最小化的窗口调用，会把它还原。
  - **小实验：App 不在前台时把窗口提到最前** —— 结论：窗口排到前面，但没有任何通知，`isKeyWindow` 仍是 `false`；等 App 回到前台，它才成为 key 并发通知。
  - **小实验：窗口挂着 sheet 时关掉它** —— 结论：直接 `close()`，sheet 跟着消失，但它的结束回调不会来；先 `endSheet` 再 `close()`，回调照常来。用户点关闭按钮时，挂着 sheet 的窗口不会关。
  - **小实验：App 被隐藏（⌘H）时窗口是什么状态** —— 结论（macOS 26.6.2）：每个窗口的 `isVisible` 都变成 `false`，与关掉的窗口分不出来；这时对一个窗口调用 `makeKeyAndOrderFront`，App 会重新显示但不激活，等 App 回到前台，成为 key 的就是它。不提前调用的话，先成为 key 的是隐藏前的那个窗口。
  - **小实验：方法取名 `window`，会不会和 `NSView.window`、`NSWindowController.window` 冲突** —— 做法：写一批现有代码里常见的写法（`let w = window`、`guard let window`、`\.window`、`for w in NSApp.windows`），只做类型检查；结论：不冲突，Xcode 27.2 与 26.6 都没有报错和警告。

## 提议方案

### 单个窗口

任何 `NSObject`（应用代理、视图控制器、窗口控制器）都能调用 `window(isPresented:)` 或 `window(item:)`，形状与 `sheet`、`modal` 相同：

- 状态有值时，用闭包返回的内容打开窗口并提到最前；变成 `false` 或 `nil` 时关掉。
- 用户关窗，先把状态清掉，窗口下屏之后调用 `onDismiss`。
- 换了标识，先关旧窗口，再开新窗口。
- 宿主释放时关掉窗口。取消返回的 token 只是不再跟随状态，窗口留到用户关闭。
- 闭包返回 `NSWindow` 或 `NSWindowController`，都由库持有到窗口关闭。用控制器时返回控制器本身，不要返回它的 `window`。
- 闭包每次打开都会调用。想保留上次的内容和滚动位置，就每次返回同一个对象。
- 由状态关窗时不问 `windowShouldClose(_:)`；用户点关闭按钮时照常问，窗口不肯关，状态就不变。
- 窗口关闭时，挂在它上面的 sheet、popover 和内容视图控制器弹出的东西一起结束，它们各自的状态也跟着清掉；sheet 上再挂的 sheet 也算。

### 一项一个窗口

`windows(items:)` 绑定一个数组，数组里每一项各有一个窗口：

- 加进一项就开一个窗口，删掉一项就关掉那一个，别的不动；只调换顺序什么都不发生。
- 用户关掉一个窗口，对应的那一项从数组里删掉，再用它的标识调用 `onDismiss`。
- 几项的标识相同，只开一个窗口；关掉它时这几项一起删。
- 值变了、标识没变的，窗口不重建。要跟着值变，就用传绑定的那个重载。

### 窗口的焦点

`NSWindow` 加上与 `NSView` 同名的 `bind(focus:equals:)` 与 `bind(focus:)`：

- 窗口成为接收键盘输入的窗口时，写入对应的值；不再是时，写回 `nil`。挂在它上面的 sheet 接收输入时也算它有焦点。
- 状态变成对应的值时，把窗口提到最前，最小化的会还原。这就是「再次打开就提到最前」：模型里把那一项加进数组（已经在就不加），再把焦点设成它。
- 切到别的 App 时写回 `nil`，切回来再写入。所以从菜单栏图标里再次打开、随后激活 App 时，值一定有变化，窗口会被提到最前。
- 状态已经是对应的值、窗口还没显示的，等它显示时再给它焦点；焦点绑定本身不会打开窗口。
- 绑定时窗口已经有焦点，而状态是 `nil`，就写入对应的值；状态指着别的窗口时不动它。
- App 被隐藏时，开着的窗口仍算开着：把状态设成它，App 会重新显示，回到前台后它有焦点。
- App 不在前台时，窗口先排到前面，等 App 回到前台才真正得到焦点；如果那时用户点的是别的窗口，就写回 `nil`。
- 把状态设成 `nil` 不会移动任何窗口。
- 模型在同一处改动里既打开窗口、又点名谁有焦点时，以点名的为准，不论先后，也不论窗口是一项一个还是各有各的绑定。没有点名时，最后打开的有焦点。点名一个本来就有焦点的窗口，状态没有变，等于没有点名。

### 退出时不清状态

App 退出时系统会逐个关闭窗口。这不是用户在关窗，所以不写回状态，也不调用 `onDismiss`。用户关掉最后一个窗口、App 因此退出的，状态照常清掉，而且在 App 收到「将要退出」之前就清好。窗口正在换内容时退出，状态保持新的那一项。模型把「哪些窗口开着」存下来的 App，下次启动时状态有值，窗口自然重新打开；库不另做窗口恢复。

### 顺带修的两个旧 bug

显示普通窗口之前，把 `isReleasedWhenClosed` 设成 `false`：窗口由库持有，AppKit 不该再释放一次。独立窗口同样处理。以窗口为内容的 `sheet` 没有这个问题（测试确认过），不改。

带 popover 的窗口关闭、或带 popover 的 sheet 收起后，popover 跟着消失，它的状态却一直说还开着。改成随窗口关掉 popover。

### 非目标

- **激活 App**：菜单栏类 App 要先切换激活策略再激活，做法各不相同，由 App 自己在打开窗口时调用 `NSApp.activate()`。
- **窗口的位置、大小与层叠**：`NSWindowController` 和 frame 自动保存已经管着，库不插手。
- **系统的窗口恢复（`NSWindowRestoration`）**：状态在模型里，恢复状态就恢复了窗口，再接一套会两边各开一个。
- **文档窗口**：由 `NSDocument` 管理。
- **`sheet`、`modal` 也接受 `NSWindowController`**：没有用例。

## 改动地图

| 文件 / 类型 | 动作 | 改什么 | 为什么 | 步骤 |
|---|---|---|---|---|
| `Sources/AppKitNavigation/Internal/WindowCloseObserver.swift` · `WindowCloseObserver` | 新增 | 窗口关闭并下屏后调用一次闭包；App 退出时不调用 | `modalSession`、独立窗口与 popover 共用 | 1 |
| `Sources/AppKitNavigation/Navigation/WindowBackedContent.swift` · `NSWindow` | 修改 | 加 `appKitNavigationKeepWhenClosed()`，以普通窗口跑 `modal` 之前调用 | 修崩溃 | 1 |
| `Sources/AppKitNavigation/Navigation/Modal.swift` · `ModalSessionStyle` | 修改 | 显示前同样调用；改用 `WindowCloseObserver`，删掉 `OneTimeObserver` | 修崩溃；共用关窗观察 | 1 |
| `Sources/AppKitNavigation/Navigation/StandaloneWindowContent.swift` · `StandaloneWindowContent` | 新增 | 公开的标记协议，`NSWindow`、`NSWindowController` 遵循；internal 的 `PresentableStandaloneWindowContent` 写怎么显示、怎么关 | 一个泛型参数接受两种内容，又不接受 `NSAlert` | 2 |
| `Sources/AppKitNavigation/Navigation/Window.swift` · `NSObject` | 新增 | `window(…)` 五个重载，`windows(items:…)` 四个重载 | 主功能 | 2、3 |
| 同上 · `StandaloneWindowStyle` | 新增 | 实现 `PresentationStyle` | 复用现有的生命周期 | 2 |
| `Sources/AppKitNavigation/Navigation/Dismiss.swift` · `NSWindowController` | 修改 | 遵循 `DismissActionHost` | 控制器里的内容也能调 `traitCollection.dismiss()` | 2 |
| `Sources/AppKitNavigation/Navigation/WindowCollectionPresenter.swift` · `WindowCollectionPresenter` | 新增 | 跟随集合，每个标识各建一个 `BindingPresenter` | 一项一个窗口 | 3 |
| `Sources/AppKitNavigation/Navigation/BindingPresenter.swift` · `BindingPresenter` | 修改 | 可选的 `onRunningEmpty`：绑定为空且内容已下屏时离开宿主，并告诉创建者；往宿主上加、减弹出者改成 internal 方法 | 关掉的项不能一直挂在宿主上 | 3 |
| 同上 · `PresentationStyle` | 修改 | 可选的 `begin(_:transaction:willEnd:didEnd:)`：内容一定会结束时先告诉弹出者，提前清状态 | 关掉最后一个窗口会让 App 退出，等下屏再清就晚了 | 2 |
| `Sources/AppKitNavigation/Bindings/NSWindow.swift` · `NSWindow` | 新增 | `bind(focus:equals:)`、`bind(focus:)`、`unbindFocus()`，私有的 `WindowFocusObserver` | 焦点与提到最前 | 4 |
| 同上 · `WindowFocusUpdate` | 新增 | 私有，等同一处改动到达所有窗口之后，再统一看谁被点名、谁有焦点 | 状态指定的窗口不被后开的盖过 | 4 |
| `Sources/AppKitNavigation/Internal/NotificationObserver.swift` · `NotificationObserver` | 修改 | 可以不限定发送者 | 要听任何窗口的焦点变化 | 4 |
| `Sources/AppKitNavigation/Navigation/Popover.swift` · `PopoverStyle`、`PopoverContent` | 修改 | 看着 popover 所在的窗口，窗口关闭、或它作为 sheet 收起时关掉 popover | 否则 popover 的状态一直是开着 | 2 |
| `Tests/AppKitNavigationTests/PopoverPresentationTests.swift` | 修改 | 所在窗口关闭、所在 sheet 收起的测试 | `main` 上也有的 bug | 2 |
| `Tests/AppKitNavigationTests/PresentationTestSupport.swift` | 修改 | 加 `whenClosing(_:_:)`、`settle()` | 几个新测试共用 | 2、3、4 |
| `Tests/AppKitNavigationTests/ClosedWindowLifetimeTests.swift` | 新增 | 默认设置的窗口关掉后，还持有它的人手里的窗口仍在 | 覆盖步骤 1、2 | 1、2 |
| `Tests/AppKitNavigationTests/QuittingTests.swift` | 新增 | 在子进程里带着打开的、最小化的窗口退出；关掉最后一个窗口让 App 退出 | 退出只能在单独的进程里测 | 2 |
| `Tests/AppKitNavigationTests/StandaloneWindowTests.swift` | 新增 | 单个窗口的测试 | 覆盖步骤 2 | 2 |
| `Tests/AppKitNavigationTests/WindowCollectionTests.swift` | 新增 | 一项一个窗口的测试 | 覆盖步骤 3 | 3 |
| `Tests/AppKitNavigationTests/WindowFocusTests.swift` | 新增 | 焦点绑定的测试 | 覆盖步骤 4 | 4 |
| `Tests/AppKitNavigationTests/PresentationOverloadTests.swift`、`DismissActionTests.swift`、`OffMainThreadCancellationTests.swift` | 修改 | 新重载的选择、控制器内容的 `dismiss()`、后台线程取消 | 与现有弹出方式同样的保证 | 2、3、4 |
| `Examples/CaseStudies/AppKit/AppKit+WindowsViewController.swift` · `WindowsViewController`、`FruitWindowController` | 新增 | 「Windows」示例页 | 演示三块功能 | 5 |
| `Examples/CaseStudies/AppKit/AppKitCaseStudies.swift`、`Examples/Examples.xcodeproj` | 修改 | 登记新页面 | 出现在侧边栏 | 5 |
| `Sources/AppKitNavigation/Documentation.docc/AppKitNavigation.md` | 修改 | 概述加一句独立窗口；「Presenting content from state」登记 `StandaloneWindowContent` | 新接口要能从首页找到 | 5 |
| `swift-navigation-bindings` skill（iCloud 的 `AgentInstructions/Global/Skills/`） | 修改 | 弹出表加两行、焦点一行、常见错误表加一行 | 写 App 的 agent 靠它选接口 | 5 |

## 架构图

改了什么：

```text
AppKitNavigation
  Navigation/
    BindingPresenter.swift
~     BindingPresenter<Style>          can leave its owner once its item is gone
~     PresentationStyle                can tell early that content is ending
    WindowBackedContent.swift
~     NSWindow                         no longer released by AppKit when closed
    Modal.swift
~     ModalSessionStyle                shares WindowCloseObserver
-     OneTimeObserver
    Popover.swift
~     PopoverStyle                     closes the popover along with its window
+   Window.swift
+     NSObject.window(isPresented:) / window(item:)
+     NSObject.windows(items:)
+     StandaloneWindowStyle : PresentationStyle
+   WindowCollectionPresenter.swift
+     WindowCollectionPresenter        one BindingPresenter per identifier
+   StandaloneWindowContent.swift
+     StandaloneWindowContent          public marker: NSWindow, NSWindowController
+     PresentableStandaloneWindowContent
    Dismiss.swift
~     NSWindowController : DismissActionHost
  Bindings/
+   NSWindow.swift
+     NSWindow.bind(focus:equals:) / bind(focus:) / unbindFocus()
+     WindowFocusObserver
+     WindowFocusUpdate                looks at every window at once
  Internal/
+   WindowCloseObserver.swift          used by ModalSessionStyle, StandaloneWindowStyle, PopoverStyle
```

一项一个窗口，从打开到用户关窗：

```text
model.openLogs.append(id)
  -> WindowCollectionPresenter.update()
       new identifier -> BindingPresenter(owner, item: $openLogs[id])
         -> content(item) -> NSWindowController
         -> StandaloneWindowStyle.begin -> showWindow, WindowCloseObserver

user clicks the close button
  -> NSWindow.willClose
  -> WindowCloseObserver (silent while the app quits)
  -> BindingPresenter.willEnd
       -> $openLogs[id] = nil          the element leaves the array
     ... until the window is off screen
  -> BindingPresenter.didEnd
       -> onDismiss(id)
       -> leaves its owner             nothing is kept for a closed window
```

窗口的焦点：

```text
model.focusedLog = id  --observe-->  requested  --+
didBecomeKey / didResignKey (any window)  --------+
                                                  v
WindowFocusUpdate, once on the main queue behind the re-runs of observe
  1. a requested window that is open  -> makeKeyAndOrderFront
  2. has focus?  isKeyWindow, or one of its sheets is
     changed     -> write id / nil
```

## 界面原型图

只有示例页「Windows」是新界面。

```text
┌─ + WindowsViewController : XiblessViewController<NSView> ─────────────┐
│ One window                                                            │
│ ┌ + FormSection ────────────────────────────────────────────────────┐ │
│ │ + FormRow  Note   [state : PresentationStateView]  [Open] [Close] │ │
│ └───────────────────────────────────────────────────────────────────┘ │
│ A window for each fruit                                               │
│ ┌ + FormSection ────────────────────────────────────────────────────┐ │
│ │ + FormRow  Apple  [state : PresentationStateView]  [Open] [Close] │ │
│ │ + FormRow  Banana [state : PresentationStateView]  [Open] [Close] │ │
│ │ + FormRow  Cherry [state : PresentationStateView]  [Open] [Close] │ │
│ │ + FormRow  Front window         [frontWindowLabel : NSTextField]  │ │
│ └───────────────────────────────────────────────────────────────────┘ │
└───────────────────────────────────────────────────────────────────────┘
┌─ + FruitWindowController : NSWindowController ─┐
│ Apple                                          │
│   message (makeMessageView)                    │
│   [Open the next fruit]  [Close all]           │
└────────────────────────────────────────────────┘
```

```text
+ WindowsViewController : XiblessViewController<NSView>
+   FormSection "One window"
+     FormRow "Note"
+       PresentationStateView          value: model.isNoteOpen
+       NSButton "Open"                sets model.isNoteOpen = true
+       NSButton "Close"               sets model.isNoteOpen = false
+   FormSection "A window for each fruit"
+     FormRow (one per Fruit)
+       PresentationStateView          value: model.openFruits.contains(fruit)
+       NSButton "Open"                action: model.open(fruit)
+       NSButton "Close"               removes the fruit from model.openFruits
+     FormRow "Front window"
+       frontWindowLabel : NSTextField value: model.frontFruit
+ FruitWindowController : NSWindowController
+   NSTextField "message"              from makeMessageView
+   NSButton "Open the next fruit"     action: model.open(fruit.next)
+   NSButton "Close all"               empties model.openFruits
```

## 详细设计

### 公开接口

```swift
/// A window of its own: `NSWindow` and `NSWindowController` conform.
@MainActor
public protocol StandaloneWindowContent: AnyObject {}

@MainActor
extension NSObject {
  @discardableResult
  public func window<Content: StandaloneWindowContent>(
    isPresented: UIBinding<Bool>,
    onDismiss: (() -> Void)? = nil,
    content: @escaping () -> Content
  ) -> ObserveToken

  @discardableResult
  public func window<Item: Identifiable, Content: StandaloneWindowContent>(
    item: UIBinding<Item?>,
    onDismiss: (() -> Void)? = nil,
    content: @escaping (Item) -> Content
  ) -> ObserveToken

  @_disfavoredOverload
  @discardableResult
  public func window<Item: Identifiable, Content: StandaloneWindowContent>(
    item: UIBinding<Item?>,
    onDismiss: (() -> Void)? = nil,
    content: @escaping (UIBinding<Item>) -> Content
  ) -> ObserveToken

  // The same two again with `id: KeyPath<Item, Identifier>` after `item:`.

  @discardableResult
  public func windows<
    Data: RandomAccessCollection & RangeReplaceableCollection,
    Content: StandaloneWindowContent
  >(
    items: UIBinding<Data>,
    onDismiss: ((Data.Element.ID) -> Void)? = nil,
    content: @escaping (Data.Element) -> Content
  ) -> ObserveToken where Data.Element: Identifiable

  @discardableResult
  public func windows<
    Data: RandomAccessCollection & RangeReplaceableCollection,
    Identifier: Hashable,
    Content: StandaloneWindowContent
  >(
    items: UIBinding<Data>,
    id: KeyPath<Data.Element, Identifier>,
    onDismiss: ((Identifier) -> Void)? = nil,
    content: @escaping (Data.Element) -> Content
  ) -> ObserveToken

  // Each of the two again, disfavored, with `content: (UIBinding<Data.Element>) -> Content`.
}

extension NSWindow {
  @discardableResult
  public func bind<Value: Hashable>(
    focus: UIBinding<Value?>, equals value: Value
  ) -> ObserveToken

  @discardableResult
  public func bind(focus condition: UIBinding<Bool>) -> ObserveToken

  public func unbindFocus()
}
```

调用处，以 XCOrganizer 的日志窗口为例：

```swift
// Model
var openLogs: [IndexedEntity.ID] = []
var focusedLog: IndexedEntity.ID?

func showLog(for entityID: IndexedEntity.ID) {
  if !openLogs.contains(entityID) {
    openLogs.append(entityID)
  }
  focusedLog = entityID
}

// App delegate
windows(items: $model.openLogs, id: \.self) { [unowned self] entityID in
  let windowController = CommandLineLogWindowController(log: model.log(for: entityID))
  windowController.window?.bind(focus: $model.focusedLog, equals: entityID)
  return windowController
}
```

### 关窗与退出

`WindowCloseObserver` 同时听两个通知：

- `NSWindow.willCloseNotification`（只听这个窗口）：先调用 `willClose`，再用 `RunLoopWait.until` 等窗口下屏，然后调用 `didClose`。最小化的窗口本来就不在屏上，也要等 `close()` 返回之后：在通知里就换内容，同一个窗口刚显示又会被 AppKit 收走。
- `NSApplication.willTerminateNotification`：窗口还没开始关的，停止观察，什么都不调用，它先于各窗口的关闭通知到达；窗口已经被用户关掉、还在等下屏的，立刻调用 `didClose`。`applicationShouldTerminate(_:)` 拒绝退出时，它不会发出，窗口照常跟随状态。

用户关窗时，状态在 `willClose` 里就清掉，`onDismiss` 等到 `didClose`。App 设成「关掉最后一个窗口就退出」时，退出可能赶在下一次等待之前，而 App 多半在 `applicationWillTerminate(_:)` 里保存模型，那时状态必须已经是对的。

窗口关闭时一起结束的东西：

- 它的 sheet，连同 sheet 上的 sheet。由视图控制器弹出的 sheet 要让弹出者 `dismiss`，直接 `endSheet` 会让视图控制器一直算作已弹出。
- 窗口里各个视图控制器弹出的 popover 等。从视图树上找视图控制器（视图的 `nextResponder`），窗口没有设 `contentViewController` 也找得到。用自定义动画就地显示在 sheet 里的也算。
- 用 `popover(isPresented:)` 弹出的 popover 自己看着所在的窗口，不靠窗口来关。

### 集合里的一项

`WindowCollectionPresenter` 只看标识。发现没见过的标识，就在宿主上建一个 `BindingPresenter`，绑定指向集合里的这一项：

```swift
extension RangeReplaceableCollection {
  /// The first element with the given identifier; setting `nil` removes every element with it.
  subscript<Identifier: Hashable>(
    elementWith identifier: Identifier, at keyPath: KeyPath<Element, Identifier>
  ) -> Element? { get set }
}
```

- 那一项不在了，绑定的值变成 `nil`，`BindingPresenter` 照常关窗。窗口下屏时绑定还是空的，它就离开宿主，`WindowCollectionPresenter` 忘掉这个标识；下屏之前那一项又加回来了，就接着开新窗口。
- 取消返回的 token：停止看标识，并取消每一项的 token。窗口留到用户关闭，关闭时仍从数组里删掉那一项。
- 宿主释放：各 `BindingPresenter` 都挂在宿主上，随它释放，逐个关窗。

### 窗口有没有焦点

- 判定：`isKeyWindow`，或者 `sheets` 里有一个有焦点。popover 出现时窗口仍是 key，不用另外处理。
- **不当场写，统一看一次**：任何窗口发出 `didBecomeKey`、`didResignKey`，或者状态点了某个窗口的名，都只登记。`WindowFocusUpdate` 在主队列上排一次，排在已经入队的 `observe` 重跑后面，然后先把被点名、已经打开的窗口提到最前，再逐个判定谁有焦点，变了才写。这样：
  - 每个窗口一打开就成为 key，但一处改动里开的几个窗口，最后只看结果，点名的不会被后开的盖过；
  - sheet 出现和收起的一瞬间，父窗口短暂失去焦点又拿回来，状态不会闪一下 `nil`；
  - 窗口得到焦点之后、写回之前，模型又点名了别的窗口，以模型的为准，这一次先不写。
- 绑定自己写进状态的值也会让 `observe` 重跑。看上次报告的结果来分辨：已经报告过有焦点的，不当成点名，否则用户刚切到别的窗口又会被拉回来。
- 被点名的窗口在屏上、已最小化，或者 App 隐藏前是开着的，才提到最前；否则用 `RunLoopWait.until` 等它显示，状态变走就取消。
- App 不在前台时提到最前，不会成为 key。记下「在等 App 回到前台」；之后如果是别的窗口成为 key，把状态写回 `nil`。
- 窗口关闭时当场写回 `nil`，因为等到统一看的时候窗口可能已经释放。App 退出时停止观察，不写回。

## 影响

### 源码兼容性（source compatibility）

纯新增，现有调用点不用改。`window`、`windows` 与系统的同名属性不冲突（见小实验）。

### 下游影响

- 本仓库：`AppKitNavigation`、它的测试和 macOS 示例。
- 下游 App 自动得到崩溃修复；改用新接口等 fork 发版后逐个项目做。

### 文档与示例

发版说明要写：新增独立窗口与窗口焦点的绑定；修复 `modal`、`modalSession` 里普通窗口关闭后的崩溃；修复窗口关闭或 sheet 收起后，里面 popover 的状态没有清掉。

## 落地步骤

1. **修 `modal` 与 `modalSession`，抽出关窗观察** —— `WindowCloseObserver`、`WindowBackedContent.swift`、`Modal.swift` 与测试
   - 行为：
     - 用默认设置新建的窗口，经 `modal` 或 `modalSession` 弹出、由用户关掉后，不会被多释放。
     - 现有的 modal 与 sheet 测试照常通过。
2. **单个窗口** —— `StandaloneWindowContent`、`window(…)` 五个重载、`StandaloneWindowStyle`、`Dismiss.swift`、`Popover.swift` 与测试
   - 行为：
     - 状态变成 `true` 时窗口出现，变成 `false` 时窗口关闭，`onDismiss` 调用一次。
     - 用户关窗时状态先清掉，窗口下屏后才调用 `onDismiss`。
     - 窗口的代理不让关时，窗口留着，状态不变。
     - 最小化的窗口不算关闭；最小化时由状态关掉，状态与 `onDismiss` 照常。
     - 返回控制器时，控制器一直活到窗口关闭，之后释放。
     - 每次返回同一个窗口，关掉后能再打开。
     - 换标识时先关旧窗口，下屏后才开新窗口。
     - 宿主释放时窗口关闭。
     - 取消 token 后窗口留着，用户关闭时仍清状态。
     - 同一个窗口最小化后换标识，会为新的一项重新显示。
     - 由状态关窗时，挂着的 sheet、sheet 上的 sheet 和 popover、视图控制器弹出的 sheet，状态都清掉；窗口不认识那个视图控制器也一样。
     - 窗口关闭时，里面的 popover 和视图控制器弹出的 popover，状态都清掉，不论谁关的窗口。
     - App 退出时不清状态、不调用 `onDismiss`，最小化的窗口也一样。
     - 用户关掉最后一个窗口、App 因此退出时，`applicationWillTerminate(_:)` 里看到的状态已经清掉。
     - 换标识、旧窗口刚关掉时 App 退出，状态仍是新的那一项。
     - 打开 `AppKitPlus` trait 时，窗口与控制器的内容都能用 `traitCollection.dismiss()` 关窗。
3. **一项一个窗口** —— `WindowCollectionPresenter`、`BindingPresenter`、`windows(items:…)` 四个重载与测试
   - 行为：
     - 数组里原有的和后加的每一项各开一个窗口。
     - 删掉一项只关它的窗口，其余窗口不动、不重建。
     - 用户关掉一个窗口，那一项从数组里消失，`onDismiss` 收到它的标识。
     - 调换顺序、改了值但标识没变，窗口不动。
     - 标识重复的项只开一个窗口，关掉时一起删。
     - 窗口正在关时那一项又加回来，关完再开。
     - 关掉的项不在宿主上留下任何东西。
     - 宿主释放时全部关闭；取消 token 后各窗口留着，用户关闭时仍删掉那一项。
     - 后台线程取消 token 不崩溃。
4. **窗口的焦点** —— `NSWindow.swift` 与测试
   - 行为：
     - 窗口成为 key 时写入值，不再是时写回 `nil`。
     - 从一个绑定的窗口切到另一个，状态留下新窗口的值。
     - 状态变成某个窗口的值，那个窗口提到最前；最小化的会还原。
     - 挂在窗口上的 sheet 接过键盘、交还键盘时，状态不变，中间也不闪。
     - 状态已是自己的值而窗口还没显示，显示时得到焦点。
     - 几个窗口一起打开时，得到焦点的是状态指定的那个，窗口各有各的绑定也一样。
     - 同一处改动里打开一个窗口、点名另一个已经开着的，得到焦点的是被点名的，不论先后。
     - 用户切换窗口之后，绑定自己写回的值不会把窗口拉回来。
     - App 不在前台时提到最前，回到前台后别的窗口成为 key，状态写回 `nil`。
     - App 被隐藏时设状态，回到前台后那个窗口有焦点；没打开过的窗口不会因此出现。
     - 绑定时窗口已有焦点，状态写入它的值；状态指着别的窗口时不动。
     - 状态设成 `nil`，窗口不动。
     - 再绑一次换掉前一个；取消绑定后不再写回。
     - App 退出时不写回。
5. **示例与文档** —— 「Windows」示例页、DocC 首页、skill
   - 行为：示例能编译；新接口在 DocC 首页能找到，生成时没有新的警告。
6. **整体验证** —— macOS 27 与 26.6 上跑全部 AppKit 测试（默认与 `AppKitPlus` 两种配置）；一个真实开关窗口、切换前后台的小 App 在两个系统上各跑几次
   - 行为：测试窗口拿不到真正的键盘焦点，焦点测试靠模拟的通知；真实的焦点变化由这个小 App 覆盖。

步骤 4 与步骤 2、3 不共用文件，可以同时做。

## 实测结果

| 检查 | 结果 |
|---|---|
| macOS 27.2.1 上的全部 AppKit 测试 | 默认 trait：Swift Testing 155 条、XCTest 161 条；`AppKitPlus` trait：160 条、184 条。除下面说的一条测试写法的问题外全部通过，另有 2 条合入前就有的已知问题 |
| macOS 26.6.2 虚拟机 | 默认 trait：Swift Testing 155 条、XCTest 161 条全部通过；`AppKitPlus` trait 下与弹出、窗口有关的 80 条全部通过 |
| 真实窗口的检查：切换、挂 sheet、最小化、隐藏 App、切到别的 App、关闭 | 两个系统都正确 |
| CaseStudies 的 macOS 版 | 编译通过 |
| 生成 DocC | 新接口没有警告 |

- 「控制器在窗口关闭后释放」这条测试在 macOS 27 上没过，原因在测试的写法：27 上显示窗口时，AppKit 会把控制器放进当前的自动释放池，测试方法里当场打开的窗口，要等方法返回才放掉。只用 AppKit、不经过库也一样；从 run loop 里打开，或放在自己的池里，关窗后立即释放。测试改成放在自己的池里。
- 两个旧 bug 的回归测试在旧代码上都失败过。

没做的验证：

- 示例页面没有人工点过：交互式操作要用户另外提出。
- macOS 14、15 没有跑过。

## 后续项

- **下游 App 改用新接口**：等 fork 发版后逐个项目做，先列清单。XCOrganizer 的日志窗口与 RuntimeViewer 的词云窗口最合适。

## 决策日志

| 日期 | 变更 | 说明 |
|------|------|------|
| 2026-12-26 | Created as Draft | 上一批控件绑定留下的后续项：下游的独立窗口全靠手写持有与关闭，模型不知道窗口开没开 |
| 2026-12-26 | 可选工序：用了做小实验，没用独立方案对比、带验收 | 用户选定。新接口沿用现有的弹出写法和生命周期，设计分歧不大 |
| 2026-12-26 | 单个窗口、一项一个窗口、窗口焦点三块一起做 | 用户选定。缺了任何一块，XCOrganizer 与 RuntimeViewer 的手写代码都删不掉 |
| 2026-12-26 | 「提到最前」做成焦点绑定，不给打开的方法加参数 | 状态没变时绑定不会触发，加参数也没用；焦点单独绑定，还能让模型知道用户正在看哪个窗口 |
| 2026-12-26 | 沿用 `focus` 这个名字，不叫 `keyWindow` | 与 `NSView.bind(focus:)` 是同一个概念；而且 sheet 接收键盘时也算，和 `isKeyWindow` 不完全一样 |
| 2026-12-26 | 内容用新的标记协议，不复用 `WindowBackedContent` | 复用就得接受 `NSAlert`，而警告框当独立窗口显示时按钮不起作用；写成两套重载则有 18 个 |
| 2026-12-26 | 退出时不清状态，也不接 `NSWindowRestoration` | 小实验发现退出会逐个关窗；状态留得住，App 存下模型就能恢复窗口 |
| 2026-12-26 | Accepted | 用户批准，开始实现。可选工序：各步按顺序在当前会话里做，不同时做、不交给 subagent |
| 2026-12-26 | 焦点变化不当场写，等同一处改动到达所有窗口后统一看一次 | 否了「只在 `windows(items:)` 打开几个窗口时合并」：分开绑定的窗口、点名已经开着的窗口，照样会被后开的盖过 |
| 2026-12-26 | 窗口关闭时，里面弹出的 sheet、popover 一起结束 | AppKit 只让它们下屏，不通知弹出者，状态会一直说还开着；popover 的问题 `main` 上就有，一并修 |
| 2026-12-26 | 实现完成，待用户看过后收尾 | 用法写在各方法的文档注释与 DocC 首页，不另写使用指南与实现说明；没有新术语 |
| 2026-12-26 | Implemented | 用户看过后验收，合进 `main` 并推送，取号 0017 |

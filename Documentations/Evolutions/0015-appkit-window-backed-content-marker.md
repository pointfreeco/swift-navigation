# 0015 - 去掉 `WindowBackedContent` 的全部要求

- **状态**: Implemented
- **作者**: JH
- **创建日期**: 2026-11-27
- **最后更新**: 2026-11-27
- **所属愿景**: 无
- **关联提案**: [0005](0005-appkit-presentation-redesign.md)（设计了这个协议和它的三个要求）、[0006](0006-appkit-window-backed-content.md)（把它从 `ModalContent` 改名为现在的名字）
- **实现分支 / PR**: `appkit-window-backed-content-marker`，已合进 `main`
- **配套文档**: 无——见决策日志
- **网页版**: 同目录同名的 `.html`

## 摘要

公开协议 `WindowBackedContent` 去掉三个带下划线的要求（`_appKitNavigationWindow`、`_appKitNavigationBeginSheet(attachedTo:completionHandler:)`、`_appKitNavigationRunModal()`），变成一个没有任何要求的标记协议，`NSWindow`（连同所有面板）与 `NSAlert` 照旧遵循。怎么把内容挂成 sheet、怎么跑模态循环，挪进模块内部的协议 `PresentableWindowBackedContent`，只有 `NSWindow` 与 `NSAlert` 在库内遵循它；两个弹出方式在开始弹出时把内容转换成它。库外的类型就算遵循了 `WindowBackedContent`，弹出时也只会报告一条 issue、当作内容立即结束（binding 复位，`onDismiss` 调用一次），不会显示任何东西。调用 `sheet(...)` 与 `modal(...)` 的代码不受影响。

## 动机

这个协议必须是 `public`：`NSWindow.sheet(...)` 的 5 个重载和 `NSObject.modal(...)` 的 5 个重载都用 `Content: WindowBackedContent` 作泛型约束（`Sources/AppKitNavigation/Navigation/Sheet.swift:26`、`Modal.swift:24` 等），Swift 要求公开签名里的约束至少同样公开。但它的三个要求只是库的实现细节，却跟着协议一起公开了：

- 它们以 `public` 成员的身份挂在每一个 `NSWindow`、`NSAlert` 上，出现在模块的公开接口里。`@_documentation(visibility: private)` 只让 DocC 不生成它们的页面，App 照样能写 `window._appKitNavigationRunModal()`，绕开库对弹出生命周期的管理。
- 库外的类型实现这三个要求就能遵循协议，于是它们事实上成了一份要长期维护的契约，尽管文档注释写着「不支持」。0005 否掉「把它开放成扩展点」时，理由正是不想多一份契约。

去掉要求以后，公开面只剩协议名本身，库内怎么改弹出逻辑都不再牵动公开接口。

## 前期调研

- **协议怎么用**：只有两个私有的弹出方式读它的要求——`SheetStyle`（`Sheet.swift:157`，`begin` 取窗口并挂 sheet，`end` 取窗口并 `endSheet`）和 `ModalLoopStyle`（`Modal.swift:280`，`begin` 取窗口并跑模态循环，`end` 取窗口并停循环）。`modalSession(...)` 只收 `NSWindow`，不经过这个协议。
- **为什么不能不公开**：公开方法的泛型约束用了 internal 协议，编译器报 `method cannot be declared public because its generic parameter uses an internal type`；`@_spi` 的协议同样不能出现在不带 SPI 的公开签名里，`package` 只对同一个包可见，外部 App 都调不到这些方法。
- **库里已有同样的手法**：`BindingPresenter.swift:182` 用 `presentation.content as? any DismissActionHost` 在运行时判断内容能不能装上 dismiss 动作，`DismissActionHost` 是内部协议。
- **误用怎么报**：本库对调用方的误用一律 `reportIssue` 后照常往下走、不崩溃，例如 `Navigation/Dismiss.swift:49`、`Navigation/Push.swift:53`、`Navigation/NavigationStackController.swift` 的几处。`SheetStyle.begin` 在父窗口已被释放时直接调用 `didEnd()`（`Sheet.swift:172-175`），通用层（`BindingPresenter.show`，`BindingPresenter.swift:150-178`）把这种「刚开始就结束」当作用户关掉：复位 binding、调用一次 `onDismiss`。不支持的内容可以走同一条路。
- **下游**：搜过 `/Volumes/Repositories/Private` 下除本库以外的全部 Swift 源码，没有代码遵循 `WindowBackedContent`、也没有调用 `_appKitNavigation…`（唯一的命中是 OpenUXKit 示例里名字恰好含 `ModalContent` 的 `ModalContentViewController`，与本库无关）。
- **Apple 的先例**：SwiftUI 的 `View._makeView`、`ShapeStyle._apply` 这类「公开但带下划线」的要求，正是现在的做法。这次有意偏离它：目标是公开面上一个要求都不留。
- **Swift 没有「只能用、不能遵循」的协议**：公开协议总能被库外类型遵循，所以只能把「遵循了也用不了」的后果从编译期挪到运行期。

## 提议方案

- `public protocol WindowBackedContent: AnyObject {}`：保留 `@MainActor` 与 `AnyObject`，去掉全部要求；`NSWindow`、`NSAlert` 用空扩展遵循。文档注释改成「没有要求；只有这几种类型能弹出，遵循别的类型会报告 issue、什么也不显示」。
- 新增 internal 的 `PresentableWindowBackedContent: WindowBackedContent`，三个要求原样搬进来，去掉下划线；名字保留 `appKitNavigation` 前缀，避免与 AppKit 自己的 `NSSavePanel.runModal()`、`NSAlert.window`、`NSAlert.beginSheetModal(for:completionHandler:)` 撞名。`NSWindow` 与 `NSAlert` 在库内遵循它，实现代码不变。
- `WindowBackedContent` 上加一个 internal 的 `presentableContent()`：能转换成 `PresentableWindowBackedContent` 就返回它，否则 `reportIssue` 并返回 `nil`。
- `SheetStyle.begin` 与 `ModalLoopStyle.begin` 先取 `presentableContent()`，取不到就直接 `didEnd()`；两个 `end` 转换失败直接返回（这样的内容在 `begin` 里已经结束了）。

### 非目标

- 不改任何公开方法的签名，也不改 `modalSession(...)`。
- 不把协议开放成扩展点，不支持库外类型弹出。
- 不为删掉的三个下划线成员保留废弃期。

## 改动地图

| 文件 / 类型 | 动作 | 改什么 | 为什么 | 步骤 |
|---|---|---|---|---|
| `Sources/AppKitNavigation/Navigation/WindowBackedContent.swift` · `WindowBackedContent` | 修改 | 去掉三个要求，变成空协议；改写文档注释 | 公开面不再暴露实现细节 | 1 |
| 同上 · `PresentableWindowBackedContent` | 新增 | internal 协议，承载三个去掉下划线的要求 | 弹出逻辑仍按类型分派，但只在库内可见 | 1 |
| 同上 · `WindowBackedContent.presentableContent()` | 新增 | 转换成内部协议，失败时 `reportIssue` 并返回 `nil` | 一处集中处理库外遵循的类型 | 1 |
| 同上 · `NSWindow`、`NSAlert` 的扩展 | 修改 | 对 `WindowBackedContent` 的遵循改成空扩展；实现挪到对 `PresentableWindowBackedContent` 的遵循里，从 `public` 降为 internal | 同上 | 1 |
| `Sources/AppKitNavigation/Navigation/Sheet.swift` · `SheetStyle` | 修改 | `begin` 经 `presentableContent()` 取内容，取不到就 `didEnd()`；`end` 转换失败直接返回 | 不再读公开要求 | 1 |
| `Sources/AppKitNavigation/Navigation/Modal.swift` · `ModalLoopStyle` | 修改 | 同上 | 同上 | 1 |
| `Tests/AppKitNavigationTests/PresentationTestSupport.swift` | 修改 | 新增库外遵循的 `UnsupportedWindowBackedContent` 与 `expectUnsupportedContentIssue(_:)`；补 `import AppKitNavigation` | 两个弹出方式的测试共用 | 2 |
| `Tests/AppKitNavigationTests/SheetPresentationTests.swift` | 修改 | 新增「不支持的内容」测试 | 覆盖 sheet 的新分支 | 2 |
| `Tests/AppKitNavigationTests/ModalPresentationTests.swift` | 修改 | 新增「不支持的内容」测试 | 覆盖 modal 的新分支 | 2 |
| `Documentations/Evolutions/0005-appkit-presentation-redesign.md` | 修改 | 决策日志加一行指向本提案 | 0005 设计了那三个要求 | 3 |
| `Documentations/Evolutions/README.md`、`Documentations/README.md` | 修改 | 登记本提案 | 索引 | 3 |

## 架构图

改了什么：

```text
 public protocol WindowBackedContent: AnyObject
-  var _appKitNavigationWindow: NSWindow
-  func _appKitNavigationBeginSheet(attachedTo:completionHandler:)
-  func _appKitNavigationRunModal()

+internal protocol PresentableWindowBackedContent: WindowBackedContent
+  var appKitNavigationWindow: NSWindow
+  func appKitNavigationBeginSheet(attachedTo:completionHandler:)
+  func appKitNavigationRunModal()

 NSWindow (and every panel)
   : WindowBackedContent                 // public, empty
+  : PresentableWindowBackedContent      // internal, the old implementation
 NSAlert
   : WindowBackedContent                 // public, empty
+  : PresentableWindowBackedContent      // internal, the old implementation
```

弹出时的流程：

```text
NSWindow.sheet(isPresented:) / NSObject.modal(isPresented:)
└─ BindingPresenter.show
   └─ SheetStyle.begin / ModalLoopStyle.begin
+     ├─ content.presentableContent()
+     │  ├─ NSWindow / NSAlert → any PresentableWindowBackedContent
+     │  └─ any other type → reportIssue(...) → nil → didEnd()
+     │                       (binding reset, onDismiss once, nothing shown)
      └─ appKitNavigationBeginSheet(...) / appKitNavigationRunModal()
```

## 详细设计

```swift
@MainActor
public protocol WindowBackedContent: AnyObject {}

extension NSWindow: WindowBackedContent {}
extension NSAlert: WindowBackedContent {}

@MainActor
protocol PresentableWindowBackedContent: WindowBackedContent {
  var appKitNavigationWindow: NSWindow { get }
  func appKitNavigationBeginSheet(
    attachedTo parentWindow: NSWindow,
    completionHandler: @escaping @MainActor () -> Void
  )
  func appKitNavigationRunModal()
}

extension WindowBackedContent {
  func presentableContent() -> (any PresentableWindowBackedContent)? {
    if let presentableContent = self as? any PresentableWindowBackedContent {
      return presentableContent
    }
    reportIssue("Content of type '\(Self.self)' could not be shown. …")
    return nil
  }
}
```

`SheetStyle.begin`：

```swift
guard let parentWindow, let presentableContent = content.presentableContent() else {
  didEnd()
  return
}
```

`ModalLoopStyle.begin` 同理，在进入 `ModalStack.startLoop` 之前取内容；原来闭包里用 `nonisolated(unsafe)` 捕获 `content`，现在改为捕获 `presentableContent`。

issue 的文字：

```text
Content of type '<Type>' could not be shown.

Only 'NSWindow', its subclasses such as the save and open panels, and 'NSAlert' can be attached as a sheet or run as a modal. Conforming other types to 'WindowBackedContent' is not supported.
```

`NSWindow` 的子类（App 自己的窗口子类、`NSSavePanel`、`NSOpenPanel`）继承 `NSWindow` 的遵循，转换照样成功。

## 替代方案考量

- **保留带下划线的要求（现状）**：与 SwiftUI 的做法一致，也有编译期检查；但三个成员仍然公开挂在每个窗口和 alert 上，库外类型也能照着实现。用户要求公开面上不留任何要求，否。
- **每种内容各一套重载、去掉协议**：`sheet` 与 `modal` 的重载从 10 个变成 20 个。0005 为了砍掉这种重复才引入协议，否。
- **在两个 style 里直接 `switch` 到 `NSWindow` / `NSAlert`**：取窗口、挂 sheet、跑模态三处各写一个 `switch`，每加一种内容要改三处；内部协议只需一次转换，加类型只加一个遵循，否。
- **转换失败时 `preconditionFailure`**：Apple 的规则是程序员的错误用 precondition；但本库对误用统一 `reportIssue` 后继续运行（Dismiss、Push、NavigationStackController），照项目惯例，否。
- **把协议改成 `@_spi` 或 `package`**：公开方法签名里用不了，编译不过，否。

## 影响

### 源码兼容性（source compatibility）

调用 `sheet(...)`、`modal(...)` 的代码不受影响，返回 `NSWindow`、`NSAlert` 或面板的闭包照旧编译、照旧弹出。

破坏的只有两种写法，都是文档早已写明不支持的：

- **直接调用三个下划线成员**，例如 `window._appKitNavigationRunModal()`：改后编译不过。改法是改用 `modal(isPresented:)` 或 AppKit 自己的 `NSApplication.runModal(for:)`。
- **在库外让自己的类型遵循 `WindowBackedContent`**：改前要实现三个要求，能弹出；改后编译得过，但弹出时报告 issue、什么也不显示。改法是返回一个 `NSWindow` 或 `NSAlert`。

下游没有这两种代码（见「前期调研」）。删掉的成员本来就带下划线、不在文档里，不提供 `@available(*, deprecated)` 过渡。

### ABI 兼容性（条件项）

不适用 —— 本库以 SPM 源码分发，使用方每次重新编译。

### 下游影响

本仓库只有 `AppKitNavigation` 及其测试受影响。下游仓库里没有遵循这个协议、也没有调用那三个成员的代码。

### 文档与示例

- 协议的文档注释改写，说明它没有要求、遵循别的类型会怎样。
- DocC 首页（`Sources/AppKitNavigation/Documentation.docc/AppKitNavigation.md:88`）只列符号名，不用改；三个要求原本就不出现在文档里。
- `swift-navigation-bindings` skill 只说「任意 `WindowBackedContent`：`NSWindow`（及所有面板）、`NSAlert`」，不提要求，不用改。
- 示例 App 只返回窗口和 alert，不用改。
- 0005 的正文保持原样，只在它的决策日志里加一行指向本提案。

## API 演进与废弃策略

- 三个下划线成员直接删除，不保留废弃期：它们从来不是受支持的 API。
- 不需要单独的 major 版本跃迁。

## 落地步骤

1. **协议改成标记协议，实现挪进内部协议，两个 style 改用转换** —— 改动地图第 1–6 行
   - 行为：已有的 sheet 与 modal 测试（窗口、alert、存取面板）全部照旧通过。
2. **不支持的内容报告 issue 并立即结束，补测试** —— 改动地图第 7–9 行
   - 行为：`SheetPresentationTests.testContentOfAnUnsupportedTypeReportsAnIssueAndWritesFalseBack`——报告 issue、binding 复位、`onDismiss` 调用一次、没有挂上 sheet。
   - 行为：`ModalPresentationTests.testContentOfAnUnsupportedTypeReportsAnIssueAndWritesFalseBack`——报告 issue、binding 复位、`onDismiss` 调用一次、没有跑模态循环。
3. **文档** —— 改动地图第 10–11 行

## 决策日志

| 日期 | 变更 | 说明 |
|------|------|------|
| 2026-11-27 | Created as Draft | 协议因为是公开方法的泛型约束而必须公开，但它的三个要求只是实现细节，却跟着公开挂在每个窗口和 alert 上 |
| 2026-11-27 | Accepted | 用户批准去掉全部要求、改在运行时分派，接受失去编译期检查 |
| 2026-11-27 | 库外遵循的类型报告 issue 并当作立即结束，不崩溃 | 与本库其他误用的处理方式一致；`begin` 里直接 `didEnd()` 是通用层已支持的路径 |
| 2026-11-27 | 内部协议的要求保留 `appKitNavigation` 前缀 | 去掉前缀会与 `NSSavePanel.runModal()`、`NSAlert.window` 等 AppKit 成员撞名 |
| 2026-11-27 | 实现完成，没有偏离方案 | Xcode 27.2、macOS 27.2 上跑 `swift test --filter AppKitNavigationTests`，退出码 0：XCTest 77 条、Swift Testing 75 条全部通过（2 条 known issue 是 `CommonControlBindingTests` 原有的 `withKnownIssue`），两条新测试确认报告的正是这条 issue。没有另跑带 AppKitPlus trait 的构建，改动的三个文件不在 trait 条件里；没有生成 DocC，文档注释里的符号链接没变 |
| 2026-11-27 | Implemented，编号 0015，落地到 `main` | 用户看过后要求收尾；合并后的代码与测过的功能分支相同。文档判断：不需要使用指南，调用方要知道的只有「只支持窗口、面板和 alert」，已写在协议的文档注释里；不需要实现说明，内部协议与转换的理由写在本提案和代码注释里；没有新术语 |

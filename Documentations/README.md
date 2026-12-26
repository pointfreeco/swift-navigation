# 文档索引

这个 fork 自己的文档。库的公开 API 文档在各 target 的 `Documentation.docc` 里，与上游共用。

## Evolutions

- [Evolutions/README.md](Evolutions/README.md)：提案索引与状态。
- [0001-appkit-navigation-cleanup.md](Evolutions/0001-appkit-navigation-cleanup.md)：AppKitNavigation 清理——警告、重复代理和多余依赖。
- [0002-appkit-test-run-loop-exit.md](Evolutions/0002-appkit-test-run-loop-exit.md)：AppKit 测试在 `swift test` 下不再中途以 0 退出。
- [0003-appkit-common-control-bindings.md](Evolutions/0003-appkit-common-control-bindings.md)：AppKit 常用控件的类型化绑定。
- [0004-appkit-table-selection-bindings.md](Evolutions/0004-appkit-table-selection-bindings.md)：表格与大纲的选中绑定、大纲的展开状态绑定。
- [0005-appkit-presentation-redesign.md](Evolutions/0005-appkit-presentation-redesign.md)：AppKit 弹出 API 重做——生命周期收进一层，重载合并。
- [0006-appkit-window-backed-content.md](Evolutions/0006-appkit-window-backed-content.md)：把公开协议 `ModalContent` 改名为 `WindowBackedContent`。
- [0007-appkit-case-studies.md](Evolutions/0007-appkit-case-studies.md)：给 AppKit 案例补上弹出与新控件绑定的演示。
- [0008-observe-unowned-self.md](Evolutions/0008-observe-unowned-self.md)：简化 `observe` 闭包里对 `self` 的捕获。
- [0009-appkit-more-control-bindings.md](Evolutions/0009-appkit-more-control-bindings.md)：AppKit 控件绑定第二批——随模型变化的选项、文本视图、集合视图的选中。
- [0010-appkit-animations-case-study.md](Evolutions/0010-appkit-animations-case-study.md)：AppKit 动画案例。
- [0011-appkit-stack-navigation.md](Evolutions/0011-appkit-stack-navigation.md)：可选集成 AppKitPlus，把 UIKit 的栈式导航搬到 AppKit。
- [0012-appkit-remove-shim.md](Evolutions/0012-appkit-remove-shim.md)：去掉 AppKitNavigationShim，不再交换系统方法。
- [0013-appkit-examples-redesign.md](Evolutions/0013-appkit-examples-redesign.md)：macOS 示例改用侧边栏外壳与系统设置式排版，每个弹出行标出导航状态，弹出的 sheet 都能关掉。
- [0014-raise-macos-minimum.md](Evolutions/0014-raise-macos-minimum.md)：把两份带 AppKitPlus trait 的清单的 macOS 下限从 12 提到 14。
- [0015-appkit-window-backed-content-marker.md](Evolutions/0015-appkit-window-backed-content-marker.md)：`WindowBackedContent` 去掉全部要求，变成标记协议，弹出逻辑挪进内部协议。
- [0016-appkit-list-and-focus-bindings.md](Evolutions/0016-appkit-list-and-focus-bindings.md)：控件绑定第三批——列表的右键菜单、双击与多选，单选勾号，任意视图的焦点，手势闭包与数值补缺。
- [0017-appkit-standalone-windows.md](Evolutions/0017-appkit-standalone-windows.md)：由状态打开和关闭独立窗口——单个窗口、数组里一项一个窗口，窗口的焦点也能绑定。
- [draft-appkit-list-and-menu-contents.md](Evolutions/draft-appkit-list-and-menu-contents.md)：列表与菜单的内容跟着模型走，补上启用状态、转圈与存取面板。

## Internal

- [ReviewDecisions.md](Internal/ReviewDecisions.md)：审查中判为误报、不修或暂缓的发现及理由，以及没能在运行时验证的部分；每次审查前先对照。

## Reviews

- [CodebaseAudits/README.md](Reviews/CodebaseAudits/README.md)：代码库体检账本——模块轮转、规则计数与各轮报告的索引。

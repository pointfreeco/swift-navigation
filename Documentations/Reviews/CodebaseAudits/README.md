# 代码库体检账本

由 `audit-codebase` 维护。每轮体检先读它决定范围，跑完再更新。

这是 pointfreeco/swift-navigation 的 fork。fork 自有的是 AppKitNavigation 的 `Bindings/`、`Navigation/`、`Internal/` 大部分文件与 AppKit 案例；其余模块与上游共用。按 [已裁决清单](../../Internal/ReviewDecisions.md) 的原则，上游代码里的发现照常记录，默认不在 fork 修，所以轮转时 fork 自有的模块排在前面。

## 模块表

| 模块 | 路径 | 源码行数 | 最近深审 | 深审时的提交 | 未结的严重问题 |
|------|------|---------|---------|-------------|---------------|
| AppKitNavigation | `Sources/AppKitNavigation/` | 6,498 | 2026-12-05 | `2842089d` | 0（第 1–5 条已在 `appkit-audit-fixes` 修复；待确认第 10 条 2026-12-17 证实并修复） |
| AppKitNavigationTests | `Tests/AppKitNavigationTests/` | 5,102 | 从未（2026-12-05 只看了测试支撑文件） | — | — |
| AppKit 案例 | `Examples/CaseStudies/AppKit/`、`Examples/CaseStudies/WiFiFeature/**/AppKit+*.swift` | 3,451 | 2026-12-05 | `2842089d` | 0 |
| SwiftNavigation（上游） | `Sources/SwiftNavigation/` | 4,540 | 2026-12-05 | `2842089d` | 0（4 条已裁决不修；另 2 待确认，建议不修） |
| SwiftNavigationTests（上游） | `Tests/SwiftNavigationTests/` | 920 | 从未 | — | — |
| SwiftNavigationMacros（上游） | `Sources/SwiftNavigationMacros/`、`Tests/SwiftNavigationMacrosTests/` | 429 + 466 | 从未 | — | — |
| SwiftUINavigation（上游） | `Sources/SwiftUINavigation/`、`Tests/SwiftUINavigationTests/` | 1,600 + 279 | 从未 | — | — |
| UIKitNavigation（上游） | `Sources/UIKitNavigation/`、`Sources/UIKitNavigationShim/`、`Tests/UIKitNavigationTests/` | 2,743 + 143 + 404 | 从未 | — | — |
| 其余案例（上游） | `Examples/CaseStudies/` 中 SwiftUI、UIKit、Internal 与 WiFiFeature 的非 AppKit 文件 | 2,971 | 从未 | — | — |
| CaseStudiesTests（上游） | `Examples/CaseStudiesTests/` | 2,050 | 从未 | — | — |
| Inventory（上游） | `Examples/Inventory/` | 478 | 从未 | — | — |

AppKitNavigation 里与上游共用的文件：`AppKitAnimation.swift`、`UITransaction.swift`、`UIBinding.swift`、`SwiftUI/Representable.swift`、`Internal/Exports.swift`；改它们会增加合并上游时的冲突。

**不审**：`.build/`、`.swiftpm/`、`.worktrees/`（其他工作树）、`Examples/DynamicFramework/`（4 行占位）、`*.xcodeproj` 与 `*.xcworkspace`、`Documentations/`、`Scripts/`。

## 规则检查式

检查式在仓库根运行；除第 6 条只查 `Sources/AppKitNavigation` 外，都查 `Sources Tests Examples`，并去掉注释行：

```bash
rg -n --pcre2 '<检查式>' -g '*.swift' Sources Tests Examples | rg -v '^[^:]+:[0-9]+:\s*//' | wc -l
```

| 规则 | 来源 | 检查式 | 2026-12-05 |
|------|------|--------|-----------|
| 1. 不用 `print` 打日志 | 全局指令「编码风格」 | `\bprint\(` | 4（SwiftNavigation 3、SwiftUINavigation 1） |
| 2. 泛型参数不用单字母 | 全局指令「编码风格」 | `(?<![A-Za-z0-9_])<\s*[A-Z]\s*[:,>]\|,\s*[A-Z]\s*(?:[:>]\|,)` | 11（SwiftNavigation 3、SwiftUINavigation 8） |
| 3. 局部与循环变量不用单字母 | 全局指令「编码风格」 | `\b(?:let\|var)\s+[a-z]\s*[:=]\|\bfor\s+[a-z]\s+in\b` | 0 |
| 4. 局部变量不用常见缩写 | 全局指令「编码风格」 | `\b(?:let\|var\|for)\s+(?:vc\|idx\|tmp\|temp\|ctx\|btn\|obj\|err\|str\|num\|val\|cfg\|info\|desc\|msg\|res\|req\|ptr\|buf\|len\|cnt\|prev\|cur\|curr\|elem\|args\|params\|sel\|attr\|attrs\|proc\|fn\|cb\|ret\|dst\|src)\b` | 47（CaseStudies 5、CaseStudiesTests 39、UIKitNavigationTests 3） |
| 5. Swift 源码与注释不写中文 | 全局指令「语言设置」 | `[\x{4E00}-\x{9FFF}]` | 0 |
| 6. AppKitNavigation 不交换系统方法 | 提案 0012 | `method_exchangeImplementations\|class_replaceMethod\|method_setImplementation\|class_addMethod` | 0 |
| 7. 不手写 `os.Logger` / `OSSignposter` | 全局指令「编码风格」 | `\bLogger\(\|OSSignposter\|os_log\(` | 1（SwiftNavigation） |
| 8. 不用 `lhs` / `rhs` | 全局指令「编码风格」 | `\b(?:lhs\|rhs)\b` | 80（SwiftNavigation 66、AppKitNavigation 4、CaseStudies 3、CaseStudiesTests 3、SwiftUINavigation 2、UIKitNavigation 2） |
| 9. 标识符不以 `ID` 结尾 | 全局指令「编码风格」 | `(?<!#)\b(?!fileID\b)[a-z]\w*ID\b` | 78（UIKitNavigation 34、CaseStudies 25、AppKitNavigation 19） |
| 10. 标识符不以 `info` / `temp` / `obj` 开头 | 全局指令「编码风格」 | `\b(?:Info\|info\|Temp\|temp\|Obj\|obj)(?=[A-Z]\w*\|\b)\w*\s*[:=(]` | 9（CaseStudies 8、AppKitNavigation 1） |

表格里的 `\|` 是 Markdown 转义，运行时写 `|`。只保留最近 6 轮的计数列。规则改了就新增一行；旧行保留到计数归零或规则作废，作废时在「规则」栏注明。

## 运行记录

| 日期 | 分支 | 提交 | 范围 | 严重 bug | 结构类 | 报告 |
|------|------|------|------|---------|--------|------|
| 2026-12-05 | `main` | `2842089d` | 首次：改动集近 30 天（91 个文件，覆盖 AppKitNavigation 与 AppKit 案例）+ 轮转 SwiftNavigation | 12（5 条 fork 自有待修；3 条待确认；4 条建议不修） | 规则新增 4 组、异味 3、死代码 6 | [CodebaseAudit20261205.md](CodebaseAudit20261205.md) |

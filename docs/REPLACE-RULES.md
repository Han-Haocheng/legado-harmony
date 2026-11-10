# 替换净化

阅读器取到正文后，按规则表依次应用文本替换，用于去广告、清理排版垃圾。

## 数据

表 `replace_rules`（见 `data/DbHelper.ets`）：

| 列 | 含义 |
| --- | --- |
| `id` | 主键 |
| `name` | 规则名 |
| `rule_group` | 分组（`group` 是 SQL 保留字，列名用 `rule_group`） |
| `pattern` | 匹配内容 |
| `replacement` | 替换为 |
| `scope` / `exclude_scope` | 作用/排除范围（预留） |
| `scope_title` / `scope_content` | 是否作用于标题 / 正文 |
| `is_enabled` | 是否启用 |
| `is_regex` | 正则还是字面量 |
| `timeout_millisecond` | 超时（鸿蒙端暂未实现，见下） |
| `sort_order` | 应用顺序（升序） |

代码位置：
- `model/ReplaceRule.ets` —— 实体
- `service/ReplaceRuleEngine.ets` —— `applyReplaceRules(text, rules, forTitle)`
- `data/ReplaceRuleRepositoryImpl.ets` —— 增删改查
- `view/ReaderView.ets` —— 取正文后调用（失败回退原文，不影响阅读）

## 与 Android 端的已知差异

移植时用 Kotlin 跑出 15 个基准场景做对照，**15/15 逐字节一致**。以下三处是**正则方言**差异，
不是替换算法差异（替换算法按 Java `Matcher.appendReplacement` 逐行实现并额外用 JVM 对拍过 18 个 `$` 边界用例）。

| 差异 | 表现 | 影响 |
| --- | --- | --- |
| Java 专有正则语法 | `\Q..\E`、`\A`、`\z`、`\G`、`a++`、`(?>...)`、`\p{IsHan}` 在 JS 里编译失败 | 该规则**静默不生效**（保留原文）。内联标志 `(?i)`/`(?m)`/`(?s)` 已解决，见下 |
| `$` 锚点语义 | `abc$` 对 `"abc\n"`：Java 匹配、JS 不匹配 | 只在正文以换行结尾时出现，规则"看起来没生效" |
| `${name}` 具名分组引用 | ArkTS 不支持索引签名，取不到 `groups[name]` | 该规则抛错→保留原文。修法是编译期把 name 解析成组号（约 25 行） |

另有两处**有意为之**、不影响结果：
- 不缓存 `RegExp`（Kotlin 的 `by lazy` 去掉），只影响性能；
- `timeout_millisecond` 暂未实现（Android 用线程中断做正则超时，ArkTS 无对应机制）。灾难性回溯的长正则可能卡住 UI，后续需要在 TaskPool 里跑并加超时。

## Java 内联标志兼容（`service/RegexCompat.ets`）

Java 允许在 pattern 里写 `(?i)` / `(?m)` / `(?s)`，JS 不支持，直接 `new RegExp` 抛错 → 规则静默失效。
`compileRuleRegex` 三级策略：

1. 原样编译
2. 开头的 `(?flags)` 提升为 RegExp 标志位
3. 去掉任意位置的 `(?flags)`，标志合并到 RegExp 标志位

**用上游真实备份（`backup2026-11-09.zip` 的 `replaceRule.json`，50 条规则）实测**：

| 策略 | 可编译 |
| --- | --- |
| 直接编译 | 36 / 50 |
| + 开头标志提升 | 44 / 50 |
| + 全局标志剥离 | **50 / 50** |

32 条启用规则对一段测试正文跑通（92 字 → 48 字，规则确实生效）。
基准 15 个场景在改动后仍 **15/15 逐字节全等**。

仍未覆盖：`@js:` 脚本替换（4/50 条用到，需要 QuickJS 规则引擎）。

## 验证

- Kotlin 基准：`.refs/replace-exp/golden.json`（15 条，覆盖全局替换、`$1` 分组引用、字面量、order、禁用、作用域、空 pattern、非法正则、换行、中文标点、非贪婪、`$` 字面量、反向引用、Unicode 类）
- TS 重放：15/15 全等
- ArkTS 编译：0 错误

# 试点页面 androidx→CMP 替换清单（静态审计）

> 对象：`ui/book/read/sheet/ThemeListContent.kt`（883 行）、`ui/book/read/sheet/TextProcessingSheet.kt`（602 行）。
> 方法：逐 import 分类 + 逐符号 grep 计数 + 传递依赖实测行数。未构建、未写代码。

## 0. 先说一个决定性事实（影响两页的估算）

**CMP 保留 `androidx.compose.*` 包名。** Compose Multiplatform 的 artifacts 是 `org.jetbrains.compose.*`，
但 Kotlin 源码里的 import 仍是 `androidx.compose.foundation.layout.Column`。
所以**替换动作不在 import 行，而在「依赖声明 + 平台 API + 资源」三处**：

| 层 | 改法 | 两者是否一样 |
| --- | --- | --- |
| 依赖坐标 | `androidx.compose.*:1.9.4` → 插件提供 `compose.runtime/foundation/material3/ui`（解析到 `org.jetbrains.compose.*:1.9.2-1.3.0`） | 两页一致，改 build.gradle.kts 一处 |
| import 行 | **不动**（CMP 的包名相同） | 两页都是 0 行 |
| 资源 | `stringResource(R.string.x)` → `stringResource(Res.string.x)`（compose resources），R.string 需变成 `composeResources/values/strings.xml` | 两页都有 26–30 处 |
| 平台 API | LocalDensity/LocalHapticFeedback/WindowInsets/LocalWindowInfo 在 CMP 均有 → 不动；**真正要改的是 Android Coupled 的数据/工具类** | 差异点 |
| 第三方 | `sh.calvin.reorderable`（拖拽排序）KMP 支持未确认 → 风险项 | 两页都有 |

## 1. ThemeListContent.kt（883 行）

### 1.1 import 统计（实测）

| 类别 | 数量 | 处理 |
| --- | ---: | --- |
| `androidx.compose.*` | **76** | **0 行改动**（包名不变），只需依赖坐标换到 CMP |
| 分组：animation 6 / foundation.layout 21 / foundation.lazy.grid 4 / material.icons 13 / material3 2 / runtime 9 / ui 18 / foundation 其它 3 | | compose.animation、compose.foundation、compose.material3、compose.materialIconsExtended、compose.ui、compose.runtime 一一对应 |
| `android.*`（非 compose） | **0** | 无需处理 |
| `io.legado.*` | 23 | 见 1.3 |
| 第三方 | 3 | `kotlinx.coroutines`（✓ KMP）、`sh.calvin.reorderable` ×2（⚠️ 待确认） |

### 1.2 平台 API 使用点（实测计数）

| API | 次数 | CMP 是否有等价物 | 处理 |
| --- | ---: | --- | --- |
| `stringResource(R.string.*)` | **26** | 有（`org.jetbrains.compose.resources.stringResource`） | 26 行改 import + 26 个 R.string 迁移到 composeResources |
| `WindowInsets.ime / navigationBars` | 6 | 有（CMP foundation insets 已支持 OHOS，HAR 内也有 PlatformInsets 处理） | 不动 |
| `LocalDensity` | 3 | 有 | 不动 |
| `LocalHapticFeedback` + `HapticFeedbackType` | 2 | 有（CMP 有 LocalHapticFeedback；OHOS 实现取决于 HAR 的 HapticFeedbackProxy，HAR 里确实有该文件） | 不动（真机效果待验） |
| `sh.calvin.reorderable`（`rememberReorderableLazyGridState`/`ReorderableItem`） | 2+2 | ⚠️ 未确认 | 若 Android-only：自写拖动排序（约 80–120 行）或先用「上移/下移」按钮替代 |

### 1.3 数据依赖（决定能不能 stub）

| 依赖 | 类型 | 是否 Android 耦合 | stub 可行性 |
| --- | --- | --- | --- |
| `ReadBookStyleConfig`（ReadBookContract:74） | @Stable data class，纯字段 | 否 | ✅ 直接构造 |
| `ReadStyleItem`（domain/model/settings） | 纯 data class | 否 | ✅ |
| `READ_STYLE_PRESET_COUNT` | const | 否 | ✅ |
| `ReadBookIntent` / `ConfigUpdate` / `ReadBookMenuRoute` | sealed interface，纯 | 否 | ✅ |
| `ReadStyleResolver`（help/config，199 行） | 工具类 | **是**：`android.graphics.Color`、`Drawable`、`androidx.core.graphics`、`MaterialColors` | ⚠️ 需 stub（只用到取色/对比度几个函数，约 30 行本地实现） |
| `LegadoTheme`（ui/theme，185 行） | Compose 主题 | 否（实测 0 处 android） | ✅ 原样带走 |
| widget 组件（12 个） | Compose | 实测仅 TinySettingItems 有 coil，本页未用 | ✅ |

**数据来源**：本页不直接取 ViewModel/Repository，全部由参数 `styleConfig` + `onIntent` 注入 → **试点 stub 成本最低的一类**。

### 1.4 改动量估算

| 项 | 行数 |
| --- | ---: |
| import 行 | 0 |
| R.string → compose resources | 26 |
| ReadStyleResolver stub（新文件） | ~30 |
| 拖拽排序替代（若 reorderable 不可用） | 80–120（可延后） |
| 编译期杂项（Modifier/insets 适配） | ~10 |
| **必须改** | **≈ 40 行 + 1 个 stub 文件** |
| **含可选（拖拽）** | ≈ 120–160 行 |

## 2. TextProcessingSheet.kt（602 行）

### 2.1 import 统计（实测）

| 类别 | 数量 | 处理 |
| --- | ---: | --- |
| `androidx.compose.*` | **46** | 0 行改动（同 §0） |
| 分组：foundation 17（含 pager 2、lazy 3）/ material.icons 8 / material3 1 / runtime 9 / ui 11 | | compose.foundation（含 pager）、compose.material3、compose.materialIconsExtended、compose.ui、compose.runtime |
| `android.*`（非 compose） | **0** | 无需处理 |
| `io.legado.*` | 24 | 见 2.3 |
| 第三方 | 4 | `kotlinx.collections.immutable`（✓ KMP）、`kotlinx.coroutines`（✓）、`sh.calvin.reorderable` ×2（⚠️ 同上） |

### 2.2 平台 API 使用点（实测计数）

| API | 次数 | CMP | 处理 |
| --- | ---: | --- | --- |
| `stringResource(R.string.*)` | **28**（R 引用行 30） | 有 | 28 行改 import + 资源迁移 |
| `LocalWindowInfo.current.containerSize` | 2 | 有（CMP 1.7+ 提供 LocalWindowInfo） | 不动，真机行为待验 |
| `LocalDensity` | 2 | 有 | 不动 |
| `rememberPagerState`（foundation.pager） | 2 | 有（CMP foundation pager） | 不动 |
| `sh.calvin.reorderable`（列表版） | 2+2 | ⚠️ 未确认 | 同上，替代成本 80–120 行或在试点里先关掉排序 |

### 2.3 数据依赖（决定能不能 stub）

| 依赖 | 类型 | 是否 Android 耦合 | stub 可行性 |
| --- | --- | --- | --- |
| `Book`（data/entities，**515 行**） | Room `@Entity` + `android.os.Parcelable` | **是** | ⚠️ 本页只用少量字段 → 本地 stub data class（~20 行） |
| `ReplaceRule`（119 行） | Room + Parcelable + `android.text.TextUtils` | **是** | ⚠️ stub（~15 行，字段：id/name/pattern/replacement/enabled/…） |
| `BookContentProcess`（60 行） | Room | 是 | ⚠️ stub（~10 行） |
| `ContentProcessConfigUiState` / `ContentProcessItemUi` / `ReplaceRuleItemUi`（ReadBookContract） | @Stable data（含 ImmutableList） | 否 | ✅ 原样 |
| `TextProcessAction`（domain/model） | enum | 否 | ✅ |
| `LegadoTheme` / widget 组件（12 个） | Compose | 否 | ✅ |

**数据来源**：`show/book/allRules/effectiveRules/replaceEnabled/contentProcessState/onIntent` 全部是参数 → 也可 stub。
但注意：`allRules`/`effectiveRules` 是 `ReplaceRuleItemUi`（纯 UI 模型，ReadBookContract 内定义）→ **stub 只需要造 UI 模型，不必真造 ReplaceRule 实体**；
`book` 参数在本页只用于显示书名（grep `book?.title`）→ 用一个 3 字段本地 Book 即可。

### 2.4 改动量估算

| 项 | 行数 |
| --- | ---: |
| import 行 | 0 |
| R.string → compose resources | 28 |
| Book / ReplaceRule / BookContentProcess 三个 stub（新文件，若走 UI 模型可再减 2 个） | ~30–45 |
| 拖拽排序替代（可选） | 80–120 |
| 编译期杂项（LocalWindowInfo 适配） | ~5 |
| **必须改** | **≈ 35 行 + 1–3 个 stub 文件** |
| **含可选（拖拽）** | ≈ 120–160 行 |

## 3. 对比与选型建议

| 维度 | ThemeListContent | TextProcessingSheet |
| --- | --- | --- |
| 行数 | 883 | 602 |
| androidx.compose import | 76（0 行改动） | 46（0 行改动） |
| `android.*` | 0 | 0 |
| 必须改的行 | ~40 | ~35 |
| 新增 stub 文件 | 1（ReadStyleResolver） | 1–3（实体） |
| 平台 API 风险 | HapticFeedback + WindowInsets（CMP 都有，OHOS 实现待验） | LocalWindowInfo + pager（CMP 都有，待验） |
| 共有风险 | `sh.calvin.reorderable` 是否 KMP（未确认，替代 80–120 行，可先关闭排序功能） | 同左 |
| 视觉可验证性 | **强**（主题网格，截图对比一目了然） | 中（纯列表+表单） |
| 传递依赖 | widget 约 1.5k 行，零 Android | widget 约 1.7k 行，零 Android |

**结论**：**TextProcessingSheet 的改造量略小（35 vs 40 行必须改），但差距不是数量级**；它的优势是「不碰 `ReadStyleResolver` 这种 Android 绘图工具类」，劣势是「要加 3 个实体 stub」。
按 Lead 的口径（试点验的是工具链，不是效果），**建议选 TextProcessingSheet**：
1. 必须改行数最少；
2. 实体 stub 是「加文件」而不是「改逻辑」，风险比改 resolver 更低；
3. 视觉中等但足够验证渲染（列表、卡片、分页 pager、下拉菜单一次覆盖）。

ThemeListContent 保留为**第二候选**（等 reorderable/CMP 结论明确后，它更能证明「视觉一致性」）。

## 4. 两个都必须先回答的外部依赖

1. **`sh.calvin.reorderable` 3.1.0 是否支持 Compose Multiplatform**（我们 pom 里只有 Android 用法）。若不支持：试点阶段把「拖动排序」按钮先隐藏（代码里 `manageMode` 分支），交付物仍能验证工具链；替代实现留到正式接入时做（估 80–120 行）。
2. **`stringResource` 资源通道**：CMP 用 `composeResources/values/strings.xml` 自动生成 `Res.string.*`；需要把 26/28 个 R.string 逐条搬过去。如果嫌重，试点也可以先用 Kotlin 常量（0 依赖），把资源通道留到正式接入。

## 5. 未验证

- 没跑过 CMP 编译，所以 `LocalWindowInfo`/`HapticFeedback`/`pager` 在 OHOS 后端是否真正可用未验；
- `sh.calvin.reorderable` 的 KMP 支持纯属未查（不在我们仓库依赖声明里，是上游原来的第三方库）；
- widget 组件（1.5–1.7k 行）虽然实测零 Android 耦合，但没编译过，可能有 `@Preview`、`R` 引用等零散问题。

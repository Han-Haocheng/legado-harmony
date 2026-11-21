# 字符串资源抽取：规则与核对口径

工具：`harmony/scripts/ui/analyze-string-resources.mjs`（生成）、`harmony/scripts/ui/check-string-resources.mjs`（门禁）
本文件是**转换规则的唯一出处**，改名/转义/占位符口径都以这里为准。

## 1. 输入 / 输出

| | 路径 |
|---|---|
| 输入（英文） | `app/src/main/res/values/*.xml` 的 `<string name>` |
| 输入（中文） | `app/src/main/res/values-zh-rCN/*.xml` |
| 输出（英文） | `harmony/entry/src/main/resources/base/element/string.json` |
| 输出（英文副本） | `harmony/entry/src/main/resources/en_US/element/string.json` |
| 输出（中文） | `harmony/entry/src/main/resources/zh_CN/element/string.json` |

上游英文 **4252** 条、中文 **4239** 条；产物每份 **4255** 条（多出 3 条是鸿蒙侧已有框架字符串 `module_desc` / `EntryAbility_desc` / `EntryAbility_label`，按名保留不覆盖）。
`values-zh-rTW` / `values-zh-rHK` 本轮不用（繁体不在目标语言内）。

## 2. 资源名：恒等映射，不改名

hvigor 的实测报错原文：`Invalid resource name 'x'. It should match the pattern [a-zA-Z0-9_]`。
上游 4252 个名字**全部**符合 `[a-zA-Z0-9_]+`（其中 17 个是 camelCase，如 `sort_by_lastUpdateTime`，大小写合法），因此：

- **`R.string.foo` → 资源名 `foo`，双向一一对应，零改名、零冲突**
- 代码里写 `$r('app.string.foo')` 即可，不需要映射表
- 若将来上游出现非法名（点/横线/首字符非字母），工具会记录到 `stats.json` 的 `renamed` 并改为 `_` 连接

## 3. 取值转换

按 aapt 语义还原，顺序固定：

1. `<![CDATA[...]]>` 内层取出（上游 1 处：`header_footer`）
2. 值被双引号包裹（`"..."`）→ 去引号、**保留内部空白**；否则把空白串折叠成单个空格并去首尾
3. XML 实体解码：`&amp; &lt; &gt; &quot; &apos; &#N; &#xN;`
4. Android 转义还原：`\\` `\'` `\"` `\n` `\t` `\r` `\uXXXX` `\@` `\?`
5. 再交给 `JSON.stringify` 做 JSON 侧转义

实测覆盖：引号转义 15 处、`\n` 24 处、`\uXXXX` 2 处、实体 18 处、CDATA 1 处、多行值 16 处。

## 4. 占位符：能降序就降，顺序有歧义就保留

Android 用 `%1$s` / `%2$d`（位置参数），按位置取参；HarmonyOS 的 `$r('app.string.x', a, b)` 常见写法是 `%s` / `%d`。

规则（共 305 个带占位符的 key）：

| 情形 | 处理 | 数量 |
|---|---|---|
| 中英两侧位置参数都单调递增且顺序一致 | **降为 `%s`/`%d`**（两种运行期语义下都正确） | 303 |
| 英文本身非单调（`ai_cast_status`：`%2$d … %1$d`） | 保留 `%2$d` 原样 | 1 |
| 中文重排（`translation_in_progress`） | 保留 `%1$d` 原样 | 1 |

保留位置参数的 key 连同**参数类型顺序**记在 `.refs/string-resources/stats.json` 的 `positionalKeys`，调用方按该顺序传参。
`%%`（字面百分号，6 处，如 `battery_show = "%d%%"`）原样保留。

## 5. 中文策略

- `zh_CN` 放中文；`base` / `en_US` 放英文
- 中文缺失 **13** 条（即上游 `translatable="false"` 的 13 条）→ **照抄英文，不编中文**
- 中英占位符数量不一致 1 条（`translation_in_progress`：EN 1 个 / ZH 2 个）属上游缺陷，原样保留并在门禁里以 `!` 提示

## 6. 合并策略

写入前读取已有 `string.json`，**鸿蒙侧独有的 key 原样保留**（`module_desc` 等被 `module.json5`/`app.json5` 引用，删了会构建失败）。
工具只增改上游 key，不删除任何现有条目。

## 7. 门禁口径（`check-string-resources.mjs`）

| 检查 | 门槛 |
|---|---|
| 引用覆盖 | `R.string.*`（本仓库 R；排除 `android.R`）全部存在；**ui 子集 3017 / 缺 0** |
| 名称合法 | 全部匹配 `[a-zA-Z0-9_]+` |
| 卫生 | 无残留实体/CDATA/反斜杠转义 |
| 中文完整 | 英文每个 key 在 zh_CN 都有 |
| 幂等 | 再跑一次抽取器必须「写入 0」 |
| 编译 | 隔离副本探针 0 error；引用不存在的 key 必须报 `Unknown resource name` |

## 8. 已知风险（未上真机）

1. `%%` 在 HarmonyOS 格式化下是否渲染成单个 `%`——未验证（6 处）。
2. 保留位置参数的 2 条（`ai_cast_status`、`translation_in_progress`）依赖 HarmonyOS 支持 `%N$s`——未验证；若不支持，需按 `positionalKeys` 里的参数顺序手工降为 `%s`。
3. `$r('app.string.x', a, b)` 多参数形式编译通过，但运行期格式化行为未上真机验证。

## 9. R.array → strarray

| | 数量 |
|---|---|
| 上游 `<string-array>` | 75（全部是 string-array，无 integer-array） |
| 条目总数 | 329（字面量 220 / 数字 48 / `@string/` 引用 61，按语言解析后共 122 处引用） |
| 上游引用 `R.array.*` | 64（缺 0） |
| 中文数组 | 33；缺中文 42 → 用英文数组的**原始项**按中文串表重新解析 |

**schema（hvigor 实测，写错会直接构建失败）：**

```json
{
  "strarray": [
    { "name": "icons", "value": [ { "value": "ic_launcher" }, { "value": "launcherw" } ] }
  ]
}
```

- `value` 必须是**对象数组**，不能是字符串数组。给字符串数组的报错原文：
  `The value type of node 'value's child' does not match. Expected type: object.`
- 条目里的 `@string/xxx` 引用 **不能在 strarray 中保留引用**，工具会在生成时按语言解析成字面值
  （英文数组用英文串表解析，中文数组用中文串表解析；中文数组缺失时用英文数组的原始项 + 中文串表，避免照搬英文文案）
- `@@` 开头的条目按字面 `@` 处理

## 10. 已知偏离（勿当 bug 修）

| key / 项 | 现象 | 原因与处置 |
|---|---|---|
| `translation_in_progress` | 中文 2 个占位符、英文 1 个 | 上游缺陷。**保留位置参数**（`%1$d/%2$d`），不得降成 `%s`，否则中文参数错位 |
| `ai_cast_status` | 英文 `%2$d … %1$d` 非单调 | **保留位置参数**，降序元会交换两个参数 |
| `cpv_default_title` 等 4 个 | 本仓库 Kotlin 引用、res 里没有定义 | 来自三方库/自定义 View 属性（`ColorPreference`），不属于要移植的文案，门禁只报 WARN |
| 42 个缺中文的数组 | 上游没有 `values-zh-rCN` 版本 | 用英文数组的原始 `@string/` 项按中文串表解析；纯英文字面量保持英文（不编中文） |

## 11. 调用侧口径（页面/组件怎么用）

1. **单条文案**：`Text($r('app.string.search'))`；组件 props 用 `ResourceStr`（`string | Resource`），
   这是 ArkUI 标准做法，组件库已经把 26 个展示型文本参数改成 `ResourceStr`。
2. **无障碍文案**：SDK 26 `component/common.d.ts` 有两个重载——`accessibilityText(value: string)`（L22019）与
   `accessibilityText(text: Resource)`（L22087）。所以：
   - 单个 `Resource` **可以直接传**（`accessibilityText($r('app.string.x'))`），语言切换自动跟随，这是正解；
   - 单个 `string` 也可以；
   - **`ResourceStr` 联合类型不行**（两个重载都不匹配，这是之前 26 条编译错误的真正原因）；
   - 需要拼接（如「标题 + 已选中」）时，先解析成 string 再拼（`a11yText(...)` / `WidgetText.resolve`）。
3. **带参数的文案**：303 个 key 已降为 `%s/%d`，可以 `$r('app.string.x', a, b)` 按顺序传；
   但**运行期格式化尚未真机验证**，验证结论出来前，多参场景建议先用模板串兜底。
4. **下拉的显示名 vs 落库值**：显示名可本地化（用 `app.string.*` 或 `app.strarray.*`），
   **落库值（如 `tonalSpot`）永远是普通 string，不得走 `$r`**。
5. **`$r('app.strarray.x')` 返回的是 Resource，不是 `string[]`**：需要数组本身时用
   `resourceManager.getStringArrayValueSync($r('app.strarray.x').id)`；若是 `Select` 之类逐项显示的场景，
   更推荐 `ResourceStr[]` 里逐个放 `$r('app.string.x')`（无需 Context，系统自动按语言取）。

## 12. 门禁现状

- `check-string-resources.mjs`：**PASS**（FAIL 0；WARN 2 类：三方库 4 key、`translation_in_progress` 参数个数）
- 覆盖：ui 子集 3,017 引用缺 0；`R.array` 64 引用缺 0
- 编译：隔离副本探针 0 error（baseline 与注入后错误数相同，证明产物自身不引入错误）
- 负控：引用不存在的资源名 → `Unknown resource name`；不存在的数组名 → 同样报错
- 幂等：连跑两次「写入 0，未变 6」

## 13. 未迁移中文硬编码扫描（`scan-hardcoded-text.mjs`）

只读度量工具，把「迁移进度」变成可核对数字。

```
node harmony/scripts/ui/scan-hardcoded-text.mjs [--top N] [--only <前缀>] [--samples N]
                                        [--json] [--baseline <json>] [--compare <json>]
```

### 口径（严格版）

计入「未迁移」（UI 位置的中文字面量，含模板串）：
1. UI 组件/展示方法调用的参数：`Text(`、`Button(`、`AlertDialog(`、`.toast(`、`.showToast(`、`.message(`、
   `.accessibilityText(`、`.accessibilityDescription(`、`a11yText(`、`prefixed(` 等
2. 组件参数里的展示型属性：`text/title/subtitle/label/description/message/hint/placeholder/content/option/confirm/cancel/okText/...`
3. 展示型属性是数组时，数组元素同样计入：`displayEntries: ['A','B']`、`labels: [...]`
4. 对话框按钮文案：`primaryButton: { value: '...' }`

**已迁移** = `$r('app.string.*')` / `$r('app.strarray.*')` 的调用点数。进度 = 已迁移 / (已迁移 + 未迁移)。

明确排除（单列统计，不混入进度）：
| 类别 | 说明 |
|---|---|
| 注释 | 行注释与块注释整段剔除（字符串内的 `//` 不受影响） |
| 纯中文标点 / 纯符号 | 无 CJK 汉字的串（`，`、`✓`、`→`、`×`）不计 |
| 资源名 | `$r('app.string.x')` 里的名字本身是英文，且已计入「已迁移」 |
| logger | `hilog.*`、`console.*`、`Logger.*`、`Log*.*` 的日志串 |
| 错误消息 | `throw new Error('...')` / `new XxxException('...')` |
| 数据表长串 | 长度 > 120 的串（繁简字典 `S2TDict`、排除词表 `T2sExcludeWords` 等） |
| 非 UI 位置其余串 | 单列为「片段」：SQL 默认值（`'默认分组'`）、标签函数返回值（`switch` 里 `return 'AI 对话'`）、拼接片段 |

### 为什么主指标只算 UI 位置

非 UI 位置的中文有三个来源：数据默认值（如默认分组名）、标签函数返回值、SQL/日志。
前两类**最终会显示给用户**，但它们不在 UI 调用的参数位上，机械分类只能三选一：
（a）全算 → 数字被 SQL 和字典污染；（b）全不算 → 漏掉标签函数；
（c）**主指标只算 (a)(b) 之外的 UI 位，其余单列「片段」供人工判断**。本工具选 (c)。

### 基线（2026-11-21 16:2x 实测，树在并行迁移中，数字会变）

| 指标 | 数值 |
|---|---|
| 扫描文件 | 216（另有调试页豁免 90 处不计入） |
| 中文串（已迁移 + 未迁移） | 1,434 |
| 已迁移 `$r` | 53 |
| 未迁移（UI 位） | 1,381 |
| 进度 | 3.7% |
| 单列：片段 / 数据长串 / logger / 错误消息 | 2,117 / 139 / 234 / 85 |

基线文件：`.refs/i18n/baseline.json`（`--baseline` 写、`--compare` 比差值），机读结果 `.refs/i18n/hardcoded-scan.json`。

## 14. 新代码规则（强制）

> **新写的 UI 文案，一律用 `$r('app.string.xxx')`，不要硬编中文。**
> 需要的 key 去 `harmony/entry/src/main/resources/base/element/string.json`（4,255 条）里找，
> 上游 `R.string.foo` 与鸿蒙 `app.string.foo` **恒等映射**，直接照抄 key。
> 找不到 key 就在群里说一声，由资源负责人补。

适用范围：新增或重写的 `.ets`/`.ts` 文件，以及改动行里新增的中文文案。存量老代码不强制回溯。

### 怎么写

| 场景 | 写法 |
|---|---|
| 单条文案 | `Text($r('app.string.search'))` |
| 组件标题/描述 | `SettingsGroup({ title: $r('app.string.settings_display') })`（props 已是 `ResourceStr`） |
| 下拉显示名 | `displayEntries: [$r('app.string.a'), $r('app.string.b')]`（`ResourceStr[]`） |
| 落库值（不翻译） | `entryValues: ['tonalSpot', 'expressive']`（保持 `string`，**永不 `$r`**） |
| 无障碍文案 | `a11yText($r('app.string.x'), '')`（`accessibilityText()` 只收 `string`） |
| 带参文案 | 先用模板串兜底；真机验证 `%s` 后再改 `$r('app.string.x', a, b)` |
| 纯符号/分隔符（`✓`、`→`、`，`） | 允许硬编，不算文案 |

### 为什么要这条

字符串资源刚落地时全仓有 **1,475 处** UI 位硬编中文。存量可以批量迁，但**新代码若继续硬编，存量永远降不下去**。
扫描器每轮给出这个数字，涨了就是新代码又硬编了：

```
node harmony/scripts/ui/scan-hardcoded-text.mjs                      # 全仓快照
node harmony/scripts/ui/scan-hardcoded-text.mjs --changed            # 只看未提交改动（本轮新写）
node harmony/scripts/ui/scan-hardcoded-text.mjs --changed --samples 3
node harmony/scripts/ui/scan-hardcoded-text.mjs --compare .refs/i18n/baseline.json
```

## 15. 工程本地字符串（上游没有的词条）

鸿蒙侧自有功能（如组件预览调试入口）在上游 `strings.xml` 里没有对应词条。这类文案**不要手改 `string.json`**，
写进 `analyze-string-resources.mjs` 顶部的 `PROJECT_EXTRA` 表：

```js
const PROJECT_EXTRA = [
  { name: 'dev_component_gallery_title', en: 'Component gallery (debug)', zh: '组件预览（调试）' },
  { name: 'dev_component_gallery_desc', en: 'Dev-only page, remove before release', zh: '开发调试页，正式版应移除' },
];
```

理由：手改会在下一次生成时被覆盖或变成「无法追溯的存量」，写进表里则**可复现、可审、可 grep**。
命名不加 `arr_`/上游前缀，用语义名（`dev_*` 表示调试相关）。加完跑一次生成 + 门禁即可。

## 16. `--since` 基线 commit 必须定期更新

增量口径 `--since <commit>` 的实现是 `git diff -U0 <commit>`（与工作树比较），因此：

- 基线 commit 越旧，覆盖的「已提交代码」越多，**增量口径会慢慢退化成全量口径**
- Lead 每打一个检查点提交后会给新基线；收到就立即用它替换命令里的 commit
- **判断阈值（工具已自动检查）**：`--since` 覆盖到的改动文件里，如果 **超过 30%** 的文件不在「本次工作树改动」内，
  说明这些是本轮没碰过的老改动被基线带进来的，基线该换了。扫描器每次都会打印这一行：

```
基线检查（--since 3e6597789）：43 个改动文件中 0 个不在本次工作树改动里（0%，阈值 30%）
  ⚠ 基线过旧：该比例超过 30%，增量口径正在退化成全量，请换新基线 commit
```

  只有超过阈值时才打印第二行警告；这两行可直接贴进检查点提交说明。

当前基线：`3e6597789`（下一个检查点提交后替换）。

## 17. 每轮固定汇报的三行

```
1. 增量合规率     --changed / --since <基线>   例：96.4%（已迁移 53 / 中文串 55）
2. 调试页豁免数   白名单命中数               例：90 处（涨了说明有人往调试页堆东西）
3. 缺标记的白名单文件                        例：ui/widget/WidgetGalleryScreen
```

**合规率要看趋势不看单点**：接近 100% 说明规则生效；掉到 70~80% 说明有人没看文档。
豁免数持续上涨是「白名单变垃圾桶」的信号，第三行专门防这个。

## 18. 反查 key 的安全判据（Lead 定）

按中文值去 `string.json` 反查得到候选 key 时，必须看命名空间，三条规则：

1. 候选 key 的前缀与**当前功能**的 key 前缀一致 → 可以用。
   例：`screen_direction` 的选项 → `screen_portrait` / `screen_landscape` / `screen_sensor`（同属 `screen_*`）
2. 前缀不一致 → **不能用**，改用 `arr_*`（即使文案完全一致）。反例（都不许用）：
   - `theme_mode` 的「跟随系统」→ `brightness_follow_system`（亮度条）
   - `screen_time_out` 的「默认」→ `ai_cast_preset_default`
   - `NavBarColors` 的「跟随」→ `ai_thinking_auto`
3. 拿不准 → 用 `arr_*`。多一个 key 的成本远低于语义错误。

### 权威映射表（不要手写 key 清单）

`.refs/string-resources/array-item-map.json`（每次生成写出）给出每个数组、每个下标的准确 key：

```json
{ "arrays": {
  "screen_direction_title": [
    { "index": 0, "key": "screen_unspecified", "source": "upstream-ref", "en": "screen_unspecified", "zh": "跟随系统" },
    { "index": 1, "key": "screen_portrait", "source": "upstream-ref", "en": "screen_portrait", "zh": "竖向" }
  ],
  "double_page_title": [
    { "index": 0, "key": "arr_single_page", "source": "generated", "en": "Single page", "zh": "全局单页" }
  ]
} }
```

- `source: upstream-ref` → 数组项引用了上游 `@string/xxx`，直接用那个 key，**不存在 `arr_*`**；
- `source: generated` → 上游没有独立 key，用工具生成的 `arr_<英文 slug>`；
- `overlapsExistingSameText` → 若存在，表示「有同文案的既有 key」，**默认仍用本项 key**，别按值硬套（见上面反例）。

历史教训：不要凭印象手写 key 清单——`arr_portrait` / `arr_landscape` / `arr_follow_system` 这些**并不存在**，
它们对应的项在上游本来就有 key（`screen_*`）。以 `array-item-map.json` 为准。

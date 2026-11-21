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

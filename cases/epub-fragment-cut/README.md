# case: epub-fragment-cut（本地书 epub 正文 fragment 截取）

> ## 本目录不是切片（2026-12-01 Lead 裁定）
>
> * **没有 `case.json`，也没有 `golden.json`**——不是遗漏。本切当前无法满足 AGENTS.md §4.1 的判据
>   （verdict=PASS / fidelityPct=100 / missingScenarios=0 / totalItems>0），建了就必然红。
> * **gate 覆盖不到它**：`scripts/gate-harmony-slice.mjs:332-334` 只收带 `case.json` 的目录，本目录被直接跳过。
>   因此它**不计入切片池、不进 gate-matrix、不为任何覆盖率数字作证**。
> * **结构性卡点（不是本切独有，是整个门禁的缺口）**：产品侧实现是
>   `LocalBookSemanticHtml.ets → lib/jsoup/Dom.ets → DomBridge.js → @ohos/htmlparser2`，
>   其中 HTML 解析器是 **ArkTS 专用包**（只有 `oh-package.json5`、没有 `package.json`；
>   补上 package.json shim 后，其 `entities` 在 Node ESM 下缺具名导出 `DecodingMode`）。
>   fidelity 通道跑在 Node 上，拿不到这层运行时；用 npm 版 htmlparser2 顶替 actual，
>   证的是「这套逻辑配另一套库成立」，不是等价证据（Lead 已否决该方案）。
> * **它现在只能当**：① 回归语料——6 个 fixture + `expectations-draft.json` 里的人工算例，
>   任何人改截取逻辑后可照表复核；② 设备侧 A/B 抽样的输入（见 `device-ab-checklist.md`）；
>   ③ 将来门禁若能提供 ArkTS 运行时或 jsoup 冷 oracle，本目录可直接升级成切片。
> * **禁止**把它当作「已验收」「有 golden」「可计入进度」引用。

## 转写面（重要）

上游 64 行，逐函数对应：

| 上游声明 | 行 | 本端位置 | 状态 |
|---|---|---|---|
| cutChapterBody | 53-72 | model/localBook/LocalBookSemanticHtml.ets 的 cutChapterBody | 已转（含末行 display:none 删除） |
| findByIdOrName | 74-77 | findByIdOrName（两分支分开实现） | 已转 |
| trimBefore | 79-92 | trimBefore | 已转 |
| trimAfter | 94-114 | trimAfter | 已转 |
| decodeFragment | 338-340 | decodeFragment | 已转 |

**未纳入本切**（同文件其它函数，避免贪大）：sanitizeImages(117-143)、parseCssRules/inlineCssSemantics(145-337)、
resolveReaderLink/classifyLink/resolveInternalLinkTarget(342-441)。它们没有 golden，也没有本批接入点。

## 三条实现前结论（本切的口径依据）

- **a) 实测**（外部权威源码，非本仓推导）：jsoup 1.16.2 Evaluator.java 中
  Evaluator.Id.matches 是 id.equals(element.id())，**大小写敏感、不 trim**；
  Evaluator.AttributeWithValue.matches 是 hasAttr(key) && value.equalsIgnoreCase(attr(key).trim())，
  **大小写不敏感 + 值 trim**。Element.getElementById 走 Collector.collect 取第 0 个（文档序）。
  所以 findByIdOrName 的两条路径必须用不同比较（本端已分开）。
- **b) 推导，非实测**：Node 侧实测不可行——entry/oh_modules/@ohos/htmlparser2 是指向 ohpm 缓存的软链，
  真实目录里有 src/main/ets/esm/index.js，但**该包只有 oh-package.json5、没有 package.json**，
  Node 裸导入解析失败；补 shim 后又卡在 entities 的 ESM 导出不兼容。
  依据 DomBridge.js:55-68 的选项集合（decodeEntities/lowerCaseTags/lowerCaseAttributeNames/
  recognizeSelfClosing，无 HTML5 树构建选项）推断：htmlparser2 **不合成**缺失的 html/body，
  上游 Jsoup.parse 永远合成 body()。
  残差：本端以 root 充当 body，上游以合成 body；差异仅出现在缺 body 的畸形 xhtml 上（fixture f5）。
- **c) 推导**：prettyPrintBlockNewlines（lib/jsoup/BlockNewline.ets:1078-1082）完全重 tokenize +
  重序列化，输入里的排版空白被丢弃后按 jsoup 布局重建。因此 DOM 侧序列化固定 prettyPrint=false
  （outerHtmlOf 第二参数）不会让上游 prettyPrint=true 的排版空白进入纯文本结果；
  若将来出现红，只可能是 token 内容差异（大小写/实体/自闭合），不是空白口径差。

## 算例（expectations-draft.json）

6 个 fixture 覆盖：单层 id 截取 / name 属性回退（含 trim 与大小写）/ 嵌套上溯 / display:none /
缺 body 兜底 / id 全缺失不截。逐条期望语义写在 expectations-draft.json 的 expect 字段。

**这 6 条是人工推导的期望草案，不是对拍结果**（该文件里 kind/isGolden/notASlice 三个字段已写死）。
它不能替代 golden，也不能用来宣称等价。

## 失效范围（C 类替身，需同步登记 docs/known-deviations.md）

1. body 缺失 → root 充当 body（推导结论见 b，差异仅在畸形 xhtml）。
2. DOM 解析抛错 → 回落 service/epub/EpubFragmentText.cutChapterBodyText 文本级替身；
   该替身的三条已知偏差写在其文件头，调用方只认 cutChapterBodyHtml 一个入口。
3. 序列化走 HTML 模式（剥 XML 声明）→ 与上游 Jsoup.parse 同语义；若将来改成 xmlMode，
   标签大小写/实体/自闭合会与上游分叉，届时本目录的 c 条结论失效。

## 当前验收方式

本目录**没有**自动判据，只有两条人工路径：

1. 回归语料复核：按 expectations-draft.json 逐条对照截取结果（人眼或临时脚本，不入门禁）。
2. 设备侧 A/B 抽样：见 `device-ab-checklist.md`（两本真实 epub，改前/改后抓章节首屏文本逐字比对）。
   它是**抽样回归**，不是等价证明；但它证的是产品代码，比「自写 TS 复刻」强。

## golden 一旦可行的两条路（记录，不执行）

1. Kotlin 通道（照 epub-book-info）：闭包放上游块 53-114 + 338-340 的 Main.kt + jsoup 1.16.2 sources，
   混合模式 javac→kotlinc 会给 kotlinc 加 -classpath classes，运行时可见 jsoup。
2. Java harness：--java-args "-cp jsoup.jar" 可编译，但 gen-golden 运行时 classpath 只有 classes
   （gen-golden.js:742），需 JDK_JAVA_OPTIONS=-Xbootclasspath/a:<jar> 绕过（已实测可用，依赖环境变量）。
两者都只解决 golden 侧；**actual 侧的 ArkTS 运行时仍是缺口**。

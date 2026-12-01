# case: epub-fragment-cut（本地书 epub 正文 fragment 截取）

> **状态：未注册切片（没有 case.json，也没有 golden.json）。**
> 原因不是偷懒：本切的 oracle 是 jsoup 1.16.2 的 DOM 行为，上游实现是 Kotlin
> （app/src/main/java/io/legado/app/model/localBook/LocalBookSemanticHtml.kt:53-114），
> 本仓现有 case 流程（apk2hap gen-golden + javac）只覆盖 Java 闭包；要给 Kotlin+jsoup 出 golden，
> 需要先决定「引 jsoup jar 跑 javac」是否允许。按「缺 golden 一律不验收」，本目录**不计入切片池**，
> 门禁 discoverCases 读到没有 case.json 的目录会直接跳过（scripts/gate-harmony-slice.mjs:332-334）。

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

## 三条实现前实测结论（本切的口径依据）

- **a) 实测**（外部权威源码，非本仓推导）：jsoup 1.16.2 Evaluator.java 中
  Evaluator.Id.matches 是 id.equals(element.id())，**大小写敏感、不 trim**；
  Evaluator.AttributeWithValue.matches 是 hasAttr(key) && value.equalsIgnoreCase(attr(key).trim())，
  **大小写不敏感 + 值 trim**。Element.getElementById 走 Collector.collect 取第 0 个（文档序）。
  所以 findByIdOrName 的两条路径必须用不同比较（本端已分开）。
- **b) 推导，非实测**：Node 侧实测不可行——entry/oh_modules/@ohos/htmlparser2 是 HAR 目录
  （build-profile.json5 + BuildProfile.ets + 空 libs/），oh-package.json5 的 main 指向
  src/main/ets/esm/index.js 而该目录不在包内，bun 直接 Cannot find module。
  依据 DomBridge.js:55-68 的选项集合（decodeEntities/lowerCaseTags/lowerCaseAttributeNames/
  recognizeSelfClosing，无 HTML5 树构建选项）推断：htmlparser2 **不合成**缺失的 html/body，
  上游 Jsoup.parse 永远合成 body()。
  残差：本端以 root 充当 body，上游以合成 body；差异仅出现在缺 body 的畸形 xhtml 上（fixture f5）。
- **c) 推导**：prettyPrintBlockNewlines（lib/jsoup/BlockNewline.ets:1078-1082）完全重 tokenize +
  重序列化，输入里的排版空白被丢弃后按 jsoup 布局重建。因此 DOM 侧序列化固定 prettyPrint=false
  （outerHtmlOf 第二参数）不会让上游 prettyPrint=true 的排版空白进入纯文本结果；
  golden 若红，只可能是 token 内容差异（大小写/实体/自闭合），不是空白口径差。

## 算例（spec.json）

6 个 fixture 覆盖：单层 id 截取 / name 属性回退（含 trim 与大小写）/ 嵌套上溯 / display:none /
缺 body 兜底 / id 全缺失不截。逐条期望语义写在 spec.json 的 expect 字段，**不是 golden**。

## 失效范围（C 类替身，需同步登记 docs/known-deviations.md）

1. body 缺失 → root 充当 body（推导结论见 b，差异仅在畸形 xhtml）。
2. DOM 解析抛错 → 回落 service/epub/EpubFragmentText.cutChapterBodyText 文本级替身；
   该替身的三条已知偏差写在其文件头，调用方只认 cutChapterBodyHtml 一个入口。
3. 序列化走 HTML 模式（剥 XML 声明）→ 与上游 Jsoup.parse 同语义；若将来改成 xmlMode，
   标签大小写/实体/自闭合会与上游分叉，届时本 case 的 c 条结论失效。

## 生成 golden 的两条路径（待裁定）

1. Java + jsoup 1.16.2 jar：写 Main.java 直接调 Elements/Element 复现上游 53-114，走 apk2hap gen-golden（lang=jvm）。
   需要 jsoup jar 与允许 javac。
2. 下游纯文本链 oracle：用上游同语义的 DOM 截取结果过 prettyPrintBlockNewlines + plainText，
   比最终纯文本（对同一 fixture 上游 jsoup 版本 vs 本端）。这只证明「文本等价」，不证明 DOM 等价。

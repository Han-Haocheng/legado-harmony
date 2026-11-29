# epub-book-info — 本地书 EPUB 导入：书名 / 作者 / 简介

上游：`app/src/main/java/io/legado/app/model/localBook/EpubFile.kt` 的 `upBookInfo()`（L266–292，27 行）
及它直接读的 `Metadata.getFirstTitle()` / `Author.toString()` / `StringUtil.isBlank()`。

补的缺口：产品树 `harmony/entry/src/main/ets/service/EpubBookParser.ets:144` 自称「同步子集」——只做了
`intro` 的一支，作者与封面「待补」，因此 EPUB 导入后作者为空、简介缺失。本切片把 `upBookInfo()` 的
**书名 / 作者 / 简介**三支与 `epubBook == null` 的异常支逐字转写并用 golden 证明。封面见 §5。

## 1. 判据结果（2026-11-29 实测）

```bash
# cwd = harmony/
$HOME/.local/bin/apk2hap gen-golden --lang jvm \
  --src $PWD/.tmp-work/refs/m1/epub-book-info/closure-min \
  --main $PWD/.tmp-work/refs/m1/epub-book-info/closure-min/Main.kt \
  --out out/case/epub-book-info/golden --json
node --experimental-strip-types cases/epub-book-info/src/replay.ts > out/case/epub-book-info/actual.json
$HOME/.local/bin/apk2hap verify-fidelity \
  --golden cases/epub-book-info/golden.json \
  --actual out/case/epub-book-info/actual.json --json
```

| 项 | 值 |
|---|---|
| verdict | **PASS**（`pass: true`） |
| fidelityPct | **100** |
| sameItems / totalItems | **66 / 66**（`noItems: false`，不是假通过） |
| sameScenarios / totalScenarios | 19 / 19 |
| missingScenarios | **0** |
| gen-golden | `stable: true`、`runs: 2`（两次 stdout 逐字节一致）、`compile.durationMs: 5749`（javac 697 + kotlinc 5052）、`javaFiles: 15` / `kotlinFiles: 4` |
| adapt-arkts | 1 文件、**残留 0 处**、rc=0 |
| 编译器 | `javac → kotlinc` 混合两遍（Kotlin 主类 + 真实 Java 源） |
| case CLI | `counts={pass:5, warn:0, fail:0, skip:0}`、rc=0（prepare/golden/replay/fidelity/adapt 全 PASS） |

## 2. 上游语义（逐字照抄的 2 块）

| 文件 | 块 | 行 | 行数 | blockSha256（前 16） |
|---|---|---|---|---|
| `EpubFile.kt`（433 行） | `upBookInfo` | 266–292 | 27 | `ad93ce1b6025223d` |
| `StringExtensions.kt`（209 行） | `String?.isXml()` | 69–73 | 5 | `7ac882c6ffb4193a` |

两块的完整 sha256、fileSha 与关键片段（`metadata.firstTitle`、`replace(".epub", "")`、`"^, |, $".toRegex()`、
`Jsoup.parse`、`书籍导入异常`）由 `prepare.mjs` 在拷闭包前**逐块校验**，块变了直接 fail（exit 2），
不会静默转写一个已经变形的上游。

闭包里 **11 个真实 Java 源**（`Metadata.java`、`Author.java`、`Relator.java`、`Date.java`、`Identifier.java`、
`MediaType.java`、`MediaTypes.java`、`epub/PackageDocumentBase.java`、`epub/DOMUtil.java`、
`epub/PackageDocumentMetadataReader.java`、`util/StringUtil.java`），共 **2706 行**。真实源里 **stub 数 0**；
随附的 5 个替身（`Book` / `EpubBook` 字段裁剪、`org.jsoup.*` 抛异常、`android.util.Log` 只吞日志参数）
都只做**边界**、不改任何一条语义，逐条见 §5。为什么前三支必须真源：`upBookInfo` 的三条语义全在 Java 侧的 getter 里——

1. `book.name = metadata.firstTitle`：`Metadata.getFirstTitle()`（L138–148）遍历 `titles`，返回**第一个
   `StringUtil.isNotBlank` 的元素，且原样返回不 trim**；全空返回 `""`。
   `isBlank`（L70–80）逐字符用 `Character.isWhitespace`（**不是** `String.trim()` 的空白集合）。
2. `book.author`：**只取 `authors[0]`**，`authors[0].toString()` 后套 `"^, |, $".toRegex()` 去掉行首/行尾的
   `", "`。`Author.toString()` = `lastname + ", " + firstname`；单参数构造 `Author(singleName)` 等价于
   `Author("", singleName)`，故单作者时 toString 尾部多一个 `", "`，正好被正则吃掉。**上游没有 join**。
3. `book.intro`：**只取 `descriptions[0]`**，`desc.isXml()` 走 `Jsoup.parse(...).text()`，否则原样写入；
   `descriptions` 为空则 `intro` 保持原值（不写任何回退文案）。
4. `epubBook == null`：`eFile = null`、`book.intro = "书籍导入异常"`，**name/author 完全不改**，
   **不调用 `upBookCover()`**（`coverCalls` 必须为 0）。

**14–19 号场景再往前走一步**：它们**不手 New `Author`**，而是喂真实 OPF 文档、由 harness 反射调用
`PackageDocumentMetadataReader.readMetadata` / `readCreators` / 私有 `createAuthor`，让 golden 钉住
「OPF 里的 `dc:creator` 文本 → `DOMUtil.getTextChildrenContent` 的 `String.trim()` →
`lastIndexOf(' ')` 切分 → `Author.toString`」整条链。因此闭包里必须同时放 `DOMUtil.java` 与
`PackageDocumentMetadataReader.java`（真实源，不是替身）。两个实现细节被实测踩到、已固定在 harness 里：
`DocumentBuilderFactory` 必须 `isNamespaceAware = true`（上游全用 `getElementsByTagNameNS` 定位，非感知模式下
`namespaceURI` 恒为 null，`readMetadata` 会静默返回空 `Metadata`）；OPF 的 `xmlns` 属性必须闭合，
否则 DOM 解析直接抛 `SAXParseException`。反射按「方法名 + 签名」定位，上游改名会直接抛异常而不是静默跳过。

## 2.1 证据边界（必读）

- golden 是**真编译真运行**产出的：javac 先编 11 个真实 Java 源（累计 15 个 `.java`），kotlinc 再带 `-classpath` 编 `Main.kt` 并跑两次
  逐字节比对。不是手写期望值。
- `src/replay.ts` 是 Node 重放 `src/epubBookInfo.ts`，它证明的是 **TS 语义等价**，
  **不是 ArkTS 运行时等价**（`harmony/docs/PIPELINE.md` 硬性规则 8）。
- 封面**二进制字节不入 golden**：golden 里只有 `coverCalls` 计数（0 / 1），没有图片数据。
- 输入是构造的 `Metadata` 对象，**不是真实 EPUB 文件**：ZIP 解析 / `EpubReader` 打开链路不在本切片（§5）。

## 3. 场景与项数（19 场景 / 66 项）

| # | 场景 | 断言 |
|---|---|---|
| 01 | firstTitle 非空 | `name=三体`、`author=刘慈欣`、`intro=科幻小说`、`coverCalls=1` |
| 02 | 元数据全空 | `name=无名`（originName 去 `.epub`）、`author=`、`intro=null` |
| 03 | originName = `a.epub.epub` | `name=a`：Kotlin `String.replace` 是**全部替换** |
| 04 | titles 全空白（`""`/`"  "`/`"\t"`） | `firstTitle=""` → name 走 originName |
| 05 | titles 首个空白、次个 `" 红楼梦 "` | `nameLen=5`：取首个非空白且**不 trim** |
| 06 | 多作者 `["甲","乙"]` | `author=甲`、`authorLen=1`：只用 `[0]`，不 join |
| 07 | `Author("三","张")` | `author=张, 三`、`authorLen=4`：内部逗号保留 |
| 08 | 多简介 `["第一段","第二段"]` | `intro=第一段`：只用 `[0]` |
| 09 | descriptions 为空 | `intro=原简介`：不写回退文案 |
| 10 | `epubBook=null` | `eFile` null、`intro=书籍导入异常`、name/author 不改、`coverCalls=0` |
| 11 | 描述为空串 `[""]` | `introLen=0`：非空列表就写回，被清成空串而非 null |
| 12 | `Author("","")` | `authorLen=0`：toString `", "` 被行首正则吃掉 |
| 13 | 简介 `"<未>完"` | `isXml=false`（结尾不是 `>`）→ 原样写入，len 4 |
| 14 | `dc:creator` = `刘慈欣`（**真跑上游 reader**，非手 New） | `creators=1`、`firstname=`（空）、`lastname=刘慈欣`、`toString="刘慈欣, "`、`author=刘慈欣`、`coverCalls=1` |
| 15 | `dc:creator` = `张 三` | 只切**最后一个**空格：`firstname=张`、`lastname=三`、`toString=三, 张`、`author=三, 张` |
| 16 | `dc:creator` = `J. K. Rowling` | `firstname=J. K.`、`lastname=Rowling`、`toString=Rowling, J. K.`、`author=Rowling, J. K.` |
| 17 | `dc:creator` = `张三 `（尾部空格） | `getTextChildrenContent` 已 trim → `creators=1`、`lastname=张三`、`author=张三`（不是 `张三, `） |
| 18 | `dc:creator` = `"   "`（全空白） | `createAuthor` 返回 null → `creators=0`、`author=原值`（**不改写**）、`name=空白`（走 originName） |
| 19 | 两个 `dc:creator`（`甲 一`、`乙 二`） | `creators=2`（保序全收）、`first=一, 甲`、`second=二, 乙`、`author=一, 甲`（只用 `[0]`） |

## 4. 复现（cwd = `harmony/`）

```bash
node cases/epub-book-info/prepare.mjs --refs $PWD/.tmp-work/refs      # 建闭包 + 块 sha 校验，rc=0
$HOME/.local/bin/apk2hap case --case $PWD/cases/epub-book-info \
  --refs $PWD/.tmp-work/refs --json                                    # 5 阶段全跑
```

`prepare.mjs` 输出 `{"ok":true,...,"realJavaFiles":11,"upstreamLines":2706,"blockLines":32,"glueFiles":7,
"jsoupBranch":"not-transcribed"}`。

golden 复算（不覆盖现有 `golden.json`）：把上面的 gen-golden 换成 `--out out/case/epub-book-info/golden-recheck`，
`sha256sum` 应与 `cases/epub-book-info/golden.json` 一致（当前
`bd46026e1f1e77009ff796060322b1f4406b776216a8693bf5842afb8a1d0875`，3687 B，19 场景 / 66 项）。

## 5. 转写面（重要）

以下项目**未转写**，**没有 golden 覆盖**，不要按 §3 的数字推断它们已被证明：

| 未转项 | 上游位置 | 为什么不转 / 落在哪个分支 |
|---|---|---|
| `upBookCover(fastCheck)` 封面提取 | `EpubFile.kt:242–264` | 依赖 `android.graphics.Bitmap` / `BitmapFactory` / `java.io.File` 写出图片，属平台文件与位图能力，不是纯数据逻辑；闭包里只留 **`coverCalls` 调用计数替身**。`upBookInfo` 里「非 null 分支会调封面」这条**调用关系**有断言（01–09、11–19 记 `coverCalls=1`，10 记 0），**封面内容本身无证据**。 |
| `epubBook` 的打开链路 `readEpub()` / `EpubReader` / ZIP 解析 | `EpubFile.kt:88–94` 等 | 需要 epublib 的 reader 与 ZIP 流；本切片的 `EpubBook` 只保留 `metadata` 字段，由 harness 直接构造。README §3 的场景因此**不从真实 .epub 文件读**。 |
| `descriptions[0].isXml() == true` → `Jsoup.parse(...).text()` | `EpubFile.kt:285–289` | jsoup 不在闭包内。闭包里的 `org.jsoup.Jsoup#parse` 是**显式抛异常**的边界替身（`UnsupportedOperationException("jsoup 不在闭包内：XML 简介分支不在转写面")`），`src/epubBookInfo.ts` 的 `jsoupParseText` 同样抛。**这条分支在 golden 与 replay 里都不可能被走过**，也就不可能假通过。场景 11/13 覆盖的是 `isXml=false` 的两条路径（`""`、`"<未>完"`）。 |
| `authors[1..]` / `descriptions[1..]` | —— | 上游只取 `[0]`，「多作者合并」在 `upBookInfo` 里**根本不存在**（不 join）。列在此处以防误判为漏转：场景 06/08 正是证明后续元素不参与。 |
| `Metadata` 的 `contributors` / `dates` / `language` / `format` / `identifiers` | `Metadata.java` | `upBookInfo` 不读这些字段，转写面外。闭包放真源只是为了 `titles`/`authors`/`descriptions` 的 getter 行为真实。 |
| `Book` 落库（`BookRepository` / DAO / `import` 事务） | `Book.kt` + 仓库 | 写库链路属上层服务，不在本切片；`Book` 在闭包里只保留 `name`/`originName`/`author`/`intro`/`bookUrl` 5 个字段。 |

**替身与裁剪清单（全部落在 `prepare.mjs` 的 GLUE 与 `SLICES` 里，可审计）**：
`EpubFile` 被剪成「`upBookInfo` 真身 + 公开 companion `eFile` + 可写 `epubBook` + `coverCalls` 计数 的壳」；
`Book` 剪成 5 字段；`EpubBook` 剪成 `metadata` 单字段；`StringExtensions.kt` 只留 `isXml`；
`org.jsoup.Jsoup` / `org.jsoup.nodes.Element` 是**抛异常**的边界替身；
`android.util.Log` 是**吞参数**的边界替身（`e/d/i/w` 全部返回 0）——上游 `PackageDocumentMetadataReader`
只把它当日志出口（:41/:173/:203），日志内容不进 `Metadata`、不进 `Author`，故不影响任何一条断言。
一句话口径：**`coverCalls` 与 `epubBook` 的可写性是替身，`upBookInfo` 的三支语义是转写。**

## 6. 手算推导链（不是照着 golden 抄）

1. **name 的三步**：`name = firstTitle` → `isEmpty()` 才回落到 `originName.replace(".epub","")`。
   Kotlin 的 `String.replace(CharSequence,CharSequence)` 替换**所有**出现，所以 `a.epub.epub → a`（场景 03）；
   若照 JS `replace(string)` 只替换首个，会得 `a.epub` —— 转写里显式用 `replaceAll`，这是本切片唯一的语义陷阱。
2. **firstTitle 的空白判定**：`isBlank` 走 `Character.isWhitespace`，故 `"\t"` 与 `"  "` 都 blank（场景 04）；
   而 `" 红楼梦 "` 含非空白字符 → 非 blank → **原样返回**，长度 5（场景 05）。不 trim 是上游既定行为，不修。
3. **单作者**：`Author(单名)` 等价于 `Author(firstname="", lastname=单名)`，toString 的字段序是
   `lastname + ", " + firstname`，故得 `"刘慈欣, "`（尾部多一个 `", "`，lastname 存名字、firstname 空）。
   正则 `", $` 吃掉尾部两字符 → `"刘慈欣"`（场景 01/06）。
4. **双字段作者**：`Author(firstname="三", lastname="张")` → `"张, 三"`，首尾都不匹配 `^, ` / `, $`
   → 内部逗号保留，len 4（场景 07）。
5. **全空作者**：`Author("","")` → `", "`。`^, ` 命中开头两字符 → 替换为空 → len 0（场景 12）。
   正则里的量词/锚点顺序不影响结论：`", "` 长度 2，`^, ` 正好整串吃掉。
6. **多作者不合并**：`authors` 长 2 时上游只读 `[0]`，第二个作者不进入任何输出（场景 06 只有 `author=甲`）。
7. **简介两支**：`descriptions` 非空即写回 `[0]`；`isXml` 为 false 走原样（场景 08/13）。
   `""` 是非空列表元素 → 写回空串，`introLen=0`（场景 11）；`descriptions` 本身为空 → 整个 `if` 不进，
   `intro` 保持原值 `原简介`（场景 09）。**不写任何「暂无简介」回退文案。**
8. **异常支**：`epubBook == null` 时先 `eFile = null` 再写 `intro = "书籍导入异常"`，`else` 分支整体不进，
   故 `name`/`author` 保持调用前的值、`upBookCover` 不被调用（`coverCalls=0`，场景 10 同时断言
   `eFileBefore=epub://10` 与 `eFileAfter=null`）。**不发明兜底书名。**
9. **dc:creator 单名**（场景 14）：OPF 里 `刘慈欣` → `getTextChildrenContent` 取纯文本 → `createAuthor` 里
   `lastIndexOf(' ')` 得 -1 → `Author("刘慈欣")` 等价于 `Author("", "刘慈欣")` → toString `"刘慈欣, "` →
   正则 `, $` 吃掉尾部两字符 → `author=刘慈欣`。这条链证明作者元**不是手 New 的**，golden 钉的是上游 reader 的真实现。
10. **dc:creator 带空格**（场景 15/16/19）：只在**最后一个**空格处切——`张 三` → first=`张` / last=`三`；
    `J. K. Rowling` → first=`J. K.` / last=`Rowling`。toString 是「姓, 名」，故得 `"三, 张"`、`"Rowling, J. K."`；
    `^, ` 与 `, $` 都不匹配（逗号不在首尾），**内部逗号原样保留**。
11. **空白与尾部空格**（场景 17/18）：`getTextChildrenContent` 返回前做 `String.trim()`，`"张三 "` 等价于
    `"张三"`（单名，toString `"张三, "` → `作者=张三`）；`"   "` trim 后为 `""`，`StringUtil.isBlank` 为真 →
    `createAuthor` 返回 null → `authors` 为空 → `book.author` **保持原值**（场景 18 的 `author=原值`）。

## 7. 未验证的风险

- **ArkTS 运行时等价未验证**：`store-only/epubBookInfo.ts` 过的是 `adapt-arkts` 静态检查（残留 0）+ Node 重放；
  真机/模拟器不可用（`KVM device not found`），没有在 ArkTS 运行时里跑过。PIPELINE 硬性规则 8 明确要求区分这两件事。
- **真实 EPUB 文件未走**：`Metadata` 是构造的，epublib 的 ZIP 解析与真实文件里的异常形态（半截文件、非法 OPF）
  不在本切片证据范围内；接产品时由 Lead 的 L5/L6b 阶段兜底。
- **XML 简介分支仍是空白**：真实书源里 `descriptions[0]` 带 HTML 是常见形态，该分支当前**必然抛异常**，
  产品接入前需另立切片（jsoup 或 UTF-8 轻量文本抽取）补上，否则一类书会导入失败而不是「简介缺失」。
- **封面**：完全未转，产品树 `EpubBookParser.ets` 的封面路径仍保持原样，不因本切片而改变。

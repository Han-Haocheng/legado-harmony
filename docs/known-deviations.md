# 已知偏差登记（known-deviations）

树 sha：`harmony/feat-m1`（2026-11-29 新增两条切片后，本批提交前 tip `d30ddb7c1`；历史快照 `ohos7 @ 32306b39d` 见下方各节）｜2026-11-29 追加 C 类「平台替身」共 **5 条**（EPUB 3 条 + `book-source-repository` / `save-marking-usecase` 2 条）与 **1 条「共享桩缺陷（跨切片，已修 2026-11-29）」**｜日期：2026-11-28（12:2x 追加「保真缺陷」「方法论」；12:3x 追加「跨语言语义差：javac 对拍审计」）｜状态：**逐条带命令或文件，可复算**｜依据：`docs/arkts-three-layer-spec.md` §5（"偏差登记"）、`harmony/AGENTS.md` §2

## 这份文件是什么

`arkts-three-layer-spec.md` §5 要求把移植过程中的两类偏差（**照抄上游 bug** / **故意不照抄**）登记成一份全局文件；此前一直缺（§5 原文写"该文件尚未建立：登记第一条真实偏差时创建"）。本文件即该落点，按模块分节。

登记口径：

- **类别**：偏差四档 `照抄上游 bug` / `故意不照抄` / `派单口径差异` / `平台替身`（第四档 2026-11-29 新增：上游能力在鸿蒙不可用而换实现，必须写清「可证范围」与「失效范围」，且不得把替身行为写成上游语义）；**「保真缺陷（已修正）」单独一节**，不混进偏差（缺陷不是偏差，混登会掩盖曾经不等价的事实）；环境差异（drvfs、工具链）不是语义偏差，单列在「环境与工具链」节并明确标注。
- **每条都要能追到命令或文件**：写成"据说""印象里"的不进本表。
- **登记不等于放行**：照抄上游 bug 的条目必须在 golden 里钉住该行为（否则等价性无从证明）；故意不照抄的条目必须写清"改什么、理由、是否已进产品"。
- 本表只登记**已发生且可取证**的条目；未验证的一律标「待验证」。

三列骨架（以下各节同一形状）：**偏差 | 类别 | 证据与理由**。

---

## modules/book（`:modules:book`）

| 偏差 | 类别 | 证据与理由 |
|---|---|---|
| 派单文本曾把包名写成 `io.legado.app.lib`；实际是 `me.ag2s` | 派单口径差异 | 实测路径与包名：`cases/epub-string-util/README.md:31` 记 `modules/book/src/main/java/me/ag2s/epublib/util/StringUtil.java`（`me.ag2s.epublib.util`）；`cases/umd-reader/README.md:29-30` 记入口 `modules/book/src/main/java/me/ag2s/umdlib/umd/UmdReader.java` 并注明「`:modules:book` 的 namespace 是 `me.ag2s`，与根 `AGENTS.md` 记载一致」。反证：全树检索 `io.legado.app.lib` **0 命中**（本会话对 `harmony/` 全量 `grep`），即该误写只存在于派单文本、仓内无留痕；两个切片各自按实路径取证（`case.json` 的 `upstream.paths` 亦为 `me/ag2s/...`） |
| `extract-closure` 不把 `Relator.java` 计入 Metadata 闭包，`javac` 报「找不到符号」；prepare 按上游真实源码补入 | 派单口径差异（工具缺口，不是替身） | `cases/epub-metadata/README.md:53`：`Author` 以 `Relator` 作字段类型与静态成员（`Relator.AUTHOR`/`byCode`），抽取器不计入 include，`javac` 实测 **7 处**「找不到符号」；`cases/epub-metadata/prepare.mjs:20-28` 把 `domain/Relator.java` 追加进闭包，并写明是真实源码。sha 取证：`sha256sum modules/book/src/main/java/me/ag2s/epublib/domain/Relator.java` 与闭包内副本同为 `7f906b9a5cf481dfe2cba5e668a452155d56013a6ae0a7d2660553b94982d5cb`（本会话于 `harmony/.tmp-work/facts-docs2/refs/epub-metadata/closure/.../Relator.java` 复算），闭包内 `stubFiles=0` |
| `StringUtils.compress` 在 gzip `finish/close` 之前就取 `ByteArrayOutputStream`，导致 `unCompress` 必抛 `EOFException`：**照抄** | 照抄上游 bug | `cases/string-utils/README.md:82` 记录实测 `b64len=16`、`b64=H4sIAAAAAAAA/w==`；golden 的 `s13_gzip_roundtrip` 钉住 `compressed=success b64len=16 … roundtrip=failure`（`cases/string-utils/golden.json`，与 `actual.json` 逐项相同，fidelity 77/77 项、15/15 场景）；harness `cases/string-utils/harness/Main.kt:101-113` 只记开关与 base64 长度，不覆盖真实往返；重放侧以能力注入复刻 JVM 语义：`cases/string-utils/src/replay.ts:54-56` 对「10 字节头 + 无 trailer」抛 `Error("EOFException: …")` |
| `ChineseLineBreaker` 的单字符超宽、悬挂行超宽等怪癖：**照抄** | 照抄上游 bug | `cases/chinese-line-breaker/README.md:36`：`s03_overflow_single` 单字符比行宽还宽时上游**先产一条零宽行**再补一行（`starts=[0,0,1]`、`wpx=[0,100]`）；`:47`：`s14_hang` 全角标点留本行、**行宽超出右边界**（`wpx=100,300`）；`:125-127` 复述同一口径。该 case 今日门禁 PASS、fidelity 205/205 项 / 19/19 场景 |
| EPUB 媒体类型：产品旧内联表是**有损副本**（JPG 缺 `.jpeg`、XHTML 靠特判补扩展名），已按 case 真源修正为上游行为 | 故意不照抄（修正产品旧实现偏差，不是偏离上游） | 旧实现：`git show HEAD^:harmony/entry/src/main/ets/service/epub/EpubBookAssembler.ets` 的 `MEDIA_TYPE_DEFS` 只有 `new MediaTypeDef('image/jpeg', '.jpg')`（L306），无 `.jpeg`；新实现 `harmony/entry/src/main/ets/lib/epublib/MediaTypes.ets:118` 为 `new MediaType("image/jpeg", ".jpg", [".jpg", ".jpeg"])`。对拍口径：`cases/epub-media-types/README.md:65-68` 记「39 条输入语料对拍旧表与新表，唯一差异是 `.jpeg`（`book.jpeg`/`cover.JPEG`：旧 `application/octet-stream` → 新 `image/jpeg`，即上游行为），其余扩展名/大小写/点号前缀/目录前缀/未知/空串/无扩展名全部一致」。注意：**39 条对拍本身由切片作者实测，本轮未重跑**（旧表已随 `5ff6b70f5` 删除，无法原地对拍），本轮只复核了「旧表无 `.jpeg` / 新表有 `.jpeg`」这一条差因 |

## 产品树（`harmony/entry`）

| 偏差 | 类别 | 证据与理由 |
|---|---|---|
| `ChineseLineBreaker.ets` 整文件替换后，旧手工移植把 Float32 累计退化成 f64 的行为**不再保留**；新版恢复 `Math.fround`，断行位置可能变化 | 故意不照抄（产品旧实现偏差，按上游行为修正） | 替换提交 `ee6642a1f`（284+/295−）；两侧 sha 相同：`6435d03d8b328f1b57e07c038a557096e13864827592fe103a523ee13599955b`（产品 `.ets` 与 case `src/store-only/chineseLineBreaker.ts`，17 879 B 各一份，逐字节相同）。行为差异与风险：**无真机证据**，见 `facts/product-integration-2026-11-28.md` §1「行为变化与待验证」 |
| `upBookInfo` 的 XML 简介分支走 `htmlToText` 平台替身，**不是 jsoup 等价** | 平台替身（C 类，2026-11-29） | 上游 `app/src/main/java/io/legado/app/model/localBook/EpubFile.kt:266-292` 的 `if (desc.isXml()) Jsoup.parse(descriptions[0]).text() else desc`（锁定版本见 `gradle/libs.versions.toml:48`：`jsoup = "1.16.2"`，同行注释「不要更新版本」；本条目下文引的行号即取自该 jar 的 sources）；产品 `harmony/entry/src/main/ets/service/EpubBookParser.ets` 的 `htmlToText()`（函数上方注释已标「平台替身，非 jsoup 等价」）。差异四条：①不建 DOM，单遍 `/</?[^>]*>/g`→空格，`<script>`/`<style>` 内容**被保留**；②只解 `&amp; &lt; &gt; &quot; &#39;` 五个实体（`&amp;` 最后解），不解数字实体；③块级/`<br>` 边界：锁定版 jsoup 1.16.2 的 `Element.text()` 只在**块级元素或 `<br>` 边界**补一个 `U+0020`（`nodes/Element.java:1361-1368`），**不是换行**（`\n` 只出现在 `wholeText()`，`Element.java:1390-1401`），所以差异是替身**多**空格而非「少一个空格」：`a<b>b</b>c` jsoup→`abc`、替身→`a b c`；而 `<p>one</p><p>two</p>` 与 `one<br>two` 两侧同为 `one two`。④空白折叠：jsoup 的 `isActuallyWhitespace` = `' '` `\t` `\n` `\f` `\r` **`U+00A0`**（`internal/StringUtil.java:205-206`），并**保留 `U+3000`**（`<p>x</p>\u3000<p>y</p>` → `x 　 y`）；替身用 JS `\s`（含 `U+3000`、`U+FEFF`）折叠，故这条的偏差是「替身多折了全角空格」，不是「jsoup 只按 ASCII 空白归一」。实跑证据（`jsoup-1.16.2.jar` + JDK 27；与上游 Android 运行时同版本，不构成运行时等价证明）：`harmony/.tmp-work/author-check/jsoup-probe-out.txt`。**可证范围**：只有「给定 html → 给定纯文本」这条映射本身，**无 golden**。**失效范围**：含 script/style、含五个之外实体或数字实体、多块元素的简介。**未覆盖说明**：`harmony/cases/epub-book-info/src/epubBookInfo.ts` 的 XML 分支是显式 throw（「未转写：XML 简介分支需要 jsoup」），故该分支无 golden，产品行为完全由本替身提供；收口路径是另开切片转写 jsoup 简介分支后替换替身 |
| PDF 页数 `pageCount` 是静态字节扫描替身，上游是 `PdfRenderer.pageCount` | 平台替身（C 类，2026-11-29） | 上游 `app/src/main/java/io/legado/app/model/localBook/PdfFile.kt` 用真渲染器计数；鸿蒙 SDK 无 PDF 渲染/解析 API，且 `@ohos.zlib` 的 `inflate*` 全返回 Promise 而 `pdfUpBookInfo` 必须同步，故 `harmony/entry/src/main/ets/service/PdfPageCount.ets`（文件头注释即本条口径）改为纯静态扫描：明文 `/Type /Pages` 后 1KB 内最大 `/Count` → 无则数 `/Type /Page` 对象 → 明文无页树时解 `/Type /ObjStm` 流后重跑 → 仍推不出给 `-1`（等价上游 `pdfRenderer == null` 的错误路径）。**可证范围**：仅 `harmony/cases/pdf-book-parser/pagecount-oracle.mjs` 的「给定字节 → 给定页数」样本；`parseChapters`/`upBookInfo` 是转写，**页数不是转写**，不计入转写覆盖率。**失效范围**：加密 PDF（`/Encrypt` → `-1`）、页树跨多个对象流分片、线性化顺序异常。硬边界：校验 zlib 头、单流 ≤8MB、块/符号/对象流有显式上限、畸形输入抛错由 `PdfBookParser` 的 catch 折成 `-1` |
| 作者被反序成「lastname, firstname」，**照抄** epublib 语义，勿「修好」 | 照抄上游 bug（语义如此，非缺陷） | `modules/book/src/main/java/me/ag2s/epublib/epub/PackageDocumentMetadataReader.java:180-196` 按 `lastIndexOf(' ')` 把 `dc:creator` 拆成 firstname/lastname，`domain/Author.java:49-51` 的 `toString()` = `lastname + ", " + firstname`，再由 `EpubFile.kt:266-292` 的 `.replace("^, |, $".toRegex(), "")` 收尾。结果：`刘慈欣`→`刘慈欣`、`张 三`→`三, 张`、`J. K. Rowling`→`Rowling, J. K.`、`张三 `（尾空格）→`张三`、全空白 creator 因 `StringUtil.isBlank` 直接 `return null` 不入列。这是 epublib 的「Last, First」语义；改成原文顺序即为偏离上游 |
| `readMetadata` 在 OPF 解析异常时 `catch` 后返回**空 metadata**，导入继续；上游是异常向上抛、整本导入中止 | 故意不照抄（已知保真缺陷，**未修正**，待收口） | 上游：`EpubFile.kt:88-94` 的 `epubBook` 惰性 getter → `:110-124` `readEpub()`（`runCatching{…}.getOrThrow()`，OPF 解析失败即抛）→ `:266-292` `upBookInfo()`；调用点 `LocalBook.kt:287/292`（在 `bookDao.insert` 之前）。产品：`harmony/entry/src/main/ets/service/EpubBookParser.ets` 的 `readMetadata`（`catch` → `return new EpubMetadata()`）。差异面：①畸形 OPF 时本端照常入库（name 回落文件名、author/intro 空），上游整本导入失败、不留记录；②上游「`epubBook == null` → `intro = 书籍导入异常`」与「抛异常 → 导入中止」两条路径，在本端被折成同一种「空 metadata」。收口方向：让 `upBookInfo` 把异常交给导入方（同上游 `getOrThrow`），而不是在这里补空值 |
| 首次导入（OPF 尚未解压）时 `name` 回落「文件名去 `.epub`」、`author`/`intro` 为空；补全只在导入事务后补 author/cover | 故意不照抄（已知保真缺陷，**未修正**，待收口） | 上游在导入**同一事务内**调 `upBookInfo()`（`LocalBook.kt:287`，`bookDao.insert` 之前），此时 `epubBook` 已能直接读本机文件（`EpubFile.kt:110-118` 的 `readEpubLazy`），故 `metadata.firstTitle`/`authors[0]`/`descriptions[0]` 当场写入（`EpubFile.kt:266-292`）。产品 `upBookInfo` 同步执行、不建解压缓存（`EpubBookParser.ets:250-264`：`dir.length === 0` → metadata 为空 → `name = originName.replaceAll(".epub","")`），补全只在 `ImportService.ets:138-166` 的 `enrichEpubInfo`，且只补 author/cover，**name/intro 不再回补**。可见差三条：①`dc:title` 与文件名不同的 EPUB 首次导入后书名是文件名；②`dc:description` 首次导入后 `intro` 恒为空；③**删掉 `dir>0` 守卫后新增的可见退化**：`dir==0` 时 `book.name` 会被 `originName.replaceAll(".epub","")` 覆盖调用方预设值——`LocalBook.ets:163` 先用 `analyzeNameAuthor(fileName)` 拆出 `nameAuthor.first`（`LocalBook.ets:373-416`，`NAME_AUTHOR_PATTERNS[1]` 对 `《三体》刘慈欣` 拆出 name=`三体`、author=`刘慈欣`），`:172` 再被 `upBookInfo` 用文件名覆盖成 `《三体》刘慈欣`。上游此时写的是 `dc:title`，两条路都不等于 `analyzeNameAuthor` 的结果，**但修前那条守卫会把 `analyzeNameAuthor` 的结果保留下来**，所以这是本次为对齐上游结构（else 分支无条件覆盖）所引入的可见变化，须随 ①② 的收口方向一并解决。收口方向：导入后再补一次 `upBookInfo`（那时缓存已就绪），而不是只补 author |
| `readMetadata` 按 **localName** 收 `title`/`creator`/`description`，丢了上游的 **DC 命名空间 + `<metadata>` 作用域**两道判据 | 故意不照抄（已知保真缺陷，**未修正**，待收口） | 上游 `PackageDocumentMetadataReader.java:35-66`：先 `getFirstElementByTagNameNS(documentElement, NAMESPACE_OPF, OPFTags.metadata)`（`<metadata>` 不存在 → 直接返回空 Metadata，不抛），再在**该元素内**用 `getElementsByTagNameNS(NAMESPACE_DUBLIN_CORE, DCTags.title/description)`（`:44-52`）与 `readCreators`（`:137-148`）取名——即「必须在 `<metadata>` 里」且「必须是 DC 命名空间」。产品 `harmony/entry/src/main/ets/service/EpubBookParser.ets` 的 `readMetadata` 在**整棵 OPF 树**上 `descendants(name)`（`service/epub/EpubBookAssembler.ets:210-219` 按**本地名相等**比较），而元素名在 `tokenizeXml` 里已被 `localName()` 去前缀（`EpubBookParser.ets:749/787/816`），于是 ①`dcterms:creator` / `opf:title` 这类非 DC 前缀的同名元素会被误收；②`<metadata>` 之外的同名元素也会被收（上游在 `<metadata>` 缺失时返回空 metadata）。**可证范围**：只有「本地名相等」这一条判据本身；**失效范围**：任何非 DC 命名空间的 `title`/`creator`/`description`、以及没有 `<metadata>` 包裹的 OPF。**无 golden 覆盖**：`cases/epub-book-info` 的语料只有「`<metadata>` 内 `<dc:*>`」一种形态（`harness/Main.kt:126-128` 手工拼 `<metadata><dc:creator>…`），全 case 检索 `dcterms` **0 命中**，命名空间与作用域两条判据都没有负例。收口方向：匹配时带 DC 命名空间（或至少限定到 `<metadata>` 子树），并补 2 条负例 golden（`dcterms:creator`、metadata 外的 `title`）。|

---

## 平台替身（C 类，切片级：2026-11-29 第二批）

> 本节只收**切片级**（`harmony/cases/` 内）的平台替身；产品树的 C 类仍登记在上一节。替身可信时 fidelity 也能 100%，那是自证，不等于上游语义。

| 偏差 | 类别 | 证据与理由 |
|---|---|---|
| `book-source-repository`：`SourceHelp`（spy）/ `TextUtils` / `Flow`·`Dispatchers` / `androidx.room` 注解四类替身；**`cnCompare` 用 `java.text.Collator` 而非上游 `android.icu`** | 平台替身（C 类，2026-11-29 第二批） | 桩清单：7 个边界桩（`BookSource` / `BookSourcePart` / **`SourceHelp` spy（只记 delete 入参）** / `StringHelpers` / `FlowExtras` / **`TextUtils`** / `BookSourceDaoStub`）+ 3 个共享桩（`_shared-stubs/room/Annotations.kt`、`coroutines/Flow.kt`、`coroutines/Scheduler.kt`），闭包不缩根（`cases/book-source-repository/README.md:13-17`）。**可证范围**：①`TextUtils.join` 与 Android 同语义（delimiter + `String.valueOf` 逐项，`README.md:107`）；②`SourceHelp` spy 只证「仓储层只转发、自己不动表」（`README.md:103`）；③`cnCompare` 在**全小写 ASCII** 分组上与码点序一致（`cases/book-source-repository/src/store.ts:149-152`，注释原文「本 case 的分组全为小写 ASCII，与码点序一致」）。**失效范围**：①删除行为本身、事务原子性、缓存 / `SourceConfig` 联动（spy 不是实现）；②`TextUtils` 除 `join` 外的成员；③**中文分组序无证据**——上游 `android.icu.text.Collator` 走 `ULocale.SIMPLIFIED_CHINESE`，替身是 `Intl.Collator("zh-CN")`，对中文 / 混合大小写 / 带重音串的排序不同，fixture 全 ASCII 所以这条差异**不被任何 golden 覆盖**（`README.md:106` 同句：「中文/混合大小写分组序不在证据内」）。 |
| `save-marking-usecase`：`GsonBridge` 替身的 `serializeNulls` 与真实 Gson 相反；`isBlank` 用 JS 空白类近似；`uuid` 用 `Math.random`；**并发去重不在 golden 覆盖** | 平台替身（C 类，2026-11-29 第二批） | ①**GSON**：共享替身固定 `serializeNulls=true`，`styleJson` 显式输出 null 键；真实 Gson 默认省略 null。**可证**：解析后语义等价（同值往返）；**失效**：**字节形态不同**，任何拿 `styleJson` 字符串做 sha / 落库迁移 / 字节级比对的场景都不等价（`cases/save-marking-usecase/src/store.ts:270` 注释；`README.md:108`）。②**isBlank**：用 JS 空白类近似 Kotlin `Char.isWhitespace`（28 码点口径）；语料只含 ASCII 空白，`U+00A0`/`U+2007`/`U+202F`/`U+3000` 无 golden（`src/store.ts:67`）。③**uuid**：`Math.random` 生成（`src/store.ts:255`），只断言形状 / 版本位 / 唯一性，**不是 CSPRNG**，不证明与上游 `UUID.randomUUID()` 等价。④**并发去重**：Mutex 替身 FIFO 且**无抢占**，两次并发 `save` 的可观察结果与顺序执行相同，故「并发双击去重」**不在 golden 覆盖内**（`README.md:104-105`；未验证清单第 3 条 `README.md:125-130`）。 |

---

## 共享桩缺陷（跨切片，已修 2026-11-29）

> 共享桩是全仓共用的语义替身（`cases/_shared-stubs/`）。它的缺陷按「影响面」登记，不按切片归属，避免每个受害者各记一条。

| 偏差 | 类别 | 证据与理由 |
|---|---|---|
| `cases/_shared-stubs/coroutines/Sync.kt` 的 `withLock` 曾**不是 `inline`**（2026-11-29 已修）：上游挂起点过不了 kotlinc，命中挂起点的 case 只能用局部 `stubs/Sync.kt`（`suspend inline`，语义不变） | 共享桩缺陷（跨切片，**已修正 2026-11-29**；不是偏差） | 共享桩原文 `cases/_shared-stubs/coroutines/Sync.kt:39`：`suspend fun <T> Mutex.withLock(block: () -> T): T`（无 `inline`）；真实 kotlinx 是 `suspend inline fun`，内联后块内挂起点才能继承协程上下文。触发面实测：`save-marking-usecase` 的 `saveMutex.withLock { … }` 块内含挂起点（`find` / `upsert`），直接引共享桩会报 suspension functions can only be called within coroutine body，故该 case 自落一份 `cases/save-marking-usecase/stubs/Sync.kt`，文件头（`:11-15`）写明「与共享桩的唯一差异：`withLock` 声明为 `suspend inline`」。**影响面（跨切片）**：本仓其余 case 只要在 `withLock` 块内出现挂起点，同样会红；这属**共享桩历史缺陷**（已于 2026-11-29 修正），不是某个切片的语义偏差。**已修（2026-11-29）**：共享桩改为 `suspend inline fun <T> Mutex.withLock(block: () -> T): T`（语义不变，只获得可内联），并删掉 `cases/save-marking-usecase/stubs/Sync.kt` 局部副本、该 case 改经 `manual-extractions.json` 引共享桩（另修了该 json 里 3 个上游桩的路径：切分后 `../../../app/…` 已失效，改用 `${UPSTREAM_ROOT}` 占位由 `prepare.mjs` 解析）。**判据（实测）**：`ARKTS_PORT_CASE_REFS=$PWD/refs apk2hap case --case cases/save-marking-usecase --json` → `pass=true`、`counts={pass:6,fail:0,skip:0}`、`fidelityPct=100`（42/42）；`grep -rl "coroutines/Sync" cases/` 共 2 个文件：本案 `manual-extractions.json`（真实引用，正是本次修法的目标）与 `_shared-stubs/coroutines/README.md`（文档示例），无第二份局部副本。**残留（与本条无关）**：`book-image-file-store` / `read-bookmark-delegate` / `coroutine` 各带自己的 `stubs/kotlinx_coroutines_sync.kt`（语义不同：ReentrantLock 版 / 最小空实现），从不引共享桩。 |

---
## 保真缺陷（已修正，不是偏差）

> 这一节与「偏差」分开：偏差是**有意**照抄或有意不照抄；缺陷是**当时没对齐、后来修了**。把缺陷登记成偏差会掩盖「曾经不等价」的事实，所以单列。
> 判定口径（本轮踩过）：**「按 Java `Char.isWhitespace` 口径」是错前提**——Kotlin 的 `Char.isWhitespace` 是 `Character.isWhitespace || Character.isSpaceChar`（**28 码点**），只按前者是 25 码点，属于漏实现，不是「换了个口径」。

| 项 | 类别 | 证据与理由 |
|---|---|---|
| `cast-markers` 的 `kotlinTrim / isBlank` 只按 `Character.isWhitespace`（25 码点），漏掉 `isSpaceChar` 独有的 `U+00A0`/`U+2007`/`U+202F`；另有第二根因：Java `Pattern` 量词按**码点**、JS 无 `u` 标志按 **code unit**，13 个 emoji 名字（26 unit / 13 码点）在 Java 匹配成功、原 TS 失败 | 保真缺陷（已修正；此前按「Java `Char.isWhitespace` 口径」登记属**判错**，本版改判为缺陷） | 对拍方式不是推断：**kotlinc 编译上游原文 vs 直接 `import` 本 case 的 TS，逐调用比较返回值**。修前/上游**四条反例**（`harmony/.tmp-work/ws-audit/{kt-out,kt2-out,ts-out,ts2-out}.txt`）：① `isValidName("\u00A0")` JVM `false` / 修前 TS `true`；② `isValidName("\u2007")` `false` / `true`；③ `isValidName("\u202F")` `false` / `true`；④ `markerText("\u00A0","")` JVM `<null>` / 修前 `<<\u00A0>>`。另一根因取证：`findMarkers("<<"+emoji×13+">>")` JVM 命中（探针 `astral13` 串长 323）/ 修前 TS `0`（不匹配）。修法：补齐三个码点（**不**改用 JS `trim()`/`\s`，它把 `U+FEFF` 当空白而 Kotlin 不当）；全部正则加 `u`/`gu` 使量词按码点计。修后：golden **231 项 / 17 场景**（原 210/16）、`fidelityPct=100`、`missingScenarios=0`、golden sha `caaac135fe5a8927…`（`cmp golden actual` 逐字节相同）；产品 `feature/reader/core/cast/CastMarkers.ets` **重新覆盖**为与 case store-only 逐字节相同、sha `19446f00f722ddc253c2c2e48c1aed3722b755f474f36112db170bc24f144dc6`，reach `arktsErrors=0`、`totalEts=650`；根因与修法的三列表见 `cases/cast-markers/README.md`「复核修订」节 |
| `EpubBookParser` 的 dc:title/creator/description 取值用 JS `trim()`，而上游是**两种**不同 trim 口径 | 保真缺陷（已修正，2026-11-29） | 上游两处口径不同：①`DOMUtil.java:161-176` `getTextChildrenContent` 末尾是 **`java.lang.String.trim()`**（只剥 `<= U+0020`，`U+3000`/`U+00A0` 都不剥）；②`StringExtensions.kt:69-73` `isXml()` 是 **Kotlin `trim()`**（`Char.isWhitespace` = `isWhitespace ∥ isSpaceChar`，`U+3000`/`U+00A0` 都剥）。修前产品两处都用 JS `trim()`：`<dc:title>　三体</dc:title>` 上游 `　三体` / 修前 `三体`；`<dc:creator>\u00A0</dc:creator>` 上游 `StringUtil.isBlank`（Java `isWhitespace`，NBSP 为 false）不丢弃 → author=`\u00A0` / 修前被当空白丢弃。`isXml()` 的偏差**不在** `U+3000`（两种口径都剥），而在 `U+FEFF`（JS 剥、Kotlin 不剥）与 `U+001C..U+001F`（Kotlin 剥、JS 不剥）。修法：`harmony/entry/src/main/ets/service/EpubBookParser.ets` 新增 `javaTrim`（`<= 0x20`）与 `kotlinTrim`（复用 `lib/jsoup/Utils.ets` 的 `Strings.isKotlinWhitespace`），`domTextChildrenContent`→`javaTrim`、`isXmlText`→`kotlinTrim`。证据：①**kotlinc 2.4.21 编译上游原文逐调用对拍**（`harmony/.tmp-work/author-check/TrimProbe.kts` → `kotlin-trim-out.txt`，2026-11-29T04:28:44Z）：`"\u3000x\u3000".trim()` → `x`（cps `U+0078`）、`"\u00A0x\u00A0".trim()` → `x`、`"\uFEFFx\uFEFF".trim()` → **3 字符**（cps `U+FEFF,U+0078,U+FEFF`）、`"\u001Cx\u001C".trim()` → `x`；同文件并列 `java.lang.String.trim()`（JDK 27，`JavaTrimProbe.java`）对同样输入的结果作对照：`U+3000`/`U+00A0`/`U+FEFF` 全保留、`U+001C` 剥掉——两组数字同时钉住「两种 trim 口径不能互换」。②`harmony/.tmp-work/author-check/check.ts` **20 条断言全 PASS**（`out.txt`，11/12/13/14b/15 钉 `U+3000`/`U+00A0`、16–18 钉 `isXml` 三个码点），但这批是**手写期望 + 产品镜像函数**，证据等级低于①。**修前状态**：「修前」指本批**未提交草案**（同一批作者链重写），不是线上发布状态——`harmony/entry` 从未提交过用 JS `trim()` 的 `EpubBookParser.ets` 版本。**未重跑** `cases/epub-book-info` 的 golden，编译与门禁由 Lead 统一做 |
| `upBookInfo` 的 `book.name` 只在已解压（`dir.length > 0`）时写入；上游 `epubBook != null` 即**无条件**覆盖 | 保真缺陷（已修正，2026-11-29） | 上游 `EpubFile.kt:266-276`：`if (epubBook == null) { intro = "书籍导入异常" } else { book.name = metadata.firstTitle; … }` —— else 分支无条件赋值，会盖掉调用前的值。修前产品把赋值包在 `if (dir.length > 0)` 里，`dir == 0`（首次导入/未解压）时保留调用前的旧名，与上游分叉。修法：删掉该 `if`，`book.name = firstTitleOf(metadata)` 无条件执行；`dir == 0` 时 metadata 为空 → `firstTitle` 为空串 → 同行走 `originName.replaceAll(".epub","")` 回退，与上游「空 firstTitle 回退」同路径；调用点 `LocalBook.ets:172/177` 传入的是刚构造的 `Book`（`name` 由 `analyzeNameAuthor` 预填）；删守卫后该预填值会被文件名覆盖（可见例见 §产品树「首次导入」条目 ③），上游同样覆盖、只是写的是 `dc:title`，故这是「更贴近上游但仍不等价」而非无副作用。**修前**同为未提交草案状态，非线上版本 |

## 方法论（跨切片必查，本轮教训）

| 项 | 类别 | 证据与理由 |
|---|---|---|
| Kotlin↔JS 语义差必须逐切片**显式检查三处**：① **空白/裁剪**（`Char.isWhitespace` = `isWhitespace ∥ isSpaceChar`，28 码点；JS `trim`/`\s` 还会把 `U+FEFF` 当空白，Kotlin 不当）；② **正则量词的码点 vs code unit**（`{1,24}`/`{1,12}` 需 `u` 标志，否则 emoji 名字按 26 unit 超限）；③ **`String.length` 的 UTF-16 语义**（代理对算 2，下标/截断/长度判定随之平移）。**golden 100% 只证明覆盖到的输入等价**，不证明没覆盖的语义差不存在 | 方法论（不是偏差） | 本轮反例：`cast-markers` 在 210 项 / 16 场景时 fidelity 同样是 **100%**，但三个 NBSP 码点在 golden 里出现 **0 次**、emoji 名字档缺失——100% 是「覆盖内等价」。取证：`harmony/.tmp-work/ws-audit/`（Kotlin 侧 `kt-out/kt2-out`、TS 侧 `ts-out/ts2-out`，12:16–12:18）、`cases/cast-markers/README.md`「复核修订」节。执行口径：新切片在步 8/9 之后补一轮「三处显式检查」，结论写进 case README；没写按未检查处理，不得以 fidelity 100% 代替 |

---

## 跨语言语义差（javac 27 对拍审计；B 级：均未接入产品）

审计方法：**javac 27 编译上游 9 个 Java 源**，与 case 的 TS 在同一份输入表上逐调用对跑（不是推断等价）。脚本与原始输出都在 `harmony/.tmp-work/audit-epub/`：`Probe.java` / `probe.mts`、输入表 `probe-inputs.txt`（及 `2`/`3`）、`ts.txt`、`java-sh.txt`（默认 Locale）、`java-tr.txt`（`-Duser.language=tr`）、`java-utc.txt`（UTC）、专项摘要 `j2.txt`/`t2.txt`。

**A 级（已进产品，判等价）**：`lib/epublib/MediaTypes.ets` 与上游 `MediaType(s)` 判 **等价，无产品面缺陷**。本轮实跑 `diff` 的差集：`eq:e` 13 组 **0 行差异**、`bom:m` 13 组 0 行、`firsttitle:t` 14 组 0 行、`hash:h` 16 组 hashCode 相同（`h9` 孤立代理组仅显示层「?/�」差异，hash 值两侧同为 `-469262726`）、`ISBLANK` 两侧同为 **25 码点**且都排除 `U+00A0`/`U+2007`/`U+202F`。下方 B 级差异都不触达该文件（`determineMediaType` 的 locale 敏感路径见 B-1，属潜在风险而非现存缺陷）。

| 偏差 | 类别 | 证据与理由 |
|---|---|---|
| **默认 Locale**：`StringUtil.endsWithIgnoreCase` 上游用 `toLowerCase()`（跟随设备默认 Locale），本移植恒为 locale 无关（等同 ROOT） | B 级·未接入产品（潜在风险）；口径：**本移植钉 ROOT** | 实测：`ends:n7/n8`（`CLİ` 与 `cli`）`java-sh.txt` **false** / `java-tr.txt` **true** / `ts.txt` **false**（只有 `-Duser.language=tr` 才分叉）。同一机制的直观例子 `x.GIF` vs `.gif`：en true、tr false（`ı`）、TS true。影响面：`MediaTypes.determineMediaType` 会调它——**若设备 Locale=tr 则与上游分叉**；鸿蒙默认 zh-CN，属潜在风险。 |
| **`equalsIgnoreCase` 的 `U+0130` 折叠**：Java 走 `Character.toUpperCase → toLowerCase` 单码点映射（`İ → i`），JS `toLowerCase` 是全映射（`İ → i + U+0307`） | B 级·未接入产品 | sweep 26 个 ASCII 基字 × 65536 码元：`EQIC` 行 Java **56 对** / TS **55 对**，唯一差 `i:0130`（`j2.txt` 有、`ts.txt` 无；`i:0131`、`k:212A`、`s:017F` 两侧都有）。反例：`bycode:b6–b8`（`clİ`）Java `CLIENT/35/cli` / TS `<null>`；`java-sh` vs `ts` 的 `bycode` 段共 8 行差异，全部集中这 3 行。**并登记一处内部不一致**：`cases/epub-relator/src/store-only/relator.ts:65-68` 用「原字符取小写」，`cases/epub-metadata/src/relator.ts:51-56` 用「大写结果再取小写」——两份实现对 `İ` 结果不同，**待统一**（两份都未进产品）。 |
| **`java.util.Date` 的日历体系**：上游 `SimpleDateFormat` 用 `GregorianCalendar`（1582-10-15 前为**儒略历**），TS 用 proleptic Gregorian | B 级·未接入产品 | 实测（`j2.txt` vs `t2.txt`，输入见 `probe-inputs2.txt`）：`-12219292800001`（x4）→ Java **1582-10-04** / TS **1582-10-14**；`-14832288000000`（x1）→ **1499-12-17** / **1499-12-26**；`-12219379200000`（x7）同型；**1582-10-15 及以后全等**（x3/x5/x6/x8 两侧同值）。影响面：仅 `epub-metadata` 的 Date 场景，未进产品。 |
| **时区契约**：上游用 JVM 默认时区，本移植硬编码 UTC | B 级·case 契约（**不是遗漏**） | `cases/epub-metadata/harness/Main.java:28` 显式把 case 钉成 UTC，属刻意契约；时区敏感性实证：`diff java-sh.txt java-utc.txt` 在 `date:d2` 等行不同（`1970-01-01` vs `1969-12-31`）。**将来接入产品须重新裁定**：产品侧若要求与设备时区一致，不能直接用 UTC 版。 |
| `Date(Long.MIN_VALUE)` 两侧不同：Java `DATE_MIN = 292269055-12-02`（纪元溢出成正值）vs TS `-292275055-05-16`（负年份） | C 级·不修 | `java-tr.txt`/`java-utc.txt` 的 `DATE_MIN`/`DATE_MAX` 行 vs `ts.txt`；现实不可达（不会有 Long.MIN_VALUE 的毫秒时间戳），**不修，仅留档**。 |

附注（证据强度）：`hash_md` 16 行（含 12000 字符溢出等路径）**只有 TS 侧输出**，本目录的 Java 探针未产出该标签——该路径标「证据不全，待补 Java 对照」，不按「逐个相等」引用；`hash:h` 的 16 组是两侧都有行、可复算的那批。

---

## 环境与工具链（非语义偏差，单列以免被误读为移植偏差）

| 偏差 | 类别 | 证据与理由 |
|---|---|---|
| `mcp__ops_copy` 在 `/mnt/d`（drvfs）上复制失败：`METADATA_UNSUPPORTED`（Copy metadata could not be fully restored; nothing published）；落证改用 `cp`/`cp -a` | 环境差异（不是语义偏差） | 本会话实测命令：`ops_copy({path:"harmony/.tmp-work/facts-docs2/results/cast-markers.json", to:"…/copytest.json", expectedRevision:"82185665650d…"})` → `status=error, code=METADATA_UNSUPPORTED, effectState=none`；同目的地的 `cp -a .refs/{b1,b2,s1,s2} …/refs` 成功（`du -sh` = 20M，37 次门禁全部读得到闭包）。结论：`ops_copy` 的元数据保持策略与 drvfs 不兼容，**不是**移植语义问题，也不是文件内容问题 |
| `reachability-probe.ts` 的 `cpSync` 缺 `verbatimSymlinks: true`，把 `oh_modules` 相对软链改写成源树绝对路径，在 `useNormalizedOHMUrl` 下产生假 OhmUrl 错误 | 环境差异（探针缺陷，已修，待同步上游） | 现场：`harmony/.tmp-work/preflight/reach.json` → `arktsErrors=2, pass=false`（2 条 `Failed to resolve OhmUrl`）；修后 `harmony/.tmp-work/preflight/reach-after.json` → `arktsErrors=0, pass=true, totalEts=647`。一行修复在 `harmony/tools/apk2hap/src/arkts/reachability-probe.ts:255`（`cpSync` 选项加 `verbatimSymlinks: true,`），取证与复现见 `harmony/.tmp-work/reach-diag/findings.md`。**待同步上游 Han-Haocheng/apk2hap**：apk2hap 已是全局 CLI（`~/.local/bin/apk2hap`，仓内无副本；`harmony/AGENTS.md` §8），所以 `git diff` 为空不代表没改 |

---

## 维护口径

- 新偏差**先登记再改判据**；同一条偏差在两处描述必须一致，冲突时以本文件 + 原始证据为准。
- 每条至少给一个可执行命令或一个仓内文件路径（含行号）；引用外部结论（如"39 条对拍"）时必须写明是本轮实测还是引用他人实测。
- 状态变化（例如 `.jpeg` 修正已进产品、探针修复已同步上游）就地更新本条，不另起新条。

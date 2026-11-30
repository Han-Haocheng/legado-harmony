# 已知偏差登记（known-deviations）

树 sha：`harmony/feat-m1`（2026-11-29 新增两条切片后，本批提交前 tip `d30ddb7c1`；历史快照 `ohos7 @ 32306b39d` 见下方各节）｜2026-11-29 追加 C 类「平台替身」共 **5 条**（EPUB 3 条 + `book-source-repository` / `save-marking-usecase` 2 条）与 **1 条「共享桩缺陷（跨切片，已修 2026-11-29）」**｜日期：2026-11-28（12:2x 追加「保真缺陷」「方法论」；12:3x 追加「跨语言语义差：javac 对拍审计」）｜状态：**逐条带命令或文件，可复算**｜依据：`docs/arkts-three-layer-spec.md` §5（"偏差登记"）、`harmony/AGENTS.md` §2｜2026-11-30 新增三节：API 映射约定 / 设计缺口 / 合并承载与命名偏差（树 sha `feat/m1-integration @ d4c3da3`）｜2026-11-30 追加「manga / translation 数据层」C 类平台替身 **4 条**（树 sha `b95911a0`）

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

## API 映射约定（跨语言形态差，全队统一）

> 2026-11-30 Lead 批准、全队执行。**这一节是规则，不是逐条偏差**：后续所有网关/模型都按它落，不再逐文件登记。

| 上游形态 | 本端形态 | 理由 / 证据 |
|---|---|---|
| 属性型 `val x: StateFlow<T>` / `val settings: Flow<T>` | `readonly x: T` + `subscribe(listener: () => void): () => void` | 「当前值 + 变化通知」；退订靠返回函数。证据：`entry/src/main/ets/domain/gateway/LabSettingsGateway.ets:9,26`、`MangaInpaintModelGateway.ets:25`、`MangaOcrModelGateway.ets:22` |
| 方法型 `fun x(): Flow<T>` | `x(): Promise<T>`（一次性快照） | 方法语义是「取一次」，属性语义是「持续观察」；混用会让调用点误以为有重放 |
| `suspend fun` | `async` + `Promise` | 全仓 `domain/gateway/*.ets` 40+ 文件一致 |
| 回调 `(T) -> Unit` | 函数类型参数 `(t: T) => void` | ArkTS 无函数引用别名；上游带默认值的参数在接口里写成必填 + 注释标注默认值 |
| `Result<T>` | `Promise` resolve/reject（不落 `Result` 壳） | 本仓不建 `Result` 类；失败走 reject，避免两套错误通道 |
| `data class` | `class` + `readonly` 字段 + 构造默认值 | 上游默认值一一映射；**规范模型只有字段+默认值时，调用点加私有 `makeXxx` 助手，不改规范类**（Lead 2026-11-30 口径） |
| 无 payload `enum class` | ArkTS `enum`，值取枚举名 | 存盘即字符串者与上游一致 |
| 带方法/属性的 `enum class` | 类 + 静态常量 + 静态方法（receiver 改首参） | ArkTS enum 装不下成员。证据：`domain/model/BookContentProcessModels.ets` 的 `MarkingEffect`、`model/HomepageModels.ets` |
| `object`（有方法） | 类 + 静态方法（**不是导出函数**） | Lead 2026-11-30 裁定。证据：`domain/model/AiModelRegistry.ets` |
| `sealed interface` / `sealed class` | `abstract class` + `kind: string` + 子类 | 判别联合口径。证据：`domain/model/PrivateAccess.ets` 的 `PrivateUnlockTarget` |
| `Set<T>` / `List<T>` | `T[]`（去重本身是语义时才用 `Set<T>`） | 产品 DAO 多为数组签名 |
| `Map<K, V>`（K 为常量值） | `Map<string, V>` | 证据：`MangaInpaintModelGateway` 的 `Map<string, MangaInpaintModelState>` |
| Kotlin `Pair<A, B>` | 具名私有类 | 证据：`domain/reader/MangaRegionDecoder.ets` 的 `MangaImagePoint` |
| `@Keep` | 忽略 | 鸿蒙无反射裁剪问题 |

---

## 平台替身（C 类，切片级：2026-11-29 第二批）

> 本节只收**切片级**（`harmony/cases/` 内）的平台替身；产品树的 C 类仍登记在上一节。替身可信时 fidelity 也能 100%，那是自证，不等于上游语义。

| 偏差 | 类别 | 证据与理由 |
|---|---|---|
| `book-source-repository`：`SourceHelp`（spy）/ `TextUtils` / `Flow`·`Dispatchers` / `androidx.room` 注解四类替身；**`cnCompare` 用 `java.text.Collator` 而非上游 `android.icu`** | 平台替身（C 类，2026-11-29 第二批） | 桩清单：7 个边界桩（`BookSource` / `BookSourcePart` / **`SourceHelp` spy（只记 delete 入参）** / `StringHelpers` / `FlowExtras` / **`TextUtils`** / `BookSourceDaoStub`）+ 3 个共享桩（`_shared-stubs/room/Annotations.kt`、`coroutines/Flow.kt`、`coroutines/Scheduler.kt`），闭包不缩根（`cases/book-source-repository/README.md:13-17`）。**可证范围**：①`TextUtils.join` 与 Android 同语义（delimiter + `String.valueOf` 逐项，`README.md:107`）；②`SourceHelp` spy 只证「仓储层只转发、自己不动表」（`README.md:103`）；③`cnCompare` 在**全小写 ASCII** 分组上与码点序一致（`cases/book-source-repository/src/store.ts:149-152`，注释原文「本 case 的分组全为小写 ASCII，与码点序一致」）。**失效范围**：①删除行为本身、事务原子性、缓存 / `SourceConfig` 联动（spy 不是实现）；②`TextUtils` 除 `join` 外的成员；③**中文分组序无证据**——上游 `android.icu.text.Collator` 走 `ULocale.SIMPLIFIED_CHINESE`，替身是 `Intl.Collator("zh-CN")`，对中文 / 混合大小写 / 带重音串的排序不同，fixture 全 ASCII 所以这条差异**不被任何 golden 覆盖**（`README.md:106` 同句：「中文/混合大小写分组序不在证据内」）。 |
| `save-marking-usecase`：`GsonBridge` 替身的 `serializeNulls` 与真实 Gson 相反；`isBlank` 用 JS 空白类近似；`uuid` 用 `Math.random`；**并发去重不在 golden 覆盖** | 平台替身（C 类，2026-11-29 第二批） | ①**GSON**：共享替身固定 `serializeNulls=true`，`styleJson` 显式输出 null 键；真实 Gson 默认省略 null。**可证**：解析后语义等价（同值往返）；**失效**：**字节形态不同**，任何拿 `styleJson` 字符串做 sha / 落库迁移 / 字节级比对的场景都不等价（`cases/save-marking-usecase/src/store.ts:270` 注释；`README.md:108`）。②**isBlank**：用 JS 空白类近似 Kotlin `Char.isWhitespace`（28 码点口径）；语料只含 ASCII 空白，`U+00A0`/`U+2007`/`U+202F`/`U+3000` 无 golden（`src/store.ts:67`）。③**uuid**：`Math.random` 生成（`src/store.ts:255`），只断言形状 / 版本位 / 唯一性，**不是 CSPRNG**，不证明与上游 `UUID.randomUUID()` 等价。④**并发去重**：Mutex 替身 FIFO 且**无抢占**，两次并发 `save` 的可观察结果与顺序执行相同，故「并发双击去重」**不在 golden 覆盖内**（`README.md:104-105`；未验证清单第 3 条 `README.md:125-130`）。 |

---

| 主题样式导入/导出走**异步文件 IO**：上游 `ReadStyleGateway` 的 7 个方法是同步签名（Android 阻塞 IO 的产物），本端改为 `Promise` | 平台替身（A 类裁定，Lead 2026-11-30） | 受影响：`refresh()`、`importCurrentStyle()`、`importOrReplaceStyle()`、`importStylesAsNew()`、`exportCurrentStyle()`、`exportStyles()`、`exportStyleAt()`（`entry/src/main/ets/domain/gateway/ReadStyleGateway.ets`）。**可证范围**：文件读写与 zip 编解码结果（字节、返回名、下标、`null` 语义）与上游一致，只是拿到结果的时机变成 await 之后；**失效范围**：任何要求「同步返回结果」的调用点（如构造函数里直接取导出字节）必须改成 await，否则拿到的是 Promise 对象。实现类 `data/repository/ReadBookStyleConfigRepository.ets` 早已是 Promise 形态（`:98,243,262,284,305,311,326`），本次是把**接口**对齐实现，不是改实现 |

---

## AI 数据层（`entry/src/main/ets/data/repository/ai`）

| 偏差 | 类别 | 证据与理由 |
|---|---|---|
| SSE 取消语义：上游把阻塞 socket 读放在子协程，父协程从 `Channel.receive()` 醒来后**关闭响应**，用「关 socket」打断那次读；本端改为 `SseCall.cancel()` → 平台 `request.destroy()` | 平台替身（C 类，2026-11-30） | 上游：`app/src/main/java/io/legado/app/data/repository/ai/AiSseUtils.kt` 的 `readSseData`（注释原文：`aiOkHttpClient` 的 readTimeout 是 0，连接挂着就会一直等，父协程从 `receive()` 里醒得过来——醒来把响应关掉，socket 一关那个读才会抛，否则这一路流式会永远卡在半章上）与 `pumpSse`。本端：`entry/src/main/ets/help/http/SseClient.ets` 的 `SseCall.cancel()`（`canceled` 标记 + `request.destroy()`，`:153-157`）、`SseFrameParser`（`:58-129`，多行 `data:` 用 `join('\n').trim()`、`[DONE]` 截止、空载荷丢弃，与 `pumpSse` 逐条一致）；三个协议 handler（`AnthropicHandler` / `OpenAiChatHandler` / `OpenAiResponsesHandler`）全部走 `SseRequest`，**0 处**自建帧解析。**可证范围**：帧解析与载荷分发（`data:` 前缀、多行拼接、`[DONE]`、空载荷）逐条等价；取消后不再回调（`canceled` 标记在 `onData`/`onComplete` 里判）。**失效范围**：①取消的**时延**不同——上游靠关闭响应让读操作抛 `IOException`，本端靠 `request.destroy()` 主动拆连接，无法证明两者在中止时刻上一致；②上游「父协程被取消 → `finally` 关响应 → 子协程读抛错」这条链路在本端不存在对应结构（ArkTS 无协程取消传播），平台 `destroy()` 之后底层回调是否还会到达，取决于 `@ohos.net.http` 的实现，**无真机时序证据**；③上游 `SseItem.Failure` 的异常传播路径在本端折成 `onError` 回调，错误对象形态不同 |
---

## 书源校验（`entry/src/main/ets/data/repository/BookSourceCheckRepository.ets`）

| 偏差 | 类别 | 证据与理由 |
|---|---|---|
| 超时：上游 `withTimeout(timeoutMillis)` 靠协程取消（`TimeoutCancellationException`），本端用 `Promise.race` + 超时哨兵 `CheckTimeoutError` | 平台替身（C 类，2026-11-30） | 上游 `BookSourceCheckRepository.kt:112`（`withTimeout(settingsGateway.currentSettings.timeoutMillis) { checkSource(...) }`）与 `:126`（按 `TimeoutCancellationException` 归入「校验超时」分组）。本端：`BookSourceCheckRepository.ets` 的 `withTimeout()` 私有函数（`setTimeout` + settled 标记）与 `CheckTimeoutError`；先例 `help/http/Call.ets:102`。**可证范围**：任务超时后 `check` 不再等待它，失败按「校验超时」分类、`respondTime` 按 `timeoutMillis + now - startedAt` 落值（与上游同式）。**失效范围**：①已发出的网络请求不会被中断（上游协程取消会传导到 OkHttp 的 cancel），所以超时后后台仍可能有请求在飞；②`CheckTimeoutError` 只在本层被识别，若该错误跨层抛出，调用方看到的是普通 `Error`，不像上游 `TimeoutCancellationException` 那样可与协程取消统一处理 |
| JS 异常分类：上游把 Rhino 的 `ScriptException` 与 `WrappedException` 都归「js失效」，本端只有 `JsEvalError` / `JsTimeoutError` 两级，**没有包装异常层** | 平台替身（C 类，2026-11-30） | 上游 `BookSourceCheckRepository.kt:128-130`：`is ScriptException, is WrappedException -> source.addGroup("js失效")`；Rhino 的 `WrappedException` 是「JS 里抛出的 Java 异常被包装」这一层。本端 JS 引擎是 QuickJS 封装（`service/jsengine/JsEngineError.ets`），错误直接是 `JsEvalError`（含 `jsName`/`jsStack`）或 `JsTimeoutError`，不存在「包一层宿主异常」的结构。**可证范围**：规则 JS 语法/运行时错误与 JS 超时都会归入同一分组「js失效」。**失效范围**：JS 代码里主动抛宿主异常的形态在 QuickJS 下不会发生，因此「包装异常」这一分类在 golden 里无法构造，也不需要用 `instanceof` 覆盖 |
| 保存：上游 `updateSources(source)` **只更新已存在行**，本端同能力方法是 `upsert(source)`（不存在则插入） | 派单口径差异（语义有差，已按保守方向收敛） | 上游 `BookSourceCheckRepository.kt:141`（`bookSourceRepository.updateSources(source)`）与 `BookSourceRepository` 的 `updateSources`；本端 `data/repository/BookSourceRepository.ets:49` 的 `upsert(source): Promise<boolean>`（返回 true=新增，false=覆盖）。保守处理：`BookSourceCheckRepository.checkOne()` 在写之前先 `getBookSource(source.bookSourceUrl)` 判存在，只有存在才 `upsert`——插入分支在本流程不可达（source 本来就从仓储读出）。**失效范围**：若将来书源在「校验中」被并发删除，上游 `updateSources` 静默无操作，本端同样因存在性判断为 null 而**跳过写入**，行为一致；但本端多出一次 `getBookSource` 查询（上游没有这次读），属性能差异不属语义差异 |
| 取消：上游由 `coroutineScope` 取消驱动，未完成任务在 `finally` 里标 `Cancelled`/`Incomplete`；本端网关没有取消入口 | 平台替身（C 类，2026-11-30） | 上游 `BookSourceCheckRepository.kt:75-107`（`completedNormally` 决定 `Failed+Incomplete` 还是 `Cancelled`）。本端实现保留同一条分支（`canceled` 字段 + `finally` 里的终态收敛），但**当前没有任何外部写入 `canceled` 的入口**（网关接口只有 `state`/`check`），所以 `Cancelled` 与 `Incomplete` 在本端不可达；`check` 正常结束时未完成任务一律标 `Failed + Incomplete`。**失效范围**：「用户中途取消校验」这条路径在本端不可用；若要恢复，需在网关加 `cancel()`（上游没有该接口，属扩展，别按 1:1 写） |
---

## manga / translation 数据层（`data/repository/manga`，C 类平台替身）

> 本节只收 manga/translation 数据层及其旁挂仓储（翻译缓存）的 **C 类平台替身**，形状同「AI 数据层」「书源校验」两节：一条一行，行内三段依次是**上游证据 / 替身可证范围 / 替身失效范围**。判类依据 `docs/arkts-three-layer-spec.md` §2 Q1（能脱离 UI 独立算 → 数据面 1:1 + oracle）。2026-11-30（树 sha `b95911a0`）登记 4 条，均**不得**读成「上游语义」。

| 偏差 | 类别 | 证据与理由 |
|---|---|---|
| 翻译缓存根：上游 `File(BookHelp.cachePath)`（下载目录下 `book_cache/`）→ 本端构造注入 `context.cacheDir + '/translation'`（照 `MangaExportRepository.ets:57` 惯例） | 平台替身（C 类，2026-11-30） | **上游证据**：`app/src/main/java/io/legado/app/data/repository/TranslationCacheRepositoryImpl.kt:16` `private val cacheDir: File = File(BookHelp.cachePath)`；`help/book/BookHelp.kt:80` `cacheFolderName = "book_cache"`、`:90` `val cachePath = FileUtils.getPath(downloadDir, cacheFolderName)`，而 `:124` 用同一 `(downloadDir, cacheFolderName, book.getFolderName())` 定位正文缓存——即缓存根在**下载目录**下、与正文缓存同根。本端 `help/book/BookHelp.ets` 无 `cachePath`（未移植），改由装配方注入：`data/repository/TranslationCacheRepositoryImpl.ets:16-17`（文件头形态差异第 3 条）、`:30-35`（`cacheDirPath` 构造参数）；装配点 `di/AppModule.ets:503-506`（`new TranslationCacheRepositoryImpl(AppModule.context.cacheDir + '/translation')`，注释自标 C 类）；路径惯例 `data/repository/manga/MangaExportRepository.ets:57`（`this.context.cacheDir + '/' + …`）。**替身可证范围**：读写同一目录内的文件——`getCacheFile`/`getChunkFile`（`:38-50`）的相对布局 `<缓存根>/<书籍目录>/<章文件名>.<lang>.nb` 与 `.chunks.jsonl`、空内容判 `null`、删除不存在文件视为成功，与上游 `:19-31` 逐条同规则。**替身失效范围**：缓存根的**绝对位置**不同（上游 `downloadDir/book_cache`，本端沙箱 `cacheDir/translation`）——①与其他模块缓存路径命名/位置不一致时无法与上游对照（正文/封面缓存的清理与容量统计不覆盖翻译缓存）；②系统清理 `cacheDir` 会连带丢翻译缓存，上游 `cachePath` 不受该清理影响；③已落盘的 `book_cache/<书>/<章>.nb` 不能直接复用。 |
| `MangaPageComposer.separateLayouts`：上游吃 `Bitmap`（函数体只读 `width/height`，不取像素）→ 本端改吃 `(width, height, plan)` | 平台替身（C 类，2026-11-30） | **上游证据**：`data/repository/manga/translation/MangaPageComposer.kt:164` `private fun separateLayouts(bitmap: Bitmap, plan: MangaTranslationPlan)`；函数体 `:165-203` 只用 `bitmap.width`/`bitmap.height`（`:165` 两处、`:167` 两处、`:170` 两处），全文件 `getPixel*` 出现在 `:115/262/314/325/364/455`，**无一落在 164–203 内**；调用点 `:65`、`:152`。本端：`MangaPageComposer.ets:248` `static separateLayouts(width: number, height: number, plan: MangaTranslationPlan)`，文件头 `:52-53` 已写该 C 类口径。**替身可证范围**：纯几何结果——输出只由 `width/height/plan` 决定，算法与上游同构（`mangaTextBoxLayoutPixels`/`mangaTextBoxPixels` + `MangaPixelRect`）。**替身失效范围**：无（上游该函数对 `Bitmap` 的唯一依赖就是两个尺寸）。补记：本端暂无外部调用点（像素侧 `prepare`/`planLayout` 仍是 TODO，见 `:203-`），落地时调用方需自取 `PixelMap` 的宽高。 |
| `MangaPixelRect`：Android 可变 `Rect` → 本端**文件私有可变矩形**（`MangaShapeRect` 是只读，照搬上游调用顺序需要可变） | 平台替身（C 类，2026-11-30） | **上游证据**：`MangaPageComposer.kt:5` `import android.graphics.Rect`；用点 `:168` `Rect(masks.first()).apply { masks.drop(1).forEach(::union) }`、`:170` `Rect(0, 0, bitmap.width, bitmap.height)`、`:172` `Rect.intersects(areas[i], areas[j])`、`:198-203` 原地写 `limits[first].right/.left/.bottom/.top`——`android.graphics.Rect` 可变；上游自己的 `MangaShapeGeometry.kt:5` `data class MangaShapeRect(val left,top,right,bottom)` 只读。本端：`MangaPageComposer.ets:84-157` 私有 `class MangaPixelRect`（4 个可变字段 + `intersects`/`of`/`union`/`intersect`/`sameAs`），`MangaShapeGeometry.ets:8-28` 的 `MangaShapeRect` 仍只读（与上游 data class 1:1）；文件头 `:47-48`、`:80-83` 记「只读框无法照搬原地 union/intersect/set 的调用顺序」。**替身可证范围**：字段语义与调用顺序——4 参构造、`width/height/exactCenterX/exactCenterY`、`intersects` 四比较、`union` 对空矩形特例（`:123-138`）、`intersect` 不相交时**不清空**（`:141-151`，照 AOSP 现行为而非旧版 setEmpty）。**替身失效范围**：引用了上游「Rect 缓存复用」的代码路径——若调用方跨函数复用同一 `Rect` 实例、依赖它被上一次调用改过的边界，本端不提供同名同类型对象（`MangaPixelRect` 文件私有未导出，对外只有只读 `MangaShapeRect`）。 |
| `MangaShapeTextLayout` 整数除法：Kotlin `Int` 除法向零截断，`anchor()` 的 `dx*step/16` 可为负 → 负数处 `Math.trunc`、非负处 `Math.floor` | 平台替身（C 类，2026-11-30） | **上游证据**：`data/repository/manga/translation/MangaShapeTextLayout.kt:46` anchor 签名；`:50-51` `val dx = (centerX - (left + right) / 2f).toInt().coerceIn(-left, width - right)`（`Float.toInt()` 向零截断，`centerX < (left+right)/2` 且 `left > 0` 时 `dx` 为负）、`:52-53` `for (step in 16 downTo 1) { val x = dx * step / 16; … }`（`Int` 除法向零截断）。本端：`MangaShapeTextLayout.ets:149-150` 签名、`:163-164` `Math.trunc(centerX - (left + right) / 2)`（=`.toInt()`）、`:166-167` `Math.trunc(dx * step / 16)`；文件头 `:17-18` 记该口径。**替身可证范围**：非负域等价——`dx,dy ≥ 0` 时 `trunc` 与 `floor` 同值，`dx*step/16` 亦同值；本文件其余整型除法（`:308`、`:467` 的 `Math.trunc(Math.ceil(...))`）分量非负，用 `Math.floor` 与上游同值。**替身失效范围**：负数域——若把 `:166-167` 统一改成 `Math.floor`，`dx<0` 且 `|dx*step|<16`（如 `dx=-1, step=1`）时上游 `0`、floor `-1`，anchor 偏 1 像素；`:163-164` 同理（`centerX < (left+right)/2` 时 floor 比 trunc 更负 1）。 |

---

## 设计缺口（不是翻译能解决的）

> 判据：**上游有明确语义、本端因平台/架构缺失而无法 1:1 承载**。这类不能靠多写代码补上，必须先定方案。完整取证明细见 `.tmp-work/handover/03-design-gaps.md`（收口清单 D1–D8）。

| 偏差 | 类别 | 证据与理由 |
|---|---|---|
| 跨 DAO 事务没有边界：上游 `database.withTransaction {}` 在本端无对应物，13 处写入路径未包事务 | 平台替身（语义缺失，非等价替身） | `BookGroupMutationRepository.ets:17,42,74,91`、`BookshelfAutoGroupRepository.ets:24,90`、`BookImportRepository.ets:45`、`ReadAloudVoiceRepository.ets:13,91`、`ReplaceRuleRepository.ets:75,153,160`、`TagGroupRuleApplier.ets:4`。**失效范围**：中途抛错留下部分行已提交，无回滚。**已定方向（Lead 2026-11-30）**：在 `AppDatabase` 加 `withTransaction`，13 处包装留到翻译清零后统一做，不改各仓储签名 |
| 缓存目录没有统一布局契约：上游靠 Android 全局 `appCtx.cacheDir/externalCache`，本端改为显式注入 | 平台替身 | `entry/src/main/ets/utils/FileUtils.ets:156` fail-closed；`data/repository/ReadStyleRepository.ets:16` 记录 `(filesDir, externalFilesDir, externalCacheDir)` 注入口径；用法分布 `cacheDir` 50 / `filesDir` 45 / `externalCacheDir` 12。**失效范围**：清理任务与阅读器缓存各用一套目录，清理责任边界未定义 |
| 文件移动非原子：`ATOMIC_MOVE` → `fileIo.moveFile` | 平台替身 | `data/repository/CoverAlbumRepository.ets:352`（注释 `:26-27` 已写）。**可证**：同目录移动同名同内容；**失效**：跨卷不原子，崩溃窗口可能留半个文件。补记：全仓 `AUTO_MOVE` **0 命中**（上游亦无该符号，需求文字里的 `AUTO_MOVE` 系口误），实际只有 `ATOMIC_MOVE`，且 3 处全在 CoverAlbum |
| 默认提示词曾为**空串**：`DEFAULT_CHAPTER_SUMMARY_PROMPT` / `DEFAULT_TRANSLATION_PROMPT` 未落地 | 故意不照抄（临时留白，不算等价） | `data/repository/AiProfileRepository.ets:83-86`、`:473`。**失效范围**：新建摘要/翻译预设的提示词为空，请求照发但提示词缺失。**已定方向（Lead 2026-11-30）**：照抄上游原文、不许留空串；已派 pin-impl 用脚本从上游抽取字面量 |
| 分组位掩码上界从 63 位降到 31 位（`Long` → JS 32 位位运算） | 平台替身 | `data/repository/BookshelfAutoGroupRepository.ets:26`（注释已声明）。**失效范围**：分组序号 ≥ 32 时归属判定静默出错 |
| `MimeTypeMap` 无等价表：`getMimeType()` 直接抛错 | 平台替身（fail-closed，不伪造） | `utils/FileUtils.ets:380-382`。这是**正确的失败形态**：宁可抛错也不返回错 MIME；调用方需自备扩展名→MIME 表 |
| `assets/` 无对应物：`resolveAssetFile()` 抛错 | 平台替身（fail-closed） | `utils/FileUtils.ets:387`；鸿蒙走 `rawfile`，不支持目录列举 |

---

## 共享桩缺陷（跨切片，已修 2026-11-29）

> 共享桩是全仓共用的语义替身（`cases/_shared-stubs/`）。它的缺陷按「影响面」登记，不按切片归属，避免每个受害者各记一条。

| 偏差 | 类别 | 证据与理由 |
|---|---|---|
| `cases/_shared-stubs/coroutines/Sync.kt` 的 `withLock` 曾**不是 `inline`**（2026-11-29 已修）：上游挂起点过不了 kotlinc，命中挂起点的 case 只能用局部 `stubs/Sync.kt`（`suspend inline`，语义不变） | 共享桩缺陷（跨切片，**已修正 2026-11-29**；不是偏差） | 共享桩原文 `cases/_shared-stubs/coroutines/Sync.kt:39`：`suspend fun <T> Mutex.withLock(block: () -> T): T`（无 `inline`）；真实 kotlinx 是 `suspend inline fun`，内联后块内挂起点才能继承协程上下文。触发面实测：`save-marking-usecase` 的 `saveMutex.withLock { … }` 块内含挂起点（`find` / `upsert`），直接引共享桩会报 suspension functions can only be called within coroutine body，故该 case 自落一份 `cases/save-marking-usecase/stubs/Sync.kt`，文件头（`:11-15`）写明「与共享桩的唯一差异：`withLock` 声明为 `suspend inline`」。**影响面（跨切片）**：本仓其余 case 只要在 `withLock` 块内出现挂起点，同样会红；这属**共享桩历史缺陷**（已于 2026-11-29 修正），不是某个切片的语义偏差。**已修（2026-11-29）**：共享桩改为 `suspend inline fun <T> Mutex.withLock(block: () -> T): T`（语义不变，只获得可内联），并删掉 `cases/save-marking-usecase/stubs/Sync.kt` 局部副本、该 case 改经 `manual-extractions.json` 引共享桩（另修了该 json 里 3 个上游桩的路径：切分后 `../../../app/…` 已失效，改用 `${UPSTREAM_ROOT}` 占位由 `prepare.mjs` 解析）。**判据（实测）**：`ARKTS_PORT_CASE_REFS=$PWD/refs apk2hap case --case cases/save-marking-usecase --json` → `pass=true`、`counts={pass:6,fail:0,skip:0}`、`fidelityPct=100`（42/42）；`grep -rl "coroutines/Sync" cases/` 共 2 个文件：本案 `manual-extractions.json`（真实引用，正是本次修法的目标）与 `_shared-stubs/coroutines/README.md`（文档示例），无第二份局部副本。**残留（与本条无关）**：`book-image-file-store` / `read-bookmark-delegate` / `coroutine` 各带自己的 `stubs/kotlinx_coroutines_sync.kt`（语义不同：ReentrantLock 版 / 最小空实现），从不引共享桩。 |

---
## 合并承载与命名偏差（文件级）

> 判据：**类名和字段必须与上游一致**；只有「文件承载位置」可以不同，且必须在表里可查。

| 偏差 | 类别 | 证据与理由 |
|---|---|---|
| `ReadAloudTypes` 合并体：上游 `domain/model/readaloud/` 多个文件（`SpeechEmotion.kt`、`ReadAloudSpeechModels.kt`、`TtsCatalogDraft.kt` 等）在本端合并为单文件 `model/audio/ReadAloudTypes.ets` | 派单口径差异（文件级合并，类名未改） | 实测 `entry/src/main/ets/model/audio/ReadAloudTypes.ets` 432 行，导出 `SpeechEmotion`/`SpeechRoleType`/`SpeechResolutionSource`/`SpeechAnalysisStatus`/`SpeechAnalysisMode` 5 个枚举 + 各自 `xxxFromStorage()` + `ReadAloudVoice`/`ReadAloudEngineSelection` 等类。**已产生的副作用**：`data/repository/ChapterSpeechRepository.ets:19` 记「产品该文件只有 `ChapterSpeechSegment` 与 5 个枚举，故本文件就地声明」——合并体直接导致了**就地重复声明**，收口时应反向消除。**归位建议**：按上游文件边界拆回 `model/audio/`，或至少在合并体文件头列「上游文件 → 本端段」对照表 |
| `BookKnowledgeEntry` 的文件位置：上游 5 个数据类同处 `data/entities/BookKnowledge.kt`，本端拆成 5 个 `.ets` | 派单口径差异（文件级拆分，**类名未改**） | 上游 `app/src/main/java/io/legado/app/data/entities/BookKnowledge.kt` 内：`BookCharacterProfile:15`、`BookCharacterEvent:79`、`BookCharacterRelation:106`、`BookKnowledgeEntry:132`、`BookOutlineNode:169`；本端对应 `data/entities/{BookCharacterProfile,BookCharacterEvent,BookCharacterRelation,BookKnowledgeEntry,BookOutlineNode}.ets`，每个文件 `export class` 同名。**注意**：曾按「改名」理解过，核实结论是**没有改名**，只是文件拆分；对账时按「一个 .kt → 五个 .ets」核 schema/DAO |
| `CacheableBook` 的位置：上游 `domain/model/CacheableBook.kt`，本端 `data/entities/CacheableBook.ets` | 派单口径差异（层位偏差） | 全仓 `export class CacheableBook` 仅 1 处，在 `data/entities/CacheableBook.ets`；`domain/model/` 无同名文件。原因：`BookDao.getCacheableBooks` 一条 SQL 直接产出该投影。**已缓解**：`domain/repository/BookDomainRepository.ets` 从 `data/entities` 导入并注明「归位后只改这一行 import」，方法签名不变。**归位建议**：若要恢复层位，把类移到 `domain/model/CacheableBook.ets` 并让 DAO 反向依赖 |
| `TextProcessAnchor` / `TextProcessStyle` / `TextProcessAction` 曾就地声明在 `domain/usecase/SaveMarkingUseCase.ets`、`SaveBookContentProcessUseCase.ets`，现已有 1:1 规范位置 `domain/model/BookContentProcessModels.ets` | 待收口（重复声明，不是偏差） | `SaveMarkingUseCase.ets:7`（`interface TextProcessAnchor`）、`:17`（`interface TextProcessStyle` + `DEFAULT_STYLE` 对象字面量）、`SaveBookContentProcessUseCase.ets:18`（`class TextProcessAction`）。规范文件类同名同字段，属**可机械迁移**；注意 `TextProcessStyle` 从 interface 换成 class 时，`DEFAULT_STYLE = {...}` 需改成 `new TextProcessStyle(...)` |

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

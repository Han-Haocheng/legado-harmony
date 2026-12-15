# pdf-book-parser — PDF 本地书：分章 / 正文切块 / 书信息

- 层归属：**数据面**（`docs/arkts-three-layer-spec.md` §2 Q1 的「纯计算」分支）。PDF 渲染/绘制/封面不进本切片。
- 上游：`app/src/main/java/io/legado/app/model/localBook/PdfFile.kt`（**229 行**，file sha256
  `93b713672c3f7924f8ca9f330d49406cb2f1bf1fd526a982d7246958afccaf94`）。
- 转写：`src/pdfFile.ts`（99 行，sha256 `4374693db5e81648c4e2055aaf5a23835a0d4d38a3b64468729f9162d187f5ec`）
  → `src/store-only/pdfFile.ts`（prepare 复制）→ `out/case/pdf-book-parser/ets/`（adapt 产出）。

## 1. 判据结果（2026-11-29 实测）

| 项 | 值 |
|---|---|
| `apk2hap verify-fidelity verdict` | **PASS** |
| `fidelityPct` | **100** |
| `sameItems / totalItems` | **178 / 178**（>0，非 `NO_ITEMS` 假通过） |
| `sameScenarios / totalScenarios` | 12 / 12 |
| `missingScenarios` | **0** |
| `golden.json` sha256 | `0b4ab94711fe8e198948ea135a5213f2ea3902889b9e566c404803fc696a566a`（8366 B） |
| `adapt-arkts --fail-on-residual` | 扫描 1 文件，**主体残留 0 处**，无变换直出 |
| `diff-gate` | `typeOnly/importPath/needsReview/cannotPair` 全 **0**，`files: []` |
| 篡改自检 | 改 `getChapterList` 块 sha 末位 → prepare `rc=2`（已还原） |

## 2. 上游语义（逐字照抄的 5 块）

| 块 | 上游行 | 块 sha256（行用 `\n` 拼接） |
|---|---|---|
| `pFileDecl` | 26–26 | `71533d21…cea39dce` |
| `pageSizeDecl` | 28–31 | `b98fbf17…cc8307ad` |
| `getContent` | 136–153 | `468d0468…c4d760383d` |
| `getChapterList` | 174–191 | `b1388e6e…c88d49476a0` |
| `upBookInfoPrivate` | 213–224 | `5e320946…beedcc311e` |

闭包 = 5 个 `.kt`：entry `PdfFile.kt`（90 行，块 53 行 + `[case-glue]` 胶水）+ 3 个桩
（`Book.kt`、`BookChapter.kt`、`stub/pdf/PageSource.kt`）+ `Main.kt`（harness，不参与 quoted 面）。
entry 产物 sha256 `b77fc2ab9653a4e850ad87bd56c14df7aacf749bf7f23367e94539ae6c774d96`。

可复算的不变量：

1. **章数** = `ceil(pageCount / PAGE_SIZE)`，`PAGE_SIZE = 10`；且仅当 `pageCount > 0` 才建章。
2. 章字段：`index = i`、`bookUrl = book.bookUrl`、`title = "分段_${i}"`、`url = "pdf_${i}"`（0 基）。
3. **正文切块**（`getContent`）：`start = chapter.index * 10`，`end = min((index+1)*10, pageCount)`，
   逐页输出 `<img src="N" >\n`（**`>` 前有一个空格**，逐字节照抄）。
4. `pdfRenderer == null` → 0 章、内容 `null`；`upBookInfo` 置 `pFile = null`、`book.intro = "书籍导入异常"`，**不调用封面**。
5. 渲染器可用时 `upBookInfo` 先 `upBookCover()`，再仅在 `book.name.isEmpty()` 时
   `book.name = book.originName.replace(".pdf", "")`。

## 2.1 证据边界（必读）

**证据边界**：golden 跑在**改写过的闭包**上，不是 Android 运行时。

- 闭包里 `PdfRenderer` 被换成桩 `PageSource?`（只暴露 `pageCount`），并带 3 个桩（`Book.kt`、`BookChapter.kt`、`stub/pdf/PageSource.kt`）。
- 因此 golden 只能证明「与本案 stub/替身语义一致」，**不能**证明 `PdfRenderer` 的真实行为（页数如何取得、渲染、封面）。
- 产品侧页数走 `@kit.PDFKit` 的 `pdfService` 真页数（2026-12-14 issue #270 起，旧静态替身已删），只有 `pagecount-oracle.mjs` 的不变量断言（以脚本尾行 `assertions=` 为准），**没有** golden；别把它当成转写等价证据。
- `parseChapters` / `upBookInfo` 是真实转写，golden 覆盖到；未转写行区间见 §5。

## 3. 场景与 oracle 抽样（12 场景 / 178 项）

| # | pageCount / 输入 | 手算期望 |
|---|---|---|
| 01 | 0 | 0 章；正文 `""`（chapter(0) 下 `end=min(10,0)=0` 不产生 img） |
| 02 | 1 | 1 章；`ctx0 = <img src="0" >\n` |
| 03 | 9 | 1 章；9 行 img |
| 04 | 10 | 1 章（**整除边界不是 2 章**）；10 行 img |
| 05 | 11 | **2 章**；`ctx1` 只有 `<img src="10" >\n`（`end=min(20,11)=11`） |
| 06 | 20 | 2 章；`ctx1` 为 10 行 img（10..19） |
| 07 | 1334 | **134 章**（`ceil(1334/10)=134`）；抽验 ch0/1/132/133 |
| 08 | −1 | 0 章（`pageCount > 0` 守卫） |
| 09 | −10 | 0 章 |
| 10 | 渲染器 null | 0 章；`intro=书籍导入异常`；`coverCalls=0`；name 不改写 |
| 11 | name 空 | `coverCalls=1`；`name=未命名`（`未命名.pdf` 去 `.pdf`） |
| 12 | name 非空 | name 保持 `已有书名`；`originName` 不变 |

> 07 的 134 与设备实测 `kourindou.pdf → 共 1334 章` **不是同一个数**：设备那个 1334 是
> `ImportService` 缺 PDF 分支、PDF 被当 TXT 按行切的错误结果（见 §5）。本切片复现的是上游**正确**分章。

## 4. 复现与复算命令（cwd = 仓根）

```bash
node cases/pdf-book-parser/prepare.mjs                     # 校验 5 块 sha256，重建闭包（改块 sha → rc=2）
$HOME/.local/bin/apk2hap gen-golden --lang jvm \
  --src refs/m1/pdf-book-parser/closure-min \
  --main refs/m1/pdf-book-parser/closure-min/Main.kt \
  --manual-extractions cases/pdf-book-parser/manual-extractions.json \
  --out out/case/pdf-book-parser/golden --json
node cases/pdf-book-parser/freeze.mjs                      # 冻结到 cases/pdf-book-parser/golden.json
node --experimental-strip-types cases/pdf-book-parser/src/replay.ts > out/case/pdf-book-parser/actual.json
$HOME/.local/bin/apk2hap verify-fidelity --golden cases/pdf-book-parser/golden.json \
  --actual out/case/pdf-book-parser/actual.json --json
# adapt / diff 两阶段见 case.json

# parseChapters/upBookInfo/loadChapterContent 不变量 + 封面回填结构断言（pageCount / 首页字节由注入值承载；rc=0 才算过）
ARKTS_PORT_CASE_REFS=<refs> node cases/pdf-book-parser/pagecount-oracle.mjs
```

## 5. 转写面（重要）

只转 `getChapterList` / `getContent` / `upBookInfo`(private) 三处纯计算 + 两个常量声明。
**以下行区间没有转写，也没有 golden 覆盖**，理由逐条列出：

| 上游行 | 内容 | 不转写理由 |
|---|---|---|
| 33–41 | `getPFile(path)` | 依赖 Android `ParcelFileDescriptor`/`PdfRenderer` 打开文件，属平台 IO；本切片由 oracle 直接注入 `pageCount` |
| 43–45 | `upBookInfo(book)` public 重载 | 只做 `pFile = getPFile(book.bookUrl)`，是上面平台 IO 的入口 |
| 121–134 | `openPdfPage(pageIndex)` | 打开具体页，绘制前置，属渲染 |
| 156–172 | `getImage(pageIndex, cache)` | 抓 `Bitmap` + 缓存，属渲染 |
| 193–211 | `upBookCover(fastCheck)` | JVM 闭包内未转写（`Bitmap` 缩放 + `BitmapUtils` 落封面文件，属渲染/封面）；**产品侧已转写**（issue #388，见 §5.1），但**不在本 golden 的 178 项内** |
| 226–228 | `finalize()` | 仅 `pdfRenderer?.close()` 的资源释放，靠 GC/生命周期，无语义可对拍 |
| 32 | `companion object {` 头 | 壳行；闭包改写成 `companion object` + `PageSource?` 注入，见下 |

**壳偏差（故意）**：上游 `private val pdfRenderer: PdfRenderer?` 换成本仓桩 `PageSource?`（只暴露
`pageCount`）；`BaseLocalBookParse` 父类换成 `companion object`。因此 kotlinc 会报一条无害警告
`PdfFile.kt:25:24: warning: unnecessary safe call on a non-null receiver of type 'PageSource'`
——桩声明为非空，`?.let` 是上游原文，没有为消警告去改原文。`prepare.mjs` 里有一条守卫：entry 中一旦出现
`override ` 就 `fail`，防止有人把父类继承又加回来而偷偷扩大闭包。

### 5.1 封面回填（issue #388）：结构断言，不是 golden

产品侧 `PdfBookParser.upBookCover`（上游 `PdfFile.kt:193-211`）已转写，但**本 case 的 golden 覆盖不到它**：
闭包里的 `PdfRenderer` 被换成只暴露 `pageCount` 的桩，没有页渲染；首页字节是平台 API（两侧都无 oracle）。
因此封面只给**结构断言**（`pagecount-oracle.mjs` F 组，19 项），**不是**等价性证据：

| 断言 | 判据 |
|---|---|
| F1–F6 | `parseChapters` 的 await 点回填 `coverUrl`；落点 = `<cacheRoot>/covers/<md5Encode16(bookUrl)>.jpg`（复用 EPUB 既有封面目录，不新造）；写盘复用 canonical `utils/FileUtils.ets#writeBytes`（不另写第三份封面写盘）；写入字节 = `pageBytesFromPath(path,0)` 的首页字节；只取第 0 页 |
| F7–F8 | `fastCheck=true` 命中既有封面 → 不再取字节、不重写 |
| F9–F11 | 首页无字节 → `coverUrl` 回退（不留悬空路径）+ warn + 不落文件 |
| F12–F14 | `pageCount=-1`（加密 / 不可解析）→ 0 章、不做封面、`intro=书籍导入异常` |
| F15–F17 | `cacheRoot` 未注入 → 显式 warn、`coverUrl` 保持空、不落文件 |
| F18–F19 | 写盘失败（canonical `FileUtils.writeBytes` 返回 false）→ `coverUrl` 回退 + warn |

复算：`ARKTS_PORT_CASE_REFS=<refs> node cases/pdf-book-parser/pagecount-oracle.mjs` → `rc=0 assertions=49 failed=0`。
落点 / 挂载点 / 失败分支三处形态差异的失效范围登记在 `docs/known-deviations.md`「PDF 封面回填」节。
**未验证**：设备侧真实 PDF 的首页字节落盘与书架封面显示（归 device 角色）。

**与诊断的关系**（`.tmp-work/t2/book-parse-diagnosis.md`）：设备缺陷 #1「PDF 显示 1334 章、无简介」的
三重根因之一是 `entry/src/main/ets/service/ImportService.ets:234-235` 的 `parseChaptersFor` 里**没有
`isPdf` 分支**，PDF 落到 `TxtBookParser` 的按行切章。本切片提供的正是该分支缺的那份能力：以 `pageCount`
驱动的 `ceil(pageCount/10)` 分章 + `分段_i`/`pdf_i` 字段 + `<img>` 正文块 + `upBookInfo` 的
`书籍导入异常`/name 回填语义。产品侧接线（补 `isPdf` 分支、替换
`ImportPlatform.ets:97-98` 的空 `pdfUpBookInfo`）不在本切片写域内，由 Lead 统一做。

## 6. 手算推导链（不是照着 golden 抄）

1. 先读上游三块原文，纸上定出 `chapterCount = ceil(pages/10)` 与两处 `coerceAtMost` 的边界。
2. 手算 12 个 pageCount 的章数与每章 `[start,end)`：0→0、1→1、9→1、10→1、11→2、20→2、
   1334→134；负值全 0（守卫）。
3. 按 `<img src="N" >\n` 逐行数出每章行数，与 `dump()` 的 `ctx` 行数对齐（10 行/章，末章截断）。
4. **先把期望写进 harness**（`expect(actual, expected)` 的 `expected` 是手算值），再跑 `gen-golden`；
   `gen-golden` 的 kotlinc 编译 + 两次运行逐字节一致（stability）都通过后，golden 才产出。
5. 任何一处不符会抛 `IllegalStateException: <场景> <label> 手算=… 实际=…`——实际发生过两次
   （`dump()` 对空章表取 `[0]`、`upBookInfo` 在断言之后才调用），都是 harness 的错，不是改期望迁就。
6. ArkTS 侧 `replay.ts` 用同一批 label / 同一批期望值独立重算，与 golden 比对得到 178/178。

## 7. 未验证的风险

- `pageCount` 由桩注入，**真实的 `PdfRenderer.pageCount` 取值路径未验证**（需要设备 + 真实 PDF）。
- 封面回填的设备侧读数未录：真实 PDF 的首页字节写盘、书架封面显示都只在设备/模拟器上可证（§5.1）。
- 未验证 ArkTS 运行时：`replay.ts` 是 Node 下 `.ts` 语义等价，不是 ArkTS 运行时等价
  （`PIPELINE.md` 硬性规则 8）。
- `<img src="N" >` 只是文本块，鸿蒙侧图片渲染需要另做（渲染属前端面/显示侧，不归本切片）。

## 8. 页数真源沿革：静态替身 → pdfService 真页数（2026-12-14，issue #270）

**旧状态（2026-11-29，已删除）**：上游 `getPFile():33-41` 用 `ParcelFileDescriptor` + `PdfRenderer`
打开真实 PDF，页数取自 `pdfRenderer.pageCount`。当时鸿蒙侧没有可用的 PDF 文档 API 认知 + `@ohos.zlib`
无同步 inflate，产品侧改成「纯静态自数页数」：`PdfPageCount.ets` 401 行（明文 `/Type /Pages` /Count →
数 `/Type /Page` → 自研 RFC1951 inflate 解 `/ObjStm`），配本 oracle 的 A 组 34 条不变量断言与
`fixtures/mk.mjs` 三份自造夹具。

**现状态（2026-12-14 issue #270，按 §5.1 替换即删除）**：静态替身整文件删除，页数改 `@kit.PDFKit`
的 `pdfService.PdfDocument`（权威出处 `viking://resources/huawei/references/pdf-arkts-pdfservice.md/
PdfDocument`，phone 5.0.0(12)+，Stage model only）：

| 文件 | 职责 | 性质 |
|---|---|---|
| `entry/src/main/ets/service/PdfPageCount.ets` | `pageCountFromPath`（`loadDocument` → `PARSE_SUCCESS` → `getPageCount`）+ `pageBytesFromPath`（`getPage(index).getPagePixelMap()` → `ImagePacker` packToData image/jpeg） | **平台 API 面**（真页数/页位图，无 golden——上游侧同为 Android 平台 API，无 oracle 可对拍） |
| `entry/src/main/ets/service/PdfBookParser.ets` | `parseChapters`（转写）/`loadChapterContent`（`getContent` 1:1 byte 形态）/`upBookInfo`（转写）/`resolveImagePath`+`readImageBytes`（平台接缝：页号 → `pdf-page://` 地址 → 页图字节） | 转写 + 平台接缝 |

一句话口径：**`pageCount` 走 pdfService 真页数（平台 API 面），`parseChapters`/`loadChapterContent`/
`upBookInfo` 是转写。**

- `loadDocument` 不支持重复调用（SDK `@hms.officeservice.pdfservice.d.ts:657-678` 明文约束）：
  `PdfPageCount` 按「装载 → 用 → `releaseDocument`」单轮收敛，同一实例不存在第二次 `loadDocument`。
- 本 oracle 的 A 组（替身行为 34 条断言）与 `fixtures/`（mk.mjs 自造 PDF）**随替身一并撤销删除**；
  现有断言 = B（分章）/ C（`upBookInfo`）/ E（`loadChapterContent` byte 形态 + `resolveImagePath` 归一），
  pageCount 全部由注入值承载。
- 真页数的行为证据在设备侧：VM 导入 ADJTEST 前缀 PDF 样本，断言章节数 = ceil(真页数/10) 且
  阅读器首页非空白（读数见 issue #270 PR 正文）。
- **加密 PDF 未验证**：`loadDocument` 非 `PARSE_SUCCESS` → `-1`（走「书籍导入异常」），
  不提示区分「加密」与「损坏」；真实加密样本没跑过。

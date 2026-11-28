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
- 产品侧 `PdfPageCount.pageCountFromBytes` 是**平台替身**（鸿蒙无 PDF 文档 API），只有 `pagecount-oracle.mjs` 的 34 条不变量断言，**没有** golden；别把它当成转写等价证据。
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

## 4. 复现与复算命令（cwd = `harmony/`）

```bash
node cases/pdf-book-parser/prepare.mjs                     # 校验 5 块 sha256，重建闭包（改块 sha → rc=2）
$HOME/.local/bin/apk2hap gen-golden --lang jvm \
  --src /mnt/d/Project/legado-with-MD3/.refs/m1/pdf-book-parser/closure-min \
  --main /mnt/d/Project/legado-with-MD3/.refs/m1/pdf-book-parser/closure-min/Main.kt \
  --manual-extractions cases/pdf-book-parser/manual-extractions.json \
  --out out/case/pdf-book-parser/golden --json
node cases/pdf-book-parser/freeze.mjs                      # 冻结到 cases/pdf-book-parser/golden.json
node --experimental-strip-types cases/pdf-book-parser/src/replay.ts > out/case/pdf-book-parser/actual.json
$HOME/.local/bin/apk2hap verify-fidelity --golden cases/pdf-book-parser/golden.json \
  --actual out/case/pdf-book-parser/actual.json --json
# adapt / diff 两阶段见 case.json

# pageCount 替身 + parseChapters/upBookInfo 不变量（34 条断言，rc=0 才算过）
node cases/pdf-book-parser/pagecount-oracle.mjs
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
| 193–211 | `upBookCover(fastCheck)` | `Bitmap` 缩放 + `BitmapUtils` 落封面文件，属渲染/封面 |
| 226–228 | `finalize()` | 仅 `pdfRenderer?.close()` 的资源释放，靠 GC/生命周期，无语义可对拍 |
| 32 | `companion object {` 头 | 壳行；闭包改写成 `companion object` + `PageSource?` 注入，见下 |

**壳偏差（故意）**：上游 `private val pdfRenderer: PdfRenderer?` 换成本仓桩 `PageSource?`（只暴露
`pageCount`）；`BaseLocalBookParse` 父类换成 `companion object`。因此 kotlinc 会报一条无害警告
`PdfFile.kt:25:24: warning: unnecessary safe call on a non-null receiver of type 'PageSource'`
——桩声明为非空，`?.let` 是上游原文，没有为消警告去改原文。`prepare.mjs` 里有一条守卫：entry 中一旦出现
`override ` 就 `fail`，防止有人把父类继承又加回来而偷偷扩大闭包。

**与诊断的关系**（`harmony/.tmp-work/t2/book-parse-diagnosis.md`）：设备缺陷 #1「PDF 显示 1334 章、无简介」的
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
- 未验证 ArkTS 运行时：`replay.ts` 是 Node 下 `.ts` 语义等价，不是 ArkTS 运行时等价
  （`PIPELINE.md` 硬性规则 8）。
- `<img src="N" >` 只是文本块，鸿蒙侧图片渲染需要另做（渲染属前端面/显示侧，不归本切片）。

## 8. 平台替身：静态页数（`pageCount`）

**这一节的结论不能算成转写覆盖率收益。** 上游 `getPFile():33-41` 用 `ParcelFileDescriptor` +
`PdfRenderer` 打开真实 PDF，页数取自 `pdfRenderer.pageCount`（渲染器自己解析）。鸿蒙侧没有 PDF
渲染 API，且 `@ohos.zlib`（SDK 26.0.0，唯一一版 `@ohos.zlib.d.ts`）**没有同步的内存内 inflate**
——所有 `inflateSync` 返回 `Promise`，因此在同步的 `upBookInfo` 里拿不到解压结果。

于是产品侧改成**自己数页**：

| 文件 | 行数 | 职责 | 性质 |
|---|---|---|---|
| `entry/src/main/ets/service/PdfBookParser.ets` | 162 | 读文件（fileIo/体积上限/失败 `-1`）、`parseChapters`、`upBookInfo` | 读文件+两个方法是转写；`pageCount` 是替身入口 |
| `entry/src/main/ets/service/PdfPageCount.ets` | 401 | `static pageCountFromBytes(bytes): number`，纯函数 | **平台替身** |

一句话口径：**`pageCount` 是替身，`parseChapters`/`upBookInfo` 是转写。**

替身的推导顺序（`PdfPageCount.ets` 头部同样写明）：

1. 明文里已在 `/Type /Pages` 附近 1KB 内找到 `/Count` → 取最大值，**完全不解压**；
2. 否则数 `/Type /Page` 对象个数；
3. 仍为 0 → 扫 `/Type /ObjStm` 对象流，自写 inflate（DEFLATE，RFC1951 stored/fixed/dynamic 三种块）
   后在新字节里再走一遍第 1、2 步；
4. 都失败或抛错 → `-1`（`-1` 与上游「渲染器不可用」等价，走 `书籍导入异常`）。

硬性边界：必须先在明文命中就不解压；解压前校验 zlib 头（首字节 `0x78`、CM=8）；解压输出上限 8MB；
霍夫曼表构建与块循环都有硬上限；非法输入一律抛错由上层折成 `-1`，不吞错。

`pagecount-oracle.mjs` 证明的是**替身行为**（给定字节 → 给定页数，且明文命中不解压），**不是上游等价**：
它用不上 `PdfRenderer`，也就没法证明与 Android 侧页数一致。三份夹具全由 `fixtures/mk.mjs` 自造
（只用 Node 内置模块），不是真实 PDF。
- 设备端仍是模拟器不可用（`KVM device not found`），无新增真机证据。
- **加密 PDF 未验证**：产品侧只要在明文里看到 `/Encrypt` 就直接返回 `-1`（当作解析器不可用），
  不解密、不提示区分「加密」与「损坏」。真实加密样本没跑过。
- **页树跨多个对象流分片未验证**：`PdfPageCount` 最多遍历 16 个 `/Type /ObjStm` 流并取其中
  最大 `/Count`；若某份 PDF 把 `/Pages` 的 Kids 拆到多个流、或页数需要跨流相加，结果会偏小，
  没有样本证明这条路径。
- **线性化（Linearized）顺序假设未验证**：实现假定 `/Count` 出现在 `/Type /Pages` 附近 1KB 内，
  不按 xref/偏移随机访问。线性化重排过的 PDF 是否仍满足该假设，无样本。

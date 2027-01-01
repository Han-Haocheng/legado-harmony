# case: mobi-b5 —— lib/mobi 批 B5（PalmDB 容器 + MobiReader 头读 + MobiBook 核心 + HUFF/CDIC）

> **证据边界（先读这条）**：golden 由闭包内上游 Kotlin 真身（mobi 域 34 文件）经 kotlinc 编译执行产出，
> 边界替身是 `manual-extractions.json` 内联的 3 个 Android stub（`android.os.ParcelFileDescriptor`、
> `android.util.SparseArray`、`androidx.core.util.Pools`）与 JVM 真实 `FileChannel`；
> replay 执行的是由产品 `.ets` 转出的 `.ts`（Node strip-types），证明的是 ETS 语义一致，
> **不等于原 Android 运行时等价**，也不代表 ArkTS 编译器/真机运行时等价。
> 0 个真实 `.mobi/.azw3` 样本，全部输入为 `fixtures.json` 的合成 PDB 记录流。

来源：卡 #590（`.tmp-work/mobi-inventory.md`）的 B5 切片；任务卡 #612；上游 pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`（HapeLee/legado-with-MD3）。

## 闭包与产品对照

| 项 | 值 |
|---|---|
| 闭包 | 34 文件 / 1,650 行（mobi 域整域；显式清单由 prepare.mjs 就位到 `${refs}/mobi-b5/closure`） |
| 产品（本批新增 6 文件） | `lib/mobi/` 下 `PDBFile.ets`(89)、`MobiReader.ets`(248)、`entities/MobiMetadata.ets`(28)、`decompress/CDICData.ets`(12)、`decompress/HuffcdicDecompressor.ets`(145)、`MobiBook.ets`(671) |
| 产品（B1/B2 替换扩展 1 文件） | `utils/ByteBuffer.ets` 149 行（B1 的 110 行补 `limit()/remaining()/slice()/array()`；Java ByteBuffer 语义） |
| harness | `cases/mobi-b5/harness/Main.kt`（Kotlin；12 场景 / 120 项） |
| fixtures | `cases/mobi-b5/fixtures.json`（21 个合成 PDB：hex 常量；hex 生成脚本不随卡入库，见 README 末「固定产物 sha256」） |
| 重放 | `cases/mobi-b5/src/replay.ts`，动态 import `.tmp/tree` 里转出的产品真身 |

| 上游（`app/src/main/java/io/legado/app/lib/mobi/`） | 行 | 产品（`entry/src/main/ets/lib/mobi/`） | 备注 |
|---|---|---|---|
| `PDBFile.kt` | 49 | `PDBFile.ets` | 79B 头 / 偏移表 / `getRecordData`；`ParcelFileDescriptor` → 本地路径 string + `fileIo` |
| `MobiReader.kt` | 232 | `MobiReader.ets` | record0 的 PalmDoc/MOBI/EXTH/KF8 头、boundary 分派、EXTH 类型表 25 项、语言表 79 项 |
| `entities/MobiMetadata.kt` | 13 | `entities/MobiMetadata.ets` | 9 字段 |
| `decompress/CDICData.kt` | 6 | `decompress/CDICData.ets` | 类名 `CDICEntry` 逐字保留；`data/decompressed` 可变 |
| `decompress/HuffcdicDecompressor.kt` | 133 | `decompress/HuffcdicDecompressor.ets` | HUFF 表 + CDIC 字典 + 位流解压；与 `MobiBook` 的 import 环在同批闭合 |
| `MobiBook.kt` | 446 | `MobiBook.ets` | `SparseArray`→`Map`；`finalize()`→显式 `close()`；文本记录/尾条目/流/资源/NCX/封面/INDX-TAGX-CNCX |

## 替身四档登记（可证 / 失效范围）

| # | 替身（位置） | 档 | 可证范围 | 失效范围 |
|---|---|---|---|---|
| 1 | `android.os.ParcelFileDescriptor` → `PDBFile.ets` 构造入参为本地文件路径 `string` + `@kit.CoreFileKit fileIo`（golden 侧 stub 持真实 JVM `FileDescriptor`，令上游 `FileChannel` 随机读真文件） | B 平台替身 | 79B 头（name/type/creator/recordCount）、78 起点偏移表、`getRecordData` 偏移/长度/越界与 buffer position 前移（s01） | Android 文件描述符所有权/dup/Seekable/close 语义；OHOS `fileIo` 运行时权限/沙箱行为未在设备取证 |
| 2 | `java.io.FileInputStream` / `FileChannel.read(buffer, pos)` / `size()` / `close()` → `PDBFile.ets#readChannel` 用 `fileIo.statSync` + `readSync` 绝对偏移读 | A 语言库重写 | 文件末记录长度取文件大小；读入 buffer 后 position=已读字节数；`close()` 关闭 file（s01） | 并发读、通道锁、文件变更后的 `size()` 动态重取（本端构造时缓存 fileSize） |
| 3 | `android.util.SparseArray<T>` → `Map<number, T>`（`IndexEntry.tagMap`/`IndexData.cncx` 已在 B3；本批 `MobiBook` 的 `tagMap`/`cncx` 同样用 Map） | B 平台替身 | 数字 key 的 set/get、同 key 覆盖、缺失键 undefined、按 key 升序取键与 CNCX 0x10000 递进（s11） | SparseArray 内部数组布局/容量压缩/GC 行为；Android 侧 `get` 返回 null 与本端 undefined 在类型边界上的表现差异 |
| 4 | `MobiBook.finalize()`（JVM GC 隐式调 `close()`）→ 删除该钩子，保留显式 `close()` | B 平台替身 | 显式 `close()` 调 `pdbFile.close()`；s01 直接验证 PDBFile.close 后可用 | GC 触发隐式关闭的时序；未显式 close 的泄漏风险 |
| 5 | `java.io.InputStream` / `ByteArrayInputStream` → `MobiBook.ets` 导出 `MobiInputStream` 接口与 `ByteArrayInputStream` 类（`read()`/`readBytes(dst)`/`skip(n)`/`available()`） | A 语言库重写 | 顺序读、批量读、跨记录 skip（含 binarySearch 命中/未命中分支）、EOF 返回 -1、available 扣减（s08 共 14 行） | `mark/reset`、`reader(charset)` 等未实现；B6 `KF6Book/KF8Book` 若消费需另补 |
| 6 | `java.nio.ByteBuffer`（B1 替身）B5 补齐 `limit()/remaining()/slice()/array()` | A 语言库重写 | 大端读取、`position`/`limit` 约束、`slice()` 共享视图与 `array()` 返回底层完整数组（s01/s10/s11） | 非大端 ByteOrder、`compact()/duplicate()/mark()/reset()`；slice 的 `array()` 与 Java 同口径返回整数组（未单独取证 arrayOffset） |
| 7 | `mobi.charset` 的 JVM `Charset.name()` 与既有 `utils/Charsets.ets` 的 `CharsetCodec.name` 大小写差异 | 派单口径（证据对齐） | s03 的 `charset` 行统一用 `lowercase()` 比对（`windows-1252`）；解码行为本身见 s03 标题 `Café` | `Charset.name()` 的原始大小写不再作为判据；非 windows-1252/UTF-8 的 charset 名 |
| 8 | Kotlin `check`/`error`（IllegalStateException）→ JS `Error`（同 message） | 错误细节差异（1:1 允许） | 6 条错误路径的 message 逐字一致：Missing MOBI header / Invalid EXTH header / unknown charset 9999 / unknown compression UTF-8 / Invalid HUFF record / Invalid CDIC record（s05） | 异常类名/栈帧/`cause` 未对拍 |
| 9 | `MobiReader.readMobi` boundary 读取失败时上游 `e.printStackTrace()` → 本端静默 | 日志细节差异（1:1 允许） | 越界 boundary 回退 KF6Book、headers 仍取主记录（s07 `bad_boundary`） | stderr 日志文本；非越界但读到坏头的 boundary 行为未取证 |
| 10 | `MobiBook.getTextRecord` 越界条件恒 false（上游 bug 照抄） | 上游行为 | `index=2` 且 `numTextRecords=2` 时返回 record3 资源字节 `ffd8010203`（s08 `t2Bug`）；`index=-1` 返回 record0 字节；`index=99` 由 PDBFile 抛 `Record index out of bounds` | 越界到文件内的任意记录都按「取 record(index+1)」传播，不保证语义合理 |
| 11 | `MobiBook` 压缩未知时文案插值 `charset`（上游 bug 照抄） | 上游行为 | `unknown compression UTF-8`（s05 `err_comp`） | 1252 编码下应输出 `windows-1252`（未单测） |
| 12 | `MobiHeader.languege` 拼写、`CDICEntry` 类名、`unknown charset $encoding` 等均逐字保留 | 1:1 字段名 | s02/s03/s05/s12 | — |

## 场景清单（12 场景 / 120 项）

| 场景 | 项数 | 覆盖内容 |
|---|---|---|
| `s01_pdb_file` | 14 | PDBFile 头 4 字段、5 条记录 hex、buffer position（309/2）、负/越界索引异常 message、close |
| `s02_mobi_reader_kf6_basic` | 7 | readMobi → KF6Book；PalmDoc 4 字段、MOBI 18 字段、kf8=null、exth 空、metadata 默认值、mobi 引用一致 |
| `s03_mobi_reader_exth_encoding` | 13 | cp1252 标题 `Café`、EXTH 25 键（多值数组、uint 含 -1、未知类型跳过）、metadata 取 EXTH、coverOffset→封面、资源读取、EXTH 类型表 25 项 |
| `s04_mobi_reader_language` | 4 | 语言表：合法区域 `zh-TW`、null 槽回退 `en`、越界区域回退 `zh`、未知语言空串 |
| `s05_mobi_reader_errors` | 6 | Missing MOBI / Invalid EXTH / unknown charset / unknown compression / Invalid HUFF / Invalid CDIC 的 message |
| `s06_mobi_reader_kf8_direct` | 9 | version>=8 直通 KF8Book：kf8 头 5 字段、UTF-8 charset、text0、空 INDX（INDX+TAGX 头 + 0 表项） |
| `s07_mobi_reader_boundary` | 14 | EXTH boundary=3 分派 KF8Book（主记录 resourceStart、boundary 记录头/文本/记录号偏移）；boundary 越界回退 KF6Book |
| `s08_mobibook_text_stream` | 23 | getTextRecord 0/1、上游 bug 的 t2/负索引/99 越界、getNCX=null、getRecord/getResource、文本记录流 read/readBytes/skip(0/1/2/8/12)/EOF/available |
| `s09_mobibook_trailing_lz` | 6 | trailingFlags=2 与 3（多字节尾条目）去尾得 `HELLO`；compression=2 LZ77 解压得 `ABCABC` |
| `s10_huffcdic` | 10 | compression=17480：HUFF/CDIC 构建、位流解压 7 组输入（含递归解压与字典缓存复算）、资源读取 |
| `s11_index_ncx` | 11 | INDX+TAGX+IDXT+CNCX（2 个 CNCX 记录 0x10000 偏移）：3 表项标签/tags/keys、cncx 3 键、getNCX 三层树（index/offset/size/label/heading/pos/parent/first/last/children） |
| `s12_entities_direct` | 3 | MobiMetadata 9 字段直构；CDICEntry 字段初值/原地改写 |

## 转写面（重要）

- **本批转写 6 文件全部落产品**（见上表）；B5 内 `HuffcdicDecompressor ↔ MobiBook` 文件级 import 环用 `import type` 在批内闭合。
- **闭包里 B6 的 5 文件未转写**（仅作 golden 闭包编译用，不宣称其有 golden 覆盖）：
  `KF6Book.kt`(140)、`KF8Book.kt`(289)、`entities/KF6Section.kt`(10)、`entities/KF8Section.kt`(14)、`entities/FdstHeader.kt`(6)。
  其中 `KF6Book/KF8Book` 在 golden 侧被 `MobiReader.readMobi` 真实构造（s02/s07 断言其类名与继承自 `MobiBook` 的 B5 行为）；B6 自身的分节/资源/定位算法不在本批覆盖内。
- **产品侧跨批依赖（未闭合）**：`MobiReader.ets` 按 1:1 直接 import `./KF6Book` 与 `./KF8Book`（B6 文件，main 上尚未移植）；
  B6 落地前 `MobiReader.ets` 在产品树不可编译（本批四门禁不跑产品全量构建，构建由 Lead 统一跑）。
  本批 **replay 侧**在 `.tmp/tree` 内写两个仅重放用的占位子类 `KF6Book.ts`/`KF8Book.ts`（直通 `super(pdbFile, headers, kf8BoundaryOffset, resourceStart)`，不含 B6 逻辑），
  只让 `MobiReader` 的 B5 分派/头解析/`MobiBook` 行为在重放面可执行；它们不是产品代码、不是 B6 替身、不计 B6 覆盖率。
- 产品 `utils/ByteBuffer.ets` 由 B1 的 110 行扩展到 149 行（补 `limit()/remaining()/slice()/array()`），对应同步更新 `cases/mobi-b1b2` 的产品钉与 README 替身说明；B1B2 13 场景重跑仍 PASS。

## 九阶段读数

| 阶段 | 读数 |
|---|---|
| 1 耦合分析 | 复用 #590 侦察读数：B5 6 文件命中平台符号 `ParcelFileDescriptor`、`SparseArray`、`finalize`；其余为 `java.nio`/`java.io` 语言库与 Kotlin 标准库 |
| 2 环境预检 | `apk2hap-cli 0.2.1`（build `a6161aa012bb`）、`kotlinc 2.4.21`、OpenJDK 27.0.1.1、Node v26 |
| 3 最小闭包 | prepare 实测 `files=34 / totalLines=1650 / stubsInClosure=false`（显式 34 文件清单，不跑 extract-closure；`MobiReader` 的 B6 引用是闭包必须覆盖的跨文件依赖） |
| 4 边界 stub | `manual-extractions.json`：3 个 inline stub（ParcelFileDescriptor/SparseArray/Pools），0 replacements |
| 5 harness | 12 场景 / 120 项；输入为 `fixtures.json` 的 Hex 常量与固定字面量；临时 fixture 用相对文件名落盘并在 finally 删除，无时间戳/随机 |
| 6 golden | exit 0、runs=2、stable=true；sha256 `0c443faf4b64099ea97f188d2d810a5a0ea66928360ba1ebf0e286e3937269b8` |
| 7 转写 | 产品 6 个 `.ets` 新增 + `utils/ByteBuffer.ets` 扩展；未转面见上节 |
| 8 重放 | 12 场景 JSON 数组（`actual.json` 落 `out/case/mobi-b5/`，不入库） |
| 9 保真 | verdict=PASS、fidelityPct=100（120/120 项、12/12 场景）、missingScenarios=0、totalItems=120 |
| 10b 产品接入 | 本批不接线（`model/localBook/MobiFile.ets` 与 `ImportService` 闸口另卡）；四门禁不含产品全量构建 |

## 与本端实现的关系（写域与后续接线）

- 本批只落 `lib/mobi/` B5 文件与 `cases/mobi-b5/`；`docs/known-deviations.md` 的第四档登记由 Lead 统一并册（本 README 已逐条写可证/失效范围）。
- `model/localBook/MobiFile.ets` 仍不存在；`ImportService` 的 MOBI 显式拒绝（#345）未改。
- `MobiReader.readMobi` / `PDBFile` 的入参在 ArkTS 侧是本地路径 string（替代 `ParcelFileDescriptor`）；后续 `MobiFile.ets` 接线时直接传 `bookUrl` 路径。

## 复现

```bash
mkdir -p .tmp-work/refs
node cases/mobi-b5/src/prepare.mjs --refs .tmp-work/refs
apk2hap gen-golden --lang jvm --src .tmp-work/refs/mobi-b5/closure --main .tmp-work/refs/mobi-b5/closure/Main.kt --manual-extractions cases/mobi-b5/manual-extractions.json --out out/case/mobi-b5/golden --json
node --experimental-strip-types cases/mobi-b5/src/replay.ts > out/case/mobi-b5/actual.json
apk2hap verify-fidelity --golden cases/mobi-b5/golden.json --actual out/case/mobi-b5/actual.json --json
apk2hap case --case cases/mobi-b5 --refs .tmp-work/refs --json
```

判据：`apk2hap case` 四 stage 全 PASS；`verify-fidelity` 输出 `verdict=PASS`、`fidelityPct=100`（120/120 项、12/12 场景）、`missingScenarios=0`、`totalItems=120`。

## 固定产物 sha256

| 文件 | 行数 | sha256 |
|---|---|---|
| `golden.json`（单行 JSON，12 场景 / 120 项） | 1 | `0c443faf4b64099ea97f188d2d810a5a0ea66928360ba1ebf0e286e3937269b8` |
| `harness/Main.kt` | 408 | `296f3345a53ed414d9484cbe77de31d9b6ca9d6ee6628ad8d45c7caecc616723` |
| `manual-extractions.json` | 26 | `c1c8fa15ea42dd88ae1d480b35ff785e6a9dd645a85db00e8c1a601f27d0cf63` |
| `fixtures.json` | 23 | `14901689d91bf5738fa095554b20e1167178789a3dc66b1b03b416dea45c2aa4` |
| `src/prepare.mjs` | 292 | `c9e55e26b55573e8e09e6fbf0983e08bbdcc801f8fd25c1a3f2194519ac60dd6` |
| `src/replay.ts` | 352 | `0a9f8e6e934b403a956eebcf8a7447556c0c7fbda7f4d707079ef0e6cfb902ed` |
| `case.json` | 139 | `7929d0dac6015ffdb7460c1efd2fa419f2c5b17d182865fe3da5f8cb6f9e87c4` |

## 未覆盖面 / 缺口

- 无真实 `.mobi/.azw3` 样本：只覆盖合成 PDB 记录流（PalmDoc/MOBI/EXTH/KF8 头、HUFF/CDIC、INDX/TAGX/CNCX、KF8 最小空 INDX/FDST、boundary 双头）。
- 未覆盖：真实书的双字节 HUFF 码表（>1 bit 码长、多 CDIC 分片补齐）、KF8 非空 SKEL/FRAG 分节、ODTT/OCR 边界、加密位（encryption 非 0 仅解析不处理）、Windows-1252 未定义字节与非法 UTF-8 序列（沿用 B1 缺口）。
- 未覆盖：`MobiBook.getTextRecordInputStream` 的 `skip` 在负 n / n 超可读量之外的分支；`available()` 归零后再次 `skip`；`readBytes` 跨多记录填充（s08 已覆盖到跨一记录但未循环多记录）。
- 未覆盖：产品 `fileIo` 在真机/模拟器的实际读数（Node 重放只证 ETS 语义）；`@kit.CoreFileKit` 替身为 Node fs。
- 未验证：产品全量构建与可达性（B6 `KF6Book/KF8Book` 未落地，`MobiReader.ets` 暂不可编译；按批次口径构建由 Lead 统一跑）。
- `docs/known-deviations.md` 第 4 档条目待 Lead 并册；本 README 登记表是完整内容来源。

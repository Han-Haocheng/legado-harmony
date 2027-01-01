# case: mobi-b6 —— lib/mobi 批 B6（KF6/KF8 书模型）

> **证据边界（先读这条）**：golden 由闭包内上游 Kotlin 真身（mobi 域 34 文件）经 kotlinc 编译执行产出；
> 边界替身仍沿用 B5 那 3 个 Android stub（`manual-extractions.json` 内联的 `ParcelFileDescriptor`、`SparseArray`、`Pools`）加 JVM 真实 `FileChannel`；
> 重放对象是本仓产品 `.ets` 转出的 `.ts`（Node strip-types 运行），它证明 ETS 语义一致，
> **不等于原 Android 运行时等价**，也不代表 ArkTS 编译器/真机运行时等价。
> 0 个真实 `.mobi/.azw3` 样本，全部输入为 `fixtures.json` 的合成 PDB 记录流。

来源：任务卡 #622（B6 切片）；上游盘点 #590；上游 pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`（HapeLee/legado-with-MD3）。

## 闭包与产品对照

| 项 | 值 |
|---|---|
| 闭包 | 34 文件 / 1,650 行（mobi 域整域；prepare.mjs 显式清单就位到 `${refs}/mobi-b6/closure`） |
| 产品（B6 新增 5 文件） | `KF6Book.ets`(294)、`KF8Book.ets`(494)、`entities/FdstHeader.ets`(13)、`entities/KF6Section.ets`(23)、`entities/KF8Section.ets`(35) |
| 依赖 | B1–B5 产品文件（B5 已随 PR #620 并入 main）；闭包含整域 34 文件仅作 golden 编译 |
| harness | `cases/mobi-b6/harness/Main.kt`（Kotlin；12 场景 / 171 项） |
| fixtures | `cases/mobi-b6/fixtures.json`（11 个合成 PDB：KF6 6 个 + KF8 5 个；hex 生成脚本不入库） |
| 重放 | `cases/mobi-b6/src/replay.ts`，动态 import `.tmp/tree` 里转出的产品真身（36 个文件含 Charsets） |

| B6 上游 Kotlin 文件 | 上游行 | 本仓产品实现 | 承载点 |
|---|---|---|---|
| `KF6Book.kt` | 140 | `KF6Book.ets` | mbp pagebreak 滑窗分节、NCX→TOC、sectionIdMap、按 href 取节/资源 |
| `KF8Book.kt` | 289 | `KF8Book.ets` | FDST 表、SKEL/FRAG 索引、分节、KF8 NCX→pos URI、`getTextByHref` 拼接、flow 文本 |
| `entities/FdstHeader.kt` | 6 | `entities/FdstHeader.ets` | `magic`/`numEntries` |
| `entities/KF6Section.kt` | 10 | `entities/KF6Section.ets` | 字段 + `next` 默认 null |
| `entities/KF8Section.kt` | 14 | `entities/KF8Section.ets` | `frags` 数组 + `linear` 只读 getter + `next` 默认 null |

## 替身四档登记（可证 / 失效范围）

| # | 替身（位置） | 档 | 可证范围 | 失效范围 |
|---|---|---|---|---|
| 1 | `java.nio.CharBuffer` 子集（capacity/limit/position/flip/compact/put）→ `KF6Book.ets` 私有 `CharWindow` | A 语言库重写 | KF6 初始填充、翻页正则匹配、满缓冲 double 扩容（s02）、非零 position compact（s03）、短流 EOF（s01/s05 空节/尾节） | Java 完整 CharBuffer API（mark/reset/duplicate/视图/只读缓冲）；非 ISO-8859-1 字符集 |
| 2 | `java.util.regex.Pattern/Matcher` 在 CharBuffer 上的 `find/start/end/reset` → `findPagebreak` + 正则 `mbpPagebreakRegex` | A 语言库重写 | 大小写不敏感、`<pagebreak>`/`<mbp:pagebreak/>`/`< pagebreak >`/属性版/`<pagebreakX>` 的最左匹配与位置（s01/s02/s03/s05）；显式 ASCII 空白类与 Java 默认 `s` 同口径 | Java Matcher 的其他 API（分组/region/透明边界/lookaround/回溯引用）；零宽匹配 |
| 3 | `InputStream.reader(ISO_8859_1).read(CharBuffer)` → `readCharsInto`（逐字节 0..255 装字符，填到 limit 或 EOF 返回 -1） | A 语言库重写 | 跨文本记录拼接后按 4096 缓冲读取；EOF 判断位置与 s02/s03 的分支（含 compact/double 后重填）；`available` 取总文本长度 | InputStreamReader/StreamDecoder 的预读缓冲与 BOM/其他字符集；非单字节编码 |
| 4 | Kotlin `String.substringAfter` / `toIntOrNull` / `toInt(radix)` / `ByteArray.copyInto` → `KF6Book.ets`/`KF8Book.ets` 本地 helper | A 语言库重写 | `recindex:`/`filepos:` 缺失分隔符与非法数字（s01/s10）；base32 字母大小写/带符号/非法字符/溢出（s09）；`copyInto` 重叠 memmove（s06/s07 拼接） | 完整 Kotlin 数字解析边界（下划线/Unicode 数字/精确异常文案）；`copyInto` 越界异常类型 |
| 5 | `java.nio.ByteBuffer`（B1/B5 替身）本批消费 `position/readString/readUInt32` | A 语言库重写（复用） | FDST 头/表项、SKEL/FRAG/NCX 索引记录读取与缓冲位置（s04/s06/s08/s09） | 非大端 ByteOrder、未消费的 ByteBuffer 方法 |
| 6 | Kotlin `List.filter/slice/sumOf/withIndex/fold/map` → 同文件顺序循环展开 | A 语言库重写 | 分片选中、逐项汇总、索引遍历顺序（s06/s07/s08） | Kotlin 集合视图/惰性序列与其他高阶扩展 |
| 7 | `readFdstTable` 的 catch 内 `e.printStackTrace()` → 静默；`readFdstHeader`/`error()` 文案保留 | 日志细节差异（1:1 允许） | 坏 magic（`Missing FDST record` 被捕获）、越界 FDST 记录、部分表项三种失败后字段状态（null/部分初始化）（s08） | stderr 日志文本；异常类名/栈帧 |
| 8 | `headers.kf8!!` 的 Kotlin NPE → TS `throw new Error('null')` | 错误细节差异（1:1 允许） | 代码路径保留（KF8Book 仅在 version>=8 构造） | NPE 类名/文案；未构造 kf8=null 的 KF8Book 场景 |
| 9 | 上游 data class 生成方法（equals/hashCode/toString/copy/componentN）未转 | 1:1 字段口径 | 字段名/构造顺序/默认值逐字保留 | 本域 34 文件无消费者；不声称 data class 全方法等价 |
| 10 | `java.util.Locale.ROOT` + `Int.toString(radix)` + `padStart` → `toString(32).toUpperCase().padStart` | A 语言库重写 | `makePosURI` 对 fid/off 的 base32 大写定长（s09 经 NCX 产出）；filepos 十进制左补零（s01/s04） | 负数的补零结果未取证（无负 fid/off 样本） |

## 场景清单（12 场景 / 171 项）

| 场景 | 项数 | 覆盖内容 |
|---|---|---|
| `s01_kf6_sections_text` | 29 | KF6 三节 + 尾节：代码块分节字段/next 链/文本、byHref 边界与异常输入、toc/sectionIdMap 空、recindex 资源（含越界与负下标透传） |
| `s02_kf6_sections_grow` | 8 | 4,100 字符无匹配→满缓冲 double 到 8192；多文本记录；三节元数据与文本首尾 |
| `s03_kf6_sections_compact` | 8 | 首匹配在 0 后满缓冲→compact 丢弃前缀并累计 droppedOffset；尾节；文本首尾 |
| `s04_kf6_ncx_toc_map` | 19 | KF6 NCX 四节点树（含越界 filepos）→ TOC 嵌套与 sectionIdMap 分桶；各节文本 |
| `s05_kf6_edge_shapes` | 17 | 无 pagebreak 空节集；大小写/空白/mbp 前缀/属性/`<pagebreakX>` 边界节切分与文本 |
| `s06_kf8_sections_text` | 13 | KF8 两节：SKEL/FRAG 字段、insertOffset 插入拼接文本、totalLength、linear、next 链、byHref（大小写/不存在/非法） |
| `s07_kf8_text_by_href` | 8 | 同节/跨节/丢弃前缀片/首末片截断/同片尾切；非法 URI 返回空串；非法 base32 抛错 |
| `s08_kf8_fdst_flow` | 25 | FDST flow 0/1、mime 后缀、嵌入前后缀、越界/负起点/零长、坏 magic/越界 FDST/部分表项三变的回退读数 |
| `s09_kf8_ncx_uri` | 16 | KF8 NCX→pos URI→TOC 嵌套与 sectionIdMap；parsePosURI 大小写/嵌入/缺段/非法字符/溢出/前导符号 |
| `s10_kf8_resource_url` | 15 | recindex（正常/负下标/怪前缀/非法）与 embed（id base32、mime、flow 返回 null、非法字符） |
| `s11_kf8_nofrags` | 8 | 无 FRAG 的 SKEL：空 frags、href 空串、linear=false、getSectionText 取骨架原文、无 flow/无 NCX |
| `s12_entities_direct` | 5 | FdstHeader 直构；KF6Section next 默认与赋值；KF8Section linear true/false 与 next 链 |

## 转写面（重要）

- 本批 5 个上游文件全部落产品（上表）；mobi 域 34 文件在 B1–B6 后全部有产品对应物（`ByteBuffer.ets` 为 ArkTS 语言库替身）。
- 闭包无未转上游文件；B5 在 `cases/mobi-b5` 里为 B6 预留的占位子类仅存在于 B5 重放树，本批产品与重放均使用真身 `KF6Book.ets`/`KF8Book.ets`。
- 本批只改产品 `lib/mobi/` 的 5 个新文件与 `cases/mobi-b6/`；不改 `MobiBook.ets`/`MobiReader.ets`/既有 case。

## 九阶段读数

| 阶段 | 读数 |
|---|---|
| 1 耦合分析 | B6 5 文件仅消费 JDK 语言库（CharBuffer/Pattern/Reader/List/String）+ 同域 B1–B5 产品（ByteBuffer/Charset/PDBFile/MobiBook）；无新增 Android 平台符号 |
| 2 环境预检 | apk2hap-cli 0.2.1（build `a6161aa012bb`）、kotlinc、OpenJDK、Node v26 |
| 3 最小闭包 | prepare 实测 `files=34 / totalLines=1650 / stubsInClosure=false`（显式整域清单） |
| 4 边界 stub | `manual-extractions.json`：3 个 inline stub（与 B5 同三个 Android 边界符号），0 replacements |
| 5 harness | 12 场景 / 171 项；输入全部为 `fixtures.json` hex；临时 fixture 落相对文件名并在 finally 删除，无时间/随机/网络 |
| 6 golden | exit 0、runs=2、stable=true；sha256 `41746738c70d8243655dcd1a75fd0e73b18d9d24900f35ad2066de28625bf140` |
| 7 转写 | 产品新增 5 个 `.ets`（共 859 行含注释/helper）；重放树由 prepare 从 36 个产品文件生成 |
| 8 重放 | 12 场景 JSON 数组（`out/case/mobi-b6/actual.json`，不入库） |
| 9 保真 | verdict=PASS、fidelityPct=100（171/171 项、12/12 场景）、missingScenarios=0、totalItems=171 |
| 10b 产品接入 | 本批不接线（`model/localBook/MobiFile.ets` 与 `ImportService` 闸口另卡）；四门禁不含产品全量构建，构建由 Lead 统一跑 |

## 复现

```bash
mkdir -p .tmp-work/refs
node cases/mobi-b6/src/prepare.mjs --refs .tmp-work/refs
$HOME/.local/bin/apk2hap gen-golden --lang jvm --src .tmp-work/refs/mobi-b6/closure --main .tmp-work/refs/mobi-b6/closure/Main.kt --manual-extractions cases/mobi-b6/manual-extractions.json --out out/case/mobi-b6/golden --json
node --experimental-strip-types cases/mobi-b6/src/replay.ts > out/case/mobi-b6/actual.json
$HOME/.local/bin/apk2hap verify-fidelity --golden cases/mobi-b6/golden.json --actual out/case/mobi-b6/actual.json --json
$HOME/.local/bin/apk2hap case --case cases/mobi-b6 --refs .tmp-work/refs --json
```

判据：`apk2hap case` 四 stage 全 PASS；`verify-fidelity` 输出 `verdict=PASS`、`fidelityPct=100`（171/171 项、12/12 场景）、`missingScenarios=0`、`totalItems=171`。

## 固定产物 sha256

| 文件 | 行数 | sha256 |
|---|---|---|
| `golden.json`（单行 JSON，12 场景 / 171 项） | 1 | `41746738c70d8243655dcd1a75fd0e73b18d9d24900f35ad2066de28625bf140` |
| `harness/Main.kt` | 362 | `b162c71a83b11585d561c87c9381d3835fcb4ad133b9cb5f2baafec47bde7a96` |
| `manual-extractions.json`（三 stub 与 B5 同文） | 26 | `c1c8fa15ea42dd88ae1d480b35ff785e6a9dd645a85db00e8c1a601f27d0cf63` |
| `fixtures.json` | 13 | `153d268eef9b8e4cb22ee0bbdda2b8b073707440611e27295a2f8dd92e1630c4` |
| `src/prepare.mjs` | 260 | `df87f19d608061b2b44f088a6ec153211a92262ba9177c44c8124cb05fae11f0` |
| `src/replay.ts` | 346 | `2aff9fbd3b5f2cf1d8ed9bf8897440bb22d61b605ad268354475355df0f9de3b` |
| `case.json` | 139 | `119ab9078c52953164f84ae1964332ca4f0dd49484116ef7fab0947c03dec4b1` |

## 未覆盖面 / 缺口

- 无真实 `.mobi/.azw3` 样本：全部为合成 PDB 记录流与合成 INDX/SKEL/FRAG/FDST 表。
- KF6 分节未覆盖：文本恰在 4096 整倍边界且末匹配落在 limit 的路径（上游该情形会因 Reader.read 返回 0 死循环，本批 fixture 均保留 match 后尾字节规避）；非 ASCII 空白（如 NBSP）与 Java `\s` 默认 ASCII 的差异未取证。
- KF6 getIndexByHref 的负数 filepos、含前导 `+` 的 filepos 未单测；getSectionText 对负 length/超 available 的异常未覆盖。
- KF8 getTextByHref 未覆盖：区间内无 frag 触发 `frags.last()` 空列表异常；startFid 不在任何 section（`sections[-1]` 越界）；pos.offset 超过片段长度导致负数组大小；nextPos.offset 越过 frag length 的负截断。
- KF8 getFlowText 未覆盖：FDST numEntries 为负的分配失败、getRaw 跳过超长文本后的零填充/异常；flow index 巨大值的溢出。
- KF8 索引读取未覆盖：FRAG 标签非十进制（`label.toInt()` 抛错）、CNCX 键缺失导致 selector 为 undefined、缺 tag 2/4/6 或 SKEL 缺 tag 1/6 的空 tagValues 访问。
- KF8 NCX 未覆盖：`item.pos == null` 或 pos 长度不足 2 的异常路径。
- `KF8Book` 在 headers.kf8=null 时构造的抛错文案只保留代码路径；实体 data class 的自动生成方法未转（同 B5 口径）。
- 产品 `KF6Book.ets`/`KF8Book.ets` 的 ArkTS 编译（hvigor）与真机/模拟器运行未由本卡取证（Node 重放只证 ETS 语义）；`docs/known-deviations.md` 第 4 档条目由 Lead 并册。

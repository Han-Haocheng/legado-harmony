# case: mobi-b1b2 —— lib/mobi 批 B1+B2（utils/解压原语 + 头/记录实体）

> **证据边界（先读这条）**：golden 由闭包内上游 Kotlin 真身（10 文件）经 kotlinc 编译执行产出，
> 唯一内联边界替身是 `androidx.core.util.Pools.SynchronizedPool`（只满足编译期类型，不改变 decompress 输出）；
> replay 跑的是产品 `.ets` 转出的 `.ts`（Node strip-types），证明的是 ETS 语义一致，
> **不等于原 Android 运行时等价**，也不代表 ArkTS 编译器/真机运行时等价。

来源：卡 #590（`.tmp-work/mobi-inventory.md`）的 B1+B2 切片；上游 pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`（HapeLee/legado-with-MD3）。

## 闭包与产品对照

| 项 | 值 |
|---|---|
| 闭包 | 10 文件 / 198 行（B1 144 + B2 54），显式清单由 prepare.mjs 就位到 `${refs}/mobi-b1b2/closure` |
| 产品 | `entry/src/main/ets/lib/mobi/**` 新增 11 个 `.ets`（另新增 1 个语言库替身文件） |
| harness | `cases/mobi-b1b2/harness/Main.kt`（Kotlin；13 场景 / 78 项） |
| 重放 | `cases/mobi-b1b2/src/replay.ts`，动态 import `.tmp/tree` 里转出的产品真身 |

| 上游文件（`app/src/main/java/io/legado/app/lib/mobi/`） | 行 | 产品 `.ets`（`entry/src/main/ets/lib/mobi/`） | 备注 |
|---|---|---|---|
| `utils/BitwiseExtensions.kt` | 7 | `utils/BitwiseExtensions.ets` | 3 条 `infix fun ... and` → `byteAnd`/`shortAnd`/`intAnd` |
| `utils/ByteBufferExtensions.kt` | 72 | `utils/ByteBufferExtensions.ets` | 依赖 `utils/ByteBuffer.ets` 替身；重载合并为可选参数 |
| `decompress/Decompressor.kt` | 7 | `decompress/Decompressor.ets` | interface，`ByteArray` → `Uint8Array` |
| `decompress/PlainDecompressor.kt` | 9 | `decompress/PlainDecompressor.ets` | 恒等返回同一引用 |
| `decompress/Lz77Decompressor.kt` | 49 | `decompress/Lz77Decompressor.ets` | 含 `SynchronizedPool` 局部替身与越界保护 |
| `entities/PalmDocHeader.kt` | 8 | `entities/PalmDocHeader.ets` | 4 字段 |
| `entities/MobiHeader.kt` | 22 | `entities/MobiHeader.ets` | 18 字段，含上游拼写 `languege` |
| `entities/KF8Header.kt` | 9 | `entities/KF8Header.ets` | 5 字段 |
| `entities/MobiEntryHeaders.kt` | 8 | `entities/MobiEntryHeaders.ets` | `exth: Map<string, Object>`；`kf8` 可空 |
| `entities/ExthRecordType.kt` | 7 | `entities/ExthRecordType.ets` | 默认 `type="string"`、`many=false` |

## 替身四档登记（可证 / 失效范围）

| # | 替身（位置） | 档 | 可证范围 | 失效范围 |
|---|---|---|---|---|
| 1 | `androidx.core.util.Pools.SynchronizedPool` → `decompress/Lz77Decompressor.ets#SynchronizedPool`（容量 2、后进先出） | B 平台替身 | 只复用输出缓冲；decompress 输出字节与上游一致（s06/s07/s08，golden 侧 stub 恒不缓存仍同值） | AndroidX 的互斥锁语义（ArkTS 单线程/Worker 各自实例）、池满 release=false 的调用方可观测点未取证 |
| 2 | `java.nio.ByteBuffer` → `utils/ByteBuffer.ets` | A 语言库重写 | 大端 u8/u16/u32/u64、getBytes、position 赋值/读取、BufferUnderflowException/IllegalArgumentException 同名错误（s02/s03/s04）；B5 已补 `limit()/remaining()/slice()/array()`（B1B2 13 场景重跑仍 PASS） | 仍不支持非大端 ByteOrder；异常消息文本未逐字对拍；`slice()/array()` 由 cases/mobi-b5 取证 |
| 3 | `java.nio.charset.Charset` → 既有产品真源 `utils/Charsets.ets`（本批只 import 不改）；重放侧 `@kit.ArkTS` → `KitArkTs.ts`（Node TextDecoder） | A 语言库/平台编码器 | UTF-8 与 windows-1252 **已定义字节**映射一致（s04） | windows-1252 未定义字节 `0x81/0x8D/0x8F/0x90/0x9D`：JVM Charset 输出 U+FFFD，Node ICU（WHATWG）输出 C1 控制字符——已实测不一致，该行从 golden 移除并登记为缺口；非法/截断 UTF-8 的 U+FFFD 归并策略未取证；OHOS `util.TextDecoder` 运行时行为未在 Node 重放面证明 |
| 4 | 默认字符集固定 UTF-8（覆盖上游 `String(bytes)` 走平台默认） | 派单口径（语言环境） | Android/JVM 默认字符集为 UTF-8 时同值（s04 的无 charset 重载） | 非 UTF-8 默认字符集运行环境未覆盖 |
| 5 | JVM 定长数组/缓冲区越界语义 → 显式检查抛同名 Error 子类 | 平台语义补齐 | 越界读抛 `BufferUnderflowException`、position 超界抛 `IllegalArgumentException`、LZ77 输出越界抛 `ArrayIndexOutOfBoundsException`（s02/s08） | 异常消息文案与栈帧未对拍 |
| 6 | Kotlin `data class` 生成成员（equals/hashCode/toString/copy/componentN）未转 | 证据缺口（非替身） | 5 个实体在本域 34 文件内只作字段容器，无结构相等/拷贝消费者（字段构造与读取由 s09–s13 覆盖） | 若后续批次出现结构相等、copy 或 componentN 用法，需另补实现与 golden |

## 场景清单（13 场景 / 78 项）

| 场景 | 项数 | 覆盖内容 |
|---|---|---|
| `s01_bitwise_and` | 12 | Byte/Short 的符号扩展 and（-1/-128/-32768）、大掩码（0x1FF/0x1FFFF）、Int.and(Long) 三条 Long 掩码 |
| `s02_bytebuffer_scalars` | 14 | readUInt8/16/32/64 带 offset 与无参顺序读；大端正负值、position 前移、3 类越界错误 simple name |
| `s03_bytebuffer_arrays` | 8 | readByteArray 两种重载、readIntArray、readUInt16Array、零长读与 position 读数 |
| `s04_bytebuffer_strings` | 8 | readString 三种重载：ASCII、UTF-8 中文（默认与显式）、windows-1252 已定义字节、顺序读 pos |
| `s05_plain_decompressor` | 4 | 空数组/字节串/文本身份返回（sameRef=true），跨实例同样恒等 |
| `s06_lz77_literals_and_spaces` | 7 | 0x01..0x08 字面块（含截断）、0x09..0x7F 单字节（含 0x00/0x7F）、0xC0.. 空格分支、尾部孤字节；0..255 全码表喂入 |
| `s07_lz77_backrefs` | 6 | location=3/1/4 与重叠复制、location=0、location>o、配对字节缺失 |
| `s08_lz77_pool_reuse_and_bounds` | 4 | 同实例两次调用与新鲜实例输出等值、location=2047 大距离（digest）、textRecordSize=4 写越界抛 ArrayIndexOutOfBoundsException |
| `s09_palmdoc_header` | 3 | 4 字段构造；含 0/负数/65535 透传 |
| `s10_mobi_header` | 2 | 18 字段逐个打印；`languege` 拼写保留；含负值构造 |
| `s11_kf8_header` | 2 | 5 字段逐个；含负值构造 |
| `s12_mobi_entry_headers` | 2 | 聚合实体；exth Map 的 String/Int/List 三值型按 key 排序输出；kf8=null 与非 null |
| `s13_exth_record_type` | 6 | 默认值（type="string"、many=false）、显式覆盖、Kotlin named 参数调用对应形态、空串 |

## 九阶段读数

| 阶段 | 读数 |
|---|---|
| 1 耦合分析 | 复用 #590 侦察读数：本 10 文件仅 `Lz77Decompressor.kt` 命中 `androidx.core.util.Pools.SynchronizedPool` 1 个平台符号，其余纯 Kotlin/JVM 标准库 |
| 2 环境预检 | `apk2hap-cli 0.2.1`（build `a6161aa012bb`）、`kotlinc 2.4.21`、JRE 27.0.1.1（`file.encoding=UTF-8`） |
| 3 最小闭包 | prepare 实测 `files=10 / totalLines=198 / stubsInClosure=false`（显式清单，不跑 extract-closure；10 文件间无跨模块内部依赖） |
| 4 边界 stub | `manual-extractions.json`：1 个 inline stub（`androidx/core/util/Pools`），0 replacements |
| 5 harness | 13 场景 / 78 项；输入为 hex 常量与字面量，无时间戳/随机/绝对路径 |
| 6 golden | exit 0、runs=2、stable=true；sha256 `49f9289797711e331b754cc422425d8b366ada891d60920341f2fd33334938de` |
| 7 转写 | 产品 11 个 `.ets`（10 个 1:1 + `utils/ByteBuffer.ets` 语言库替身）；未转面见下节 |
| 8 重放 | 13 场景 JSON 数组（`actual.json` 落盘 out/，不入库） |
| 9 保真 | verdict=PASS、fidelityPct=100（78/78 项、13/13 场景）、missingScenarios=0、totalItems=78 |

## 转写面（重要）

- B1 5 文件 + B2 5 文件**全部转写**，无闭包子集裁剪；未转文件 0。
- 产品新增 `utils/ByteBuffer.ets`（110 行）是 `java.nio.ByteBuffer` 的语言库替身，不对应任何上游文件；其行为证据来自 s02/s03/s04。
- 真实 `androidx.core.util.Pools.SynchronizedPool` 未转（B 档替身，见登记 #1）。
- 未覆盖：JVM 异常消息/栈帧文案；windows-1252 未定义字节与非法 UTF-8 序列（见登记 #3）；未实现 ByteBuffer 的 limit/slice/remaining（B5 才消费）。

## 与本端实现的关系（写域与后续接线）

- 本批只落 `lib/mobi/` 基础层；产品入口（`MobiFile`/`MobiBook`/`MobiReader` 等）在 B5/B6，尚未 import 本批文件，按 AGENTS §4.2 属待接线（死码登记），本批不跑 hvigor/reach（批次验证口径）。
- 现有导入闸口 `ImportService` 的 MOBI 显式拒绝（#345）未改；解除拒绝与产品接线另卡。
- 四档替身登记见本 README 上节；`docs/known-deviations.md` 不在本批写域，收口由 Lead 统一并册。

## 复现

```bash
mkdir -p .tmp-work/refs
node cases/mobi-b1b2/src/prepare.mjs --refs .tmp-work/refs
apk2hap gen-golden --lang jvm --src .tmp-work/refs/mobi-b1b2/closure --main .tmp-work/refs/mobi-b1b2/closure/Main.kt --manual-extractions cases/mobi-b1b2/manual-extractions.json --out out/case/mobi-b1b2/golden --json
node --experimental-strip-types cases/mobi-b1b2/src/replay.ts > out/case/mobi-b1b2/actual.json
apk2hap verify-fidelity --golden cases/mobi-b1b2/golden.json --actual out/case/mobi-b1b2/actual.json --json
apk2hap case --case cases/mobi-b1b2 --refs refs --json
```

判据：`apk2hap case` 四 stage 全 PASS；`verify-fidelity` 输出 `verdict=PASS`、`fidelityPct=100`、`missingScenarios=0`、`totalItems=78`。

## 固定产物 sha256

| 文件 | 行数 | sha256 |
|---|---|---|
| `golden.json`（单行 JSON，13 场景 / 78 项） | 1 | `49f9289797711e331b754cc422425d8b366ada891d60920341f2fd33334938de` |
| `harness/Main.kt` | 393 | `4447a5cd39dbdd556e14d412146a0753c6a7a1c9cf6b0b68b5259bf5563942fa` |
| `manual-extractions.json` | 13 | `d07a73f58d6b35b4b6fe4a3577f62f0ab98ac5afc54206657df88d4b67d0eec4` |
| `src/prepare.mjs` | 176 | `075c4f3d1d8c3dde629e77fc5f47536f4f8f72f112ed22e54a661df0c7fb860b` |
| `src/replay.ts` | 466 | `d6be93077a2a8dacad868569800dd5effcd20f6c962f341ab43de5c0cbbea5bd` |
| `case.json` | 115 | `b3aadffd03d1a7ad3c3488683e8bf9e6376ea45942dcd6486bb955c749ed2f0f` |

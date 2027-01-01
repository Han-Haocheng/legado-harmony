# case: epub-bom-proxy（modules/book 批次 3 切片 2 · BOMInputStream / ProxyInputStream）

> **证据边界（先读这条）**：golden 来自上游 5 文件闭包（BOMInputStream 383 行 + ProxyInputStream 252 行，加依赖 ByteOrderMark / IOConsumer / IOUtil），在 JDK 27 上用 javac 编译执行；`android.os.Build` 由 manual-extractions 的可写 `SDK_INT` 平台替身提供，`android.util.Log` 不在本闭包。TS 侧重放还依赖 `src/javaIo.ts` 的 JDK 流替身层。故本案 golden 只代表「上游 BOM/代理流逻辑 + 替身语义」，**不能**声称与原 Android 系统上的实现等价。

## 切片定位

- 上游入口：`util/commons/io/BOMInputStream.java`、`util/commons/io/ProxyInputStream.java`，pin `2e2c63c3a7d2`；闭包另含 `ByteOrderMark.java`、`IOConsumer.java`、`IOUtil.java`。
- 新增 2 文件 / 635 行（`wc -l`）；其余 3 文件是依赖面，已在 `epub-bom`（ByteOrderMark）与 `epub-io-util`（IOUtil/IOConsumer）各自成案。
- 四档归类：A×1（ProxyInputStream 纯 JDK 1:1）+ B×1（BOMInputStream 依赖 `android.os.Build.SDK_INT` 排序分支，局部替身）。

## 闭包与闸门读数

| 项 | 实测 |
|---|---|
| 闭包文件 | 5（BOMInputStream 383 + ProxyInputStream 252 + ByteOrderMark 203 + IOConsumer 59 + IOUtil 959） |
| prepare 报数 | files=5 / totalLines=1860 / stubsInClosure=false |
| 3b 去污染 | 闭包内无 `tools/`、无 `cases/`；stub 只经 manual-extractions 内联注入，不预置进闭包 |
| 3c 外部库闸 | JDK（java.io / java.util）+ android.os.Build 单符号，无第三方语义库，未命中 |
| 3d 自研耦合闸 | manualExtractions=1（仅平台类）< 8，未命中 |
| ROI 双门 | 门 A 不承诺自动转写；门 B body=635、evidenceCost=518+1、stubFiles=1 ≤ 2×2，通过 |

## 替身登记（第四档：平台替身）

| 符号 | 做法 | 可证范围 | 失效范围 |
|---|---|---|---|
| android.os.Build（VERSION.SDK_INT / VERSION_CODES.N） | manual-extractions 内联类：`VERSION_CODES.N=24`，`VERSION.SDK_INT` 为可写 int（默认 24）；harness 在 s7 切 23 与 24；TS 侧 `Build.SDK_INT` 同语义 | BOM 长度降序排序分支在 SDK<24 与 ≥24 的开关行为；排序稳定序（等长保持输入序） | 真实 Android Build 字段为 final 且不可改写；其它 Build 版本码、设备/厂商差异未模拟 |
| java.io 流族 + java.nio.charset（TS 侧 `javaIo.ts`） | 手写 ByteArray* / String* / Charset 编解码等替身 | harness 触达的 read/skip/mark/reset/available/close 与 UTF-8/US-ASCII 编解码 | 真实设备 I/O、畸形序列解码细节、NIO 全量 API 未覆盖 |

## 九阶段读数（2026-01-02 实测）

| 阶段 | 读数 |
|---|---|
| 1 判栈 | 复用 modules/book 判栈结论；BOM/Proxy 面纯 JVM + 单平台类，无 blocker |
| 2 闭包 | prepare 就位 5 文件 / totalLines=1860 |
| 3 分诊 | triage-boundary 无候选；入口取 BOMInputStream/ProxyInputStream |
| 4 边界 stub | manual-extractions 1 个平台类（android.os.Build）；javac 0 未解析 |
| 5 harness | 7 场景：单 BOM 探测、多 BOM 与构造校验、read 重载、mark/reset/skip/available/close、Proxy 钩子、Proxy IOException 路径、SDK 排序分支 |
| 6 golden | gen-golden exit 0、stable=true、runs=2 |
| 7 转写 | `src/epubBomProxy.ts` 279 行；另复用 byteOrderMark.ts 148 / ioUtil.ts 484 / javaIo.ts 834 |
| 8 重放 | 7 场景 / 82 项 |
| 9 保真 | verdict=PASS、fidelityPct=100（82/82 项、7/7 场景）、missingScenarios=0 |
| 10 适配 | adapt-arkts --fail-on-residual 残留 0（扫描 4 文件） |

## 覆盖面（golden 断言点）

- 五种 BOM（UTF-8/UTF-16BE/UTF-16LE/UTF-32BE/UTF-32LE）的 exclude/include 两态：hasBOM、getBOMCharsetName、读出字节序列。
- 默认构造（仅 UTF-8）、`(delegate, include)` 构造、varargs 排除构造、无 BOM、空流、仅 BOM 流。
- 多 BOM 数组排序检测（UTF-32BE / UTF-16BE 命中）、空数组 IllegalArgumentException("No BOMs specified")、未配置 BOM 时 hasBOM(bom) 的报错消息（含 ByteOrderMark.toString 的十六进制大小写）。
- `ByteOrderMark.equals` 按字节的 contains 语义：换 charset 名但同字节的 BOM 仍视为已配置。
- maxBomSize 大于命中 BOM 长度时的 fbIndex 缓冲路径（UTF-8 3 字节 BOM 在 4 字节 max 下）。
- `read()`、`read(byte[])`、`read(byte[], off, len)` 全路径：含 include=true 时缓冲小于 BOM、len=0、仅 BOM 流。
- `mark/reset`（首次读前与读后两种 markedAtStart 分支）、`skip`（include/exclude、超尾、0）、`available`（BOM 探测前后）、markSupported 委托、close 委托与 close 抛错传播。
- ProxyInputStream：beforeRead/afterRead 参数（1、缓冲长度、off/len 的 len、EOF=-1）、skip/available/reset/close 的异常处理、默认重抛与子类吞掉（返回 EOF/0）两条路径、close 经 IOUtil.close(consumer) 的 handleIOException 回调。
- SDK 分支：同一 UTF-32LE 输入在 SDK_INT=23（不排序，UTF-16LE 先命中）与 24（排序，UTF-32LE 命中）下检出结果不同；varargs 排除构造同测。

## 转写面（重要）

- 全转 `BOMInputStream`：hasBOM()/hasBOM(bom)/getBOM/getBOMCharsetName、三个 read 重载、mark/reset/skip；构造器 4 个合并为按第二参类型（undefined/boolean/数组）分派的 TS 构造器，与上游 4 个重载一一对应。
- 全转 `ProxyInputStream`：read 三形态、skip、available、close、mark、reset、markSupported 与受保护钩子 beforeRead/afterRead/handleIOException。字段 `in` 在 TS 侧命名 `inStream`；`synchronized` 不做并发断言。
- 未转写：无（两个上游文件的方法面全部落 TS）；TS 侧未实现 Java `serialVersionUID`/注解语义。
- 依赖文件 TS 副本：`byteOrderMark.ts`（与 epub-bom 同源）、`ioUtil.ts`/`javaIo.ts`（与 epub-io-util 同源），均随本案 store-only 一起接受 adapt 扫描。

## 差异登记

- 上游 `Build.VERSION.SDK_INT >= Build.VERSION_CODES.N` 的分支在 TS 写成 `Build.SDK_INT >= Build.VERSION_CODES_N`（`Build` 为平台替身类，可写 SDK_INT）；harness 用同一可写 stub 切 23/24。
- TS `ByteOrderMark.equals` 的入参类型宽于 Java；`hasBOM(bom)` 的 contains 用逐项 equals（按字节）而非引用相等，与上游 `List.contains` 一致。
- Java `in.mark/read/skip` 的可重入/同步语义不在 golden 断言面；TS 中以普通方法承载。

## 与产品实现关系

证据基座切片：本 PR 不改 `entry/**`，也不删除既有实现（删除：无）；产品接线在后续批统一收口。

## 复现

```bash
mkdir -p .tmp-work/refs/epub-b3/epub-bom-proxy
node cases/epub-bom-proxy/prepare.mjs --refs .tmp-work/refs/epub-b3/epub-bom-proxy
$HOME/.local/bin/apk2hap gen-golden --lang jvm --src .tmp-work/refs/epub-b3/epub-bom-proxy/closure --main .tmp-work/refs/epub-b3/epub-bom-proxy/closure/Main.java --manual-extractions cases/epub-bom-proxy/manual-extractions.json --out out/case/epub-bom-proxy/golden --json
node --experimental-strip-types cases/epub-bom-proxy/src/replay.ts > out/case/epub-bom-proxy/actual.json
$HOME/.local/bin/apk2hap verify-fidelity --golden cases/epub-bom-proxy/golden.json --actual out/case/epub-bom-proxy/actual.json --json
```

## 固定产物（sha256）

| 文件 | 行数 | sha256 |
|---|---|---|
| cases/epub-bom-proxy/golden.json | 1 | cd9bba7a980b730740957deadd1683a2a54323f6d2f5129314412508da44be0c |
| cases/epub-bom-proxy/harness/Main.java | 518 | 2235902f832fb1a7b6ca3471882d082bbab006733d7215cc0cd40e7788cf7430 |
| cases/epub-bom-proxy/prepare.mjs | 53 | d14c93ebbdba474443a9ef0ebd0a5164b4c9be627a3c9e74d05671a25b9bd2bd |
| cases/epub-bom-proxy/case.json | 118 | 6ea75b30df4d369a7a8ebb1b9f2a4e8cdabb6a2b82de110ae2de1d1a0a189965 |
| cases/epub-bom-proxy/manual-extractions.json | 11 | a95ce3ca54a1c2dc4146aa11e1070b0146667c671d5a5a39aaa9548633509ca3 |
| cases/epub-bom-proxy/src/epubBomProxy.ts | 279 | 8a60447003de8fa743fa9bd6cd86ec410b6a10342ee4e9930767e15d9226f673 |
| cases/epub-bom-proxy/src/byteOrderMark.ts | 148 | 2e50d3632e42a0fa6900fda9cbcb3769799c2e8a189f2b31aff874fe0bd82b5e |
| cases/epub-bom-proxy/src/ioUtil.ts | 484 | 20f246732f7958b6a279d27dd92431a0ba9849f0139df8ae3d2f92bd35f8540e |
| cases/epub-bom-proxy/src/javaIo.ts | 834 | d94ae7b4cb9b28f19ef41e606c32610e3ddfdc4913a8781bf889c910f5269516 |
| cases/epub-bom-proxy/src/replay.ts | 415 | 922e1bf492bda64ef1645a8b10626e6631f36f0d211ad913353c8c5c35f04701 |

## 未验证项

- 构建 / reachability 交 Lead 攒批执行，本 PR 未跑。
- 真实 Android 设备上的 Build 字段、流 mark/reset 与并发共享偏移行为未取证；排序关闭分支仅证明替身可写时的逻辑。
- 非 harness 压缩/编码字节序列与超长 BOM 配置未纳入场景。

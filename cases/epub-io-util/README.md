# case: epub-io-util（modules/book 批次 3 切片 1 · IOUtil / IOConsumer / XmlStreamReaderException）

> **证据边界（先读这条）**：golden 由上游 3 个文件（`IOUtil` / `IOConsumer` / `XmlStreamReaderException`，闭包 3 文件、prepare 报 totalLines=1160）在 JDK 27 上以 javac 直接编译运行，不含 Android 平台替身；TS 侧重放依赖 `src/javaIo.ts` 手写的 JDK 流/字符集替身层。因此 golden 证明的是「上游这段 Java 逻辑 + JDK 替身语义」，**不等于**与原 Android 实现等价。

## 切片定位

- 上游入口：`util/IOUtil.java`、`util/commons/io/IOConsumer.java`、`util/commons/io/XmlStreamReaderException.java`，pin `2e2c63c3a7d2`。
- 这是 IO 链最底层；3b `epub-bom-proxy` 与 3c `epub-xml-reader` 的 TS 侧复用本 case 的 `ioUtil.ts` / `javaIo.ts` 副本。
- 四档归类：A 1:1（纯 JDK，无平台替身）。manual-extractions 未使用（stub 数 0）。

## 闭包与闸门读数

| 项 | 实测 |
|---|---|
| 闭包文件 | 3（IOUtil 959 行 + IOConsumer 59 行 + XmlStreamReaderException 139 行，`wc -l` 合计 1,157） |
| prepare 报数 | files=3 / totalLines=1160（split 换行计数含末尾空行）/ stubsInClosure=false |
| 3b 去污染 | 闭包内无 `tools/`、无 `cases/` |
| 3c 外部库闸 | 仅 JDK（java.io / java.nio / java.net），无第三方语义库，未命中 |
| 3d 自研耦合闸 | manualExtractions=0 < 8，未命中 |
| ROI 双门 | 门 A 不承诺自动转写（javac 直编 + 人工语义转写）；门 B body=1157、evidenceCost=527、stubFiles=0，通过 |

## 替身登记（TS 侧 JDK 替身层，非上游转写面）

| 符号 | 做法 | 可证范围 | 失效范围 |
|---|---|---|---|
| java.io 流族（InputStream / OutputStream / Reader / Writer / ByteArray* / String*） | `javaIo.ts` 手写最小实现 | harness 用到的 read/skip/mark/reset/close、copy 读写与 EOF=(-1) 语义 | 真实文件、管道、并发流、异常文本细节未覆盖 |
| java.nio.charset（UTF-8 / UTF-16BE / UTF-16LE / UTF-32* / US-ASCII / ISO-8859-1） | 手写编解码 | 合法序列与 US-ASCII 不可映射字符转 '?' 的行为 | 畸形序列 U+FFFD 的逐个计数与 JDK 解码器边界未逐位对齐 |
| CharBuffer / ByteBuffer / ReadableByteChannel | 仅 allocate/wrap/flip/position/limit/read | IOUtil.skip(Channel) 与 copy(Reader, Appendable, CharBuffer) 的调用契约 | 其余 NIO Buffer/Channel API、直接缓冲、并发访问未模拟 |
| URLConnection / HttpURLConnection | 仅 isHttp()/disconnect() 判定 | IOUtil.close(URLConnection) 的 instanceof 分支 | 真实网络、URL 解析、连接状态未覆盖 |
| Charset.defaultCharset() | 固定返回 UTF-8 | 与 JDK 27 本机默认字符集一致时的 default 重载 | 非 UTF-8 默认平台环境的差异未覆盖 |

## 九阶段读数（2026-01-02 实测）

| 阶段 | 读数 |
|---|---|
| 1 判栈 | 沿用 modules/book 既有栈结论；AS1 闭包不含 device 面，无新增 blocker |
| 2 闭包 | prepare 就位 3 文件 / totalLines=1160 |
| 3 分诊 | triage-boundary 无候选；入口三文件均在 util/commons/io |
| 4 边界 stub | 无 stub；javac 0 未解析引用 |
| 5 harness | 9 场景：toByteArray、copy/copyLarge 流、字符 copy、skip/length、close、calcNewNrReadSize、IOConsumer、XmlStreamReaderException、Stream2String |
| 6 golden | gen-golden exit 0、stable=true、runs=2 |
| 7 转写 | `src/ioUtil.ts` 484 行（三段上游合并）+ `src/javaIo.ts` 834 行（JDK 替身层） |
| 8 重放 | 9 场景 / 112 项 |
| 9 保真 | verdict=PASS、fidelityPct=100（112/112 项、9/9 场景）、missingScenarios=0 |
| 10 适配 | adapt-arkts --fail-on-residual 残留 0（扫描 2 文件） |

## 覆盖面（golden 断言点）

- `toByteArray(Reader, encoding)`：UTF-8 / UTF-16BE / UTF-16LE / US-ASCII 读数，含 US-ASCII 非 ASCII 字符映射。
- `toByteArray(InputStream)` 与带初始容量的重载：size=0 / 16 / -5（上游对负值回落默认容量）与空流。
- `copy` / `copyLarge` 字节流：默认 8192 缓冲、4 字节缓冲、0 缓冲+空输入、偏移 3 长度 5、长度 -1 全量、长度 0、自定义 3 字节缓冲、null 输入返回 0、跳过越界 EOFException 消息、9995 偏移+100 长度截断。
- 字符流：`copy(Reader, Writer)`、`copy(Reader, Appendable[, CharBuffer])`、`copy(Reader, OutputStream[, Charset|String])`、`copyLarge(Reader, Writer[, buffer])`、移位/定长/0 长/越界分支。
- `skip(InputStream|Reader|ReadableByteChannel, long)` 与 `skipFully` 三族：正常、越界、负数 IllegalArgumentException（两种消息前缀）、EOFException 的 Bytes/Chars 措辞。
- `length(byte[]|char[]|CharSequence|Object[])` 的空值/非空值；`close(Closeable)`、`close(Closeable...)`、`close(Closeable, IOConsumer)`（close 抛错、consumer null、closeable null）、`close(URLConnection)` 的 HTTP/非 HTTP/null 三分支。
- `calcNewNrReadSize` 的 9 组边界（含 Integer.MAX_VALUE 附近）。
- `IOConsumer.andThen`：二/三级组合、复用、前段抛错不执行后段、后段抛错、andThen(null) 的 NullPointerException。
- `XmlStreamReaderException`：4 参与 6 参构造、五个 getter、null 字段与 null message、被 IOException 捕获。
- `Stream2String`：UTF-8 解码、空流、抛出 IOException 时回落 getLocalizedMessage。

## 转写面（重要）

- 全转：`IOUtil` 的全部静态方法（含已弃用重载）、`IOConsumer` 的 accept+andThen 语义、`XmlStreamReaderException` 两构造与全部 getter。
- 重载拆名（TS 无重载）：`toByteArrayFromReader` / `toByteArray` / `toByteArraySized`；`copyStream*`、`copyStreamToWriter*`、`copyReaderTo*`、`copyLarge*`；`skipStream|Channel|Reader` 与 `skipFully*`；`lengthBytes|Chars|CharSequence|Objects`；`close` / `closeAll` / `closeWithConsumer` / `closeConnection`。
- `calcNewNrReadSize` 上游为 protected static，harness 的 `Main` 放在同包 `me.ag2s.epublib.util` 直接调用；TS 侧放宽为 public static。
- 上游 `copy(InputStream, OutputStream, 0)` 对非空输入会经 `InputStream.read(byte[0])` 反复返回 0 而无法结束，harness 仅以空输入取证该分支（`copy_buf0_empty`），不构造挂起输入。
- `toByteArray(InputStream, int)` 的 `catch OutOfMemoryError → null` 未做可观测断言，TS 侧以 RangeError 近似捕获。
- `IOConsumer` 在 TS 侧保留 `accept`/`andThen` 方法名，闭包构造用 `newIOConsumer(fn)` 替代 Java lambda → 函数式接口转换。

## 差异登记

- TS `Reader`/`InputStream` 用可选参数的 `read(buf?, off?, len?)` 表达 Java 重载；`len<0` 表示整缓冲，与 harness 的调用一一对应。
- `ByteBuffer.wrap` 与 JDK 一样共享底层数组（供 channel 写入 harness 数组观察），`CharBuffer.allocate` 独立分配。
- 异常类名与 message 逐条对齐；`XmlStreamReaderException` 的 `serialVersionUID`/Serializable 形态未转写。

## 与产品实现关系

证据基座切片：本 PR 只落 `cases/epub-io-util/`，不触碰 `entry/**`，不改动任何既有实现（删除：无）；产品侧接线留待后续批。

## 复现

```bash
mkdir -p .tmp-work/refs/epub-b3/epub-io-util
node cases/epub-io-util/prepare.mjs --refs .tmp-work/refs/epub-b3/epub-io-util
$HOME/.local/bin/apk2hap gen-golden --lang jvm --src .tmp-work/refs/epub-b3/epub-io-util/closure --main .tmp-work/refs/epub-b3/epub-io-util/closure/Main.java --out out/case/epub-io-util/golden --json
node --experimental-strip-types cases/epub-io-util/src/replay.ts > out/case/epub-io-util/actual.json
$HOME/.local/bin/apk2hap verify-fidelity --golden cases/epub-io-util/golden.json --actual out/case/epub-io-util/actual.json --json
```

## 固定产物（sha256）

| 文件 | 行数 | sha256 |
|---|---|---|
| cases/epub-io-util/golden.json | 1 | f636f546a1b3d5ef8b3f7eb731adb1f0d3115d8933a2bcc876ccc125cd073b18 |
| cases/epub-io-util/harness/Main.java | 527 | 113fa3534519f040b66682ea853fb3052ff5cdb175ffccc94693bfff407312b9 |
| cases/epub-io-util/prepare.mjs | 51 | 70d1928c8ceaefeacf139aa7f380104db055f96608f44217e5845902a141a673 |
| cases/epub-io-util/case.json | 117 | 0456067eac204793938d2a407dbfd89839b51de7494d9cf96c8f0adb349ee91e |
| cases/epub-io-util/src/ioUtil.ts | 484 | 20f246732f7958b6a279d27dd92431a0ba9849f0139df8ae3d2f92bd35f8540e |
| cases/epub-io-util/src/javaIo.ts | 834 | d94ae7b4cb9b28f19ef41e606c32610e3ddfdc4913a8781bf889c910f5269516 |
| cases/epub-io-util/src/replay.ts | 454 | 7f4777976a98cc05697796ed5c431070958f6cb2b8a876cf95006d2620f37183 |

## 未验证项

- 构建 / reachability 由 Lead 攒批，本 PR 未跑；本切片只交 golden/fidelity 证据。
- 真机 ART 上的 JDK 流行为、非 UTF-8 默认字符集环境、OutOfMemoryError 回落分支未取证。
- 非 harness 的 JDK API 形态（NIO 完整面、Reader/Writer 派生类）不在替身可证范围内。

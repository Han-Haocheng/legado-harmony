# umd-reader —— UMD 电子书解析（读方向解析链 + 章节切分）

S 档切片。上游是 `modules/book` 里的 UMD 解析链（Java，9 文件 / 1,158 行闭合，0 桩、0 外部三方库）。

## 结论（数字）

| 项 | 值 | 证据 |
|---|---|---|
| 闭包 | 9 文件 / includeLoc **1158** / coupledLoc **0** / boundaries **0** | `extract-closure --json`：`totals:{files:9,loc:1158,include:9,coupled:0}` |
| unresolved | **29** 个符号，`kind` 全为 `external`，族仅 `java.io` / `java.util` / `java.util.zip` / `java.nio.charset` | 同上 `unresolved[]`；**没有**新三方库 |
| 3c 外部库可行性闸 | 不命中（只有 JDK 标准库） | 无 Gson/OkHttp/Hutool 语义库符号 |
| 3d 自研耦合闸 | 不命中（`manualExtractions=0`、`coupledLoc=0`） | 同上 |
| 门 A（自动转写） | 不过（`autoLines=0`）→ 人工/语义转写 + golden 取证 | 侦察结论（本 case 未重算 autoLines） |
| 门 B（证据投资） | 通过（body 1158 ≥ 80、`stubFiles=0`、evidence≈0.20×） | 侦察值，本 case 未重算 |
| golden | `runs=2`、`stable=true`、`goldenFormat=json`、exit 0 | `gen-golden --lang jvm`（javac 27 纯 Java 闭包） |
| 保真 | `fidelityPct=100`、`sameItems=48/48`、`totalScenarios=9/9`、`missingScenarios=0`、`noItems=false` | `verify-fidelity --json`，`verdict=PASS` |
| ArkTS 适配 | `residuals=0`、exit 0 | `adapt-arkts --src src/store-only --ets --fail-on-residual` |
| case 自验 | `pass=true`、`counts={pass:5,warn:0,fail:0,skip:0}` | `case.ts --case umd-reader --json` |

产物 sha256：

- `golden.json`（本目录）与 gen-golden 输出：`f8170c086825859a…`（两者逐字节相同；空 refs 目录重建闭包后重跑仍为同一 sha，可复算）
- `actual.json`（本目录）：`028e734170944e42…`
- `src/store.ts` = `src/store-only/store.ts` = 产品 `entry/src/main/ets/lib/umd/UmdStore.ets`：`94f03b20b31f9608…`（三份逐字节相同）
- 夹具：`harness/fixtures.sha256.json` 逐条登记，合计 9 个 / 573 字节

## 前置路径更正（重要）

派单里给的入口是 `modules/book/src/main/java/io/legado/app/lib/umdlib/umd/UmdReader.java`，**该路径不存在**。
实测入口在 `modules/book/src/main/java/me/ag2s/umdlib/umd/UmdReader.java`（`:modules:book` 的 namespace 是
`me.ag2s`，与根 `AGENTS.md` 记载一致）。本 case 一律用实测路径，闭包行数与侦察值 1,158 完全吻合。

## 复现（复跑命令）

```bash
APK2HAP_BIN=${APK2HAP_BIN:-$HOME/.local/bin/apk2hap}   # 工具为全局 CLI，仓内无副本
# 全流程（闭包缺失会由 prepare.mjs 自动重建）
"$APK2HAP_BIN" case --case "<repo>/harmony/cases/umd-reader" --refs "<repo>/harmony/.tmp-work/refs" --json
# 只跑保真
"$APK2HAP_BIN" verify-fidelity \
  --golden <repo>/harmony/cases/umd-reader/golden.json \
  --actual <repo>/harmony/cases/umd-reader/actual.json --json
# 重放（Node 侧）
cd <repo>/harmony/cases/umd-reader/src && node --experimental-strip-types replay.ts
# 重建夹具（幂等，产物是两个生成文件 + 一个 sha 清单）
cd <repo>/harmony/cases/umd-reader && node harness/build-fixtures.mjs
```

工具为全局 CLI，仓内无副本；外部语料需 `APK2HAP_CODE_ROOT` 指向自造数据根（详见 `docs/facts/apk2hap-tool-feedback.md` P0-1）。

gen-golden 的 `--out` 落在 `out/case/umd-reader/golden/`；本目录的 `golden.json` 是它的入库镜像
（sha 相同，见上）。`prepare.mjs` 会校验 `harness/Fixtures.java` 与 `src/fixtures.ts` 的夹具十六进制一致，
防止两侧从不同一次 build-fixtures 出发。

## 夹具与 golden 契约

- 夹具是**构造字节流**，不是真实 .umd 文件；构造脚本 `harness/build-fixtures.mjs` 是唯一真源，
  输出十六进制常量到 `harness/Fixtures.java`（Java 侧）与 `src/fixtures.ts`（TS 侧）。
- 压缩流只在构造脚本里压一次并固化成字节：JDK 与 Node 的 zlib 版本不保证压缩结果一致，两边各自 deflate 会让 golden
  依赖实现；解压是确定性且版本无关的，所以「压一次、两边都只是读同一段字节」是可复算的做法。
- golden 契约是 `[{scenario, pages:[{text}]}]`（jvm 规范形状），9 场景 48 项，逐项是可定位的观察点：
  `header|` / `book|` / `titles|` / `cover|` / `raw|` / `content|<i>|`，解析抛错时为 `readError|<Java异常简单名>|<message>`。
- 闭包里的 `System.out.println` 调试行不算 golden 契约：`Main.java` 在跑场景期间把 `System.out` 指向
  `null`，场景跑完再恢复，只让最终 JSON 进 stdout。转写侧不复刻这些日志（s-tier 允许「日志不同」）。

场景覆盖：`full`（段 1–12 / 129 / 131 / 132 标题分支 / 132 正文解压分支 / 130 / 135 / 241 / 240）、
`minimal`（只有文件头）、`badmagic`（`IOException("Wrong header")`）、`empty-author`（0 长度段 →
`readBytes(0)` 返回 null → `""`）、`titles-only`（有标题无正文 → `ArrayIndexOutOfBoundsException` 与
`NegativeArraySizeException`）、`offsets-overrun`（偏移越界 → `ArrayIndexOutOfBoundsException`）、
`truncated`（声明长度大于实际字节 → 读到 EOF 逐字节补 0）、`unknown-section`（default 分支按长度吞掉）、
`utf16-surrogate`（UTF-16LE 代理边界 6 个样本，见下「与 JDK 对拍」）。

| 夹具 | 字节 | sha256（前 16） |
|---|---|---|
| `full` | 337 | `ba2b6a53a9bf407d` |
| `minimal` | 5 | `fe426de75baf862f` |
| `badmagic` | 5 | `8855508aade16ec5` |
| `empty-author` | 17 | `6713872d27acd8a5` |
| `titles-only` | 55 | `f3ce5d5528671d44` |
| `offsets-overrun` | 64 | `5b99b45bd04c1da1` |
| `truncated` | 14 | `ce7418d611d0313d` |
| `unknown-section` | 20 | `a9471f1774227b4c` |
| `utf16-surrogate` | 56 | `1617474b61e73db8` |

## 与 JDK 对拍修的两处（audit-reader 复核实测驱动）

两处都是「JDK 会拒绝/吞码元，我们的实现静默放过」，修完用同一组输入与 JDK 逐字段对拍。

### 1. zlib 容器尾部 Adler-32（严重：坏流当正文显示）

| | 翻转正文流第 10 字节 | 翻转 Adler-32 尾字节 | 好流 |
|---|---|---|---|
| JDK `Inflater`（nowrap=false） | `DataFormatException: incorrect data check` | 同左 | OK，3200 字节 |
| 修复前（只做 2 字节头 + `inflateRaw`） | **静默返回 3200 字节坏数据**（firstDiff@7） | 同样静默放过 | OK |
| 修复后（`UmdZlibInflater` 校验尾部 4 字节 Adler-32，大端） | `ZipFormatException: zlib adler32 mismatch` | 同左 | OK，3200 字节，sha `2f0fd041239b…`（与 JDK 相同） |

- 校验位置在 **`lib/umd/UmdZlib.ets`**（不在通用原语 `help/http/Zlib.ets` 里）：`inflateZlib` 只有这一个调用方，
  保持它作为「通用 RFC1950 原语」不被单点语义污染；`inflateZlib` 的 2 字节头校验与 `inflateRaw` 行为均未改动。
- 依赖的不变量：UMD 正文块的「块长度」字段就是压缩块长度（上游 `writeChaptersChunks` 写 `chunk.length + 9`），
  所以传入的字节数组恰好是「2 字节头 + DEFLATE + 4 字节 Adler-32」，trailer 严格等于末 4 字节。

### 2. UTF-16LE 孤立高位代理（吞第二个码元）

JDK 的 `UTF_16` 解码器把「高位代理 + 非低位代理」整段（2 个码元）判为 malformed，**只输出 1 个 U+FFFD 并吞掉第二个码元**。

| 输入 | JDK | 修复前 | 修复后 |
|---|---|---|---|
| `00 d8 41 00` | 1 码点 `U+FFFD` | `U+FFFD U+0041` | 1 码点 `U+FFFD` |
| `00 d8 00 d8` | 1 码点 `U+FFFD` | `U+FFFD U+FFFD` | 1 码点 `U+FFFD` |
| `00 d8`（流尾） | 1 码点 `U+FFFD` | 1 码点 `U+FFFD` | 1 码点 `U+FFFD` |
| `00 dc 41 00`（孤立低位） | `U+FFFD U+0041` | 同 JDK | 同 JDK |
| `41 00 42`（奇数尾字节） | `U+0041 U+FFFD` | 同 JDK | 同 JDK |
| `3d d8 00 de`（合法代理对） | `U+1F600` | 同 JDK | 同 JDK |

对拍方式：JDK 侧 `new String(bytes, StandardCharsets.UTF_16LE)` + `codePointAt`，本侧把
`lib/umd/UmdStore.ets` 原样复制成 `.ts` 跑同一组样本；7 / 7 样本逐字段全等（`failures=[] pass=true`）。
这条已固化成 case 夹具 `utf16-surrogate`，进 golden（`header|` 一页就能看出 6 个样本的解码结果）。

### 3. 比上游更安全的地方（不改，登记为偏差）

上游 `UmdUtils.decompress` 的循环是 `while (!inflater.finished())`，且在 `inflate` 返回 0 时没有退出分支：
输入被截断 / 短流 / FDICT 时会**死循环**。本端这些情况一律抛 `ZipFormatException`（fail-closed）。
这是刻意的行为偏差（更安全，不是更等价），不要为了「与上游一致」改回挂死。

## 转写面（重要）

按 s-tier 步 11b 做**闭包子集转写**：只转「读」方向被 `read()` / `getContentString()` 消费的声明。
写入方向（`build*`）、文件 IO、随机字节一概未转，**它们没有任何 golden 覆盖，不得计入完成度**。

| 上游文件 | 行 | 已转 | 未转（理由） |
|---|---|---|---|
| `umd/UmdReader.java` | 223 | `read` / `readSection` / `readAdditionalSection` | `toString`（拼的是 `Object.toString` 身份串，不可端口化，非确定性）；`synchronized`（TS 单线程，无对应物）；`inputStream` 字段（改由 `StreamReader` 持有字节，读方向无观察点） |
| `domain/UmdHeader.java` | 164 | 全部字段 + 访问器 + `toString` | `buildHeader` / `buildType`（写入方向，依赖 `WrapOutputStream` 与随机字节） |
| `domain/UmdBook.java` | 88 | 字段 + 访问器 | `buildUmd`（写入方向） |
| `domain/UmdChapters.java` | 212 | 标题表 / 偏移表 / 正文流 / `getContent` / `getContentString` / `getTitle` / `getTotalContentLen` / `setTotalContentLen` / `clearChapters` | `buildChapters` 及三个 `write*` /`writeChaptersChunks`（写入方向）、`addChapter` / `addFile`（写入方向）、`addTitle(String)`（走写入方向编码） |
| `domain/UmdCover.java` | 97 | 数据字段 + 访问器 | `buildCover`（写入方向）、`load` / `initDefaultCover`（文件 IO 与已注释掉的 AWT 代码） |
| `domain/UmdEnd.java` | 20 | 类壳（`UmdBook` 需要它） | `buildEnd`（写入方向），**整个文件无转写成员** |
| `tool/StreamReader.java` | 134 | `readUint8` / `readByte` / `readBytes` / `readHex` / `readShort` / `readShortLe` / `readInt` / `readIntLe` / `skip` | `read(byte[])` / `read(byte[],int,int)`（缓冲区重载，读方向无调用方）、`getSize`/`setSize`（上游未使用） |
| `tool/UmdUtils.java` | 129 | `stringToUnicodeBytes` / `unicodeBytesToString` / `toHex` / `decompress` | `readFile` / `saveFile`（文件 IO）、`genRandomBytes`（`java.util.Random`，不可复算） |
| `tool/WrapOutputStream.java` | 91 | 无 | 纯写入方向包装流，**整个文件无转写成员** |

按上表口径粗算：已转 ≈ 760 行 / 未转 ≈ 400 行（`buildChapters` 系 127 行、`initDefaultCover` 已注释
约 38 行、`WrapOutputStream` 91 行、`UmdEnd` 20 行是大头）。行数只是量级提示，**上表才是权威范围**：
已转部分有 golden 覆盖；未转部分没有，也没有替代证据。

## 证据边界

- golden 跑的是**真实上游 Java**（javac 编译原文件，零 stub、零替身），`manual-extractions.json` 只做机械剥离
  `androidx.annotation.NonNull`（4 条 replacement，删除 import 与注解各 1 处 × 2 文件），**不改任何语义**。
  因此读方向的等价性证明不是自证。
- **不等于**证明 ArkTS 运行时等价：`actual.json` 由 Node 重放 `src/store.ts` 得到（PIPELINE 硬性规则 8），
  只证明 TS 语义等价。本转写**已进产品树**：`entry/src/main/ets/lib/umd/UmdStore.ets` 与本 case 的
  `src/store-only/store.ts` 逐字节相同（sha `94f03b20b31f9608…`，`cmp` 无差异），并跑了
  `reachability-probe --include-oh-modules`（`arktsErrors=0`、`hvigorExitCode=0`、`errors=[]`）；
  但**没有真机/模拟器实跑**，也没有真实 .umd 样本。
- 章节切分的上游语义是「`contentLengths` 存每章起始偏移、末章取 `TotalContentLen`」，与写入方向
  `addChapter` 存长度的做法不一致。这是**上游既有行为**，照抄不修正（golden 里 `titles-only` /
  `offsets-overrun` 两个场景把越界失败面也钉住了）。
- 夹具是构造字节流，不是真实 UMD 文件；真实文件的兼容性未验证。

## 文件

```
case.json                 5 stage：prepare / golden / replay / fidelity / adapt
prepare.mjs               闭包自举 + harness 就位 + store-only 落盘 + 夹具防漂移
manual-extractions.json   4 条 replacement，剥离 androidx.annotation.NonNull
harness/Main.java         golden harness（场景与页序见上）
harness/build-fixtures.mjs 夹具唯一真源（幂等）
harness/Fixtures.java     夹具十六进制（生成物）
harness/fixtures.sha256.json 逐夹具 sha256
src/store.ts              转写（可被 adapt-arkts 直接消费，无宿主依赖）
src/fixtures.ts           夹具十六进制（生成物，与 Fixtures.java 同步）
src/replay.ts             重放：平台 zlib 注入 store 的 Inflater 接口
src/store-only/store.ts   adapt-arkts 输入（prepare 复制；与产品 lib/umd/UmdStore.ets 逐字节相同）
golden.json / actual.json 入库证据镜像
```

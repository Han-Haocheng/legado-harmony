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
| 保真 | `fidelityPct=100`、`sameItems=43/43`、`totalScenarios=8/8`、`missingScenarios=0`、`noItems=false` | `verify-fidelity --json`，`verdict=PASS` |
| ArkTS 适配 | `residuals=0`、exit 0 | `adapt-arkts --src src/store-only --ets --fail-on-residual` |
| case 自验 | `pass=true`、`counts={pass:5,warn:0,fail:0,skip:0}` | `case.ts --case umd-reader --json` |

产物 sha256：

- `golden.json`（本目录）与 gen-golden 输出：`9ca358b7cccdb493…`（两者逐字节相同；空 refs 目录重建闭包后重跑仍为同一 sha，可复算）
- `actual.json`（本目录）：`059d129a3f0faa65…`
- 夹具：`harness/fixtures.sha256.json` 逐条登记，合计 8 个 / 517 字节

## 前置路径更正（重要）

派单里给的入口是 `modules/book/src/main/java/io/legado/app/lib/umdlib/umd/UmdReader.java`，**该路径不存在**。
实测入口在 `modules/book/src/main/java/me/ag2s/umdlib/umd/UmdReader.java`（`:modules:book` 的 namespace 是
`me.ag2s`，与根 `AGENTS.md` 记载一致）。本 case 一律用实测路径，闭包行数与侦察值 1,158 完全吻合。

## 复现（复跑命令）

```bash
cd <repo>/harmony/tools/apk2hap        # 工具本地副本，不在 PATH
# 全流程（闭包缺失会由 prepare.mjs 自动重建）
node cli/case.ts --case umd-reader --refs <repo>/.refs --json
# 只跑保真
node cli/verify-fidelity.ts \
  --golden <repo>/harmony/cases/umd-reader/golden.json \
  --actual <repo>/harmony/cases/umd-reader/actual.json --json
# 重放（Node 侧）
cd <repo>/harmony/cases/umd-reader/src && node --experimental-strip-types replay.ts
# 重建夹具（幂等，产物是两个生成文件 + 一个 sha 清单）
cd <repo>/harmony/cases/umd-reader && node harness/build-fixtures.mjs
```

gen-golden 的 `--out` 落在 `out/case/umd-reader/golden/`；本目录的 `golden.json` 是它的入库镜像
（sha 相同，见上）。`prepare.mjs` 会校验 `harness/Fixtures.java` 与 `src/fixtures.ts` 的夹具十六进制一致，
防止两侧从不同一次 build-fixtures 出发。

## 夹具与 golden 契约

- 夹具是**构造字节流**，不是真实 .umd 文件；构造脚本 `harness/build-fixtures.mjs` 是唯一真源，
  输出十六进制常量到 `harness/Fixtures.java`（Java 侧）与 `src/fixtures.ts`（TS 侧）。
- 压缩流只在构造脚本里压一次并固化成字节：JDK 与 Node 的 zlib 版本不保证压缩结果一致，两边各自 deflate 会让 golden
  依赖实现；解压是确定性且版本无关的，所以「压一次、两边都只是读同一段字节」是可复算的做法。
- golden 契约是 `[{scenario, pages:[{text}]}]`（jvm 规范形状），8 场景 43 项，逐项是可定位的观察点：
  `header|` / `book|` / `titles|` / `cover|` / `raw|` / `content|<i>|`，解析抛错时为 `readError|<Java异常简单名>|<message>`。
- 闭包里的 `System.out.println` 调试行不算 golden 契约：`Main.java` 在跑场景期间把 `System.out` 指向
  `null`，场景跑完再恢复，只让最终 JSON 进 stdout。转写侧不复刻这些日志（s-tier 允许「日志不同」）。

场景覆盖：`full`（段 1–12 / 129 / 131 / 132 标题分支 / 132 正文解压分支 / 130 / 135 / 241 / 240）、
`minimal`（只有文件头）、`badmagic`（`IOException("Wrong header")`）、`empty-author`（0 长度段 →
`readBytes(0)` 返回 null → `""`）、`titles-only`（有标题无正文 → `ArrayIndexOutOfBoundsException` 与
`NegativeArraySizeException`）、`offsets-overrun`（偏移越界 → `ArrayIndexOutOfBoundsException`）、
`truncated`（声明长度大于实际字节 → 读到 EOF 逐字节补 0）、`unknown-section`（default 分支按长度吞掉）。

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
  只证明 TS 语义等价；`.ets` 产物只做了 `adapt-arkts` 结构残留检查，**没有进产品树，也没有跑
  reachability-probe / hvigor / 真机**。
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
src/store-only/store.ts   adapt-arkts 输入（prepare 复制）
golden.json / actual.json 入库证据镜像
```

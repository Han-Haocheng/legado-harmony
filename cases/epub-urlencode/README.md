# case: epub-urlencode（modules/book epub 解析核心批次 1 · 切片 c5）

> **证据边界（先读这条）**：golden 由**库内上游真实** `URLEncodeUtil.java`（118 行）经 `javac` 编译执行，
> 唯一替换 = `kotlin.text.Charsets` → `java.nio.charset.StandardCharsets`（manual-extractions replacement，
> UTF_8 常量逐位同 Charset，闭包本体保持干净）。golden 只证明「该 Java 源在 JDK 27 上的等价物」，
> **不等于与原 Android 实现等价**。

## 范围

| 项 | 值 |
|---|---|
| 上游 | `modules/book/src/main/java/me/ag2s/epublib/util/URLEncodeUtil.java`（118 行，pin `2e2c63c3`） |
| 闭包 | 1 文件 / 118 行（kotlin-stdlib 由编译 classpath 供，运行面经替换后无 kotlin 依赖） |
| harness | 5 场景 / 33 项 |
| 判层 | 逻辑层（util）；1:1 逐字 |

## 覆盖面

- `dontNeedEncoding` 表：a-z/A-Z/0-9 + mark `-_.!~*'()` + reversed `;/?:@&=+$,#` 逐字符单测；空格/`%` 必转。
- 多字节 UTF-8（书/书籍）与混合串（a书b）。
- 代理对成组（U+1F600 与 a😀b）。
- `needToChange=false` 短路返回**原字符串引用**（Java `==` 判 true / TS `===` 判 true）。
- 单参 `encode` 与双参 UTF-8 同值。

## 边界替身（1 条，行为等价）

| 替身 | 上游位置 | 做法 | 等价依据 | 失效范围 |
|---|---|---|---|---|
| `kotlin.text.Charsets` → `StandardCharsets` | `URLEncodeUtil.java:8/115` | manual-extractions replacements 改 import 与唯一使用点 | UTF_8 单例语义同（JDK Charsets.UTF_8 即 UTF-8）；JDK27 实测逐位同值 | 未来引用 Charsets 其它常量（ISO_8859_1/US_ASCII）须重评 |

## 证据缺口（未纳入 golden）

| 缺口 | 原因 | 影响面 |
|---|---|---|
| `encode(null, charset)` 的 NPE 路径 | Objects.requireNonNull 消息不含确定值；TS 侧参数非空类型 | 产品调用方保证非空 |
| 非 UTF-8 charset 分支 | 上游唯一调用点走默认 UTF-8；其它 charset 未取证 | 同上 |
| 乱码代理（孤立高代理不成对） | 上游按「当普通字符处理」；输入域内未出现，未单测 | 非法输入不在证据面 |

## 九阶段读数（2026-12-26 实测，cwd=仓根，apk2hap-cli 0.2.1）

| 阶段 | 读数 |
|---|---|
| 1 判栈 | 复用批 A 结论；本切片无新增 blockers |
| 2 闭包 | prepare 实测 files=1 / totalLines=118 / stubsInClosure=false |
| 3 分诊 | triage-boundary 无候选（.kt 漏斗不收 Java）；入口按覆盖缺口清单取 |
| 4 边界 stub | manualExtractions=1（1 replacement，0 stub） |
| 5 harness | 5 场景，无时间戳/随机/绝对路径 |
| 6 golden | exit 0、stable=true、runs=2 |
| 7 转写 | `src/epubUrlEncodeUtil.ts`（BitSet256 表 + utf8Bytes + 代理成组 + 大写十六进制 + 短路原引用） |
| 8 重放 | 5 场景 JSON 数组 |
| 9 保真 | verdict=PASS、fidelityPct=100、totalItems=33、missingScenarios=0 |
| 10 适配 | adapt-arkts --fail-on-residual：残留 0 处、rc=0 |

## 与本端实现的关系（替换即删除）

证据基座批：本端尚无对应物；接线由后续接线批统一做（本 PR 不碰 entry/）。

## 复现

```bash
mkdir -p .tmp-work/refs/epub-urlencode
node cases/epub-urlencode/prepare.mjs --refs .tmp-work/refs/epub-urlencode
$HOME/.local/bin/apk2hap gen-golden --lang jvm --src .tmp-work/refs/epub-urlencode/closure \
  --main .tmp-work/refs/epub-urlencode/closure/Main.java \
  --manual-extractions cases/epub-urlencode/manual-extractions.json \
  --out out/case/epub-urlencode/golden --json
cp out/case/epub-urlencode/golden/golden.json cases/epub-urlencode/golden.json
node --experimental-strip-types cases/epub-urlencode/src/replay.ts > out/case/epub-urlencode/actual.json
$HOME/.local/bin/apk2hap verify-fidelity --golden cases/epub-urlencode/golden.json \
  --actual out/case/epub-urlencode/actual.json --json
```

## 固定产物（sha256）

> 复算一致性（epub-urlencode · 1 文件闭包 / 118 行）：`prepare.mjs` 重现同一闭包，重跑 `gen-golden` 产出的 `golden.json` sha256 与入库值逐字节一致（2026-12-25 批次自验实测）。`actual.json` 不入库（随 CI warn-only 缺失口径），重放命令见上节。

| 文件 | 行数 | sha256 |
|---|---|---|
| `golden.json（单行 JSON，5 场景 / 33 项）` | 1 | `602e9318afec1b3715453e4f66de8088f17874eeebc7b104ad313382d88142f2` |
| `harness/Main.java` | 122 | `2a2c3d9c1663e62d00ee162e56c9bef38820195eb19b7b369ffdea26fea971d2` |
| `prepare.mjs` | 84 | `be5e6efcfaf51151fb22024322aee724381ff88564807d0d00467905b74e533b` |
| `case.json` | 64 | `ea64c10a3585cbad99503003a3ba6f264f2f0384ed231567311b1e841c31582e` |
| `src/epubUrlEncodeUtil.ts` | 142 | `9652d35219e4fbb96f35fc56844fbc29b55a972f261b4b4bcd5865456b31d36c` |
| `src/replay.ts` | 69 | `814a5321bc56d19b3cf3101e8dcb83916dde63d931062245dff806540d66df26` |
| `manual-extractions.json` | 20 | `dc447f1af91a30c9281fee4f0717e2ab701ae1ccf6813825b1bd471c840041be` |
## 未验证项

- 产品构建 / reach 由 Lead 攒批（批次口径：批次内只做 golden/fidelity 自验）。
- 非 UTF-8 charset、孤立代理、null 输入不在证据面（上表）。
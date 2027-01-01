# case: epub-date-event（modules/book epub 解析核心批次 1 · 切片 c3）

> **证据边界（先读这条）**：golden 由**库内上游真实** Java 源码（2 文件闭包：`Date.java` 112 行 + `PackageDocumentBase.java` 95 行）
> 经 `javac` 直接编译执行，stubFiles=0、manualExtractions=0。golden 只证明「这批 Java 源在 JDK 27 上的等价物」，
> **不等于与原 Android 实现等价**：SimpleDateFormat 的默认时区按 harness 宿主时区取值（golden 与 replay 同机同 TZ）。

## 范围

| 项 | 值 |
|---|---|
| 上游 | `domain/Date.java`（112 行全量）+ `epub/PackageDocumentBase.java`（dateFormat 依赖，pin `2e2c63c3`） |
| 闭包 | 2 文件 / 207 行 |
| harness | 4 场景 / 33 项 |
| 判层 | 控制层·模型（模型实体面）；1:1 逐字 |

## 覆盖面

- `Event` 枚举：3 常量声明序、`fromValue`（含未命中 null、null 入参）、`toString` 返回 value。
- 构造器族：`Date(String)`、`Date(String, Event)`、`Date(String, String event)`（checkDate + fromValue 原值覆盖路径）、
  `Date(java.util.Date[, Event|String])`（yyyy-MM-dd 格式化，Locale.US 语义按本地时区）。
- `getValue` / `getEvent` / `setEvent` / `toString`（event null 与非 null 两形态）。
- `checkDate`：null 抛 IllegalArgumentException（消息不入 golden）。

## 转写面（重要）

- 全转：`Date.java` 的全部公开声明，**除无参构造器 `Date()` 与 `Date(java.util.Date)` 无 Event 重载共享的当前时钟路径**——
  harness 无法确定性触达 `new java.util.Date()`（当前时钟），该路径在 TS 侧转写为 `of()` 家族不含的 `Date()` 私有禁用
  （构造收窄，见 README 缺口表）；`java.util.Date` 在 TS 侧用结构类型 `JsDate`（getFullYear/getMonth/getDate）承载，
  适配面 ArkTS 禁 globalThis 已按结构类型消解。
- 未转文件：无（闭包 2 文件全转，PackageDocumentBase 只消费 dateFormat 常量）。

## 证据缺口（未纳入 golden）

| 缺口 | 原因 | 影响面 |
|---|---|---|
| 无参构造 `Date()`（当前时钟格式化） | 不可确定性，golden 拒绝时钟读取 | 产品侧如需「现在」语义，调用方自行传 Date 实例走 `ofJsDate` |
| IllegalArgumentException 消息全文 | golden 只取异常简单类名 | — |
| SimpleDateFormat 非默认 TZ 行为 | harness 与 replay 同机同时区（CST）；其它 TZ 未取证 | 跨时区部署由平台替身登记 |

## 九阶段读数（2026-12-26 实测，cwd=仓根，apk2hap-cli 0.2.1）

| 阶段 | 读数 |
|---|---|
| 1 判栈 | 复用批 A 结论；本切片无新增 blockers |
| 2 闭包 | prepare 实测 files=2 / totalLines=207 / stubsInClosure=false |
| 3 分诊 | triage-boundary 无候选（.kt 漏斗不收 Java）；入口按覆盖缺口清单取 |
| 4 边界 stub | stubFiles=0、manualExtractions=0 |
| 5 harness | 4 场景（GregorianCalendar 固定日期，无时钟读取/随机） |
| 6 golden | exit 0、stable=true、runs=2 |
| 7 转写 | `src/epubDateEvent.ts`（Date 112 行全量、JsDate 结构类型承载 java.util.Date 触达面） |
| 8 重放 | 4 场景 JSON 数组 |
| 9 保真 | verdict=PASS、fidelityPct=100、sameItems=33/33、totalItems=33、missingScenarios=0 |
| 10 适配 | adapt-arkts --fail-on-residual：残留 0 处（globalThis 残留 4 处已改结构类型后归零）、rc=0 |

## 与本端实现的关系（替换即删除）

证据基座批：本端尚无 Date/Event 对应物（Epublib.ets 无此类段）；接线由后续接线批统一做（本 PR 不碰 entry/）。

## 复现

```bash
mkdir -p .tmp-work/refs/epub-date-event
node cases/epub-date-event/prepare.mjs --refs .tmp-work/refs/epub-date-event
$HOME/.local/bin/apk2hap gen-golden --lang jvm --src .tmp-work/refs/epub-date-event/closure \
  --main .tmp-work/refs/epub-date-event/closure/Main.java --out out/case/epub-date-event/golden --json
cp out/case/epub-date-event/golden/golden.json cases/epub-date-event/golden.json
node --experimental-strip-types cases/epub-date-event/src/replay.ts > out/case/epub-date-event/actual.json
$HOME/.local/bin/apk2hap verify-fidelity --golden cases/epub-date-event/golden.json \
  --actual out/case/epub-date-event/actual.json --json
```

## 固定产物（sha256）

> 复算一致性（epub-date-event · 2 文件闭包 / 207 行）：`prepare.mjs` 重现同一闭包，重跑 `gen-golden` 产出的 `golden.json` sha256 与入库值逐字节一致（2026-12-25 批次自验实测）。`actual.json` 不入库（随 CI warn-only 缺失口径），重放命令见上节。

| 文件 | 行数 | sha256 |
|---|---|---|
| `golden.json（单行 JSON，4 场景 / 33 项）` | 1 | `da397dd40b1cd954b24f8b02f0d4b215860d926b1cfaf225c3761dbfb7cdb154` |
| `harness/Main.java` | 155 | `0201d3c091309ae04f48a425c7d2c3ca7a23d4c3293f41f488858d69e83a2455` |
| `prepare.mjs` | 59 | `142f33cd053c60bc97d0dcfbda032f1cb4585f0b32a22fd50ace0ac5843bc488` |
| `case.json` | 65 | `767b42ce12fa691b07257c49050b4a6a5dfaa61f0b75e250a74d03e0983457f2` |
| `src/epubDateEvent.ts` | 143 | `f9139b60eb18f0eeea493c9faed6ac636fd04f954aa715841f88dba000a54792` |
| `src/replay.ts` | 104 | `8630762b1c100f8ca2f24ae290c7b995d1e20333cb6deaa032d0e93b52be7636` |
## 未验证项

- 产品构建 / reach 由 Lead 攒批（批次口径：批次内只做 golden/fidelity 自验）。
- 非 CST 时区行为未取证（上表）。
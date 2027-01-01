# case: epub-guideref-chain（modules/book epub 解析核心批次 1 · 切片 c1）

> **证据边界（先读这条）**：golden 由**库内上游真实** Java 源码（8 文件闭包，Resource IO 面裁剪后 1,059 行）经 `javac` 直接编译执行，
> stubFiles=0、manualExtractions=0（8 文件闭包 / 1,059 行）。golden 只证明「这批 Java 源在 JDK 27 上的等价物」，
> **不等于与原 Android 实现等价**：`toLowerCase()` 默认 locale 语义（g1 "Cover"→"cover"）在土耳其语等 locale 下会分叉，
> golden 在宿主默认 locale（非 tr）产出。

## 范围

| 项 | 值 |
|---|---|
| 上游 | `GuideReference.java`（100 行全量）+ `TitledResourceReference.java`（91 行全量）+ `ResourceReference.java`（43 行全量）；闭包连带 Constants/MediaType/MediaTypes/Resource/StringUtil（pin `2e2c63c3`） |
| 闭包 | 8 文件 / 1,059 行（Resource 的 getReader + 2 IO 构造器按 assembly-family 同款裁剪，XmlStreamReader/IOUtil 六文件链出闭包） |
| harness | 5 场景 / 37 项 |
| 判层 | 控制层·模型（模型实体面）；1:1 逐字 |

## 覆盖面

- `GuideReference` 17 个 type 常量逐个（COVER…TEXT）+ 4 构造器 + `getType`/`setType`。
- type 归一：`isNotBlank(type) ? type.toLowerCase() : null`（大写→小写、空串/空白串→null、null→null）。
- 继承链：`TitledResourceReference` 91 行全量（title/fragmentId 访问器、`getCompleteHref` blank 判定与 `#` 拼接、
  `getResource` 的 title 回写副作用、`setResource(resource[, fragmentId])` 两形态）；`ResourceReference` 43 行全量（getResourceId null 安全）。
- 支撑面：`Resource(String href)`（determineMediaType）与 `Resource(id,data,href,mediaType)`、MediaTypes.XHTML。

## 转写面（重要）

- 全转：三个本体文件（GuideReference/TitledResourceReference/ResourceReference）的**全部公开声明**。
- 部分转（支撑面）：Resource 只转 2 构造器 + id/href/title 访问器；MediaTypes 只转 XHTML + determineMediaType 的 xhtml/html/htm 分支；
  StringUtil 只转 isBlank/isNotBlank（含 Character.isWhitespace 的输入域子集）。未转部分由 cases/epub-toc-domain、
  cases/epub-assembly-family、cases/epub-string-util 的转写声明覆盖（同一上游源、同一 pin），本切片不重复登记。

## 证据缺口（未纳入 golden）

| 缺口 | 原因 | 影响面 |
|---|---|---|
| `getCompleteHref()` 对 resource=null 的 NPE | Java 抛 NPE 属 JVM 语义，非上游逻辑；harness 已排除该输入（t2 只取 getResource） | 上游真实行为是 NPE；TS 侧同路径抛 TypeError，行为面等价但异常类型不同 |
| Resource IO 面（getReader/IO 构造器） | 零场景触达，按 assembly-family 口径裁剪 | 未来 IO 场景须先过 3c 重评 |
| `toLowerCase` 的 locale 分叉 | JDK 默认 locale vs TS Unicode 默认映射；tr 等 locale 未取证 | 非默认 locale 输入不在证据面 |

## 九阶段读数（2026-12-26 实测，cwd=仓根，apk2hap-cli 0.2.1）

| 阶段 | 读数 |
|---|---|
| 1 判栈 | 复用批 A 结论；本切片无新增 blockers |
| 2 闭包 | prepare 实测 files=8 / totalLines=1059 / stubsInClosure=false |
| 3 分诊 | triage-boundary 无候选（.kt 漏斗不收 Java）；入口按覆盖缺口清单取 |
| 4 边界 stub | stubFiles=0、manualExtractions=0（裁剪走 prepare 内 trim） |
| 5 harness | 5 场景，无时间戳/随机/绝对路径 |
| 6 golden | exit 0、stable=true、runs=2 |
| 7 转写 | `src/epubGuideRefChain.ts`（三本体全量 + 支撑面触达子集） |
| 8 重放 | 5 场景 JSON 数组 |
| 9 保真 | verdict=PASS、fidelityPct=100、totalItems=37、missingScenarios=0 |
| 10 适配 | adapt-arkts --fail-on-residual：残留 0 处、rc=0 |

## 与本端实现的关系（替换即删除）

证据基座批：`entry/src/main/ets/lib/epublib/Epublib.ets` 的 `TitledResourceReference`(:80) 类段由批 A（epub-toc-domain）声明替换面；
`GuideReference`(:262) 由批 B（epub-assembly-family）声明替换面。本切片补齐 type 归一与 fragmentId 完整链的独立证据面，不重复登记替换。
接线由后续接线批统一做（本 PR 不碰 entry/）。

## 复现

```bash
mkdir -p .tmp-work/refs/epub-guideref-chain
node cases/epub-guideref-chain/prepare.mjs --refs .tmp-work/refs/epub-guideref-chain
$HOME/.local/bin/apk2hap gen-golden --lang jvm --src .tmp-work/refs/epub-guideref-chain/closure \
  --main .tmp-work/refs/epub-guideref-chain/closure/Main.java --out out/case/epub-guideref-chain/golden --json
cp out/case/epub-guideref-chain/golden/golden.json cases/epub-guideref-chain/golden.json
node --experimental-strip-types cases/epub-guideref-chain/src/replay.ts > out/case/epub-guideref-chain/actual.json
$HOME/.local/bin/apk2hap verify-fidelity --golden cases/epub-guideref-chain/golden.json \
  --actual out/case/epub-guideref-chain/actual.json --json
```

## 固定产物（sha256）

> 复算一致性（epub-guideref-chain · 8 文件闭包 / 1,059 行）：`prepare.mjs` 重现同一闭包，重跑 `gen-golden` 产出的 `golden.json` sha256 与入库值逐字节一致（2026-12-25 批次自验实测）。`actual.json` 不入库（随 CI warn-only 缺失口径），重放命令见上节。

| 文件 | 行数 | sha256 |
|---|---|---|
| `golden.json（单行 JSON，5 场景 / 37 项）` | 1 | `8d0e9f78518d235183fe65be4b3cad73f205be6387c78106db2a38c560db289e` |
| `harness/Main.java` | 155 | `e47d43e7092f933c62b93969afa8f8874d921866dba03b8c8bab2dad9fd7c2d7` |
| `prepare.mjs` | 109 | `2013d881c8a1100411dcaad1af8b57438af3180b47972a870f420a692d869cb0` |
| `case.json` | 66 | `807ca655334525f1538cf422e6c30b128793df32e77bbe60f37a07b76b8d2195` |
| `src/epubGuideRefChain.ts` | 260 | `e29b3d029662ad9fd7420e9d14cf5d23898cbe807dc8670f792b2b3ce472f453` |
| `src/replay.ts` | 107 | `dac4535d1aa3a533a2c5fb371d3926672b9d404a68ab87a3b83a7ad76bb94564` |
## 未验证项

- 产品构建 / reach 由 Lead 攒批（批次口径：批次内只做 golden/fidelity 自验）。
- locale 分叉、NPE 面不在证据面（上表）。
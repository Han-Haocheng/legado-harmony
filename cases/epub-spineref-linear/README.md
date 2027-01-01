# case: epub-spineref-linear（modules/book epub 解析核心批次 1 · 切片 c2）

> **证据边界（先读这条）**：golden 由**库内上游真实** Java 源码（7 文件闭包，Resource IO 面裁剪后）经 `javac` 直接编译执行，
> stubFiles=0、manualExtractions=0。golden 只证明「这批 Java 源在 JDK 27 上的等价物」，
> **不等于与原 Android 实现等价**（linear 布尔语义无平台分叉点，但未做第二 JVM 交叉验证）。

## 范围

| 项 | 值 |
|---|---|
| 上游 | `SpineReference.java`（52 行）+ `ResourceReference.java`（43 行）；闭包连带 `Constants` / `MediaType` / `MediaTypes` / `Resource` / `StringUtil`（pin `2e2c63c3`） |
| 闭包 | 7 文件（prepare 实测；Resource 的 getReader + 2 IO 构造器按 epub-assembly-family 同款裁剪，XmlStreamReader/IOUtil 六文件链出闭包） |
| harness | 4 场景 / 14 项（linear 默认 true、显式双参、getResource/setResource 往返、多实例混排） |
| 判层 | 控制层·模型（模型实体面）；1:1 逐字 |

## 覆盖面

- `SpineReference(Resource)`：linear 默认 true；`SpineReference(Resource, boolean)`：显式 true/false。
- `isLinear` / `setLinear` 往返。
- 继承面 `getResource` / `setResource`（ResourceReference 43 行全量：resource 字段 + 两方法）。
- 支撑面：`Resource(String href)`（determineMediaType 走 .xhtml 命中 XHTML）、`Resource(String id, byte[], href, MediaType)`、`getId/getHref`。

## 转写面（重要）

- 全转：`SpineReference` / `ResourceReference` 两文件的**全部公开声明**。
- 部分转（支撑面）：`Resource` 只转场景触达的 2 构造器 + id/href/title 访问器；`MediaTypes` 只转 XHTML 常量与 determineMediaType 的 .xhtml/.html/.htm 分支；`MediaType` 只转 name/defaultExtension 字段。
- 未转部分**不声明 golden 覆盖**：Resource 的其余公开面（getData/getInputEncoding/getReader/equals/hashCode 等）由 cases/epub-toc-domain 与 cases/epub-assembly-family 的转写声明覆盖（同一上游源、同一 pin），本切片不重复登记。

## 证据缺口（未纳入 golden）

| 缺口 | 原因 | 影响面 |
|---|---|---|
| Resource IO 面（getReader / IO 构造器） | 零场景触达，按 assembly-family 口径裁剪为 throw | 未来任何 IO 行为场景须先过 3c 重评 |
| MediaTypes 全表 | 本切片只触 XHTML；全表由 epub-media-types case 覆盖 | — |

## 九阶段读数（2026-12-26 实测，cwd=仓根，apk2hap-cli 0.2.1）

| 阶段 | 读数 |
|---|---|
| 1 判栈 | 复用批 A 结论；本切片无新增 blockers |
| 2 闭包 | prepare 实测 files=7（裁剪后）/ stubsInClosure=false |
| 3 分诊 | triage-boundary 无候选（.kt 漏斗不收 Java）；入口按覆盖缺口清单取 |
| 4 边界 stub | stubFiles=0、manualExtractions=0（裁剪走 prepare 内 trim，非 manual-extractions） |
| 5 harness | 4 场景，无时间戳/随机/绝对路径 |
| 6 golden | exit 0、stable=true、runs=2（javac） |
| 7 转写 | `src/epubSpineRefLinear.ts`（SpineReference/ResourceReference 全量 + 支撑面触达子集） |
| 8 重放 | 4 场景 JSON 数组 |
| 9 保真 | verdict=PASS、fidelityPct=100、totalItems=14、missingScenarios=0 |
| 10 适配 | adapt-arkts --fail-on-residual：残留 0 处、rc=0 |

## 与本端实现的关系（替换即删除）

证据基座批：`entry/src/main/ets/lib/epublib/Epublib.ets` 的 `SpineReference`(:221) / `ResourceReference`(:59) 类段
由批 B（cases/epub-assembly-family）已声明替换面；本切片补齐 linear 语义的独立证据面，不重复登记替换。
接线由后续接线批统一做（本 PR 不碰 entry/）。

## 复现

```bash
mkdir -p .tmp-work/refs/epub-spineref-linear
node cases/epub-spineref-linear/prepare.mjs --refs .tmp-work/refs/epub-spineref-linear
$HOME/.local/bin/apk2hap gen-golden --lang jvm --src .tmp-work/refs/epub-spineref-linear/closure \
  --main .tmp-work/refs/epub-spineref-linear/closure/Main.java --out out/case/epub-spineref-linear/golden --json
cp out/case/epub-spineref-linear/golden/golden.json cases/epub-spineref-linear/golden.json
node --experimental-strip-types cases/epub-spineref-linear/src/replay.ts > out/case/epub-spineref-linear/actual.json
$HOME/.local/bin/apk2hap verify-fidelity --golden cases/epub-spineref-linear/golden.json \
  --actual out/case/epub-spineref-linear/actual.json --json
```

## 固定产物（sha256）

> 复算一致性（epub-spineref-linear · 7 文件闭包）：`prepare.mjs` 重现同一闭包，重跑 `gen-golden` 产出的 `golden.json` sha256 与入库值逐字节一致（2026-12-25 批次自验实测）。`actual.json` 不入库（随 CI warn-only 缺失口径），重放命令见上节。

| 文件 | 行数 | sha256 |
|---|---|---|
| `golden.json（单行 JSON，4 场景 / 14 项）` | 1 | `b59badffc06b61682a84295e30c0b054c6249a42e09793d5a352c16d3a4b5302` |
| `harness/Main.java` | 127 | `4ac1bc9e9309018d77c77e13574b20c8b04a24f2ff0c7c93bac74a3a83ce3fb9` |
| `prepare.mjs` | 108 | `de1811d23464fbcf9621abcdefd73ed927aead52de2a44825c5352d927e95c1b` |
| `case.json` | 65 | `1fe2d43083474c75965f6bad7e03f5724002e22c773a6db2f2943f583720298d` |
| `src/epubSpineRefLinear.ts` | 136 | `c86d935642fc98dd628b636cff9adabad2270af98e150d946d9738d4a07c2800` |
| `src/replay.ts` | 79 | `498f0b8257881e17e71a960bce3bd4f05d7480e662d2777b1fdd319f8ae6a132` |
## 未验证项

- 产品构建 / reach 由 Lead 攒批（批次口径：批次内只做 golden/fidelity 自验）。
- Resource 裁剪面之外的行为不在证据面（上表）。
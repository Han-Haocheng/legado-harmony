# case: epub-package-doc-base（modules/book epub 解析核心批次 1 · 切片 c6）

> **证据边界（先读这条）**：golden 由**库内上游真实** `PackageDocumentBase.java`（95 行）经 `javac` 直接编译执行，
> stubFiles=0、manualExtractions=0。golden 只证明「该 Java 源在 JDK 27 上 public 常量的等价物」，
> **不等于与原 Android 实现等价**；protected 接口表不在 golden 内（见下）。

## 范围

| 项 | 值 |
|---|---|
| 上游 | `modules/book/src/main/java/me/ag2s/epublib/epub/PackageDocumentBase.java`（95 行，UPSTREAM.lock pin `2e2c63c3`） |
| 闭包 | 1 文件 / 95 行（prepare 实测） |
| harness | 1 场景 / 7 项（7 个 public 常量） |
| 判层 | 逻辑层（lib 常量基座）；1:1 逐字 |

## 覆盖面

- public 常量 7 个：`BOOK_ID_ID` / `NAMESPACE_OPF` / `NAMESPACE_DUBLIN_CORE` / `PREFIX_DUBLIN_CORE` / `PREFIX_OPF`（空串）/ `version` / `dateFormat`。

## 证据缺口（未纳入 golden）

| 缺口 | 原因 | 影响面 |
|---|---|---|
| protected 嵌套接口 `DCTags` / `DCAttributes` / `OPFTags` / `OPFAttributes` / `OPFValues` 的常量表 | default-package harness 对 protected 成员不可达；这些表只被 PackageDocumentReader/Writer 消费（不在本批） | TS 侧已逐字转写为 `DC_TAGS`/`DC_ATTRIBUTES`/`OPF_TAGS`/`OPF_ATTRIBUTES`/`OPF_VALUES` 常量对象，但**无 golden 逐项对拍**；接线批消费它们时须另补取证 |

## 转写面（重要）

上游 5 个 protected 接口在 ArkTS 无 interface-constant 对应物，按常量对象聚合转写（成员名与值逐字；
`packageTag` 因 `package` 是 TS 保留字改名，上游字段名 `package` 登记为已知偏差）。其余 7 个 public 常量逐字同值。

## 九阶段读数（2026-12-26 实测，cwd=仓根，apk2hap-cli 0.2.1）

| 阶段 | 读数 |
|---|---|
| 1 判栈 | 复用批 A 结论（同一上游树 stackGate pass=true）；本切片无新增 blockers |
| 2 闭包 | prepare 实测 files=1 / totalLines=95 / stubsInClosure=false |
| 3 分诊 | triage-boundary 无候选（.kt 漏斗不收 Java）；入口按覆盖缺口清单取 |
| 4 边界 stub | stubFiles=0、manualExtractions=0 |
| 5 harness | 1 场景，无时间戳/随机/绝对路径 |
| 6 golden | exit 0、stable=true、runs=2 |
| 7 转写 | `src/epubPackageDocBase.ts`（7 常量逐字 + 5 表逐字） |
| 8 重放 | 1 场景 JSON 数组 |
| 9 保真 | verdict=PASS、fidelityPct=100、totalItems=7、missingScenarios=0 |
| 10 适配 | adapt-arkts --fail-on-residual：残留 0 处、rc=0 |

## 与本端实现的关系（替换即删除）

证据基座批：本端尚无对应物；接线由后续接线批统一做（本 PR 不碰 entry/）。

## 复现

```bash
mkdir -p .tmp-work/refs/epub-package-doc-base
node cases/epub-package-doc-base/prepare.mjs --refs .tmp-work/refs/epub-package-doc-base
$HOME/.local/bin/apk2hap gen-golden --lang jvm --src .tmp-work/refs/epub-package-doc-base/closure \
  --main .tmp-work/refs/epub-package-doc-base/closure/Main.java --out out/case/epub-package-doc-base/golden --json
cp out/case/epub-package-doc-base/golden/golden.json cases/epub-package-doc-base/golden.json
node --experimental-strip-types cases/epub-package-doc-base/src/replay.ts > out/case/epub-package-doc-base/actual.json
$HOME/.local/bin/apk2hap verify-fidelity --golden cases/epub-package-doc-base/golden.json \
  --actual out/case/epub-package-doc-base/actual.json --json
```

## 固定产物（sha256）

> 复算一致性（epub-package-doc-base · 1 文件闭包 / 95 行）：`prepare.mjs` 重现同一闭包，重跑 `gen-golden` 产出的 `golden.json` sha256 与入库值逐字节一致（2026-12-25 批次自验实测）。`actual.json` 不入库（随 CI warn-only 缺失口径），重放命令见上节。

| 文件 | 行数 | sha256 |
|---|---|---|
| `golden.json（单行 JSON，1 场景 / 7 项）` | 1 | `8b179b060680b9a4a94a3fe7af9b44967f4c521290eeecf10a1f4dcacc5808a0` |
| `harness/Main.java` | 91 | `5dfb9ec7f1007aa99bbc7013afb86e5f884133483a2f79548dfa6b713f4993db` |
| `prepare.mjs` | 58 | `4d9c58430a7dca4df60bea9e2531e0d47a64267ef7d1456d1f83ae86ba6228ee` |
| `case.json` | 64 | `5e485e7fc6dc5dd951fd376e9519c0981319b99db0643e1c750fc40f0fc763f2` |
| `src/epubPackageDocBase.ts` | 42 | `6d31a3012f71702047ac884b56ba71d88aa017e081d5854d05f55e4771e3b6cd` |
| `src/replay.ts` | 38 | `e771bb62980a007d8172f5019eaa4b141a756be77c814c23ab9cb01cc0fb922e` |
## 未验证项

- 产品构建 / reach 由 Lead 攒批（批次口径：批次内只做 golden/fidelity 自验）。
- protected 接口表无 golden（上表）。
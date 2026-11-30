# M1 集成基线：产品树 reach 首次全绿

树 sha：`feat/m1-integration @ f3c740b`（全 sha `f3c740bc95cece96a770386b5c0d16bd6707c0de`）｜日期：2026-11-30｜状态：**实测（到编译门禁；未跑真机/模拟器、未验运行时语义）**｜来源：`.tmp-work/gates/reach-r9.json`（`.tmp-work` 已 gitignore，摘要见本页）

## 结论

1. **产品树第一次 reach 全绿**：`arktsErrors=0`、`warnArktsErrors=0`、`signingErrors=0`、`hvigorExitCode=0`、`spawnError=null`、`pass=true`；`probeModules=982`、`totalEts=983`、`injectedFiles=983`、`missing=[]`、`ohModulesIncluded=true`。判据是 AGENTS.md §4.2 的两条同时成立（`arktsErrors===0` 且 `hvigorExitCode===0`）。
2. **错误数轨迹（同一口径、逐轮实测）**：`132 → 29 → 16 → 14 → 8 → 7 → 4 → 3 → 0`。
3. **今天踩到并记录在案的三种 fail-open**（见 §3）——它们把「错误变少」四次伪装成「修好了」；本页把它们钉成常驻方法学约束。
4. **口径**：reach 只证明**可达图 + 注入文件在 ArkTS 编译期无错**，不证明运行时语义、不证明装配完整（见 §4）。

## 1 执行命令与原始报告

```bash
cd <repo>/.dsh-ops/worktrees/m1int
node scripts/gate-harmony-reach.mjs --product-tree --json --report .tmp-work/gates/reach-r9.json
```

门禁前置（缺任一 fail-closed，不假装通过）：`/opt/deveco-sdk/openharmony-sdk`（需含 `26.0.0/ets`）、`<repo>/.ohos-tools/node_modules`（需含 `@ohos/hvigor/bin/hvigor.js`）。

报告关键字段原文：

```json
{ "pass": true, "arktsErrors": 0, "warnArktsErrors": 0, "signingErrors": 0,
  "hvigorExitCode": 0, "spawnError": null, "probeModules": 982, "totalEts": 983,
  "injectedFiles": 983, "missing": [], "ohModulesIncluded": true,
  "src": "entry/src/main/ets" }
```

## 2 数字轨迹与关键转折

| 轮次 | arktsErrors | 这一轮的关键线索 | 留证 |
|---|---|---|---|
| 起点 | 132 | 集成树首次全量 reach | 报告已随 `.tmp-work` 轮转，数字由 Lead 台账留 |
| R1–R3 | 29 → 16 → 14 | 按域分派（data-repo / model-state / reader） | 同上 |
| R4–R5 | 8 → 7 | 收敛到 7 条无位置报文（4×`Argument … 'Object'`、2×`Type … 'Object'`、1×`Map<string, Object> \| null`） | `handover/10-object-receivers.md` |
| R6 | 7 → 4 | `data/repository/AiToolRepository.ets` 5 处按 GSON「null 键不写」改成 `putIfNotNull` | `handover/13`、`handover/14` |
| R7 | 4 → 3 | `data/repository/manga/MangaExportWriter.ets:113` `zlib.compressFile` 缺第三参 `options`（`Expected 3-4 arguments, but got 2`） | `handover/14` |
| R8 | 3 → 0 | `data/repository/TranslationCacheRepositoryImpl.ets:333/335`（ArkTS 不窄化属性访问，`Record<string, Object>` 值位收到 `string \| null`）+ `AiToolRepository.ets:852` 漏改的 `wordCount` | `handover/14` |
| **R9** | **0** | 全绿：本页基线 | `.tmp-work/gates/reach-r9.json` |

两条最终修复的形态（已入库于 `f3c740b`）：

- `TranslationCacheRepositoryImpl.chunkToJson`：改成按上游字段声明顺序逐条写 `Record<string, Object>`，可空项**先落局部变量**再判空写入（ArkTS 只窄化局部变量，不窄化属性），语义与 `Gson().toJson` 的「null 键缺失」一致。
- `AiToolRepository.toSummaryMap`：`map.set('wordCount', book.wordCount)` → `AiToolRepository.putIfNotNull(map, 'wordCount', book.wordCount)`，与同文件其它可空字段统一。

## 3 ⚠️ 三条 fail-open（本页最重要的内容）

### 3.1 `--without-oh-modules` 会丢文件，不能当「0 错误」的证据

- **现象**：默认配置 `arktsErrors=7`；加 `--without-oh-modules` 变成 `1`（只剩一条 cmake 构建异常），看起来「去掉 oh_modules 就干净了」。
- **为什么不能当证据**：`entry/oh-package.json5` 有两条 `file:` 本地路径依赖（`@legado/jsengine: file:../lib/quickjs`、`@cpf-kmp-cmp/compose: file:../cmp/ohpm/...`）。排除 oh_modules 后这两条解析不到；同时 native CMake 配置失败（`was not found`），**ArkTS 编译阶段根本没跑到**。错误归零是「检查没执行」，不是「代码干净」。
- **现在的防护**：`--include-oh-modules` 必给（门禁脚本 `--product-tree` 默认已带）；报告必须同时给出 `hvigorExitCode`，`hvigorExitCode!=0` 时 `arktsErrors=0` **不得**判绿（门禁脚本按 fail-closed 已实现，见 `reasons` 字段）。

### 3.2 改坏模块入口会让类型检查整体跳过

- **现象**：为定位无位置的 6 条错误，把 `lib/quickjs/Index.ets` 临时改名（该文件是 `oh-package.json5` 的 `main`），reach 报 `arktsErrors=1：Invalid main file 'Index.ets'`，那 6 条「全消失」；一度据此判断「错误在这 6 条所在的消费者文件」。
- **为什么不能当证据**：`Invalid main file` 是**工程配置错误**，ArkTS 在配置失效时**不继续做类型检查**。控制实验证明：往 `data/ServerDaoImpl.ets` 注入 `const __probe_type_error: number = "x";`，同一配置下该确定错误**没有被报出来** ⇒ 类型检查被跳过，那次「6 条消失」无效。
- **现在的防护**：定位只允许用「**同签名桩**」或「**搬出文件**」（模块解析与配置保持有效）；每轮必须带**阳性对照**（注入一条确定的类型错误，确认它被报出），否则本轮结论作废。

### 3.3 报告曾经不完整，会导致「错误数变少」的假象

- **现象**：同一次改动（用同签名桩替换 `lib/quickjs/Index.ets`）的一次运行报告 `arktsErrors=17`，比基线的 7 条**多出 10 条** `Argument of type 'XxxDao | null' …` —— 这 10 条此前从未被报出过。
- **为什么不能当证据**：那 10 条来自 `di/AppModule.ets` 的装配（第 1 批 DAO 实例化语句被一次脚本替换整段覆盖，20 个字段永远是 `null`；同时 14 处把可空字段直接传给构造器）。它们在前几轮报告里**完全没出现**：说明报告在不同配置下的**覆盖面不同**（哪些文件被注入、哪些编译单元被激活会变）。「错误数从 17 降到 7」这种比较毫无意义。
- **现在的防护**：① 每轮报告必须记录 `totalEts / injectedFiles / probeModules / missing`，与基线不一致即视为不可比；② 阳性对照常驻；③ 区间替换类脚本改动后必须核对**被覆盖区间的邻居**（`git diff --stat` 的删除行数），本次事故正是「只核对了目标区间行数」。

## 4 口径声明：reach 覆盖什么、不覆盖什么

- **覆盖**：`--src entry/src/main/ets` 下**全部注入文件**（983 个）在可达图中被 ArkTS 编译一遍；包括入边 0 的孤儿文件（探针会把它们注入入口）。这是 `lint-arkts` 做不到的（孤儿不被 lint 编译，实测同一文件 `lint 0 ERROR / reach 27 ERROR`）。
- **不覆盖**：① **运行时语义**——不证明逻辑与上游等价，等价性只由 golden + `verify-fidelity` 给出（AGENTS.md §4.1）；② **装配完整性**——编译不报错 ≠ 依赖被装进 `AppModule`，字段为 `null` 时只在运行期抛「未初始化」；③ 平台能力缺失（如 `zlib.compressFile` 目录打包语义仍需真机实测）。
- **装配进度（Lead 台账口径）**：孤儿 **126** 个中已接管装配 **40** 个，**剩余 86 个仍未装配**；剩余项的共同点是需要端口实现或平台上下文（`PrivateAccessGateway`、`CloudTtsCredentialCipher`、`TagGroupRuleApplier`、`AppLocalePlatform`、`UIAbilityContext` 等），见 `handover/05-wiring.md`。

## 5 复算与判据

```bash
# 复算（约 30–40s；必须 --include-oh-modules，默认已带）
node scripts/gate-harmony-reach.mjs --product-tree --json --report .tmp-work/gates/reach-r9.json
echo $?   # 0 = pass
```

判据（三条同时成立才算绿）：`arktsErrors === 0`、`hvigorExitCode === 0`、`spawnError === null`。只看 `rules` 分桶为空会假绿（未具名错误 `rule="?"` 不进分桶）。

**阳性对照步骤**（怀疑报告不完整时做，30 秒）：

```bash
printf '\nconst __probe_type_error: number = "x";\n' >> entry/src/main/ets/data/ServerDaoImpl.ets
node scripts/gate-harmony-reach.mjs --product-tree --json --report /tmp/ctl.json
# 预期：arktsErrors 由 0 变 1，且报文是 Type 'string' is not assignable to type 'number'
# 然后用 git checkout 撤掉那一行（本次为手工删除追加行）
```

## 6 相关证据（worktree 内，未入库）

| 文件 | 内容 |
|---|---|
| `.tmp-work/gates/reach-r9.json` | 本次全绿报告原文 |
| `.tmp-work/handover/10-object-receivers.md` | 无位置报文的全仓穷举口径 |
| `.tmp-work/handover/13-appmod-fix-and-attribution.md` | AppModule 装配修复与 6 条错误归属反证 |
| `.tmp-work/handover/14-remaining-3.md` | 最后 3 条的定位（搬出 + 报文计数）与改法 |
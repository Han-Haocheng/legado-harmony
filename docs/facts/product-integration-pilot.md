# 产品接入试点：cache-download-state-store 的 .ets 进工程

树 sha：`harmony/ohos7`｜日期：2026-11-23｜状态：**实测（到编译门禁，未接路由/DI、未装机）**｜来源：`.refs/b2/product-integration-pilot.md`

## 结论

1. **`.ets` 不能直接进工程**：可达图内 **27 个 ArkTS ERROR / 4 类规则**（`arkts-no-untyped-obj-literals` 13、`arkts-no-spread` 10、`arkts-no-obj-literals-as-types` 3、`arkts-no-destruct-decls` 1），`pass=false`、`hvigorExitCode=255`。
2. **但只是写法问题，不是平台能力缺失**：`unsupported API = 0`、Android 符号残留 0；改造量约 **30 行**，集中在 3 个 type 声明与 6 个 `updateBook` 回调，业务语义（`recalculate` 汇总口径、`failureMessage` 保持条件）一行不用动。
3. **对既有基线零回归**：同一份 reach 报告 `fileCount=1`，647 个既有文件 0 错误；`totalEts=648 / injectedFiles=648 / missing=0` 证明新文件确实进入可达图。

## ⚠️ 方法学发现：`lint-arkts` 对孤儿文件是 fail-open

| 检查 | 接入后结果 | 说明 |
|---|---|---|
| `lint-arkts` | `arktsErrors=0, pass=true` | **没有编译新文件**：`grep -c legacy/cache lint-after.log → 0` |
| `reachability-probe` | `arktsErrors=27, pass=false` | 确实编译了：`grep -c legacy/cache reach-after.log → 27` |

**结论：任何「放进工程 → lint 0 ERROR → 判定可接入」的流程都会漏掉全部 27 个错误。验收必须用 `reachability-probe`（或先把文件真正 import 进可达路径再编译）。**

## 原始报告（全文）

# 产品接入试点：cache-download-state-store → harmony 工程

日期：2026-11-23　执行：b2-progress-manager（子代理）　工作区：.refs/b2/pilot/

## 0 结论摘要

1. **.ets 不能「直接」进工程**：一旦进可达图就有 **27 个 ArkTS ERROR**（4 类规则），`hvigorExitCode=255`。
   但**全部是 ArkTS 语言限制**（对象字面量 / 展开 / 内联对象类型 / 解构声明），**没有一条是平台 API 缺失** ——
   改造是机械的，不涉及平台能力。
2. **接入后 lint 仍 0 ERROR，这是 fail-open，不能当证据**：新文件是孤儿（无任何 import），hvigor 不编译它。
   实测 `lint-after.log` 里 `legacy/cache` 出现 **0 次**，而 `reach-after.log` 出现 **27 次**。
   **只看 lint 会得出「接入无影响」的错误结论。**
3. **对既有 647 文件零影响**：同一份 reach 报告里 `fileCount=1` —— 27 个错误全部来自新文件，
   647 个既有文件贡献 0 错误；`missing=0`、`totalEts=648`，新文件确实被注入可达图。
4. 改造量估计：**约 30 行机械改动**（3 个 interface + 13 处对象字面量改构造 + 10 处展开改显式拷贝 +
   1 处解构改迭代），可在一个 PR 内完成；**不需要改任何业务语义**。

## 1 试点了什么（范围与边界）

| 项 | 内容 |
|---|---|
| 试点对象 | `cases/cache-download-state-store`（S 档切片 2，已通过 fidelity 100%）的转写产物 |
| 产物来源 | `src/store-only/cacheDownloadStateStore.ts` → `adapt-arkts --ets` 重新产出（case 的 `out/` 已被清空） |
| 注入位置 | **新建** `harmony/entry/src/main/ets/legacy/cache/cacheDownloadStateStore.ets`（164 行 / 5931 B） |
| sha256 | `cc59f0801ff0c6322b75cc67bfedf037a14d1801cb732d7181d2b2bb06593c2b` |
| 改动既有工程文件 | **0 个**（不碰 `Index.ets`、不接路由、不接 DI、不改 `module.json5`） |
| adapt 残留 | 0（`--fail-on-residual` exit 0） |

## 2 基线 vs 接入后（原始数字）

| 检查 | 基线（接入前） | 接入后（孤儿状态） | 接入后（可达图内） |
|---|---|---|---|
| `lint-arkts` arktsErrors | **0** | **0** | 不适用（lint 不编译孤儿文件） |
| `lint-arkts` pass / hvigorExit | true / 0 | true / 0 | — |
| `reachability-probe` totalEts | 647（lead 基线） | — | **648** |
| `reachability-probe` missing | 0 | — | **0** |
| `reachability-probe` probeModules | 647 | — | 647 |
| `reachability-probe` arktsErrors | 0（lead 基线） | — | **27** |
| `reachability-probe` pass / hvigorExit | true / 0 | — | **false / 255** |

命令（均可复现，从 `tools/arkts-port` 起跑）：

```bash
node cli/lint-arkts.ts --project ../../harmony --sdk ../../.ohos-sdk/linux \
  --hvigor ../../.ohos-tools/node_modules --json --report ../../.refs/b2/pilot/lint-after.json
node cli/reachability-probe.ts --project ../../harmony --sdk ../../.ohos-sdk/linux \
  --hvigor ../../.ohos-tools/node_modules --include-oh-modules --json \
  --report ../../.refs/b2/pilot/reach-after.json
```

### 2.1 「是否影响基线」的直接证据

- `reach-after.json` → `fileCount = 1`（explain-errors 口径）：27 个错误只落在 1 个文件上，
  即新注入的 `legacy/cache/cacheDownloadStateStore.ets`。**既有 647 文件在同一构建里 0 错误 → 无回归。**
- `totalEts = 648`、`injectedFiles = 648`、`missing = 0`：新文件**确实**被注入可达图（否则不会有它的错误路径）。
- `probeModules = 647`：探针模块数比文件数少 1，与「入口页 `pages/Index.ets` 本身不需要额外探针」一致；
  这里只记录原始字段，未进一步归因。

### 2.2 fail-open 实证（本次最重要的方法学发现）

```
grep -c 'legacy/cache' .refs/b2/pilot/lint-after.log   → 0     （lint 从没编译过这个文件）
grep -c 'legacy/cache' .refs/b2/pilot/reach-after.log  → 27    （reach 编译了，27 条错误）
```

结论：**孤儿文件对 `lint-arkts` 完全不可见**。任何「把 .ets 放进工程 → 跑 lint → 0 ERROR → 判定可接入」
的流程都是 fail-open。验收必须用 `reachability-probe`（或真正被 import 后编译）。

## 3 错误分类表（27 条 / 4 类）

分类维度按 lead 要求：语法 / 类型 / unsupported API。

| # | 规则 | 条数 | 类别 | 含义 | 建议修法 |
|---|---|---|---|---|---|
| 1 | `arkts-no-untyped-obj-literals` | **13** | 类型 | 对象字面量必须对应显式声明的 class/interface | 为 State/BookState/ChapterProgress 建 interface，用工厂函数或 new 构造 |
| 2 | `arkts-no-spread` | **10** | 语法 | 只能展开数组/数组派生类，不能展开普通对象 | `{ ...current, x }` 改成显式 `copyBookState(current, x)`（逐字段赋值）或 class 的 `withX()` 方法 |
| 3 | `arkts-no-obj-literals-as-types` | **3** | 类型 | 不能用内联对象类型做类型声明（第 3/9/20 行） | `export type X = { ... }` → `export interface X { ... }` |
| 4 | `arkts-no-destruct-decls` | **1** | 语法 | 不支持解构变量声明（第 150 行） | `for (const [url, book] of map)` → 用 `Map.forEach` 或 `entries()` |
| — | **unsupported API** | **0** | — | **没有任何平台 API 缺失** | 无需平台适配 |

说明：只有 4 类（不足 5 类），已全部列出。规则锚点见 `rules/arkts-restrictions.md`（第 98 / 50 条）。

### 3.1 逐类示例（源码 → 改法）

**类 3（3 条，第 3/9/20 行）**

```ts
// 现在
export type ChapterProgress = { phase: ProgressPhase; completed: number; total: number };
// 改后
export interface ChapterProgress { phase: ProgressPhase; completed: number; total: number }
```

**类 1（13 条，如第 31/38/59 行）**

```ts
// 现在
return { isRunning: false, totalWaiting: 0, /* ... */ books: new Map<string, BookState>() };
// 改后（interface + 工厂函数，逐字段赋值）
function makeState(isRunning: boolean, /* ... */): State { const s: State = { /* 逐字段 */ }; return s; }
```

**类 2（10 条，如第 77/82/96 行）**

```ts
// 现在
this.current = recalculate({ ...this.current, books });
// 改后
const next: State = copyState(this.current);
next.books = books;
this.current = recalculate(next);
```

**类 4（1 条，第 150 行）**

```ts
// 现在
for (const [url, book] of this.current.books) { /* ... */ }
// 改后
this.current.books.forEach((book: BookState, url: string) => { /* ... */ });
```

## 4 结论：.ets 能否直接进工程

**不能直接进。** 但要区分两件事：

| 维度 | 判定 | 依据 |
|---|---|---|
| 平台/API 兼容 | **可接入** | 27 条错误里 unsupported API = 0；无 Android 符号残留（adapt 残留 0） |
| ArkTS 语言合规 | **不可直接进** | 4 类语言限制规则，27 条 ERROR |
| 对既有基线 | **无影响** | 同构建内 647 文件 0 错误；孤儿状态下 lint 完全看不见它 |
| 改造性质 | **机械改造** | 只动类型声明与对象构造写法，不动业务语义 |

### 需要的改造清单（预计 1 个 PR）

1. `type X = {...}` × 3 → `interface X {...}`。
2. 13 处对象字面量 → 显式 interface 类型标注 + 工厂函数（或 class 构造）。
3. 10 处 `{ ...obj, k: v }` → 逐字段拷贝函数（或 class 的 `withX()`）。
4. 1 处解构 `for` → `Map.forEach` / `entries()`。
5. 改造后**必须重跑 reachability-probe**（不能只跑 lint）才算验真。

估计改动：~30 行，集中在类型声明与 6 个 `updateBook` 回调内；业务语义（recalculate 的汇总口径、
`failureMessage` 的保持条件）一行都不用动。

## 5 未验证 / 风险

- **未接路由与 DI**：文件仍是孤儿，没有被 `Index.ets` 或任何页面 import，所以真实调用路径未验证。
- **未跑 build-hap / 装机**：只到编译门禁（reach 的 hvigor 构建），没有签名、安装、真机行为。
- **未做基线 reach 复测**：接入前 reach 用的是 lead 给的基线（0 ERROR / 647 文件），本次只测了接入后；
  但「`fileCount=1` + 既有文件 0 错误」已足以证明无回归。
- `probeModules=647` 与 `totalEts=648` 的差 1 未进一步归因（记录原始字段，不臆测）。
- 本 case 是**纯逻辑 store**，结论不能外推到带 UI/Ability/媒体能力的 .ets。

## 6 回滚

试点只新增了一个目录，回滚即删除：

```bash
rm -rf /mnt/d/Project/legado-with-MD3/harmony/entry/src/main/ets/legacy
```

**当前状态：文件保留在工程里（孤儿，无引用）**。孤儿状态下 `lint-arkts` 仍 0 ERROR，
但如果后续有人把它 import 进页面，就会立刻出现上述 27 条错误。是否保留由 lead 决定。

## 7 产物清单

| 文件 | 说明 |
|---|---|
| `.refs/b2/pilot/ets/cacheDownloadStateStore.ets` | adapt 产出（注入源） |
| `.refs/b2/pilot/lint-baseline.json` | 接入前 lint 报告（0 ERROR） |
| `.refs/b2/pilot/lint-after.json` | 接入后 lint 报告（0 ERROR，fail-open） |
| `.refs/b2/pilot/reach-after.json` | 接入后 reach 报告（648 文件 / 27 ERROR / exit 255） |
| `.refs/b2/pilot/explain.json` | 27 条错误的规则/位置/修法锚点 |
| `.refs/b2/pilot/adapt-report.json` | adapt 残留 0 |
| `harmony/entry/src/main/ets/legacy/cache/cacheDownloadStateStore.ets` | 注入的试点文件（孤儿） |

# ArkTS 改写 playbook（.ets 进工程前的必备变换）

树 sha：`harmony/ohos7`｜日期：2026-11-23｜状态：**实测 1 轮探针达标**｜来源：`.refs/b2/arkts-rewrite-playbook.md`

## 结论速览

| 项 | 值 |
|---|---|
| 改写前 | `arktsErrors=27`、`pass=false`、`hvigorExitCode=255` |
| 改写后 | **`arktsErrors=0`、`pass=true`、`hvigorExitCode=0`、`totalEts=648`、`missing=0`** |
| 探针轮次 | **1 轮**（预算 3） |
| 产物 | `.refs/b2/pilot/fix/cacheDownloadStateStore.ets`（274 行，原 164 行；sha `d9b91b2a…`） |

**27 条错误实际只有 3 种变换**——不是一个一个改：

| 错误族 | 条数 | 变换 | 陷阱 |
|---|---|---|---|
| `arkts-no-untyped-obj-literals` + `arkts-no-obj-literals-as-types` | 13 + 3 = **16（同根因）** | 补显式 `interface` 作为上下文类型 | 声明要能同时被读写两侧复用 |
| `arkts-no-spread` | 10 | 显式浅拷贝函数 | **不能顺手深拷贝**：展开是浅拷贝，`Map`/`Set` 字段必须保持引用（`recalculate` 依赖 `books` 同一实例）；`Object.assign` 在 ArkTS 返回 `Object`，会把类型错挪到下一处 |
| `arkts-no-destruct-decls` | 1 | 先收集键、后分趟处理 | **唯一需要判断、不能机械改**：`for (const [url, book] of map)` 里带 `delete`，直接 `forEach` 化会引入"边遍历边删"；且 `forEach` 回调是 `(value, key)`，与 `for…of` 的 `[key, value]` 相反 |

语义保真方式：只新增两个 `export` 拷贝函数（`copyState`/`copyBookState`），其余全是结构变换；`recalculate` 汇总口径、`failureMessage` 保持条件、`clearRuntimeState` 保留判据逐条对照未变。

## ⚠️ 最大证据缺口

**"业务语义没动"没有机器证明**：改写后的 `.ets` 只证明"编译合规"，**没有重跑 golden/fidelity**（产品树 `.ets` 不是 case 的 TS 转写产物，替身与 harness 都在 TS 侧）。要机器化，得等 ArkTS 侧有可执行运行时或把替身移植过去。

## 适用范围

- 只覆盖**纯逻辑 store**；带 UI/Ability/媒体能力的 `.ets` 会引入 `arkts-no-any-unknown`、`arkts-no-func-apply`、组件状态装饰器等新族，本 playbook 不覆盖。
- 未跑 `build-hap` / 装机 / 真机行为，只到 `reachability-probe` 的编译门禁。

## 原始 playbook（全文）

# ArkTS 改写清单（playbook）

来源：cache-download-state-store 产品接入试点 —— 同一份 .ets 在 reachability-probe 下 **27 个 ArkTS ERROR**，
改写后 **0 个**。本清单可直接复用于后续所有「TS/.ets → ArkTS 合规」的改造。

## 0 最终数字（可复算）

| 指标 | 改写前 | 改写后 |
|---|---|---|
| `reachability-probe` arktsErrors | **27** | **0** |
| `hvigorExitCode` | 255 | **0** |
| `pass` | false | **true** |
| `totalEts` / `missing` | 648 / 0 | 648 / 0 |
| 规则分布 | untyped-obj-literals 13、no-spread 10、obj-literals-as-types 3、destruct-decls 1 | `{}` |
| **探针轮次** | — | **1 轮**（预算 3） |

产物：`.refs/b2/pilot/fix/cacheDownloadStateStore.ets`（274 行 / 8796 B / sha256 `d9b91b2a915656a4069300ba2b3a557ba91e389624c975144f9d949a3a469eaa`），
探针报告：`.refs/b2/pilot/reach-fix1.json`（`arktsErrors=0 pass=true hvigorExit=0`）。

## 1 改写流程（4 步，含探针纪律）

1. **复制到工作区改**：`.refs/<domain>/pilot/fix/xxx.ets`。产品树全程不动。
2. **一次改完四类**再验：不要改一处跑一次探针（每轮探针要跑一次完整 hvigor 构建，
   并发跑多个会打满编译资源）。
3. **探针**：`cp` 进 `harmony/entry/src/main/ets/legacy/…` → 跑
   `node cli/reachability-probe.ts --project <harmony> --include-oh-modules --json --report …`
   → **立刻 `rm -rf harmony/entry/src/main/ets/legacy`**（产品树必须随时可删干净）。
4. **读数字**：`reach-*.json` 的 `arktsErrors` / `rules`。0 即收口；否则按 `rules` 的规则名定向修，
   剩余预算内再来一轮（本 case 总共 3 轮预算，实际用 1 轮）。

> **不要用 `lint-arkts` 当验收**：孤儿文件（无 import）不会被 hvigor 编译，lint 恒定 0 ERROR。
> 实测同一文件 `lint-after.log` 里路径出现 0 次、`reach-after.log` 出现 27 次。
> 产品接入验收一律用 `reachability-probe`（循环表 10b 硬口径）。

## 2 四类规则：错误 → 正确 → 注意事项

### 类 1　`arkts-no-untyped-obj-literals`（本 case 13 条）

**错误示例**

```ts
// 返回类型是 type alias / 推断类型时，字面量拿不到「显式声明的 class/interface」上下文
export function emptyState(): State {
  return { isRunning: false, totalWaiting: 0, books: new Map<string, BookState>() };
}
```

**正确写法**

```ts
export interface State { isRunning: boolean; totalWaiting: number; books: Map<string, BookState>; }

export function emptyState(): State {
  const state: State = {
    isRunning: false,
    totalWaiting: 0,
    books: new Map<string, BookState>(),
  };
  return state;
}
```

**注意事项**

- 关键是**先声明带类型的局部变量**再返回；`return {…}` 直接返回常常拿不到上下文。
- `Map`/`Set` 的构造调用不算对象字面量，无需处理；只有 `{ k: v }` 形态受管。
- 不要为了消除错误改成 `new Object()`、`Record<string, Object>` 或 `any` —— 那会把类型保护丢掉，
  后续调用点会出更多错。
- 嵌套结构（interface 里再嵌 interface）逐层给字段类型即可，不需要 class。

### 类 2　`arkts-no-spread`（本 case 10 条）

**错误示例**

```ts
// 只能展开数组/数组派生类；普通对象展开一律不支持
this.current = recalculate({ ...this.current, books });
(current) => ({ ...current, waitingCount, runningIndices })
```

**正确写法**

```ts
export function copyState(src: State): State {
  const next: State = {
    isRunning: src.isRunning,
    totalWaiting: src.totalWaiting,
    books: src.books,
  };
  return next;
}

const next: State = copyState(this.current);
next.books = books;
this.current = recalculate(next);
```

**注意事项**

- **不能改写成 `Object.assign({}, src, patch)`**：ArkTS 里它返回 `Object`，再当 `State` 用会报类型错，
  等于把问题挪到下一处。必须**逐字段显式拷贝**。
- **不能顺手改成深拷贝**：展开是浅拷贝，`Map`/`Set` 字段要**赋引用**。改成 `new Map(src.books)` 会改变
  调用点共享同一份集合的语义（本 case 里 `recalculate` 就依赖 `books` 是同一实例做原地修改）。
- 拷贝函数建议 `export`（`copyState` / `copyBookState`），多个改写点复用，避免每处各写一份再漂移。
- 数组展开 `[...arr]` 是**合法**的，不用改。

### 类 3　`arkts-no-obj-literals-as-types`（本 case 3 条）

**错误示例**

```ts
export type ChapterProgress = { phase: ProgressPhase; completed: number; total: number };
export type State = { isRunning: boolean; books: Map<string, BookState>; };
```

**正确写法**

```ts
export interface ChapterProgress { phase: ProgressPhase; completed: number; total: number }
export interface State { isRunning: boolean; books: Map<string, BookState> }
```

**注意事项**

- 只改「对象类型别名」；**字符串字面量联合是合法的**（`export type Phase = "CONTENT" | "IMAGES"` 不用动），
  不要一看 `type` 就全改。
- 用 `interface` 不用 `class`：本类只有数据字段、没有方法，`interface` 不引入运行时构造与实例身份差异。
- 如果某个类型别名带泛型默认值或条件类型，先确认 ArkTS 是否支持该写法，不要机械替换。

### 类 4　`arkts-no-destruct-decls`（本 case 1 条）

**错误示例**

```ts
for (const [url, book] of this.current.books) {
  if (!keep) { this.current.books.delete(url); continue; }
  this.current.books.set(url, { ...book, waitingCount: 0 });
}
```

**正确写法**

```ts
// 先收集键，再分两趟处理（避免边遍历边删）
const toDelete: string[] = [];
const toReset: string[] = [];
this.current.books.forEach((book: BookState, url: string) => {
  if (keep) { toReset.push(url); } else { toDelete.push(url); }
});
toDelete.forEach((url: string) => { this.current.books.delete(url); });
toReset.forEach((url: string) => { /* 逐字段拷贝后 set */ });
```

**注意事项**

- **不能机械改成 `forEach` 里直接 delete**：边遍历边删 `Map` 的迭代语义脆弱，换个引擎就可能漏项。
  必须「先收集、后处理」。
- `forEach` 的回调参数顺序是 `(value, key)`，与 `for…of` 的 `[key, value]` **相反**，这里最容易写反。
- 数组解构 `const [a, b] = arr` 同样不支持，用下标取值。
- 迭代顺序若被外部依赖（如按插入序输出），收集阶段要保持原顺序，不要顺手 sort。

## 3 语义保真清单（改写时一行都不许动的部分）

| 位置 | 必须保持的语义 |
|---|---|
| `recalculate` | `totalFailure` = `failedIndices.size` 之和 **再加**「`failureMessage !== null` 的书各 +1」；`isRunning = totalWaiting > totalPaused || totalRunning > 0` |
| `updateBookQueue` | 只有三组队列**全空**时才保留既有 `failureMessage`；改写时把布尔表达式提成局部 `hasQueue` 保持一致 |
| `copyBookState` | 必须是**浅拷贝**：`runningIndices`/`pausedIndices`/`failedIndices`/`chapterProgress` 传引用 |
| `clearRuntimeState` | 保留判据（`paused>0 || failed>0 || failureMessage!==null`）；被保留的书归零 `waitingCount`/`runningIndices`/`successCount`/`chapterProgress`，`paused`/`failed` **不清** |
| `markSuccess` | 同时从 running/paused/failed 三集合删索引、删章节进度、`successCount+1`、`failureMessage=null` |

## 4 不能机械改的三类情况（本次实测踩到的）

1. **边遍历边增删集合**（类 4）：改成「先收集键、后分趟处理」。机械 forEach 化会引入未定义行为。
2. **对象展开是浅拷贝**（类 2）：不要用深拷贝「顺手优化」，`Map`/`Set` 字段必须保持引用共享。
3. **字面量里带方法/计算属性**：这种情况不能换成 `interface` 一笔带过，要改成 class + 工厂函数；
   但 class 会引入 `new` 与实例身份差异，若下游有 `===` 比较要先确认语义。本 case 没有这种字面量。

## 5 复现命令

```bash
# 1) 把改写后的文件临时放进产品树
mkdir -p harmony/entry/src/main/ets/legacy/cache
cp .refs/b2/pilot/fix/cacheDownloadStateStore.ets \
   harmony/entry/src/main/ets/legacy/cache/cacheDownloadStateStore.ets

# 2) 探针（必须用 reach，不能用 lint）
cd tools/arkts-port
node cli/reachability-probe.ts --project ../../harmony \
  --sdk ../../.ohos-sdk/linux --hvigor ../../.ohos-tools/node_modules \
  --include-oh-modules --json --report ../../.refs/b2/pilot/reach-fix1.json

# 3) 立刻清理产品树（不留孤儿文件）
rm -rf ../../harmony/entry/src/main/ets/legacy
```

## 6 复用提示

- 本清单的四类覆盖了「TS 切片直接 adapt 成 .ets」最常见的语法面。
- `adapt-arkts` 只做结构适配（`import`/类型层漂移），**不做 ArkTS 语言合规**——它的「残留 0」
  不代表能编译，必须再过 reach。
- 改写后仍要跑一次 `diff-gate --before <ts> --after <ets>` 复核类型层漂移（本 case needsReview=0）。
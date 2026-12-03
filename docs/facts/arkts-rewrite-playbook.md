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

## 泛化验证（第二条结构不同的 .ets，2026-11-23）

对象：`translation-manager` 的 `store.ets`（DI 味重、13 个网关/依赖契约 type alias）。

| 轮次 | arktsErrors | rules 分桶 |
|---|---|---|
| 第 1 轮（原样） | **28** | obj-literals-as-types:14, untyped-obj-literals:7, no-spread:5 |
| 第 2 轮（按本 playbook 改完） | **2** | `{}`（空） |

**结论一：四类改法可迁移**。26/28 条被同一批变换清掉；错误族构成随结构漂移（类 3 从 3 到 14，类 4 从 1 到 0），说明四类是按形状划分而非按文件，因此能跨文件复用。

**结论二：存在第五类，现有四类处理不了** —— 判别联合的负向窄化（属性 `message` 在 `ExecResult` 上不存在，×2）。这不是写法问题，是类型系统少一个能力，机械改写消不掉。候选修法按成本排序：

| 候选 | 做法 | 成本 | 状态 |
|---|---|---|---|
| **B（推荐）** | 显式类型谓词（`isFail(r): r is ExecFail`） | 无契约变更，1 轮探针可验 | **未实测** |
| A | 扁平化契约（所有字段挂一个 interface） | 需 Lead 裁决，改动大 | 未实测 |
| C | 拆返回值（成功/失败两套） | 扩散面最大 | 未实测 |


## 类 5 修法 B 实测（2026-11-23，代理被暂停前回报）

- 结果：**2 → 1**。两条 `rule="?"`（判别联合负向窄化）**全部消失**，但冒出一条新规则错误 **`arkts-no-is`**。
- 解读：ArkTS 不支持类型谓词 `is` 这种写法，所以修法 B（`function isFail(r): r is ExecFail`）**只是把问题换了个形态**，并未解决。
- 待试的替代方向（未实测）：① 用判别字段（`kind: "ok" | "fail"`）+ `switch` 收窄；② 失败分支改成独立返回类型（拆分返回值，即候选 C）；③ 用 `in` 运算符判字段存在性而非 `is`。
- 结论：类 5 **仍未解决**；playbook 里类 5 的正确写法保持"待验证"。

## 类 6：`@Builder` 按值传参不参与状态跟踪（2026-11-28 实测）

**现象**：`@Builder summaryCell(label: string, value: string)` 走**按值传参**，首帧 `book=null` 时算出的 `—` 被钉住——后续状态更新**不重渲染该 builder**；同一份 dump 里 header 的内联文本却已是新值。

**证据**：`BookInfoScreen.ets` 旧代码 `detailSummary()`（已删）与 `summaryCell()`（定义仍在 `entry/src/main/ets/ui/book/info/BookInfoScreen.ets:581`，但已无调用点）；对照 dump `.tmp-work/import/d-det-txt.json`（早期，标题区是 `bach`/`b` 这类片段）与 `.tmp-work/import/d-restored-detail.json`（`全民魔女1994` 已出现在 header，而「分组」仍显示 `—`，同 dump 另有 `无分组`）。判据是「同一 dump 内 header 新值 + 汇总格旧值」并存，不是刷新时序问题。

**规则**：汇总格/单元格这类「每次 render 都该重算」的内容**内联进 `build()`**（直接读状态表达式，天然跟随刷新）；或传 `@State`/`@Prop` 的**对象**，不要传 `string`/`number` 值。`@Builder` 只用于**静态结构**（标题栏骨架、固定分隔、图标行），不承载会变的业务值。

**交叉引用**：`docs/arkts-three-layer-spec.md` §1 2.3 视图「必须显式声明刷新依赖」硬规则已加一行指向本条。两者分工：spec 讲「渲染函数必须读一次被观察状态」；本条讲「传值是拷贝、拷贝不算读」——读不到依赖就不重渲染。
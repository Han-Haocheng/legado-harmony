# case: cast-syntax（多角色标记语法 Store —— 产品侧用例）

**证据边界（重要）**：本用例直接吃**产品 .ets**（`entry/src/main/ets/feature/reader/core/cast/CastMarkers.ets` +
`CastSyntaxStore.ets`），run.mjs 只做三件事：改 import 后缀、把 `@kit.ArkData`/`@kit.AbilityKit`/`AppLog` 换成
内存替身、把 ArkTS `enum` 换成等价 const 对象（node type stripping 不支持 enum）。**不改被测逻辑**。
它证明的是 ETS 语义等价（PIPELINE 硬性规则 8），不是 ArkTS 运行时等价。

上游：`app/src/main/java/io/legado/app/help/readaloud/cast/CastSyntaxStore.kt`（105 行）
+ `feature/reader/core/cast/CastSyntax.kt`（108 行，由 CastMarkers.ets 1:1 落地并复用）。

## 覆盖

| 组 | 断言 |
|---|---|
| a 空库读 | 4 个默认值 `<<` `>>` `（` `）`、holder 同一实例、只开 1 个 prefs 文件、盘上空 |
| b 合法写入 | `save(NONE)` → current/config/盘上/holder 四处读回 `[[ \]\] {{ }}` |
| c 三类非法 | 空（含全空白）→ EMPTY；超 4 字符 → TOO_LONG；池分隔撞包裹符号 / 四值重复 → DUPLICATED；**四类拒绝后盘上快照与内存 cache 都不变** |
| d preview | `<<张三（男青年）>>`；`【张三(男青年)】` |
| r reset | `reset()`（= 上游 ViewModel 的 Reset：`save(Config())`）回到 4 个默认值 |

期望值在 `replay.ts` 里写成**上游字面量**，不 import 产品常量 —— 默认值或校验被改坏时用例才会红。

## 复现

```bash
cd /mnt/d/Project/legado-harmony/.dsh-ops/worktrees/m1int
node cases/cast-syntax/run.mjs --json               # 实测 pass=true total=23 failed=0
node cases/cast-syntax/run.mjs --json --selftest    # 基线通过 + 3 个变异全红（变异验证）
node cases/cast-syntax/run.mjs --json --mutate defaults   # 单个变异
```

## 变异验证（实测）

| 变异 | 改动（只改 out/ 副本） | 结果 |
|---|---|---|
| `defaults` | `DEFAULT_MARK_START` `"<<`` → `"[[`` | 红 3 项（a 组默认值） |
| `maxchars` | `MAX_SYMBOL_CHARS` `4` → `1` | 红 9 项（b 组合法写入被误判超长） |
| `writeguard` | `save` 的校验短路改成恒不返回 | 红 7 项（c 组「拒绝后不改盘」被击穿） |

## 与 `cases/cast-syntax-store` 的关系

`cast-syntax-store` 是 apk2hap 切片期的 **golden** 证据（Kotlin harness 9 场景 + 转写副本 replay）。
本用例是**产品侧**回归：直接跑产品 `.ets`，不依赖转写副本，也不进每次全量门禁（无 refs 依赖，秒级）。
两者不互相替代：golden 证明「转写对得上上游」，本用例证明「产品文件没被后续改动改坏」。

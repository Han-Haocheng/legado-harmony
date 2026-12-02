# case: debug-session-event-kind

对象：`entry/src/main/ets/model/Debug.ets` 的纯函数部分（上游 `model/Debug.kt` L403-406 + `Debug.log` 的 state 映射）。

## 形态

runner 式 case（同 `cases/js-ts` 的 runner 思路，但不拉 apk2hap / 不生成 golden）：

- `debug-pure.ts`：从 `Debug.ets` **逐字复制**的 `DebugEventKind`（7 值 + 两个判定）与 `kindOf`（6 档），逻辑未改；
- `run.mjs`：期望表写死，跑 20 条判定并输出 `items / passed / missing / pass`。

## 判据

```bash
node cases/debug-session-event-kind/run.mjs
# items=20 passed=20 missing=0 pass=true
```

- 覆盖：7 个枚举值 × `isSourcePayload`/`isTerminal` = 14 条；`kindOf` 的 -1/10/20/30/40/1000 = 6 条。
- **不覆盖**：`Session.emit` 的终止清会话、`replaceSession`/`cancel`、三个 `startDebug` 的事件顺序 —— 这些依赖运行时（真连书源/数据库），无 golden，判据是点检表（见交付报告）。
- 不是 apk2hap golden：本 case 证明「纯判定与上游一致」，不证明会话状态机等价。

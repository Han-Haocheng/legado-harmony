# replace-rules 翻译门禁 fixture

> 上游：`app/src/main/java/io/legado/app/data/entities/ReplaceRule.kt`（119 行）
> 替换阶段：`app/src/main/java/io/legado/app/help/book/ContentProcessor.kt`（order 排序 / scope / isRegex / 异常兜底）
> 采用版：`harmony/entry/src/main/ets/model/ReplaceRule.ets`、`harmony/entry/src/main/ets/service/ReplaceRuleEngine.ets`
> 原始证据：`.refs/replace-exp/`（未入库；根 `.gitignore` 的 `.*/` 规则排除）

## 1. 门禁口径

`src/Main.kt` 用 15 个场景驱动 `applyRules`，覆盖：按 `order` 升序应用、`isEnabled=false`、空 pattern、
`scopeTitle`/`scopeContent`、`isRegex` vs 字面量、替换串 `$1` / `\$` 语义、非法正则兜底、Java/Kotlin
`Regex.replace` 的全局替换语义。golden 记录每个场景的最终字符串（`result` 字段），不是 pages 结构。

## 2. 保真度（实测）

| 项 | 数值 |
|---|---|
| golden | 15 场景，952 B，sha256 `f2bfed722da5495b51462698b5e5c99ff936c69b4b19b86cdb08c3fa51615d9f` |
| TS 重放 | `node replay.ts` -> `actual.json`；`node compare.ts` -> `fidelity: 100`（15/15） |
| pages 形态 | `golden-pages.json`（1,175 B）与 golden 同内容，供 `verify-fidelity` 使用 |
| 采用版 sha256 | `ReplaceRule.ets` `5e5b15bb…f59050`；`ReplaceRuleEngine.ets` `8938001e…92b23a` |
| 原始 case 等级 | 审计 §7.1 定为 **B**：页级 100%，但采用版与门禁产物有已知行为差异（见下） |

### 2.1 与采用版的已知差异（审计 §8.2，必须保留）

- 采用版 `model/ReplaceRule.ets` 的 `isValid()` 改成了 `compileRuleRegex(this.pattern) !== null`；
  case 的 `ets/ReplaceRule.ets` 仍是 `try { new RegExp(pattern) }`。
- 采用版把 `compileRuleRegex` 拆到了 `service/RegexCompat.ets`，`ReplaceRuleEngine.ets` 改为 import。
- 本 golden **不覆盖** `isValid()`，也没有 `(?i)` 内联标志规则的有效性场景。因此这里只证明
  `applyReplaceRules` 的替换语义保真；在补 1 条 `(?i)` 有效性 golden 前，不应引用「ReplaceRule 100% 保真」。

## 3. 目录内容

```
golden.json          # 基准：[{scenario, result}]
golden-pages.json    # 同一数据的 pages 形态：[{scenario, pages:[{text}]}]
replay.ts            # 重放：内联 15 个场景输入，用 ts/ 实现重算
compare.ts           # 逐场景比较 result（golden vs actual），非 100% 时 exit 1
to-pages.mjs         # actual.json -> actual-pages.json，给 verify-fidelity 用
ts/                  # TS 实现（ReplaceRule / ReplaceRuleEngine，含 compileRuleRegex）
src/                 # Kotlin harness：Main.kt（15 场景）+ ReplaceRule.kt（上游纯逻辑切片）
```

`src/` 只用于用 arkts-port 重新生成 golden；日常复跑只需要 `ts/`。

## 4. 复跑

依赖：Node >= 22.18（`.ts` 直接运行，本仓库实测 Node 26.13）；`verify-fidelity` 来自仓库外的
`tools/arkts-port`（下称 `$ARKTS_PORT`）。

```bash
cd harmony/testdata/replace-rules
export ARKTS_PORT="$(git rev-parse --show-toplevel)/tools/arkts-port"

node replay.ts                                  # -> actual.json
node compare.ts golden.json actual.json         # 100 / 15-15 / exit 0

node to-pages.mjs actual.json actual-pages.json
node "$ARKTS_PORT/cli/verify-fidelity.ts" --golden golden-pages.json --actual actual-pages.json
# 保真度: 100%  (15/15) / 门禁: PASS
```

重新生成 golden（可选，需 JDK 21 + kotlinc + arkts-port）：

```bash
export CASE=/mnt/d/Project/legado-with-MD3/harmony/testdata/replace-rules
cd "$ARKTS_PORT"
node cli/gen-golden.ts --lang jvm --src "$CASE/src" --main "$CASE/src/Main.kt" \
  --out "$CASE" --logs /tmp/legado-testdata-logs --json
```

## 5. 边界与注意事项

- TS 侧用逐行复刻的 Java `Matcher.appendReplacement` 语义，**不要**换成 `String.prototype.replace`：
  JS 只有带 `g` 才全局，且 `$&` / `$\`` / `$'` 的语义与 Java 不同。
- 生成器输出与 `.refs/replace-exp/golden.json` 的 15 条结果一致；golden 文件末尾带换行，`actual.json` 不带，
  所以 sha256 不同，但 `compare.ts` 按 JSON 值比较。
- 未覆盖：`ReplaceRule.regex` 的 lazy 缓存、`getValidTimeoutMillisecond()`、Room/Parcelable 字段。

## 6. 原始证据

`.refs/replace-exp/{golden.json,golden-pages.json,src/,ts/,ets/,ets-parity/,replay.ts,compare.ts}`。
未复制的中间产物：`out/`（kotlinc class）、`probe/`（探针源码，非门禁）。

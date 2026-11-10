# htmlformatter 翻译门禁 fixture

> 上游：`app/src/main/java/io/legado/app/utils/HtmlFormatter.kt`（245 行）
>       `app/src/main/java/io/legado/app/domain/model/TextProjection.kt`（178 行）
>       `app/src/main/java/io/legado/app/utils/TextProjectionExtensions.kt`（80 行）
> 采用版：`harmony/entry/src/main/ets/service/epub/{HtmlFormatter,HtmlEntities,HtmlFormatterDependencies,TextProjection,TextProjectionExtensions}.ets`
> 原始证据：`.refs/htmlformatter-case/`（未入库；根 `.gitignore` 的 `.*/` 规则排除）

## 1. 门禁口径

**只使用 batch1 的 106 场景**（`out-batch1/`）：每页同时输出 `text` 和 `projection`（ASCII 快照），
两个字段都要 100%。原始的 15 场景 fmt 门禁是 `NO_ITEMS` 空转（审计 §8.5：golden 是扁平结构、actual 是
`pages[]`，逐项比对没跑），本目录刻意不把它当基准。

## 2. 保真度（实测）

| 项 | 数值 |
|---|---|
| golden | 106 场景 / 106 页 / 164,991 B，sha256 `8e28c581f7fd056645f9d49d36c182c1dd8a38ae38f3f51c05638b3e15ac6428` |
| TS 重放 | `text` + `projection` 各 100%（106/106） |
| ETS 副本重放 | `text` + `projection` 各 100%（106/106） |
| 字节一致 | `actual-batch1.json` 与 `actual-batch1-ets.json` 同 sha256 `217c7477…043e` |
| 采用版 sha256 | `HtmlFormatter.ets` `8eb6c09a…44d6c`；`HtmlEntities.ets` `657b3fc3…32e5`；`HtmlFormatterDependencies.ets` `3499e73f…b6ec`；`TextProjection.ets` `8a3603c8…ab51`；`TextProjectionExtensions.ets` `e67c0f64…32d3` |
| 原始 case 等级 | batch1 **A**；fmt 15 场景 **C**（NO_ITEMS） |

## 3. 目录内容

```
golden.json        # 106 场景基准（来自 .refs/htmlformatter-case/out-batch1/golden.json）
replay.ts          # TS 重放 -> actual-batch1.json
replay-ets.ts      # ETS 副本重放 -> actual-batch1-ets.json
ts/                # TS 实现（HtmlFormatter / HtmlEntities / HtmlFormatterDependencies / TextProjection / TextProjectionExtensions）
ets-parity/        # 采用版 .ets 的 .ts 副本（仅 import 后缀不同）
src/               # .refs 的 src-batch1 原样复制（MainBatch1.kt + 上游程序化抽取切片）
tools/             # 实体表导出（gen-html-entities.mjs）+ 导出快照 html-entities.json
```

## 4. 复跑

```bash
cd harmony/testdata/htmlformatter
export ARKTS_PORT="$(git rev-parse --show-toplevel)/tools/arkts-port"

node replay.ts                                  # -> actual-batch1.json
for f in text projection; do
  node "$ARKTS_PORT/cli/verify-fidelity.ts" --golden golden.json --actual actual-batch1.json --field "$f"
done
# 两个字段都应输出 保真度: 100% (106/106) / 门禁: PASS

node replay-ets.ts                              # -> actual-batch1-ets.json
for f in text projection; do
  node "$ARKTS_PORT/cli/verify-fidelity.ts" --golden golden.json --actual actual-batch1-ets.json --field "$f"
done
```

重新生成 golden（可选，需 JDK 21 + kotlinc + commons-text 1.15.0 jar）：

```bash
export REPO=/mnt/d/Project/legado-with-MD3
export CASE=$REPO/.refs/htmlformatter-case
cd "$CASE"
bash tools/gen-golden-batch1.sh     # 编译 -> 跑两次 -> 逐字节比较 -> 写 out-batch1/golden.json
```

注意：**不能**直接用 `cli/gen-golden.ts --lang jvm`，它不接收 `-cp`，而 `unescapeHtml4Mapped` 需要
commons-text。该脚本依赖 `.refs/htmlformatter-case` 的原始布局与 `tools/commons-classpath.sh`，
所以没有复制进本目录；本目录只保留可复跑的 golden + 重放。

实体表重新导出：`node tools/gen-html-entities.mjs`，它读取 `tools/html-entities.json`（内含导出时
commons-text jar 的路径与实体表快照）并重写 `ts/HtmlEntities.ts`；没有该 jar 时会失败。

## 5. 边界与注意事项

- batch1 只覆盖 jsoup-free 的 formatter / projection 链；上游的 jsoup 入口（`formatDisplayText`、
  `textForWordCount`、`formatIntroText`、`formatSummaryText`、`formatReadableText`、
  `countReadableTextLength`）不在本批。
- `src/` 由 `tools/prepare-src-batch1.py` 从上游程序化抽取，最小可编译集；改动上游后需要重跑抽取脚本。
- 15 场景 `out-golden/`、`out-flagtest/` 未复制：它们是 NO_ITEMS / 旗标实验，不是有效门禁。
- `HtmlEntities.ets`（277 行）是导出后的实体表，不是手抄；采用版 sha256 与 case 相同。

## 6. 原始证据

`.refs/htmlformatter-case/{out-batch1/,replay-batch1.ts,replay-batch1-ets.ts,src-batch1/,ts/,ets/,ets-parity/,tools/,README-batch1.md}`。
未复制的中间产物：`closure-report.json`（171 KB）、`logs/`、`out-golden/`、`out-flagtest/`。

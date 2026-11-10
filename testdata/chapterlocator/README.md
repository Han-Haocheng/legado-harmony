# chapterlocator 翻译门禁 fixture

> 上游：`app/src/main/java/io/legado/app/help/book/BookHelp.kt`（1,147 行中的 1,011-1,145 行：`getDurChapter` /
>       `getChapterNum` 等章节定位方法）+ `utils/StringUtils.kt`、`constant/AppPattern.kt` 切片
> 采用版：`harmony/entry/src/main/ets/service/ChapterLocator.ets`
> 原始证据：`.refs/bookhelp-case/batch1/`（未入库；根 `.gitignore` 的 `.*/` 规则排除）

## 1. 门禁口径

220 个场景 / 1,053 页，覆盖：三级标题匹配、序号兜底、章节数比例换算、正负 10 章窗口 Jaccard、
书名/作者清洗、中文数字解析、Int 算术与严格整数解析。输出为每场景多页 `text`。

## 2. 保真度（实测）

| 项 | 数值 |
|---|---|
| golden | 220 场景 / 1,053 页 / 48,109 B，sha256 `83b4cd535ac9331197a9255782a8d71f4f9012a24122e2a83a023c49a75c72b7` |
| TS 重放 | 100%（1053/1053），场景全等 220/220 |
| ETS 副本重放 | 100%（1053/1053），`ets-parity/ChapterLocator.ts` |
| 采用版 sha256 | `service/ChapterLocator.ets` `a6627970…cfb92a` |
| 原始 case 等级 | 审计 §7.1 定为 **A**（`ChapterLocator` sha256 相同，可达性 88/0） |

## 3. 目录内容

```
golden.json                # 220 场景 / 1053 页基准
replay.ts                  # 重放；在模块目录下运行，golden/actual/impl 路径都相对 cwd
ts/                        # TS 实现：ChapterLocator / Cases（场景表）/ StringUtils / AppPattern / JaccardSimilarity
ets-parity/ChapterLocator.ts  # 采用版 .ets 的 .ts 副本（仅 import 后缀不同）
src/                       # Kotlin harness（Main.kt + Cases.kt）+ 上游切片（BookHelp / StringUtils / AppPattern）
data/gen-cases.mjs         # Cases.kt / Cases.ts 的场景生成器（改场景只改这里）
```

`ts/Cases.ts` 已随目录入库（约 45 KB），保证离线可复跑；`data/gen-cases.mjs` 用于重新生成两侧场景表。

## 4. 复跑

```bash
cd harmony/testdata/chapterlocator
export ARKTS_PORT="$(git rev-parse --show-toplevel)/tools/arkts-port"

node replay.ts                                  # -> actual.json
node "$ARKTS_PORT/cli/verify-fidelity.ts" --golden golden.json --actual actual.json
# 保真度: 100%  (1053/1053) / 场景全等: 220/220 / 门禁: PASS

node replay.ts golden.json actual-ets.json ets-parity/ChapterLocator.ts
node "$ARKTS_PORT/cli/verify-fidelity.ts" --golden golden.json --actual actual-ets.json
```

重新生成 golden（可选，需 JDK 21 + kotlinc + arkts-port）：

```bash
export CASE=/mnt/d/Project/legado-with-MD3/harmony/testdata/chapterlocator
cd "$CASE" && node data/gen-cases.mjs           # 重新生成 src/Cases.kt 与 ts/Cases.ts
cd "$ARKTS_PORT"
node cli/gen-golden.ts --lang jvm --src "$CASE/src" --main "$CASE/src/Main.kt" \
  --out "$CASE" --logs /tmp/legado-testdata-logs --json
```

## 5. 边界与注意事项

- 上游有 4 个「不能凭直觉写」的点（case README §5）：commons-text 1.15.0 **没有**两位四舍五入；
  `regexOther` 的五位转义在 Java 里退化（必须照抄，不能“修好”）；Java 的 `\s` / `.` / `$` 与 JS 不等价；
  Int 算术与严格整数解析。
- 上游 `getDurChapter` 永远返回 `0..size-1`；采用版 `ChapterLocator` 与之一致，并额外暴露 `matched` 标记，
  不改变返回值。
- Jaccard A/B（真 commons-text 1.15.0 jar）不随本目录入库；需要时用 `.refs/bookhelp-case/batch1/ab/`。

## 6. 原始证据

`.refs/bookhelp-case/batch1/{golden.json,ts/,ets/,ets-parity/,src/,data/,ab/,README.md}`。
未复制的中间产物：`classes/`、`ets-codemod/`、`scratch/`、`probe-arkts.json`。

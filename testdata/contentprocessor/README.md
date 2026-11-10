# contentprocessor 翻译门禁 fixture

> 上游：`app/src/main/java/io/legado/app/help/book/ContentProcessor.kt`（417 行）
>       `app/src/main/java/io/legado/app/help/book/MixedContentSegments.kt`（113 行，纯文本子集）
>       `Book` / `BookChapter` / `ReplaceRule` 的字段切片
> 采用版：`harmony/entry/src/main/ets/service/{ContentProcessor,MixedContentSegments}.ets`
> 原始证据：`.refs/contentprocessor-case/`（未入库；根 `.gitignore` 的 `.*/` 规则排除）

## 1. 门禁口径

27 个场景，覆盖替换 / 简繁转换 / 段落重排 / 同标题去重 / 日志与错误路径。golden 每页有 **4 个字段**：
`text` / `rules` / `sameTitleRemoved` / `logs`。`verify-fidelity` 默认只比 `text`，所以四个字段要各跑一遍，
否则同标题、规则记账、错误路径会漏检。

## 2. 保真度（实测）

| 项 | 数值 |
|---|---|
| golden | 27 场景 / 27 页 / 3,871 B，sha256 `102ae5409fc40bdca19bc5b2231b45b111ce58a8419455d97cf77a0ced468817` |
| TS 重放 | `text` / `rules` / `sameTitleRemoved` / `logs` 四字段各 100%（27/27） |
| 字节一致 | `actual.json` 与 golden sha256 相同（`102ae540…8817`） |
| ETS 副本重放 | 100%（27/27），`ets-parity/` |
| 采用版 sha256 | `ContentProcessor.ets` `c51aca8f…d54522`；`MixedContentSegments.ets` `ec5d826e…a329b` |
| 原始 case 等级 | 审计 §7.1 定为 **A**（4 字段各 100%，采用版 sha256 相同，可达性 79/0） |

## 3. 目录内容

```
golden.json            # 27 场景 × 4 字段基准
replay.ts              # 重放；第 4 个参数 implRoot 默认 ts，可传 ets-parity
ts/                    # TS 实现：service/{ContentProcessor,MixedContentSegments,ContentHelp,RegexCompat,ReplaceRuleEngine}.ts + model/ReplaceRule.ts
ets-parity/            # 采用版 .ets 的 .ts 副本（仅 import 后缀不同）
src/                   # Kotlin harness（Main.kt）+ 上游切片（ContentProcessor / MixedContentSegments / ContentHelp / 实体）
tools/                 # check-extraction.py（抽取自检）、make-parity.mjs（.ets -> .ts 副本）
```

## 4. 复跑

```bash
cd harmony/testdata/contentprocessor
export ARKTS_PORT="$(git rev-parse --show-toplevel)/tools/arkts-port"

node replay.ts                                  # -> actual.json
for f in text rules sameTitleRemoved logs; do
  node "$ARKTS_PORT/cli/verify-fidelity.ts" --golden golden.json --actual actual.json --field "$f"
done
# 每个字段都应输出 保真度: 100% (27/27) / 门禁: PASS

node replay.ts golden.json actual-ets.json ets-parity
node "$ARKTS_PORT/cli/verify-fidelity.ts" --golden golden.json --actual actual-ets.json
```

重新生成 golden（可选，需 JDK 21 + kotlinc + arkts-port）：

```bash
export CASE=/mnt/d/Project/legado-with-MD3/harmony/testdata/contentprocessor
python3 "$CASE/tools/check-extraction.py"   # 抽取自检：上游指纹 / 阶段顺序 / 平台符号清零
cd "$ARKTS_PORT"
node cli/gen-golden.ts --lang jvm --src "$CASE/src" --main "$CASE/src/Main.kt" \
  --out "$CASE" --logs /tmp/legado-testdata-logs --json
```

## 5. 边界与注意事项（来自 case README 的诚实清单）

- 6 类平台 boundary 被替换：`<usehtml>` 富文本段退化为恒等；`@js:` 替换显式抛错后逐条 catch（保留原文）；
  用户编辑 / 划线高亮未翻译（上游无编辑时才等价）；`removeSameTitleCache` 在鸿蒙侧永不跳过（无下载阶段）；
  `isAndroid8` 变成构造参数（默认 false）；`BookChapter.getDisplayTitle` 搬到管线里。
- 场景 s25b 把 `@js:` boundary 行为钉进 golden —— 它**不是上游行为**，是适配层行为。
- golden 不覆盖“简繁转换器 + usehtml 富文本”组合。

## 6. 原始证据

`.refs/contentprocessor-case/{golden.json,replay.ts,src/,ts/,ets/,ets-parity/,tools/,README.md}`。
未复制的中间产物：`classes/`、`ts-deliver/`、可达性探针日志。

# epub-blocknewline 翻译门禁 fixture

> 上游：`app/src/main/java/io/legado/app/model/localBook/EpubFile.kt`（433 行，第 179 行 `elements.outerHtml()`）
>       `app/src/main/java/io/legado/app/model/localBook/LocalBookSemanticHtml.kt`（442 行，`plainText`）
>       以及 jsoup 1.16.2 的序列化行为（`prettyPrint=true` 的换行/缩进规则）
> 采用版：`harmony/entry/src/main/ets/service/epub/{BlockNewline,JsoupEntities}.ets`
> 原始证据：`.refs/epub-blocknewline-case/`（未入库；根 `.gitignore` 的 `.*/` 规则排除）

## 1. 门禁口径

不建 DOM，用 token 扫描复现 jsoup 的块级换行 / 缩进。golden 每页两个字段：
`text` = `LocalBookSemanticHtml.plainText(pretty)` 的正文，`pretty` = `Jsoup.parse(xhtml).body().outerHtml()`。
门禁比 `text`（正文）；`pretty` 只作证据保留。

场景分三组：`corpus/synth`（32，手写 XHTML 覆盖块级元素/嵌套/实体/外来内容）、
`corpus/adv`（30，对抗样本）、`corpus/real`（185，10 本真实 EPUB 解包章节）。

## 2. 保真度（实测）

| 项 | 数值 |
|---|---|
| 全量门禁（原始） | **247/247**（32 synth + 30 adv + 185 real），正文逐字相等，`verify-fidelity` PASS |
| 本目录 golden | **62/62**（synth + adv），18,759 B，sha256 `f07d081b233abe8751759c30b2b9299b7c7de895879f81aeecda0058346f14fd` |
| TS 重放 | 62/62 identical，`node replay.ts` 自报 `identical=62, diff=0`；verify 100%（62/62） |
| ETS 副本重放 | 62/62，`ets-parity/` |
| 分层（全量 247） | textEq 247/247、prettyEq 214/247、lineCountEq 239/247（差异全部来自 jsoup 树修复） |
| 采用版 sha256 | `BlockNewline.ets` `5e360b51…f6e64`；`JsoupEntities.ets` `5d0454da…9e15` |
| 原始 case 等级 | 审计 §7.1 定为 **A（集成）**，可达性 79/0（含两条阴性对照） |

### 2.1 为什么入库的是 62 场景而不是 247

全量 golden 11.8 MB、`corpus/real` 11 MB（10 本 Gutenberg/仓库 EPUB 的解包结果），不适合入库。
本目录保留 **自包含** 的 synth + adv 62 场景，可直接复跑；被裁掉的 185 个真实书场景在
`golden-real-manifest.json` 里记录了每个场景 `text` / `pretty` 的字节数与 sha256（56 KB），
将来重新生成全量 golden 后可用它核对。

## 3. 目录内容

```
golden.json                 # 62 场景基准（synth + adv）
golden-real-manifest.json   # 被裁掉的 185 个真实书场景的 sha256/长度清单
replay.ts                   # 重放：读 golden + corpus，跑实现 + formatter + unescape，写 actual.json
ts/                         # TS 实现：BlockNewline.ts / JsoupEntities.ts / vendor/（已移植的 formatter 链）
ets-parity/                 # 采用版 .ets 的 .ts 副本（仅 import 后缀不同）
corpus/synth/, corpus/adv/  # 62 个 XHTML 语料（约 8 KB）
src/                        # Kotlin harness（Main.kt）+ 上游 HtmlFormatter/TextProjection 切片
tools/make-subset-golden.mjs# 从全量 golden 重新生成 golden.json + manifest（实测可复现）
```

## 4. 复跑

```bash
cd harmony/testdata/epub-blocknewline
export ARKTS_PORT="$(git rev-parse --show-toplevel)/tools/arkts-port"

node replay.ts                                  # -> actual.json（62 场景）
node "$ARKTS_PORT/cli/verify-fidelity.ts" --golden golden.json --actual actual.json
# 保真度: 100%  (62/62) / 门禁: PASS

node replay.ts golden.json actual-ets.json corpus ets-parity
node "$ARKTS_PORT/cli/verify-fidelity.ts" --golden golden.json --actual actual-ets.json
```

重新生成全量 golden（可选，需 JDK 21 + kotlinc + jsoup 1.16.2 / commons-text jar + arkts-port；
jar 与 PATH shim 在 `.refs/epub-blocknewline-case/tools/`，不随本目录入库）：

```bash
export REPO=/mnt/d/Project/legado-with-MD3
export CASE=$REPO/.refs/epub-blocknewline-case

cd "$CASE"
PATH=$PWD/tools/bin:$PATH node "$ARKTS_PORT/cli/gen-golden.ts" \
  --lang jvm --src "$CASE/src" --main "$CASE/src/Main.kt" \
  --out "$CASE/out/golden" --logs "$CASE/logs" --json --report "$CASE/out/golden/report.json"

# 然后裁出可入库子集（golden.json / golden-real-manifest.json）
node "$REPO/harmony/testdata/epub-blocknewline/tools/make-subset-golden.mjs" \
  "$CASE/out/golden/golden.json" "$REPO/harmony/testdata/epub-blocknewline"
```

## 5. 边界与注意事项

- 33/247 个场景的 `pretty` 串不逐字相等、8 个行数不同，但正文 100% 相等；差异全部来自 jsoup 的树修复
  （插 `<tbody>`、隐式闭合 p/li/td、foster parenting、frameset、外来内容大小写、CRLF 归一）。
- 未验证：真机运行时（只在 Node 跑 .ts 副本 + ArkTS 编译）；非 UTF-8 章节（harness 统一 `readText()`）；
  svg `viewBox` / `xlink:href` 被小写化（只影响 HTML 串，不影响正文）；`<template>` / `<select>` 非 option
  内容只各覆盖一例。
- 性能只在 Node 侧量过（110 KB xhtml -> 6.9 ms，Node 26，单线程），真机未测。

## 6. 原始证据

`.refs/epub-blocknewline-case/{out/golden/golden.json,actual.json,ets/,ts/,corpus/,src/,tools/,README.md}`。
未复制的中间产物：`logs/gen-golden.log`（23 MB）、`out/{actual-ets,negative}.json`（各 11-12 MB）、`corpus/real/`（11 MB）。

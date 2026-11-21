# harmony/testdata — 翻译门禁证据索引

> 背景：`harmony/docs/TRANSLATION-AUDIT.md` §8.1 指出，翻译门禁的 golden 与重放脚本原本只在 `.refs/`
> （被根 `.gitignore` 的 `.*/` 规则排除），生成器 `tools/arkts-port` 已随仓库提供；
> harmony 没有 `ohosTest`，新克隆无法复跑任何门禁。本目录把 10 个 case 的 golden + 重放脚本 +
> 必要实现/小语料裁剪入库，保证「golden -> 重放 -> verify-fidelity」这条链可在新克隆上执行。

边界：这是**离线 fixture**，不参与 hvigor 构建，也不是 `ohosTest`；CI 尚未接入。

## 1. 门禁总表

| 模块 | 上游（仓库内） | golden | 保真度（实测） | 采用版（harmony） |
|---|---|---|---|---|
| [`replace-rules/`](replace-rules/README.md) | `app/src/main/java/io/legado/app/data/entities/ReplaceRule.kt` + `ContentProcessor.kt` 替换阶段 | 15 场景，952 B | 页级 100%（15/15）；采用版有已知差异，审计等级 **B** | `model/ReplaceRule.ets`、`service/ReplaceRuleEngine.ets` |
| [`textfile/`](textfile/README.md) | `model/localBook/TextFile.kt`（519 行）+ `TxtTocRuleSelector.kt`（66 行） | 19 场景 / 142 页，24,892 B | 100%（142/142），采用版副本同字节 | `service/localBook/*.ets`（5 文件） |
| [`contenthelp/`](contenthelp/README.md) | `help/book/ContentHelp.kt`（664 行） | 15 场景 / 15 页，1,380 B | 100%（15/15）；差分 141,072 例 0 差异 | `service/ContentHelp.ets` |
| [`contentprocessor/`](contentprocessor/README.md) | `help/book/ContentProcessor.kt`（417 行）+ `MixedContentSegments.kt` | 27 场景 × 4 字段，3,871 B | 4 字段各 100%（27/27） | `service/ContentProcessor.ets`、`service/MixedContentSegments.ets` |
| [`chunker/`](chunker/README.md) | `domain/model/ContentChunker.kt`（200 行）+ `TranslationModels.kt` | 8 场景 / 8 页，1,805 B | 100%（8/8）；差分 319 + BMP 77,834 例 | `domain/ContentChunker.ets`、`domain/TranslationModels.ets`（**未接线**） |
| [`chapterlocator/`](chapterlocator/README.md) | `help/book/BookHelp.kt`（1,147 行，1,011-1,145）+ `StringUtils.kt` | 220 场景 / 1,053 页，48,109 B | 100%（1053/1053），采用版副本 100% | `service/ChapterLocator.ets` |
| [`htmlformatter/`](htmlformatter/README.md) | `utils/HtmlFormatter.kt`（245）+ `domain/model/TextProjection.kt`（178）+ `utils/TextProjectionExtensions.kt`（80） | 106 场景，164,991 B | `text` + `projection` 各 100%（106/106）；15 场景 fmt 门禁是 NO_ITEMS，已弃用 | `service/epub/{HtmlFormatter,HtmlEntities,HtmlFormatterDependencies,TextProjection,TextProjectionExtensions}.ets` |
| [`epub-blocknewline/`](epub-blocknewline/README.md) | `model/localBook/EpubFile.kt`（433）+ `LocalBookSemanticHtml.kt`（442）+ jsoup 1.16.2 序列化 | 62 场景（原全量 247），18,759 B | 本目录 62/62；原始全量 247/247，采用版副本 62/62 | `service/epub/{BlockNewline,JsoupEntities}.ets` |
| [`reader-pagination/`](reader-pagination/README.md) | `feature/reader/core/layout/ReaderPaginator.kt`（1,075 行） | 16 场景 / 62 页 | **100%（62/62 页，16/16 场景）**；镜像由生产 `.ets` 生成且有漂移检查 | `feature/reader/core/**`（22 文件） |
| [`rss/`](rss/README.md) | `model/rss/{Rss,RssParserByRule,RssParserDefault}.kt`（440）+ `data/entities/Rss*.kt`（约 440）+ `help/source/RssSourceExtensions.kt`（57） | 20 场景 / 342 页，152 KB | **100%（342/342，20/20）** | `model/rss/*.ets`（8）、`data/entities/Rss*.ets`（5）、`ui/rss/**` |

等级来源：`harmony/docs/TRANSLATION-AUDIT.md` §7.1。A = 有 golden、有保真数字、采用版与门禁产物可复核一致；
B = golden 存在但采用版有已知差异；C = 无有效 golden。

## 2. 复跑前置

- **Node >= 22.18**（直接运行 `.ts` 类型剥离；本目录在 Node 26.13 实测）。
- **`tools/arkts-port`**：`verify-fidelity` / `gen-golden` 在仓库内 `tools/arkts-port/`。
  重放只需要 `cli/verify-fidelity.ts`；重新生成 golden 才需要 JDK 21 + `kotlinc`（部分 case 还要 jsoup / commons-text jar）。
- 各模块的 `README.md` 给出该模块的准确命令；通用形式：

```bash
export ARKTS_PORT="$(git rev-parse --show-toplevel)/tools/arkts-port"
cd harmony/testdata/<module>
node replay.ts
node "$ARKTS_PORT/cli/verify-fidelity.ts" --golden golden.json --actual actual.json
```

- `actual*.json` 是重放产物，可随时再生成，已被 `harmony/testdata/.gitignore` 排除。

## 3. 目录约定

```
harmony/testdata/
├── README.md                 # 本索引
├── package.json              # {"type":"module"}，让 Node 按 ESM 解析 .ts/.mjs 重放脚本
├── .gitignore                # 只排除重放产物与生成的 TXT 语料
└── <module>/
    ├── README.md             # 模块说明 / 上游 / 保真度 / 复跑命令 / 边界
    ├── golden.json           # 基准数据（从 .refs 复制，未改动数值）
    ├── replay.ts             # 重放脚本（从 .refs 复制，仅改默认路径以适配本目录）
    ├── ts/                   # 门禁用的 TS 实现
    ├── ets-parity/           # 采用版 .ets 的 .ts 副本（仅 import 后缀不同），用于在 Node 复跑采用版
    ├── src/                  # Kotlin harness + 上游切片，仅在重新生成 golden 时使用
    └── data/ 或 corpus/      # 语料；大语料只放生成脚本（见下）
```

## 4. 体量与裁剪

| 模块 | fixture 大小 | 文件数 | 说明 |
|---|---:|---:|---|
| replace-rules | 29,089 B | 10 | — |
| textfile | 162,679 B | 24 | TXT 语料 1.1 MB 不入库，`data/gen-data.mjs` 可确定性重建 |
| contenthelp | 109,461 B | 8 | — |
| contentprocessor | 220,217 B | 24 | — |
| chunker | 54,001 B | 15 | 差分探针语料 655 KB 不入库，`probe/gen-corpus*.mjs` 可重建 |
| chapterlocator | 248,618 B | 18 | 场景表 `Cases.kt` / `Cases.ts` 已入库，保证离线重放 |
| htmlformatter | 374,859 B | 22 | golden 165 KB 是最大单文件 |
| epub-blocknewline | 318,626 B | 82 | 全量 golden 11.8 MB + 真实书语料 11 MB 不入库，改 62 场景 + 185 条 sha256 清单 |

总计 **≈ 1.45 MiB / 206 个文件**（实测 1,525,669 B，随 README 编辑略有浮动）；**没有单文件超过 1 MB**。所有超过 1 MB 的中间产物（EPUB 语料、
全量 golden、探针输出、kotlinc class、HAP）都留在 `.refs/`，没有复制。

## 5. `.gitignore` 与可入库性

```bash
git check-ignore -v harmony/testdata/README.md harmony/testdata/textfile/golden.json \
  harmony/testdata/epub-blocknewline/corpus/synth/s01_blocks.xhtml
# 无输出，exit 1 -> 没有被忽略

git check-ignore -v .refs/textfile-case/golden.json
# .gitignore:33:\.*/   .refs/textfile-case/golden.json   -> 仍按原设计被忽略
```

`harmony/testdata/.gitignore` 只排除两类可再生产物：`actual*.json`、`textfile/data/*.txt`，
不影响 golden/replay/README/源码入库。

## 6. 已知缺口（诚实清单）

- **生成器不在版本库**：`tools/arkts-port` 仍缺失，所以本目录能复跑门禁，但**不能**在不带该工具的
  机器上重新生成 golden。审计 §9 P0-5 的完整目标需要把 `gen-golden` / `verify-fidelity` 也入库。
- **CI 未接入**：没有 `ohosTest`，没有流水线任务执行这些 fixture；它们目前是人工复跑入口。
- **replace-rules 的采用版偏离**（审计 §8.2）：`isValid` 与 `compileRuleRegex` 不在 golden 覆盖内。
- **textfile 不验证编码探测**（审计 §8.4）：`detectCharset` 是 boundary 注入。
- **epub-blocknewline 的 185 个真实书场景**：语料 11 MB，未入库；`golden-real-manifest.json` 保留 sha256 供核对。
- **chunker 未接线**（审计 §8.3）：golden 保真，但运行时没有消费方。
- **htmlformatter 的 15 场景 fmt 门禁**（审计 §8.5）：`NO_ITEMS` 空转，本目录只收 106 场景。
- **可达性探针未复制**：`reachability-probe.ts` 需要 HarmonyOS SDK / hvigor 环境，不在本目录。

## 7. 证据来源

每个模块的 `README.md` 都记录了原始 case 路径（`.refs/<case>/`）、golden sha256、采用版文件 sha256、
以及未复制的大文件清单。审计报告的 §7（Golden 证据索引）与 §8（审计发现）是这些数字的上游来源。

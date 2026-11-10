# chunker 翻译门禁 fixture

> 上游：`app/src/main/java/io/legado/app/domain/model/ContentChunker.kt`（200 行，零 import）
>       `app/src/main/java/io/legado/app/domain/model/TranslationModels.kt`（66 行，`TextChunk`）
> 采用版：`harmony/entry/src/main/ets/domain/ContentChunker.ets`、`domain/TranslationModels.ets`
> 原始证据：`.refs/chunker-case/`（未入库；根 `.gitignore` 的 `.*/` 规则排除）

## 1. 门禁口径

8 个场景，覆盖 `ContentChunker` 的 render / merge 行为：长章节切块、句末/段末切分、
UTF-16 代理对（非 BMP 字符）、默认参数 3000、空输入边界。输出为单页 `text`（含 UTF-16 code unit 序列）。

## 2. 保真度（实测）

| 项 | 数值 |
|---|---|
| golden | 8 场景 / 8 页 / 1,805 B，sha256 `27ed01b16439225a0cef524f49a872dc12a555e4dca865a110d6edf0817b15ec` |
| TS 重放 | 100%（8/8），`actual.json` 与 golden sha256 相同 |
| ETS 副本重放 | 100%（8/8），`ets-parity/ContentChunker.ts` |
| 差分探针 | 随机+边界 319 例、全 BMP 码点 77,834 例，Kotlin 与 TS 逐字节相同 |
| 采用版 sha256 | `domain/ContentChunker.ets` `909fd87c…e7937b` |
| 原始 case 等级 | 审计 §7.1 定为 **A（保真）/ —（可达）** |

> 注意（审计 §8.3）：`ContentChunker.ets` + `TranslationModels.ets` 目前在 harmony 仓内**没有外部引用**（只有
> 互相引用），运行时收益为 0。这里保留 golden 是为了将来接线时不丢基线，不代表已接入正文链路。

## 3. 目录内容

```
golden.json              # 8 场景基准
replay.ts                # 重放；第 4 个参数可指定实现（默认 ts/ContentChunker.ts）
ts/                      # TS 实现（ContentChunker / TranslationModels）
ets-parity/              # 采用版 .ets 的 .ts 副本（仅 import 后缀不同）
src/Main.kt              # Kotlin harness
probe/                   # 差分探针：gen-corpus*.mjs 生成语料，DiffProbe/SplitProbe 为 Kotlin/TS 探针
```

## 4. 复跑

```bash
cd harmony/testdata/chunker
export ARKTS_PORT="$(git rev-parse --show-toplevel)/tools/arkts-port"

node replay.ts                                  # -> actual.json
node "$ARKTS_PORT/cli/verify-fidelity.ts" --golden golden.json --actual actual.json
# 保真度: 100%  (8/8) / 门禁: PASS

node replay.ts golden.json actual-ets.json ets-parity/ContentChunker.ts
node "$ARKTS_PORT/cli/verify-fidelity.ts" --golden golden.json --actual actual-ets.json
```

重新生成 golden（可选，需 JDK 21 + kotlinc + arkts-port）：

```bash
export CASE=/mnt/d/Project/legado-with-MD3/harmony/testdata/chunker
cd "$ARKTS_PORT"
node cli/gen-golden.ts --lang jvm --src "$CASE/src" --main "$CASE/src/Main.kt" \
  --out "$CASE" --logs /tmp/legado-testdata-logs --json
```

差分探针（可选，需 kotlinc/JDK 与 Node；会生成约 655 KB 的 `probe/corpus-bmp.txt`）：

```bash
cd harmony/testdata/chunker/probe
node gen-corpus.mjs
node gen-corpus-bmp.mjs
# 然后用 kotlinc/java 跑 DiffProbe.kt、用 node 跑 diff-probe.ts，比对两侧输出
```

## 5. 边界与注意事项

- 未做任何“优化”：分支顺序、默认参数 3000、只写不读的 `currentChunkParagraphCount` /
  `currentChunkSentences` 都原样保留（上游遗留）。
- 差分探针语料不入库：`probe/corpus-bmp.txt`（655 KB）与 `corpus.txt`（13 KB）可由 `gen-corpus*.mjs`
  确定性重建；`kt.out` / `ts.out`（各 45 KB）是可再生成的探针输出。

## 6. 原始证据

`.refs/chunker-case/{golden.json,replay.ts,src/,ts/,ets/,ets-parity/,probe/,README.md}`。

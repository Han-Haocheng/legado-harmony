# textfile 翻译门禁 fixture

> 上游：`app/src/main/java/io/legado/app/model/localBook/TextFile.kt`（519 行，含分章 / 内容读取 / 缓冲区换载）
>       `app/src/main/java/io/legado/app/model/localBook/TxtTocRuleSelector.kt`（66 行）
> 采用版：`harmony/entry/src/main/ets/service/localBook/{TextFile,Models,Utils,TxtTocRuleSelector,Charsets}.ets`
> 原始证据：`.refs/textfile-case/`（未入库；根 `.gitignore` 的 `.*/` 规则排除）

## 1. 门禁口径

19 个场景 / 142 页，覆盖：UTF-8 探测与快速路径、GBK 解码、UTF-8 BOM、CRLF、无章节、空文件、
超长行（> txtBufferSize）、大章节拆分（循环内 / 循环后）、分卷规则、非法规则、内容读取时缓冲区换载。
每页 `text` 不是纯正文，而是 `book|…` / `ch|…` / `ct|…` 的渲染行（正文 >200 字符时记 sha256 + 前 60 字符），
定义见 `replay.ts` 的 `bookPage` / `chapterPage` / `contentPage`，与 `src/Main.kt` 对齐。

## 2. 保真度（实测）

| 项 | 数值 |
|---|---|
| golden | 19 场景 / 142 页 / 24,892 B，sha256 `87c4f67229a472acfbf4be4745f5e80e4ad3b62f0c34c5b1c0689f740fe457f9` |
| TS 重放 | 100%（142/142），场景全等 19/19 |
| ETS 副本重放 | 100%（142/142），`ets-parity/TextFile.ts` |
| 字节一致 | `actual.json`、`actual-ets.json` 与 `golden.json` 的 sha256 完全相同 |
| 采用版 sha256 | `TextFile.ets` `171f6492…96a842`、`Models.ets` `ad7b0807…80cdb9`、`Utils.ets` `dc73f53e…bd4876`、`TxtTocRuleSelector.ets` `96106dd4…2c224d`、`Charsets.ets` `ee5aa622…ff287a` |

## 3. 目录内容

```
golden.json      # 19 场景 / 142 页基准
replay.ts        # 重放；第 4 个参数可指定实现（默认 ts/TextFile.ts）
ts/              # TS 实现（TextFile / Models / Utils / Charsets / TxtTocRuleSelector）
ets-parity/      # 采用版 .ets 的 .ts 副本（仅 import 后缀不同），用于 Node 复跑
src/             # Kotlin harness 与上游切片：Main.kt + TextFile.kt / TxtTocRuleSelector.kt / 实体 / Utils
data/gen-data.mjs# 生成 11 个 TXT 语料（约 1.1 MB，不入库）
```

## 4. 复跑

依赖：Node >= 22.18（实测 26.13）；`verify-fidelity` 来自 `tools/arkts-port`（仓库外）。
复跑前先生成语料（golden 是对着这批语料生成的）：

```bash
cd harmony/testdata/textfile
export ARKTS_PORT="$(git rev-parse --show-toplevel)/tools/arkts-port"

node data/gen-data.mjs                          # 生成 data/*.txt（gitignore 已排除）
node replay.ts                                  # -> actual.json
node "$ARKTS_PORT/cli/verify-fidelity.ts" --golden golden.json --actual actual.json
# 保真度: 100%  (142/142) / 门禁: PASS

node replay.ts golden.json actual-ets.json ets-parity/TextFile.ts
node "$ARKTS_PORT/cli/verify-fidelity.ts" --golden golden.json --actual actual-ets.json
```

重新生成 golden（可选，需 JDK 21 + kotlinc + arkts-port；先跑一次 `node data/gen-data.mjs`）：

```bash
export CASE=/mnt/d/Project/legado-with-MD3/harmony/testdata/textfile
cd "$CASE" && node data/gen-data.mjs
cd "$ARKTS_PORT"
node cli/gen-golden.ts --lang jvm --src "$CASE/src" --main "$CASE/src/Main.kt" \
  --out "$CASE" --logs /tmp/legado-testdata-logs --json
```

## 5. 边界与注意事项

- **golden 不验证编码探测**（审计 §8.4）：`EncodingDetect.getEncode`（上游 97 行）在 case 里是 boundary，
  `replay.ts` 直接把探测结果作为构造参数注入（`Ctx` 的 `detected`）。GB18030 / Big5 / 无 BOM UTF-16 中文 TXT
  仍是高风险输入。
- 手工抽取把平台依赖改成构造参数：`openStream`、`detectCharset`、`maxLengthWithNoToc`（默认 3000）、
  `txtBufferSize`；方法体逐行保留上游写法。
- `data/gen-data.mjs` 用 `TextDecoder('gbk')` 反推 GBK 编码表，生成结果确定性可复现（本目录实测重跑 golden
  仍逐字节一致）。

## 6. 原始证据

`.refs/textfile-case/{golden.json,replay.ts,src/,ts/,ets/,ets-parity/,data/,README.md}`。
未复制的中间产物：`classes/`（kotlinc class）、`platform/`（boundary 桩的临时副本）、探针日志。

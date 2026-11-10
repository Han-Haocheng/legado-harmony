# contenthelp 翻译门禁 fixture

> 上游：`app/src/main/java/io/legado/app/help/book/ContentHelp.kt`（664 行，段落重排 / 缩进 / 空行压缩）
> 采用版：`harmony/entry/src/main/ets/service/ContentHelp.ets`
> 原始证据：`.refs/contenthelp-case/`（未入库；根 `.gitignore` 的 `.*/` 规则排除）

## 1. 门禁口径

15 个场景，覆盖 `ContentHelp` 的段落重排：中文缩进（全角空格）、空行压缩、段落合并、
标题识别、`<img>` 保留、`\s` 与 Java 字符类语义。场景输入在 `replay.ts` 内联，输出为单页 `text`。

## 2. 保真度（实测）

| 项 | 数值 |
|---|---|
| golden | 15 场景 / 15 页 / 1,380 B，sha256 `517165b35c0febf605dd5fdab410a05202bb7f9ee7b3b30dac36be2026841a96` |
| TS 重放 | 100%（15/15），`actual.json` 与 golden sha256 相同 |
| ETS 副本重放 | 100%（15/15），`ets-parity/ContentHelp.ts` |
| 差分探针 | 141,072 例随机/边界输入，Kotlin 与 TS 输出 0 差异（探针脚本不随本目录入库） |
| 采用版 sha256 | `service/ContentHelp.ets` `fd32c841…8d2d7e` |
| 原始 case 等级 | 审计 §7.1 定为 **A**（有 golden、有保真数字、采用版 sha256 相同） |

## 3. 目录内容

```
golden.json        # 15 场景基准
replay.ts          # 重放；第 4 个参数可指定实现（默认 ts/ContentHelp.ts）
ts/ContentHelp.ts  # TS 实现
ets-parity/        # 采用版 .ets 的 .ts 副本（仅 import 后缀不同），用于 Node 复跑
src/               # Kotlin harness（Main.kt）+ 上游抽取切片（io/legado/.../ContentHelp.kt）
tools/extract.py   # 从上游闭包重新抽取 ContentHelp.kt 的脚本（幂等，带断言）
```

## 4. 复跑

```bash
cd harmony/testdata/contenthelp
export ARKTS_PORT="$(git rev-parse --show-toplevel)/tools/arkts-port"

node replay.ts                                  # -> actual.json
node "$ARKTS_PORT/cli/verify-fidelity.ts" --golden golden.json --actual actual.json
# 保真度: 100%  (15/15) / 门禁: PASS

node replay.ts golden.json actual-ets.json ets-parity/ContentHelp.ts
node "$ARKTS_PORT/cli/verify-fidelity.ts" --golden golden.json --actual actual-ets.json
```

重新生成 golden（可选，需 JDK 21 + kotlinc + arkts-port）：

```bash
export CASE=/mnt/d/Project/legado-with-MD3/harmony/testdata/contenthelp
python3 "$CASE/tools/extract.py"   # 可选：从上游闭包重新抽取 ContentHelp.kt
cd "$ARKTS_PORT"
node cli/gen-golden.ts --lang jvm --src "$CASE/src" --main "$CASE/src/Main.kt" \
  --out "$CASE" --logs /tmp/legado-testdata-logs --json
```

## 5. 边界与注意事项

- 抽取版从 665 行裁到 633 行左右：删掉 30 行 projection 相关逻辑（`TextProjection` 参数化），
  并去掉了平台 boundary。重放输入与抽取后语义一致。
- `\s` 语义已按 Java 字符类展开（原版直接译成 JS `\s` 会多吃/少吃全角空格），见 case README §`\s` 语义对齐。
- 141,072 例差分探针不在本目录：它在 `.refs/contenthelp-case/scratch/`，需要 Kotlin/JS 两侧同时跑，
  且会生成大中间文件。

## 6. 原始证据

`.refs/contenthelp-case/{golden.json,replay.ts,src/,ts/,ets/,ets-parity/,scratch/,README.md}`。

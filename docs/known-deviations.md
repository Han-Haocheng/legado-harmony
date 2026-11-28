# 已知偏差登记（known-deviations）

树 sha：`harmony/ohos7 @ 5ff6b70f5`｜日期：2026-11-28｜状态：**逐条带命令或文件，可复算**｜依据：`docs/arkts-three-layer-spec.md` §5（"偏差登记"）、`harmony/AGENTS.md` §2

## 这份文件是什么

`arkts-three-layer-spec.md` §5 要求把移植过程中的两类偏差（**照抄上游 bug** / **故意不照抄**）登记成一份全局文件；此前一直缺（§5 原文写"该文件尚未建立：登记第一条真实偏差时创建"）。本文件即该落点，按模块分节。

登记口径：

- **类别只有三档**：`照抄上游 bug` / `故意不照抄` / `派单口径差异`；环境差异（drvfs、工具链）不是语义偏差，单列在「环境与工具链」节并明确标注。
- **每条都要能追到命令或文件**：写成"据说""印象里"的不进本表。
- **登记不等于放行**：照抄上游 bug 的条目必须在 golden 里钉住该行为（否则等价性无从证明）；故意不照抄的条目必须写清"改什么、理由、是否已进产品"。
- 本表只登记**已发生且可取证**的条目；未验证的一律标「待验证」。

三列骨架（以下各节同一形状）：**偏差 | 类别 | 证据与理由**。

---

## modules/book（`:modules:book`）

| 偏差 | 类别 | 证据与理由 |
|---|---|---|
| 派单文本曾把包名写成 `io.legado.app.lib`；实际是 `me.ag2s` | 派单口径差异 | 实测路径与包名：`cases/epub-string-util/README.md:31` 记 `modules/book/src/main/java/me/ag2s/epublib/util/StringUtil.java`（`me.ag2s.epublib.util`）；`cases/umd-reader/README.md:29-30` 记入口 `modules/book/src/main/java/me/ag2s/umdlib/umd/UmdReader.java` 并注明「`:modules:book` 的 namespace 是 `me.ag2s`，与根 `AGENTS.md` 记载一致」。反证：全树检索 `io.legado.app.lib` **0 命中**（本会话对 `harmony/` 全量 `grep`），即该误写只存在于派单文本、仓内无留痕；两个切片各自按实路径取证（`case.json` 的 `upstream.paths` 亦为 `me/ag2s/...`） |
| `extract-closure` 不把 `Relator.java` 计入 Metadata 闭包，`javac` 报「找不到符号」；prepare 按上游真实源码补入 | 派单口径差异（工具缺口，不是替身） | `cases/epub-metadata/README.md:53`：`Author` 以 `Relator` 作字段类型与静态成员（`Relator.AUTHOR`/`byCode`），抽取器不计入 include，`javac` 实测 **7 处**「找不到符号」；`cases/epub-metadata/prepare.mjs:20-28` 把 `domain/Relator.java` 追加进闭包，并写明是真实源码。sha 取证：`sha256sum modules/book/src/main/java/me/ag2s/epublib/domain/Relator.java` 与闭包内副本同为 `7f906b9a5cf481dfe2cba5e668a452155d56013a6ae0a7d2660553b94982d5cb`（本会话于 `harmony/.tmp-work/facts-docs2/refs/epub-metadata/closure/.../Relator.java` 复算），闭包内 `stubFiles=0` |
| `StringUtils.compress` 在 gzip `finish/close` 之前就取 `ByteArrayOutputStream`，导致 `unCompress` 必抛 `EOFException`：**照抄** | 照抄上游 bug | `cases/string-utils/README.md:82` 记录实测 `b64len=16`、`b64=H4sIAAAAAAAA/w==`；golden 的 `s13_gzip_roundtrip` 钉住 `compressed=success b64len=16 … roundtrip=failure`（`cases/string-utils/golden.json`，与 `actual.json` 逐项相同，fidelity 77/77 项、15/15 场景）；harness `cases/string-utils/harness/Main.kt:101-113` 只记开关与 base64 长度，不覆盖真实往返；重放侧以能力注入复刻 JVM 语义：`cases/string-utils/src/replay.ts:54-56` 对「10 字节头 + 无 trailer」抛 `Error("EOFException: …")` |
| `ChineseLineBreaker` 的单字符超宽、悬挂行超宽等怪癖：**照抄** | 照抄上游 bug | `cases/chinese-line-breaker/README.md:36`：`s03_overflow_single` 单字符比行宽还宽时上游**先产一条零宽行**再补一行（`starts=[0,0,1]`、`wpx=[0,100]`）；`:47`：`s14_hang` 全角标点留本行、**行宽超出右边界**（`wpx=100,300`）；`:125-127` 复述同一口径。该 case 今日门禁 PASS、fidelity 205/205 项 / 19/19 场景 |
| EPUB 媒体类型：产品旧内联表是**有损副本**（JPG 缺 `.jpeg`、XHTML 靠特判补扩展名），已按 case 真源修正为上游行为 | 故意不照抄（修正产品旧实现偏差，不是偏离上游） | 旧实现：`git show HEAD^:harmony/entry/src/main/ets/service/epub/EpubBookAssembler.ets` 的 `MEDIA_TYPE_DEFS` 只有 `new MediaTypeDef('image/jpeg', '.jpg')`（L306），无 `.jpeg`；新实现 `harmony/entry/src/main/ets/lib/epublib/MediaTypes.ets:118` 为 `new MediaType("image/jpeg", ".jpg", [".jpg", ".jpeg"])`。对拍口径：`cases/epub-media-types/README.md:65-68` 记「39 条输入语料对拍旧表与新表，唯一差异是 `.jpeg`（`book.jpeg`/`cover.JPEG`：旧 `application/octet-stream` → 新 `image/jpeg`，即上游行为），其余扩展名/大小写/点号前缀/目录前缀/未知/空串/无扩展名全部一致」。注意：**39 条对拍本身由切片作者实测，本轮未重跑**（旧表已随 `5ff6b70f5` 删除，无法原地对拍），本轮只复核了「旧表无 `.jpeg` / 新表有 `.jpeg`」这一条差因 |

## 产品树（`harmony/entry`）

| 偏差 | 类别 | 证据与理由 |
|---|---|---|
| `ChineseLineBreaker.ets` 整文件替换后，旧手工移植把 Float32 累计退化成 f64 的行为**不再保留**；新版恢复 `Math.fround`，断行位置可能变化 | 故意不照抄（产品旧实现偏差，按上游行为修正） | 替换提交 `ee6642a1f`（284+/295−）；两侧 sha 相同：`6435d03d8b328f1b57e07c038a557096e13864827592fe103a523ee13599955b`（产品 `.ets` 与 case `src/store-only/chineseLineBreaker.ts`，17 879 B 各一份，逐字节相同）。行为差异与风险：**无真机证据**，见 `facts/product-integration-2026-11-28.md` §1「行为变化与待验证」 |

## 环境与工具链（非语义偏差，单列以免被误读为移植偏差）

| 偏差 | 类别 | 证据与理由 |
|---|---|---|
| `mcp__ops_copy` 在 `/mnt/d`（drvfs）上复制失败：`METADATA_UNSUPPORTED`（Copy metadata could not be fully restored; nothing published）；落证改用 `cp`/`cp -a` | 环境差异（不是语义偏差） | 本会话实测命令：`ops_copy({path:"harmony/.tmp-work/facts-docs2/results/cast-markers.json", to:"…/copytest.json", expectedRevision:"82185665650d…"})` → `status=error, code=METADATA_UNSUPPORTED, effectState=none`；同目的地的 `cp -a .refs/{b1,b2,s1,s2} …/refs` 成功（`du -sh` = 20M，37 次门禁全部读得到闭包）。结论：`ops_copy` 的元数据保持策略与 drvfs 不兼容，**不是**移植语义问题，也不是文件内容问题 |
| `reachability-probe.ts` 的 `cpSync` 缺 `verbatimSymlinks: true`，把 `oh_modules` 相对软链改写成源树绝对路径，在 `useNormalizedOHMUrl` 下产生假 OhmUrl 错误 | 环境差异（探针缺陷，已修，待同步上游） | 现场：`harmony/.tmp-work/preflight/reach.json` → `arktsErrors=2, pass=false`（2 条 `Failed to resolve OhmUrl`）；修后 `harmony/.tmp-work/preflight/reach-after.json` → `arktsErrors=0, pass=true, totalEts=647`。一行修复在 `harmony/tools/apk2hap/src/arkts/reachability-probe.ts:255`（`cpSync` 选项加 `verbatimSymlinks: true,`），取证与复现见 `harmony/.tmp-work/reach-diag/findings.md`。**待同步上游 Han-Haocheng/apk2hap**：apk2hap 是本地副本不入库（`harmony/AGENTS.md` §8），所以 `git diff` 为空不代表没改 |

---

## 维护口径

- 新偏差**先登记再改判据**；同一条偏差在两处描述必须一致，冲突时以本文件 + 原始证据为准。
- 每条至少给一个可执行命令或一个仓内文件路径（含行号）；引用外部结论（如"39 条对拍"）时必须写明是本轮实测还是引用他人实测。
- 状态变化（例如 `.jpeg` 修正已进产品、探针修复已同步上游）就地更新本条，不另起新条。

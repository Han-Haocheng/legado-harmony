# 已知偏差登记（known-deviations）

树 sha：`harmony/ohos7 @ 32306b39d`｜日期：2026-11-28（12:2x 追加「保真缺陷」「方法论」；12:3x 追加「跨语言语义差：javac 对拍审计」）｜状态：**逐条带命令或文件，可复算**｜依据：`docs/arkts-three-layer-spec.md` §5（"偏差登记"）、`harmony/AGENTS.md` §2

## 这份文件是什么

`arkts-three-layer-spec.md` §5 要求把移植过程中的两类偏差（**照抄上游 bug** / **故意不照抄**）登记成一份全局文件；此前一直缺（§5 原文写"该文件尚未建立：登记第一条真实偏差时创建"）。本文件即该落点，按模块分节。

登记口径：

- **类别**：偏差三档 `照抄上游 bug` / `故意不照抄` / `派单口径差异`；**「保真缺陷（已修正）」单独一节**，不混进偏差（缺陷不是偏差，混登会掩盖曾经不等价的事实）；环境差异（drvfs、工具链）不是语义偏差，单列在「环境与工具链」节并明确标注。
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

---

## 保真缺陷（已修正，不是偏差）

> 这一节与「偏差」分开：偏差是**有意**照抄或有意不照抄；缺陷是**当时没对齐、后来修了**。把缺陷登记成偏差会掩盖「曾经不等价」的事实，所以单列。
> 判定口径（本轮踩过）：**「按 Java `Char.isWhitespace` 口径」是错前提**——Kotlin 的 `Char.isWhitespace` 是 `Character.isWhitespace || Character.isSpaceChar`（**28 码点**），只按前者是 25 码点，属于漏实现，不是「换了个口径」。

| 项 | 类别 | 证据与理由 |
|---|---|---|
| `cast-markers` 的 `kotlinTrim / isBlank` 只按 `Character.isWhitespace`（25 码点），漏掉 `isSpaceChar` 独有的 `U+00A0`/`U+2007`/`U+202F`；另有第二根因：Java `Pattern` 量词按**码点**、JS 无 `u` 标志按 **code unit**，13 个 emoji 名字（26 unit / 13 码点）在 Java 匹配成功、原 TS 失败 | 保真缺陷（已修正；此前按「Java `Char.isWhitespace` 口径」登记属**判错**，本版改判为缺陷） | 对拍方式不是推断：**kotlinc 编译上游原文 vs 直接 `import` 本 case 的 TS，逐调用比较返回值**。修前/上游**四条反例**（`harmony/.tmp-work/ws-audit/{kt-out,kt2-out,ts-out,ts2-out}.txt`）：① `isValidName("\u00A0")` JVM `false` / 修前 TS `true`；② `isValidName("\u2007")` `false` / `true`；③ `isValidName("\u202F")` `false` / `true`；④ `markerText("\u00A0","")` JVM `<null>` / 修前 `<<\u00A0>>`。另一根因取证：`findMarkers("<<"+emoji×13+">>")` JVM 命中（探针 `astral13` 串长 323）/ 修前 TS `0`（不匹配）。修法：补齐三个码点（**不**改用 JS `trim()`/`\s`，它把 `U+FEFF` 当空白而 Kotlin 不当）；全部正则加 `u`/`gu` 使量词按码点计。修后：golden **231 项 / 17 场景**（原 210/16）、`fidelityPct=100`、`missingScenarios=0`、golden sha `caaac135fe5a8927…`（`cmp golden actual` 逐字节相同）；产品 `feature/reader/core/cast/CastMarkers.ets` **重新覆盖**为与 case store-only 逐字节相同、sha `19446f00f722ddc253c2c2e48c1aed3722b755f474f36112db170bc24f144dc6`，reach `arktsErrors=0`、`totalEts=650`；根因与修法的三列表见 `cases/cast-markers/README.md`「复核修订」节 |

## 方法论（跨切片必查，本轮教训）

| 项 | 类别 | 证据与理由 |
|---|---|---|
| Kotlin↔JS 语义差必须逐切片**显式检查三处**：① **空白/裁剪**（`Char.isWhitespace` = `isWhitespace ∥ isSpaceChar`，28 码点；JS `trim`/`\s` 还会把 `U+FEFF` 当空白，Kotlin 不当）；② **正则量词的码点 vs code unit**（`{1,24}`/`{1,12}` 需 `u` 标志，否则 emoji 名字按 26 unit 超限）；③ **`String.length` 的 UTF-16 语义**（代理对算 2，下标/截断/长度判定随之平移）。**golden 100% 只证明覆盖到的输入等价**，不证明没覆盖的语义差不存在 | 方法论（不是偏差） | 本轮反例：`cast-markers` 在 210 项 / 16 场景时 fidelity 同样是 **100%**，但三个 NBSP 码点在 golden 里出现 **0 次**、emoji 名字档缺失——100% 是「覆盖内等价」。取证：`harmony/.tmp-work/ws-audit/`（Kotlin 侧 `kt-out/kt2-out`、TS 侧 `ts-out/ts2-out`，12:16–12:18）、`cases/cast-markers/README.md`「复核修订」节。执行口径：新切片在步 8/9 之后补一轮「三处显式检查」，结论写进 case README；没写按未检查处理，不得以 fidelity 100% 代替 |

---

## 跨语言语义差（javac 27 对拍审计；B 级：均未接入产品）

审计方法：**javac 27 编译上游 9 个 Java 源**，与 case 的 TS 在同一份输入表上逐调用对跑（不是推断等价）。脚本与原始输出都在 `harmony/.tmp-work/audit-epub/`：`Probe.java` / `probe.mts`、输入表 `probe-inputs.txt`（及 `2`/`3`）、`ts.txt`、`java-sh.txt`（默认 Locale）、`java-tr.txt`（`-Duser.language=tr`）、`java-utc.txt`（UTC）、专项摘要 `j2.txt`/`t2.txt`。

**A 级（已进产品，判等价）**：`lib/epublib/MediaTypes.ets` 与上游 `MediaType(s)` 判 **等价，无产品面缺陷**。本轮实跑 `diff` 的差集：`eq:e` 13 组 **0 行差异**、`bom:m` 13 组 0 行、`firsttitle:t` 14 组 0 行、`hash:h` 16 组 hashCode 相同（`h9` 孤立代理组仅显示层「?/�」差异，hash 值两侧同为 `-469262726`）、`ISBLANK` 两侧同为 **25 码点**且都排除 `U+00A0`/`U+2007`/`U+202F`。下方 B 级差异都不触达该文件（`determineMediaType` 的 locale 敏感路径见 B-1，属潜在风险而非现存缺陷）。

| 偏差 | 类别 | 证据与理由 |
|---|---|---|
| **默认 Locale**：`StringUtil.endsWithIgnoreCase` 上游用 `toLowerCase()`（跟随设备默认 Locale），本移植恒为 locale 无关（等同 ROOT） | B 级·未接入产品（潜在风险）；口径：**本移植钉 ROOT** | 实测：`ends:n7/n8`（`CLİ` 与 `cli`）`java-sh.txt` **false** / `java-tr.txt` **true** / `ts.txt` **false**（只有 `-Duser.language=tr` 才分叉）。同一机制的直观例子 `x.GIF` vs `.gif`：en true、tr false（`ı`）、TS true。影响面：`MediaTypes.determineMediaType` 会调它——**若设备 Locale=tr 则与上游分叉**；鸿蒙默认 zh-CN，属潜在风险。 |
| **`equalsIgnoreCase` 的 `U+0130` 折叠**：Java 走 `Character.toUpperCase → toLowerCase` 单码点映射（`İ → i`），JS `toLowerCase` 是全映射（`İ → i + U+0307`） | B 级·未接入产品 | sweep 26 个 ASCII 基字 × 65536 码元：`EQIC` 行 Java **56 对** / TS **55 对**，唯一差 `i:0130`（`j2.txt` 有、`ts.txt` 无；`i:0131`、`k:212A`、`s:017F` 两侧都有）。反例：`bycode:b6–b8`（`clİ`）Java `CLIENT/35/cli` / TS `<null>`；`java-sh` vs `ts` 的 `bycode` 段共 8 行差异，全部集中这 3 行。**并登记一处内部不一致**：`cases/epub-relator/src/store-only/relator.ts:65-68` 用「原字符取小写」，`cases/epub-metadata/src/relator.ts:51-56` 用「大写结果再取小写」——两份实现对 `İ` 结果不同，**待统一**（两份都未进产品）。 |
| **`java.util.Date` 的日历体系**：上游 `SimpleDateFormat` 用 `GregorianCalendar`（1582-10-15 前为**儒略历**），TS 用 proleptic Gregorian | B 级·未接入产品 | 实测（`j2.txt` vs `t2.txt`，输入见 `probe-inputs2.txt`）：`-12219292800001`（x4）→ Java **1582-10-04** / TS **1582-10-14**；`-14832288000000`（x1）→ **1499-12-17** / **1499-12-26**；`-12219379200000`（x7）同型；**1582-10-15 及以后全等**（x3/x5/x6/x8 两侧同值）。影响面：仅 `epub-metadata` 的 Date 场景，未进产品。 |
| **时区契约**：上游用 JVM 默认时区，本移植硬编码 UTC | B 级·case 契约（**不是遗漏**） | `cases/epub-metadata/harness/Main.java:28` 显式把 case 钉成 UTC，属刻意契约；时区敏感性实证：`diff java-sh.txt java-utc.txt` 在 `date:d2` 等行不同（`1970-01-01` vs `1969-12-31`）。**将来接入产品须重新裁定**：产品侧若要求与设备时区一致，不能直接用 UTC 版。 |
| `Date(Long.MIN_VALUE)` 两侧不同：Java `DATE_MIN = 292269055-12-02`（纪元溢出成正值）vs TS `-292275055-05-16`（负年份） | C 级·不修 | `java-tr.txt`/`java-utc.txt` 的 `DATE_MIN`/`DATE_MAX` 行 vs `ts.txt`；现实不可达（不会有 Long.MIN_VALUE 的毫秒时间戳），**不修，仅留档**。 |

附注（证据强度）：`hash_md` 16 行（含 12000 字符溢出等路径）**只有 TS 侧输出**，本目录的 Java 探针未产出该标签——该路径标「证据不全，待补 Java 对照」，不按「逐个相等」引用；`hash:h` 的 16 组是两侧都有行、可复算的那批。

---

## 环境与工具链（非语义偏差，单列以免被误读为移植偏差）

| 偏差 | 类别 | 证据与理由 |
|---|---|---|
| `mcp__ops_copy` 在 `/mnt/d`（drvfs）上复制失败：`METADATA_UNSUPPORTED`（Copy metadata could not be fully restored; nothing published）；落证改用 `cp`/`cp -a` | 环境差异（不是语义偏差） | 本会话实测命令：`ops_copy({path:"harmony/.tmp-work/facts-docs2/results/cast-markers.json", to:"…/copytest.json", expectedRevision:"82185665650d…"})` → `status=error, code=METADATA_UNSUPPORTED, effectState=none`；同目的地的 `cp -a .refs/{b1,b2,s1,s2} …/refs` 成功（`du -sh` = 20M，37 次门禁全部读得到闭包）。结论：`ops_copy` 的元数据保持策略与 drvfs 不兼容，**不是**移植语义问题，也不是文件内容问题 |
| `reachability-probe.ts` 的 `cpSync` 缺 `verbatimSymlinks: true`，把 `oh_modules` 相对软链改写成源树绝对路径，在 `useNormalizedOHMUrl` 下产生假 OhmUrl 错误 | 环境差异（探针缺陷，已修，待同步上游） | 现场：`harmony/.tmp-work/preflight/reach.json` → `arktsErrors=2, pass=false`（2 条 `Failed to resolve OhmUrl`）；修后 `harmony/.tmp-work/preflight/reach-after.json` → `arktsErrors=0, pass=true, totalEts=647`。一行修复在 `harmony/tools/apk2hap/src/arkts/reachability-probe.ts:255`（`cpSync` 选项加 `verbatimSymlinks: true,`），取证与复现见 `harmony/.tmp-work/reach-diag/findings.md`。**待同步上游 Han-Haocheng/apk2hap**：apk2hap 已是全局 CLI（`~/.local/bin/apk2hap`，仓内无副本；`harmony/AGENTS.md` §8），所以 `git diff` 为空不代表没改 |

---

## 维护口径

- 新偏差**先登记再改判据**；同一条偏差在两处描述必须一致，冲突时以本文件 + 原始证据为准。
- 每条至少给一个可执行命令或一个仓内文件路径（含行号）；引用外部结论（如"39 条对拍"）时必须写明是本轮实测还是引用他人实测。
- 状态变化（例如 `.jpeg` 修正已进产品、探针修复已同步上游）就地更新本条，不另起新条。

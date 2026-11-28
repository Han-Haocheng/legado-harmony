# 产品接入实测：ChineseLineBreaker 与 MediaTypes（2026-11-28）

树 sha：`harmony/ohos7 @ a216fe787`｜日期：2026-11-28｜状态：**实测（编译可达性；三处均未做真机验证）**｜证据落盘：`harmony/.tmp-work/reach-linebreaker/`、`harmony/.tmp-work/reach-mediatypes/`、`harmony/.tmp-work/preflight/`、`harmony/.tmp-work/reach-diag/findings.md`｜相关提交：`ee6642a1f`（line-breaker 接入）、`5ff6b70f5`（MediaType 接入）、`a216fe787`（cast-markers 接入）

## 0 一页结论

| 项 | ChineseLineBreaker | MediaTypes |
|---|---|---|
| 产品落点 | `entry/src/main/ets/feature/reader/core/layout/ChineseLineBreaker.ets`（整文件替换） | `entry/src/main/ets/lib/epublib/MediaTypes.ets`（**新建**） |
| 与 case store-only 的关系 | sha256 相同（17 879 B） | sha256 相同（8 648 B） |
| 既有文件改动 | `ReaderPaginator.ets` **1 处 ctor 调用**（9+/9−，1 个 hunk） | `EpubBookAssembler.ets` 21+/104−（删内联表与内联查表）；`Epublib.ets` +9 行注释 |
| reach 复跑 | `arktsErrors=0`、`pass=true`、`totalEts=647` | `arktsErrors=0`、`pass=true`、`totalEts=648`、`errors=[]` |
| 行为变化 | 恢复 `Math.fround`（旧版退化 f64）→ **可能改变断行位置，无真机证据** | 修正旧内联表丢 `.jpeg` 的偏差（旧→octet-stream，新→image/jpeg，上游行为） |
| 真机验证 | **无** | **无** |

- 第三个接入：**cast-markers**（详见 §3bis）——接入 sha `26c3791d…`（210 项版本）→ 保真修复后重新覆盖为 `19446f00…`（231 项）；reach `totalEts=650`、`arktsErrors=0`、`pass=true`；**仍无真机验证**。

## 1 chinese-line-breaker → 产品树

### 1.1 落点与逐字节相同

```bash
sha256sum harmony/cases/chinese-line-breaker/src/store-only/chineseLineBreaker.ts \
          harmony/entry/src/main/ets/feature/reader/core/layout/ChineseLineBreaker.ets
```

两行输出同为：

```text
6435d03d8b328f1b57e07c038a557096e13864827592fe103a523ee13599955b  …/chineseLineBreaker.ts   (17 879 B)
6435d03d8b328f1b57e07c038a557096e13864827592fe103a523ee13599955b  …/ChineseLineBreaker.ets  (17 879 B)
```

- 结论：产品文件是 case store-only 产物的**逐字节副本**（内容相同；文件名后缀不同，case 侧是 `.ts`、产品侧是 `.ets`，这是"整文件替换"的既定形态，不是内容差异）。
- 替换提交：`ee6642a1f`，`ChineseLineBreaker.ets` **284+/295−**（`git show --numstat --format='' ee6642a1f`）。

### 1.2 ReaderPaginator 只改 1 处 ctor 调用

```bash
git show ee6642a1f -- harmony/entry/src/main/ets/feature/reader/core/layout/ReaderPaginator.ets
git show ee6642a1f -- …/ReaderPaginator.ets | grep -c '^@@'      # → 1
git show --numstat --format='' ee6642a1f                          # → 9  9  ReaderPaginator.ets
```

改动形状（options 对象 → 7 个位置参数）：

```diff
-    const breaker = new ChineseLineBreaker({
-      clusters: clusters,
-      widthsPx: breakerWidthsPx,
-      indentCharacters: 0,
-      widthPx: Math.trunc(Math.max(this.config.contentWidthPx - paragraph.restLineIndentWidthPx, 0)),
-      ideographWidthPx: ideographWidth + letterSpacing,
-      letterSpacingPx: letterSpacing,
-      firstLineWidthPx: Math.trunc(Math.max(this.config.contentWidthPx - indentWidth, 0)),
-    });
+    const breaker = new ChineseLineBreaker(
+      clusters,
+      breakerWidthsPx,
+      0,
+      Math.trunc(Math.max(this.config.contentWidthPx - paragraph.restLineIndentWidthPx, 0)),
+      ideographWidth + letterSpacing,
+      letterSpacing,
+      Math.trunc(Math.max(this.config.contentWidthPx - indentWidth, 0)),
+    );
```

- 1 个 hunk、只此一处调用点；`grep -n 'ChineseLineBreaker(' entry/src/main/ets/feature/reader -r` 只命中 `ReaderPaginator.ets:1100`。

### 1.3 reach 复跑

```bash
node tools/arkts-port/cli/reachability-probe.ts \
  --project /mnt/d/Project/legado-with-MD3/harmony --include-oh-modules \
  --json --report harmony/.tmp-work/reach-linebreaker/reach.json
```

报告关键字段（`harmony/.tmp-work/reach-linebreaker/reach.json`）：

```text
probeModules=646  totalEts=647  injectedFiles=647  missing=[]
arktsErrors=0     warnArktsErrors=0  pass=true  hvigorExitCode=0  rules={}  errors=[]
```

- 基线同值：`harmony/.tmp-work/reach-linebreaker/reach-base.json` 也是 `totalEts=647 / arktsErrors=0 / pass=true`，即**对既有 646 个探针模块零回归**。
- 判据对齐：`arktsErrors === 0` 才是进产品判据，`lint-arkts` 对孤儿文件 fail-open（见 `facts/product-integration-pilot.md`）。

### 1.4 行为变化与待验证（不掩盖）

- **旧版手工移植把 Float32 累计退化成 f64**；新版恢复 `Math.fround`（与上游一致）。
- 影响面：断行位置（`lineClusterStarts`）可能变化，进而影响分页结果与阅读器视觉行宽。
- **无真机证据**：本轮与接入提交都只做到编译可达；未在设备上比对同一本书的断行/分页。状态：**待验证**（需要真机或 ArkTS 运行时用同一批 golden 场景重放）。

## 2 epub-media-types → 产品树

### 2.1 新建 MediaTypes.ets，与 case store-only 逐字节相同

```bash
sha256sum harmony/cases/epub-media-types/src/store-only/mediaTypes.ts \
          harmony/entry/src/main/ets/lib/epublib/MediaTypes.ets
```

```text
47a16214e84ea3de6346f677e79367055a01ec01fc231c6ac47bde4cd858e711  …/mediaTypes.ts    (8 648 B)
47a16214e84ea3de6346f677e79367055a01ec01fc231c6ac47bde4cd858e711  …/MediaTypes.ets   (8 648 B)
```

- 新文件 188 行（`git show --numstat --format='' 5ff6b70f5` → `188  0  MediaTypes.ets`）。

### 2.2 三个既有文件的改动（`git show --numstat --format='' 5ff6b70f5`）

| 文件 | +/- | 内容 |
|---|---|---|
| `lib/epublib/Epublib.ets` | **+9 / −0** | 仅加注释：同名 `MediaType` 窄视图**保留**（`export class MediaType`，L19），说明"媒体类型表与查表的唯一真源是 `./MediaTypes`，边界转换只在 `EpubBookAssembler.toEpubMediaType` 一处发生" |
| `lib/epublib/MediaTypes.ets` | **+188 / −0** | 新建：`MediaType`（含 `equals`/`hashCode` 语义）+ `MediaTypes`（20 个常量 + `mediaTypes` 数组 + 名字表 + 4 个静态方法） |
| `service/epub/EpubBookAssembler.ets` | **+21 / −104** | 删除内联 `MEDIA_TYPE_DEFS`、`XHTML_EXTENSIONS` 特判、内联 `MediaTypeRegistry` 与内联 `determineMediaType`；改为 `import { MediaType as SourceMediaType, MediaTypes } from '../../lib/epublib/MediaTypes'`，`mediaTypeOf()` 走 `MediaTypes.getMediaTypeByName` / `MediaTypes.determineMediaType`，再经 `toEpubMediaType`（L751）转成 `Epublib.MediaType` |

### 2.3 reach 复跑

```bash
node tools/arkts-port/cli/reachability-probe.ts \
  --project /mnt/d/Project/legado-with-MD3/harmony --include-oh-modules \
  --json --report harmony/.tmp-work/reach-mediatypes/reach.json
```

```text
probeModules=647  totalEts=648  injectedFiles=648  missing=[]
arktsErrors=0     warnArktsErrors=0  pass=true  hvigorExitCode=0  rules={}  errors=[]
```

- 基线：`harmony/.tmp-work/reach-mediatypes/baseline.json` = `totalEts=647 / arktsErrors=0`；接入后 `648`（只多新文件 1 个），既有 647 文件零回归。

### 2.4 旧/新 39 条映射语料对拍：唯一差异是 `.jpeg`

- 记录出处：`harmony/cases/epub-media-types/README.md:65-68`——"39 条输入语料对拍旧表与新表，**唯一差异是 `.jpeg`**（`book.jpeg` / `cover.JPEG`：旧 `application/octet-stream` → 新 `image/jpeg`，即上游行为），其余扩展名、大小写、点号前缀、目录前缀、未知/空串/无扩展名全部一致"。
- 本轮复核到的**机制**（差因可复算，39 条对拍本身未重跑）：
  - 旧表：`git show 5ff6b70f5^:harmony/entry/src/main/ets/service/epub/EpubBookAssembler.ets` L303 起 `MEDIA_TYPE_DEFS`，L306 为 `new MediaTypeDef('image/jpeg', '.jpg')`，**没有 `.jpeg`**；查表按该数组顺序比后缀，未命中落 `application/octet-stream`。
  - 新表：`MediaTypes.ets:118` `public static readonly JPG: MediaType = new MediaType("image/jpeg", ".jpg", [".jpg", ".jpeg"])`；`determineMediaType` 按 `mediaTypes` 顺序匹配 `.jpeg` → `image/jpeg`（上游行为）。
- 为什么不能"原地"重跑 39 条：旧表已随 `5ff6b70f5` 删除，只能从 git 历史取旧实现；要完整重跑需复原旧实现再对新实现，属额外工作。状态：**引用他人实测（切片作者）+ 本轮复核差因**。

## 3 探针缺陷与修复（影响上面两个 reach 数字的可靠性）

### 3.1 症状

`harmony/.tmp-work/preflight/reach.json`：

```text
totalEts=647  arktsErrors=2  pass=false
errors[0]: level=ERROR rule="?" message="Failed to resolve OhmUrl. Failed to …"
```

2 条错误不是产品错误，是两个 import 位点：`entry/src/main/ets/service/jsengine/JsEngineWorkerMain.ets:20`、`JsHostBridge.ets:25`（均 `import … from '@legado/jsengine'`）。

### 3.2 机制（复现见 `harmony/.tmp-work/reach-diag/findings.md`）

- `entry/oh_modules/@legado/jsengine -> ../../../lib/quickjs` 是**相对软链**。
- `reachability-probe.ts:253` 的 `cpSync(project, work, { recursive: true, … })` 默认 `verbatimSymlinks=false`：复制时把相对链接的**目标改写成源树绝对路径** → 副本里的依赖指回 `/mnt/d/.../harmony/lib/quickjs`。
- 产品 `useNormalizedOHMUrl=true` 时 hvigor 按"工程根归属"解析模块，产品绝对路径不在 `/tmp/arkts-probe-*` 内 → OhmUrl 解析失败（探针副本伪影）。
- 伴随事实：`entry/oh_modules` 与根 `oh_modules` 下 0 条绝对软链（`find -type l | grep ^/ = 0`），所以默认 `cpSync` 会把**全部** ohpm 依赖指回产品树，副本并不自洽。

### 3.3 修复与复跑

- 一行修复：`harmony/tools/apk2hap/src/arkts/reachability-probe.ts:255` 在 `cpSync` 选项里加 `verbatimSymlinks: true,`（`recursive` 之后、`filter` 之前）。（工具已迁全局 CLI，此处路径指当时的仓内副本，现已不存在；该修复已并入工具侧 probe-copy）。
- 复跑：`harmony/.tmp-work/preflight/reach-after.json` → `arktsErrors=0 / pass=true / totalEts=647`（`arktsErrors` 2 → 0）。
- `git diff` 为空的原因：apk2hap 是**本地副本、不入库**，路径被 `.git/info/exclude` 排除（`harmony/AGENTS.md` §8），所以"没 diff"不等于"没改"。
- **待同步上游 Han-Haocheng/apk2hap**：上游 `src/arkts/reachability-probe.ts` 同样缺这一行；不补则本仓重新 vendor 时会丢，带 `--include-oh-modules` 的基线会再次出现 2 条 quickjs OhmUrl 伪影。建议上游加回归夹具（`file:` 本地依赖经 `oh_modules` 相对软链 + `useNormalizedOHMUrl=true` 的工程应 0 错）。

## 3bis cast-markers 接入与随后的保真修复

- 接入提交：`a216fe787`（2026-11-28 12:15），改动 `CastMarkers.ets` **628+/309−**、删除 `CastSyntax.ets`（0/137）、`ReaderLocalPresentation.ets` **3+/3−**（`git show --numstat --format="" a216fe787`）。
- 接入时产品文件与 case store-only 逐字节相同、sha `26c3791d082a9cbfb1e8e3d4eeffbe597baeff4c3a00cf5a7c6a41bad6487f69`（210 项版本；`git show a216fe787:harmony/entry/.../CastMarkers.ets | sha256sum` 与同提交的 `harmony/cases/cast-markers/src/store-only/castMarkers.ts` 同值）。
- 随后实跑对拍发现**不等价并修复**（修复已随 `32306b39d` 提交——`CastMarkers.ets` sha `19446f00…`，case 侧 8 文件同笔）：根因一，`kotlinTrim/isBlank` 只按 `Character.isWhitespace`（25 码点），漏掉 `isSpaceChar` 独有的 `U+00A0`/`U+2007`/`U+202F`（Kotlin `Char.isWhitespace` = 二者取或，28 码点）；根因二，Java `Pattern` 的 `{1,24}`/`{1,12}` 按码点、JS 无 `u` 标志按 code unit（13 emoji 名字 = 26 unit + 13 码点，按 unit 计超 24 就不匹配）。修后 golden **231 项 / 17 场景**（原 210/16）、`fidelityPct=100`、`missingScenarios=0`、golden sha `caaac135fe5a8927…`（`cmp golden actual` 逐字节相同）；产品文件随后**重新覆盖**为与 case store-only 逐字节相同、sha `19446f00f722ddc253c2c2e48c1aed3722b755f474f36112db170bc24f144dc6`。

### 正文可见行为变化（两处可能改变朗读标记落点）

1. **含 NBSP 的标记 name/pool 现在被裁净**：`labelOf("甲","\u00A0")` 修前 `甲（\u00A0）` → 修后 `甲`；`markerText("甲","\u00A0")` 修前 `<<甲（\u00A0）>>` → 修后 `<<甲>>`；`markerText("\u00A0","")` 修前 `<<\u00A0>>` → 修后 `<null>`。
2. **纯 NO-BREAK 名字判非法**：`isValidName("\u00A0")` 修前 `true`（会被当成合法标记名）→ 修后 `false`（上游值），只含 NBSP 的标记不再被识别；`parse("<<\u00A0>>")` 修前给出 `name=\u00A0`，修后 `<null>`。
3. **≥13 个 emoji 的名字由不匹配改为匹配**：`findMarkers("<<"+emoji×13+">>")` 修前 **0 命中** → 修后命中（与 JVM 侧一致）；25 个 emoji（超 24 码点）仍不匹配。

### reach 与验证边界

- 修复后 reach：`harmony/.tmp-work/reach-castmarkers2/reach.json` → `probeModules=649`、`totalEts=650`、`injectedFiles=650`、`missing=[]`、`arktsErrors=0`、`pass=true`、`hvigorExitCode=0`；修复前那次（`harmony/.tmp-work/reach-castmarkers/reach.json`，12:14）同为 `totalEts=650 / arktsErrors=0`。
- 修复后的门禁复跑：`node harmony/scripts/gate-harmony-slice.mjs --case cast-markers --refs …/refs --json` → `pass=true`、case.ts `counts={pass:5,warn:0,fail:0,skip:0}`、`durationMs=8150`。
- **仍无真机验证**：以上只有编译可达 + golden 对拍（JVM vs TS），没有设备上的标记命中、段落切分或朗读路径实测。

## 4 口径（引用本页数字时必须一起引用）

1. **reach 只证编译可达，不证运行时行为**：`arktsErrors=0` 说明全量可达图能编过，不说明断行/媒体类型判定/朗读标记命中在设备上与上游一致。
2. **三处接入都未做真机验证**：line-breaker 无同一本书的断行/分页对比，media-types 无 EPUB 打开实测，cast-markers 无标记命中/段落切分实测；三处均无设备日志与 HAP 安装运行记录。状态记 **待验证**。
3. **line-breaker 的行为差异是"可能"而非"已确认"**：`Math.fround` 与 f64 的差异只在长文本累计误差处显现；没有真机或运行时重放就不能断言"断行结果变了/没变"。
4. **media-types 的 39 条对拍是引用**：数字来自 case README（切片作者实测），本轮只复核了 `.jpeg` 这一条差因；引用时写"引用 + 差因已复核"。
5. **文件名后缀差异不算差异**：case store-only 产物是 `.ts`，产品侧是 `.ets`，sha256 相同即视为逐字节相同；不要把后缀差异写成"内容改动"。
6. **等价口径与可达口径不混用**：37/37 gate + fidelity 100% 见 `facts/gate-matrix.md`；本页只谈进产品（reach）。

## 5 复算清单（本轮实际跑过的命令）

| 目的 | 命令 | 关键输出 |
|---|---|---|
| 两侧文件相同 | `sha256sum <case store-only> <产品文件>` ×2 组 | `6435d03d…` / `47a16214…`，各两行同值 |
| line-breaker 改动面 | `git show --numstat --format='' ee6642a1f` | `284/295` + `9/9` |
| ctor 改 1 处 | `git show ee6642a1f -- …/ReaderPaginator.ets \| grep -c '^@@'` | `1` |
| media 改动面 | `git show --numstat --format='' 5ff6b70f5` | `9/0`、`188/0`、`21/104` |
| 旧表无 `.jpeg` | `git show 5ff6b70f5^:…/EpubBookAssembler.ets \| grep -n jpeg` | L306 `new MediaTypeDef('image/jpeg', '.jpg')` |
| reach（line-breaker） | `node cli/reachability-probe.ts --project harmony --include-oh-modules --json --report …/reach-linebreaker/reach.json` | `totalEts=647 arktsErrors=0 pass=true` |
| reach（media-types） | 同上 `--report …/reach-mediatypes/reach.json` | `totalEts=648 arktsErrors=0 pass=true` |
| 探针缺陷现场 | 读 `…/preflight/reach.json` 与 `reach-after.json` | `2` → `0` 条 OhmUrl 错误 |

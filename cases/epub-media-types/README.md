# case: epub-media-types（modules/book 的「映射表面」切片）

> **定位（2026-11-28 Lead 裁定后收窄）**：本条只做 **MediaTypes / MediaType 的映射表面证据**——扩展名 ↔ MIME 的正查与反查
> 全表逐项枚举、大小写与点号前缀、未知扩展名、同 MIME 多扩展名、空串/null 边界、共轭判定（isBitmapImage/isImage）。
> **不做** metadata 消费面（Metadata / Identifier / Author / Relator / Date / PackageDocumentBase 全不在本条闭包），
> 那条线由 `cases/epub-metadata` 负责，见下面「与 epub-metadata 的分工」。

> **证据边界（先读这条）**：本案 `stubFiles = 0`——golden 由**库内上游真实**三份 Java 源码
> （`MediaTypes.java` / `MediaType.java` / `util/StringUtil.java`）经 `javac` 直接编译执行，
> 没有任何内存 stub 参与。即便如此，golden 仍然只是「**这三份 Java 源在 JDK 27 上的等价物**」，
> **不等于与原 Android 实现等价**：ART 与 HotSpot 的 `String.toLowerCase`（默认 locale）、
> `String.hashCode`、字符集默认值都不在本证据面内，也没有第二个 JVM 版本交叉验证。
> 对外引用这句话必须一起带上。

## 与 epub-metadata 的分工

`cases/epub-metadata` 的闭包**已经包含** `MediaType.java` / `MediaTypes.java` 并转写了它们，
在 `s10_media_type_lookup`（26 项）、`s11_media_type_identity`（27 项）、`s12_media_types_registry`（6 项）
共 **59 项**上给了 golden。因此本条与它**存在语义重叠**，重叠处**不包装成第二份成果**，分工如下：

| 断言族 | epub-metadata（59 项） | 本条 | 判定 |
|---|---|---|---|
| `determineMediaType` 覆盖 23 个扩展名 | s10 用 22 个文件名（`.html/.HTM/.xhtml/.jpeg/.JPG/.png/.gif/.svg/.webp/.css/.js/.ttf/.otf/.woff/.mp3/.ogg/.mp4/.smil/.xpgt/.pls/.ncx/.epub`），只断返回的 MIME 名 | s2 用 23 个「类型 × 扩展名」对（含 `.htm`/`.jpg` 的独立写法），断 MIME 名 **+ 命中同一实例** | **事实重叠**（同一批输入输出）；本条多一条「同一实例」断言 |
| 未知 / `""` / `null` / 无扩展名 → UNKNOWN | s10 4 项（`w.zzz`、`""`、`null`、`no-extension`） | s7 2 项 + s5 22 项（多尾空格、前导空格、反斜杠、`.`/`..`、`.jpg.png` vs `.png.jpg`、`.htmlx`、`.xhtml5` 等） | 4 项重叠，其余独有 |
| `isBitmapImage` / `isImage` | s11 11 项（JPG/PNG/GIF/WEBP/SVG/XHTML + null；SVG/WEBP/NCX/null） | s8 44 项（**20 项逐个** + null + 同名不同实例） | 11 项重叠（**其中同文 1 项**：`isImage(null)=false`）；本条多 33 项全枚举 |
| 注册表长度 / 顺序 / 按名查 | s12 6 项（`mediaTypes.length`、`mediaTypesByName.size`、`declaredOrder` 一个串含 20 名、`byName(epub+zip).ext`、`byName(xhtml)` 同一实例、`byName(nope)=null`） | s1 43 项（20 项逐项 `name/default/exts/isConst` + 20 项插入序 `sameValue`）+ s3 27 项 | 3 项重叠（length、size、顺序名单），其余独有 |
| `MediaType` 值对象 | s11 15 项（`fresh.*` 6 项、XHTML/JPG/UNKNOWN 的 extensions 3 项、UNKNOWN.name、`nullName` 的 hashCode/toString/equals 3 项、`eq` 组若干） | s6 + s9（**20 项逐个** `getName/getDefault/getExtensions/hashCode/toString` = 120 项 + equals 组 + 构造器形态） | 约 15 项重叠（**其中同文 1 项**：`nullName.toString=<null>`），其余独有 |
| `endsWithIgnoreCase` 原语 | s15 有 **10 项** `endsWith(...)`（`books/KS`、`books/` 空串、`空串/空串`、`空串/x`、`a/abc`、`aBcDe/CDE`、`abc/abcd`、`<null>/a`、`a/<null>`、`中文书/书`），且其 TS 也导出该函数 | s7 14 项（点号开头的后缀 `.a`、大小写 `A/a`、两层后缀 `book.htm` vs `.html`、`.B`、`null+""` 等） | **部分重叠**：**3 项同文** = `endsWith(,)=true`、`endsWith(,x)=false`、`endsWith(a,<null>)=true`；2 项同族（空后缀 → true、null source → false）；其余 **9 项输入独有** |

**量化（三个数，口径不同别混）**：① **事实族重叠 ≈ 55 项**——按「同一事实被两边各断一次」的族级口径（determineMediaType 22、isBitmap/isImage 11、注册表 3、值对象约 15、endsWithIgnoreCase 族约 5），这 55 项里**含下面 3 项同文**；
② **严格同文 5 项**——item 原文逐字相同（`endsWith(,)=true`、`endsWith(,x)=false`、`endsWith(a,<null>)=true`、`isImage(null)=false`、`nullName.toString=<null>`）；
③ **原文严格独有 363 项** = 368 − 5。注意 **55 与 363 不互补**：前者是族级人工判断，后者是文本级去重。按最保守下限（把整族重量都让给 metadata，368 − 55 = 313）本条仍剩 313 项不重复断言，所以**不建议**并入 metadata。

**本条独有、metadata 不可替代的断言族**（逐条见下「场景清单」）：

1. **表完整性逐项枚举**：20 个类型逐项给出 `name / defaultExtension / extensions 顺序`；metadata 只有 1 个 `declaredOrder` 串 + 3 个 `extensions` 串，**没有 defaultExtension 全表**，也没有「扩展名顺序」的逐项断言。
2. **数组项就是常量**（`isConst` 20 项）+ **LinkedHashMap 插入序 = 数组序**（`byName.order[*]` 20 项，断 value 同一性）；metadata 的 `declaredOrder` 只断名字串，不断同一性。
3. **反查全表**：20 个 MIME 名逐个 `getMediaTypeByName` 断同一实例 + 7 类未知键（大写 MIME、`;charset` 后缀、前后空格）；metadata 只有 3 个 byName 断言。
4. **大小写 / 点号前缀 / 目录前缀 / 中文文件名** 32 项（`.jpg` 当文件名、`dir/sub/book.html`、`书.HTML`、`book.htmlx`、`book.htm `）。
5. **同 MIME 多扩展名 → 同一实例**（XHTML `.htm/.html/.xhtml`、JPG `.jpg/.jpeg`）。
6. **~~`endsWithIgnoreCase` 原语~~ 已移入上表「部分重叠」**（订正：metadata 的 s15 确有 10 项 `endsWith(...)`，其 TS 也导出该函数；本条 14 项里 3 项与其同文、2 项同族，其余 9 项输入为我方独有，其中 `null + "" → true` 仍只有本条取证）。
7. **`hashCode` / `toString` 逐项数值**（20 个，含中文 MIME `中文/类型` 的 `String.hashCode`）；metadata 只断 1 个 fresh 与 1 个 nullName。
8. **构造器形态**（2 参 / `String[]` / `Collection` 引用同一性）+ 自定义类型不进静态表（`ctor3.notInTable`）。

**已知代价（如实记账）**：`MediaTypes/MediaType` 的 TS 转写现在有**两份**——metadata 的 `src/metadata.ts` 内含一份、本条的
`src/mediaTypes.ts` 是独立第二份；两条 case 的 golden 互不替代（各自的闭包与 harness 独立）。若产品接入时只需要一份实现，
产品实现已改用本条（见「转写面」的产品接入条）；`epub-metadata` 里那份 MediaTypes 只作该案例自己的证据实现。

## 转写面（重要）

闭包实测 **3 文件 / 480 行**（102 + 73 + 305，与派单 triage 的 `includeLoc=480` 一致），
但**只有被 `MediaTypes` 真正消费的声明全部转写**，`StringUtil.java` 按步 11b 做**闭包子集转写**：

> **产品归属（Lead 2026-11-28 第二次裁定，取代上一条）**：本条实现**已成为产品唯一真源**——
> `harmony/entry/src/main/ets/lib/epublib/MediaTypes.ets` 与 `src/store-only/mediaTypes.ts` **逐字节相同**
> （sha256 `47a16214…`、`diff -q` 无差异）；`EpubBookAssembler.ets` 的内联 20 项表与内联 `determineMediaType` 已删除，
> 改调 `MediaTypes.getMediaTypeByName` / `MediaTypes.determineMediaType`。`lib/epublib/Epublib.ets` 的窄 `MediaType`
> （只有 name/defaultExtension、`toString()` 恒为 string）**保留并加注来源**，因为它被 `EpubFile.ets:102` 的
> `must(...).toString().indexOf("htm")` 消费，换成本条类型会让该文件报 ArkTS「Object is possibly 'null'」，
> 而该文件不在本卡写域；两种类型之间的转换只有 `EpubBookAssembler.toEpubMediaType` 一处。
>
> **产品可达性探针**（`--include-oh-modules`，646 → 647 模块 / 648 文件）：`arktsErrors=0`、`warnArktsErrors=0`、
> `pass=true`、`errors=[]`、`hvigorExitCode=0`。
>
> 内联表被删掉的是**有损副本**：每个类型只留 1 个扩展名（JPG 缺 `.jpeg`，XHTML 靠特判补 `.html/.xhtml`）。
> 39 条输入语料对拍旧表与新表，**唯一差异是 `.jpeg`**（`book.jpeg` / `cover.JPEG`：旧 `application/octet-stream`
> → 新 `image/jpeg`，即上游行为），其余扩展名、大小写、点号前缀、目录前缀、未知/空串/无扩展名全部一致。
> 现在**真正进产品**的 golden 断言：表顺序与 20 名反查、23 个扩展名正查（含 `.jpeg`）、大小写、点号前缀、
> 目录前缀、未知/空串/null → UNKNOWN、UNKNOWN 兜底；**未进产品**：`extensions/getExtensions`、`equals/hashCode`、
> `isBitmapImage/isImage`（产品侧目前无消费者，且 `Resource.mediaType` 走的是窄领域模型）。

| 闭包文件 | 行数 | 转写面 | golden 覆盖 |
|---|---|---|---|
| `domain/MediaTypes.java` | 102 | **全转**：20 个 `MediaType` 常量、`mediaTypes` 数组、`mediaTypesByName`、`isBitmapImage`、`isImage`、`determineMediaType`、`getMediaTypeByName` | s1–s9 |
| `domain/MediaType.java` | 73 | **全转**：`getName` / `getDefaultExtension` / `getExtensions` / `hashCode` / `equals` / `toString`，3 个构造器合并为 1 个 | s6、s9 |
| `util/StringUtil.java` | 305 | **子集**：只转 `isEmpty` 与 `endsWithIgnoreCase`（`determineMediaType` 的唯一依赖）；**其余 14 个公开声明不转**（`collapsePathDots` / `isBlank` / `formatHtml` 等） | s7 只覆盖这 2 个；其余由既有 `epub-string-util` 覆盖，**本案不声明它们有 golden** |

未纳入 golden 覆盖、必须登记为**证据缺口**的部分：

| 缺口 | 原因 | 影响面 |
|---|---|---|
| `StringUtil` 的另外 14 个公开方法 | 本案只消费 `endsWithIgnoreCase` | 不声明有覆盖（见 `cases/epub-string-util`；`epub-metadata` 另覆盖 7 个） |
| `toLowerCase()` 的 locale 依赖 | Java 用默认 locale，TS 用 Unicode 默认映射；土耳其语等 locale 下 `I/ı` 会分叉 | golden 只在默认 locale 下产出 |
| `mediaTypesByName` 被外部改写后的行为 | 上游 `determineMediaType` 遍历 map 的 values，本案遍历数组（见「偏差与未转面」） | 只影响外部写入 map 的场景，切片内无此写入 |
| `new MediaType(name, null)` 这类 null `defaultExtension` 构造 | 上游形参是 `String`，null 可传但会污染扩展名集合 | 未取证 |
| `getExtensions()` 返回集合的可变性 | Java 是可写 `Collection` 视图，TS 是数组；只取证了「引用同一性」，未取证「向集合加元素后表的反应」 | 未取证 |

## 范围

| 项 | 值 |
|---|---|
| 上游 | `:modules:book` 的 `me.ag2s.epublib.domain.MediaTypes`（102 行）+ `MediaType`（73 行）+ `util.StringUtil`（305 行，纯 `java.*`） |
| 闭包 | `closureMode=minimal`：3 文件 / `includeLoc=480` / `coupledLoc=0` / `manualExtractions=0` / `unresolved` 只有 `java.util`·`java.io` 的外部符号（派单 triage 实测；本次由 `prepare.mjs` 按同一 3 文件重建，未重跑 `extract-closure`） |
| 边界 stub | **0**（无第三方库、无 Android 依赖、无自研耦合） |
| harness | `harness/Main.java`（313 行，纯 Java；`gen-golden --lang jvm` 走 javac 通道：`compilePasses=["javac"]`、`javaFiles=4`、`kotlinFiles=0`、`runs=2`、`stable=true`） |
| 场景 | 9 个 / **368 项** |
| 转写产物 | `src/mediaTypes.ts`（188 行）+ `src/replay.ts`（248 行） |
| 期望数字 | fidelity **100%（368/368 项、9/9 场景、0 MISSING）**；adapt 残留 **0**；`case.ts` **pass=true counts={pass:5,warn:0,fail:0,skip:0}** |

### 场景清单（逐项枚举，不是挑样例）

| 场景 | 项数 | 覆盖内容 |
|---|---|---|
| `s1_table_registry` | 43 | 20 项逐项枚举 `name / defaultExtension / extensions 顺序`，并断言「数组第 i 项就是第 i 个常量」+ `LinkedHashMap` 插入序等于数组序（value 同一性） |
| `s2_determine_by_extension` | 24 | 正查：23 个「类型 × 扩展名」对逐个建文件名再查，断言命中**同一实例** |
| `s3_by_name_reverse` | 27 | 反查：20 个 MIME 名逐个查回同一实例；再打 7 个未知 / 大小写 / 带 `;charset` / 前后空格 |
| `s4_case_and_dot_prefix` | 32 | 大小写混合、点号前缀（`.jpg`）、无点（`html`）、目录前缀、中文名、后缀边界 |
| `s5_unknown_and_no_extension` | 22 | `.txt`/`.zip`/`.htmlx`/无扩展名/`""`/`"   "`/`.`/`..`/反斜杠/尾空格/前导空格——全部落到 UNKNOWN 并打印 `isUnknown` |
| `s6_multi_extension_same_type` | 22 | 同名多扩展名（XHTML `.htm/.html/.xhtml`、JPG `.jpg/.jpeg`）映射到同一实例 + 3 种构造器形态 + 自定义类型不进静态表 |
| `s7_empty_null_primitives` | 18 | `determineMediaType(null/"")`、`getMediaTypeByName(null/"")`、`endsWithIgnoreCase` 的 14 组 null/空串原语（含 `null + "" → true`） |
| `s8_image_predicates` | 44 | `isBitmapImage` / `isImage` 对 20 项逐个 + null + 同名不同实例（证明是身份判定不是名字判定） |
| `s9_value_object` | 136 | `getName/getDefaultExtension/getExtensions/hashCode/toString` 逐项 + `equals` 语义（自身 / 同名新实例 / 异名 / null / 字符串）+ `name=null` 的 `hashCode=0` 与 `equals` NPE + 中文 MIME 的 `String.hashCode` + 传入集合的引用同一性 |

## 上游行为事实（照抄，不「修好」）

1. **`determineMediaType(null)` 返回 `UNKNOWN` 而不是 `null`**：`StringUtil.endsWithIgnoreCase` **先判 suffix 是否为空**，
   而 `MediaTypes.UNKNOWN` 的扩展名正是 `""`，所以任何 `source`（含 null）都会在遍历到 UNKNOWN 时命中。
   上游 Javadoc 写的是「Null of no matching extension found」，与实现不符——本案照抄实现（PIPELINE 硬性规则 7），
   由 `s7` 的 `determine(null)=application/octet-stream|isUnknown=true` 固定。
2. **`MediaType.equals(Object)` 在 `name == null` 时抛 NPE**（`name.equals(...)`），而 `hashCode` 对同一对象返回 0。
   `s9` 用 `throws:NullPointerException` 与 `nullName.hash=0` 两条一起固定。
3. `toString()` 直接返回 `name`，因此 `name=null` 时返回 null（`s9` 打 `nullName.toString=<null>`）。

## 判据交互（ROI v3 与两道闸）

| 闸 | 实测 | 结论 |
|---|---|---|
| 门 A（自动转写）`coverage ≥ 0.30 ∧ autoLines ≥ 40` | `autoLines = 0`（无自动通道） | **不过** → 不做自动转写承诺；本案是人工语义转写 + `javac` golden |
| 门 B（证据投资）`body ≥ 80 ∧ evidenceCost/body ≤ 2.0 ∧ stubFiles ≤ 2×includeFiles` | body 480、stubFiles 0 ≤ 2×3 | **通过** |
| 3c 外部库可行性 | `unresolved` 只有 JDK `java.util`/`java.io`，无三方语义库 | **未命中** |
| 3d 自研耦合 | `manualExtractions=0`、`coupledLoc=0`、无 `object`/Room/Koin | **未命中** |

## 偏差与未转面（内部实现，行为已由 golden 固定）

1. **3 个构造器合并为 1 个**：ArkTS 不支持重载；`constructor(name, defaultExtension, extensions = null)`，
   第 3 参缺省等价上游 2 参构造器（`extensions = [defaultExtension]`），传数组等价 `String[]` 构造器。
2. **`determineMediaType` 遍历 `mediaTypes` 数组**，上游遍历 `mediaTypesByName.values()`。
   本静态表下两者顺序与内容一致（`s1` 的 `byName.order[i]|sameValue=true` 20 项固定了这一点）；
   仅当外部改写 map 时才有差异。
3. **`getMediaTypeByName` 显式挡 null**：上游 `LinkedHashMap.get(null)` 返回 null，TS `Map.get` 返回 undefined，
   两者都归成 null（`s3`/`s7` 固定）。
4. **构建名字索引时跳过 `name == null`**：上游会把 null 当 key 放进 map，但静态表 20 项全非 null，行为不可观测。
5. **`LinkedHashMap` → ES `Map`**：ES Map 保留插入序，`s1` 的 `byName.order[*]` 逐项断言顺序。
6. **`equals` 的 NPE 用导出类 `NullPointerException extends Error`（空消息、`name = "NullPointerException"`）表达**，
   与 Java 的 `java.lang.NullPointerException`（无自定义消息）同形；`replay.ts` 的 `javaClassName()` 先按 `instanceof` 取类名、
   再退回按 message 末段还原。golden 侧比较的仍是 `throws:NullPointerException` 这一字符串（改载体前后 golden/actual 逐字节不变）。

## 复现

```bash
APK2HAP_BIN=${APK2HAP_BIN:-$HOME/.local/bin/apk2hap}   # 工具为全局 CLI，仓内无副本
cd /mnt/d/Project/legado-with-MD3/harmony                    # 单步命令的相对路径以 harmony 为根

# 全量（prepare → golden → replay → fidelity → adapt）
"$APK2HAP_BIN" case --case "/mnt/d/Project/legado-with-MD3/harmony/cases/epub-media-types" \
  --refs /mnt/d/Project/legado-with-MD3/harmony/.tmp-work/refs --timeout 180000 --json
# 期望：pass=true counts={pass:5,warn:0,fail:0,skip:0}

# 单步
node cases/epub-media-types/prepare.mjs --refs /mnt/d/Project/legado-with-MD3/harmony/.tmp-work/refs
"$APK2HAP_BIN" gen-golden --lang jvm \
  --src <refs>/epub-media-types/closure --main <refs>/epub-media-types/closure/Main.java \
  --out out/case/epub-media-types/golden --json
node --experimental-strip-types cases/epub-media-types/src/replay.ts > out/case/epub-media-types/actual.json
"$APK2HAP_BIN" verify-fidelity --golden cases/epub-media-types/golden.json \
  --actual out/case/epub-media-types/actual.json --json
"$APK2HAP_BIN" adapt-arkts --src cases/epub-media-types/src/store-only \
  --out out/case/epub-media-types/ets --ets --report out/case/epub-media-types/logs/adapt-report.json --fail-on-residual

# 切片门禁（仓库根执行）
node harmony/scripts/gate-harmony-slice.mjs --case epub-media-types \
  --refs /mnt/d/Project/legado-with-MD3/harmony/.tmp-work/refs --json
```

工具为全局 CLI，仓内无副本；外部语料需 `APK2HAP_CODE_ROOT` 指向自造数据根（详见 `docs/facts/apk2hap-tool-feedback.md` P0-1）。

> `--refs` 指向**已存在**的目录；指向不存在的目录时 `case.ts` 会把 prepare/golden 判成 `SKIP`
> 并因缺少 `cases/epub-media-types/golden.json` 让 fidelity 失败。
> 复算一致性：`prepare.mjs` 重现同一份 3 文件闭包，重跑 `gen-golden` 产出的 `golden.json` sha256
> 与入库值逐字节一致（`2eda9dac2c36…`）。

## 固定产物（sha256）

| 文件 | 行数 | sha256 |
|---|---|---|
| `golden.json`（单行 JSON，9 场景 / 368 项，17958 字节） | 1 | `2eda9dac2c3674a48280fad97ce6706dd6f9546dbabda72ffcfddeade3a10804` |
| `actual.json`（单行 JSON，17957 字节） | 0 | `e5bfb4b19ee6a4b28dcf26cf6522e43252c0770bf243a6bc584d99c87caeaa06` |
| `harness/Main.java` | 313 | `35b469907dc3515bfcf6d16f6b18cbc6c14f7c14ca89b949da7de1a6ae00b679` |
| `src/mediaTypes.ts`（= `src/store-only/mediaTypes.ts`） | 188 | `47a16214e84ea3de6346f677e79367055a01ec01fc231c6ac47bde4cd858e711` |
| `src/replay.ts` | 248 | `c6204b038ac9bcba066ffd7764f7b1c4308827823eb934bb5a073c8c6c962403` |
| `prepare.mjs` | 63 | `4864fe976e8dcfb881475822e4ecad13ff86ded871fa81633c6d8dfeb2e9f227` |
| `case.json` | 118 | `a767c0462d19a406a70bf8a4f07ed066d83f65440cba4ed17dfdf581a8c7eb1a` |

## 踩过的坑（都已固化进 prepare / harness）

1. **harness 必须自己打外层方括号**：`gen-golden` 要求 stdout 是 `[{scenario,pages}]`；只拼 `{...},{...}` 会报
   `Unexpected non-whitespace character after JSON at position N`（第一次跑就撞到，位置正好在第一个 scenario 结束处）。
2. **JSON 转义别靠反斜杠叠层**：harness 的 `esc()` 用字符码（`0x22`/`0x5c`）构造转义，避免 Java 字面量里
   出现多层反斜杠；`s5` 的 `a\htm` 与 `   ` 就是靠它对转义与空白取证的。
3. **`ops_copy` 在 /mnt/d（NTFS）上会因 `METADATA_UNSUPPORTED` 拒绝发布**（元数据无法完整保留，nothing published）；
   入库 golden/actual 用 `cp` 完成（属 ops 未覆盖的域），并在这里登记。
4. **`adapt-arkts` 只喂 `src/store-only/`**：把 `replay.ts` 一起喂给 `--fail-on-residual` 会出假红
   （`replay.ts` 的 `interface Page` 会被算成 `inline-object-type`），故 `prepare.mjs` 只把转写主体复制进 store-only。
5. **`src/store-only/` 由 prepare 生成但按仓库惯例入库**：既有切片全部把 `src/store-only/*.ts` 入库，
   本案同样入库，两份文件 sha256 相同（`47a16214…`）。
6. **枚举对数是 23 不是 25**：20 个类型里 XHTML 占 3 个扩展名、JPG 占 2 个，其余各 1 个，
   `3+2+18=23`；`s2` 的 `determine.pairs=23` 把它写死，改表就会红。

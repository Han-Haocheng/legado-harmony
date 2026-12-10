# case: epub-assembly-family（modules/book epublib 批 B：Resources/Spine/Guide 装配族）

> **证据边界（先读这条）**：golden 由**库内上游真实** Java 源码（14 文件闭包 + harness，见下）经 `javac` 直接编译执行，
> 边界替身共两类：`android.util.Base64` 符号（data-URI 分支）与 `Resource` 的 Reader/InputStream 构造器 +
> `getReader` IO 面（裁剪替身，见「边界替身」节）。即便如此，golden 仍然只是「这批 Java 源在 JDK 27 上的等价物」，
> **不等于与原 Android 实现等价**：ART 的 `String.toLowerCase`（默认 locale）、`String.hashCode`、字符集默认值都不在本证据面内。
> 对外引用这句话必须一起带上。

## 上游与闭包

- 上游：`modules/book/src/main/java/me/ag2s/epublib`（`UPSTREAM.lock` pin `2e2c63c3a7d2`；被读文件与 pin blob 逐字节一致，
  本批 14 文件逐文件 `git show <pin>:<path> | sha256sum` 与工作副本对照全部 SAME，2026-12-11 实测）。
- 闭包 = **14 文件 / 2,186 行**（prepare.mjs 实测 files=14 / totalLines=2186；harness 1 文件另计）：
  - 装配族本体：`Resources` / `Spine` / `SpineReference` / `Guide` / `GuideReference`
  - 引用族（消费面）：`TableOfContents` / `TOCReference` / `TitledResourceReference` / `ResourceReference` / `Resource`
  - 类型表：`MediaType` / `MediaTypes`；util：`StringUtil`；`Constants`
- **拆分裁定（为什么不是 EpubBook 入口）**：`extract-closure --entry EpubBook.java` 实测 26 文件 / 5,727 行
  （includeLoc 4,926 / coupled 801），**超单 case 上限**；EpubBook 经 Metadata 拖入 Author(88)+Relator(1,143)+Date(112)+Identifier(133)
  链。按「方法族拆子 case」裁定：本批 = Resources+Spine+Guide 装配族（14f/2,186L ≤ 16f/4,100L）；
  **EpubBook 本体登记在「未覆盖清单」**，等 Metadata 族切片后另批。
- **3b 去污染**：闭包内无 `tools/`、无 `cases/` 路径；prepare 每次重建闭包并显式删除 `.src-manual`
  （stub 只经 `--manual-extractions` 落到 gen-golden 的临时副本）。
- **3c 外部库可行性闸**：外部符号族 = `java.io` / `java.util` / `java.util.regex` / `android.util.Base64(1)`，
  全部 JDK 标准库 + 1 个 Android 符号（符号语义 = 标准 RFC 4648 base64，替身可信）；无 Gson/OkHttp/jsoup 语义库，闸**通过**。
  本批无 xmlpull/DOM 面（XmlStreamReader IO 链在闭包内被裁剪，见下），**无外移项**。
- **3d 自研耦合闸**：manualExtractions=1（<8）、无 object 单例 / Room / KoinComponent 行为需求；coupledLoc=0（IO 链裁剪后），闸**通过**。

## 边界替身（两类，行为等价 / 零触达裁剪）

| 替身 | 上游位置 | 做法 | 等价依据 | 失效范围 |
|---|---|---|---|---|
| `android.util.Base64` 符号 | `Resources.java:3(import)/329(decode 调用)` | `manual-extractions` 内联 `android/util/Base64.java` stub：`decode(String,int)` 委托 `java.util.Base64.getDecoder()`；**import 不删**（与 epub-toc-domain 的 Build 替身不同，Base64 的 import 必须保留） | 上游 data-URI 输入是无空白标准字母表 base64；JDK decoder 与 android.util.Base64.DEFAULT 在该输入域逐位等价 | 含空白/URL-safe/带 padding 变体的 base64 输入；非 DEFAULT flags |
| `Resource` IO 面裁剪 | `Resource.java:75(Reader ctor)/95(InputStream ctor)/getReader` | prepare 用 `trimCtor`/`trimBlock` 把三个 IO 方法体换成同签名 `throw new IOException("trimmed IO surface")`，并删 `IOUtil` import（XmlStreamReader/BOMInputStream/ByteOrderMark/IOConsumer/XmlStreamReaderException/IOUtil 六文件随之出闭包，-3,162 行） | **零场景触达**：harness 10 场景不构造 Reader/InputStream Resource、不调 getReader；被测行为面为空集，替身后恒等 | 任何未来需要 IO 真实行为的场景（须先过 3c 重评）；`Resource(Reader/InputStream)` 构造器签名本身保留（throws 契约不变） |

## 九阶段读数（2026-12-11 实测，cwd=仓根，工具 apk2hap-cli@0.2.1）

| 阶段 | 命令 | 读数 |
|---|---|---|
| 1 判栈 | 上游栈已由批 A port --stages analyze 实测（同一上游树，stackGate pass=true、route=source-translate、confidence=high） | 复用批 A 结论；本批无新增 blockers |
| 2 闭包 | `apk2hap extract-closure --entry Resources.java --closure-mode minimal`（规模核对用；实际闭包 = prepare.mjs 14 文件清单） | 13 文件 / 3,835 行（含 XmlStreamReader 链 3,162 行）；裁剪后 14 文件 / **2,186 行**（含 Base64 stub 前 13 源文件 + harness 外的 Constants） |
| 3 分诊 | triage-boundary 无候选（Java 树不进 .kt 漏斗，#130 实测教训）；入口按 extract-closure include 清单取 | 装配族 = Resources/Spine/Guide 本体 + 9 个闭包依赖文件；**禁 basename 猜**（本轮全部 `git show pin:path` 核对） |
| 4 边界 stub | `--manual-extractions`（version 1，1 stub + 0 replacement）+ prepare 内 getReader/ctor 裁剪 | javac 0 未解析；16 javaFiles 全过（16 = 14 闭包 + Main + stub） |
| 5 golden | `apk2hap gen-golden --lang jvm --src <closure> --main <closure>/Main.java --manual-extractions cases/epub-assembly-family/manual-extractions.json --out out/case/epub-assembly-family/golden --json` | exit 0、`stable=true`、`runs=2`（javac 纯 Java）、javaFiles=16 |
| 6 harness | `harness/Main.java`（10 场景，无时间戳/随机/绝对路径/Iterator 序） | 10 场景 / 111 项 |
| 7 转写 | `src/epubAssemblyFamily.ts`（类/字段/方法名逐字对齐；12 类 + javaStringHash/javaHashMapOrder 模拟器） | 10 场景逐条对应 |
| 8 重放 | `node --experimental-strip-types cases/epub-assembly-family/src/replay.ts > actual.json` | JSON 数组 10 场景 / 111 项 |
| 9 保真 | `apk2hap verify-fidelity --golden cases/epub-assembly-family/golden.json --actual out/case/epub-assembly-family/actual.json --json` | **verdict=PASS、fidelityPct=100、sameItems=111/111、sameScenarios=10/10、missingScenarios=0、noItems=false** |
| 10 适配 | `apk2hap adapt-arkts --src cases/epub-assembly-family/src/store-only --out out/case/epub-assembly-family/ets --ets --fail-on-residual` | 扫描 1 文件、**残留 0 处**、rc=0 |
| 11 diff | `apk2hap diff-gate --before cases/epub-assembly-family/src/store-only --after out/case/epub-assembly-family/ets --json` | typeOnly 0 / importPath 0 / needsReview 0 / cannotPair 0 |

## 覆盖面（本 case 覆盖 / 不覆盖）

**覆盖**（golden 逐项断言，111 项）：

| 上游声明 | 场景 |
|---|---|
| `Resources.add` + `fixResourceId`（blank id 从 href 派生 substringBeforeLast/AfterLast、非法首字符 `item_` 前缀、重复 id 自增 item_N） | s1 |
| `containsId`（blank/null false） | s1 |
| `fixResourceHref` + `createHref`（blank href 自动 image_N/item_N + 默认扩展名；冲突自增；no-href-no-mediatype 抛 IAE） | s2 |
| `getById`（blank/null）/`getByHref`（fragment 剥离 + data-URI 分支 + 普通回退）/`getByIdOrHref`/`getByProperties`/`remove`/`isEmpty`/`size` | s3 |
| `notContainsByHref`/`containsByHref`（fragment 剥离、blank/null 语义） | s4 |
| `findFirstResourceByMediaType`（实例 + 静态 + 空集 + miss）/`getResourcesByMediaType(s)`（含 null 入参）/`getAllHrefs` | s5 |
| `getByHref` 的 data-URI 全链（mediaType 解析 + Base64 解码 + size/id 语义） | s6 |
| `Spine(TableOfContents)`/`Spine(List)`/`Spine()` 构造族、`getResource`（越界 null）、`findFirstResourceById`（blank/null -1）、`addSpineReference`/`addResource`、`getResourceIndex`（Resource/href/blank/null）、`SpineReference.isLinear/setLinear`（默认 true）、`setTocResource/getTocResource` | s7 |
| `Guide`：`getReferences/setReferences`、cover 缓存三态（NOT_FOUND/-2 重建）、`setCoverReference`（置顶 + 置换）、`setCoverPage`、`getCoverPage`、`addReference`、`getGuideReferencesByType`（大小写不敏感）、`GuideReference` 类型常量表 + type 小写归一（blank→""→null、null→null） | s8 |
| `TableOfContents`：`addSection(Resource, String[])`（建树/同名复用）、`addTOCReference`、`getAllUniqueResources`（href 去重保序）、`size`/`calculateDepth`、`TOCReference.getChildren` 默认空表、`getCompleteHref`（fragment 面）、`addSection` 空树 | s9 |
| 装配消费面交叉检索：Resources ↔ Spine ↔ TOC ↔ Guide 的 id/href/cover 互查（EpubBook `getContents` 的去重可达序，无 Metadata 等价） | s10 |

**不覆盖（必须登记的证据缺口）**：

| 缺口 | 原因 | 影响面 |
|---|---|---|
| `EpubBook` 本体（323 行：addSection 族 / generateSpineFromTableOfContents / metadata 面 / getContents 本体） | extract-closure 26 文件 / 5,727 行超上限（Metadata→Author→Relator 1,143 行链）；按方法族拆子 case 裁定另批 | **本端 `Epublib.ets` 的 EpubBook 类段不由本批声明替换**；等 Metadata 族切片后由该批覆盖 |
| `Metadata` / `Author` / `Relator` / `Date` / `Identifier` | 同上（EpubBook 闭包连带）；Relator 1,143 行已由 cases/epub-relator 覆盖枚举表 | 引用该 case |
| `Resource.getReader` / `Resource(Reader,href)` / `Resource(InputStream,href)` 的编码探测行为 | IO 链裁剪替身（上表）；XmlStreamReader 行为属 epub-bom 已证/未来切片 | TS 版按同签名 throw；`Resource.getData/setData/getSize` 面已转写 |
| `Resource(String href)` / `Resource(byte[],MediaType)` 单独构造重载 | TS 主构造是 5 参主形式；2 参重载在 Java 侧仅做转发（determineMediaType + 空 data），其行为已经被 s1（href→mediaType 推断）与 s2（空 data + mediaType）间接覆盖；dedicated 场景不再单列 | TS 侧如需 1/2 参重载按主构造等价展开 |
| `Resource.hashCode` / `Serializable` / `serialVersionUID` | JVM identity 语义会让 runs=2 不稳定（同 epub-toc-domain 口径） | TS 版未实现，不要假定存在 |
| `Resources.set(Map)` / `addAll` 独立场景 | `set(Collection)` 分支在 TS 已实现；Map 分支的 resourcesById 重建序依赖 HashMap 模拟器（已实现），未设独立断言场景（10 场景预算内优先高频消费面） | 引用时按实现读 TS，不按 golden 宣称 |
| `PackageDocumentReader` / `NCXDocumentV2/V3` / `EpubWriter` | 不在本批族（#130 拆分建议②③，各自先过 3c） | 后续批 |

## 转写面（重要）

**闭包子集转写**（s-tier 步 11b）：只转被测主体（装配族 + 引用族 + 类型表 + StringUtil 消费面）。
闭包内其余**未转写、无 golden 覆盖**，逐条列出：

| 未转文件 | 理由 |
|---|---|
| `util/IOUtil.java`（959 行） | IO 面已被裁剪替身剥离出闭包（`-3,162 行` 六文件链）；无被测行为 |
| `util/commons/io/XmlStreamReader.java`（819 行）/ `BOMInputStream.java`（383 行）/ `ByteOrderMark.java`（203 行）/ `IOConsumer.java`（59 行）/ `XmlStreamReaderException.java`（139 行） | 同上；BOM/编码探测行为已由 cases/epub-bom 覆盖 |
| `Constants.java` | 只消费 `FRAGMENT_SEPARATOR_CHAR`（已转写为同值常量）；`DEFAULT_TOC_ID` 未消费不转 |

## 差异登记（arkts-three-layer-spec §5）

- **内部实现差异（语义等价，均已实测对拍）**：
  - **HashMap 迭代序模拟器**：`Resources` 的 `resources` 是 Java `HashMap`，`values()/keySet()` 遍历序 ≠ 插入序。TS 侧用
    `javaStringHash`（JDK `String.hashCode` 32 位有符号）+ `javaHashMapOrder`（容量 16 起、负载 0.75、
    **桶下标用 JDK8+ 扰动 hash `h ^ (h>>>16)`**，桶内按插入序）精确模拟。**第一版模拟器漏了扰动函数**，
    javac 实测 4 键序不符后修正 —— 这是本轮 fidelity 96.4% → 100% 的根因。失效范围：同桶链 ≥8 触发红黑树化（本切片每桶 < 8）；
    `HashMap` resize 后链表拆分再混序（本切片键数 ≤ 5 不触 0.75 负载扩容……4 键容量 16 阈值 12，5 键亦 12，均不扩容）。
  - `Map.forEach` 无法提前返回 → `determineMediaType` 用 for-of values()（同 epub-toc-domain 口径）。
  - `getChildren()?.orEmpty()` → `?? new Array<TOCReference>()`。
  - `Arrays.asList(mediaTypes).contains`（MediaType.equals 按 name 相等）→ TS `indexOf`（同一 MediaType 实例常量表，=== 语义等价；已由 s5 对拍证明）。
  - `references.add(0, ref)` → `unshift`。
- **C 类替身**：仅「边界替身」表中的 `android.util.Base64` 与 IO 面裁剪两条，可证/失效范围已写明。

## 与本端自建实现的关系（替换即删除）

本切片是 epublib 批 B 的证据基座，对应面：`entry/src/main/ets/lib/epublib/Epublib.ets` 的
**`SpineReference`(:221) / `Spine`(:230) / `GuideReference`(:262) / `Guide`(:271) / `Resources`(:288)` 类段
（自建合并实现的装配族，约 130 行）**。`EpubBook`(:318) 类段不在本批替换面（见未覆盖清单第 1 条）。

**替换不到的部分不删**：

- `Epublib.ets` 的 `MediaType`(:19) / `Resource`(:33) / `ResourceReference`(:59) / `TitledResourceReference`(:80) /
  `TOCReference`(:118) / `TableOfContents`(:149) 类段由批 A（cases/epub-toc-domain）声明替换面，本批不重复登记；
- 产品接线（`EpubBookAssembler` / `EpubFile` / `EpubBookParser` 切换消费面与删除对应类段）由**后续接线批统一做**
  （用户已定：接线也走执行代理 PR，不归 Lead），**本 PR 不碰 entry/**。

**删除：无**（证据基座批，接线批统一删旧）。

## 复现（golden 复算）

```bash
# cwd = 仓根（.refs 不存在时先跑 prepare；case runner 用法 = apk2hap case --case <id>）
mkdir -p .refs/epub-assembly-family
node cases/epub-assembly-family/prepare.mjs --refs .refs/epub-assembly-family
$HOME/.local/bin/apk2hap gen-golden --lang jvm \
  --src .refs/epub-assembly-family/closure \
  --main .refs/epub-assembly-family/closure/Main.java \
  --manual-extractions cases/epub-assembly-family/manual-extractions.json \
  --out out/case/epub-assembly-family/golden --json
node --experimental-strip-types cases/epub-assembly-family/src/replay.ts > out/case/epub-assembly-family/actual.json
$HOME/.local/bin/apk2hap verify-fidelity \
  --golden cases/epub-assembly-family/golden.json \
  --actual out/case/epub-assembly-family/actual.json --json
```

golden sha256 前 12 位：`a7bb1e24d30b`（10 场景 / 111 项）。

## 未验证项

- **产品构建 / reach 由 Lead 攒批**：本 PR 未跑 hvigor / reachability-probe（批次验证口径：批次内只做 golden/fidelity 自验）。
- golden 只证明「上游 Java 源在 JDK 27 的等价物」，ART 默认 locale 的 toLowerCase、字符集默认值不在证据面（README 首节）。
- `entry/` 产品接线与旧实现删除不在本 PR（接线批统一做）。

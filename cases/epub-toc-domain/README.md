# case: epub-toc-domain（modules/book epublib 批 A 首切片：TableOfContents 目录树领域模型）

> **证据边界（先读这条）**：golden 由**库内上游真实** Java 源码（15 文件闭包，见下）经 `javac` 直接编译执行，
> 唯一的边界替身是 `android.os.Build` 符号与 `BOMInputStream` 的 SDK_INT 分支（见「边界替身」节）。
> 即便如此，golden 仍然只是「这批 Java 源在 JDK 27 上的等价物」，**不等于与原 Android 实现等价**：
> ART 的 `String.toLowerCase`（默认 locale）、`String.hashCode`、字符集默认值都不在本证据面内。
> 对外引用这句话必须一起带上。

## 上游与闭包

- 上游：`modules/book/src/main/java/me/ag2s/epublib`（`UPSTREAM.lock` pin `2e2c63c3a7d2`；被读文件与 pin blob 逐字节一致，静态校验 `node scripts/upstream-pin.mjs` OK）。
- 闭包 = `extract-closure --closure-mode minimal` 实测 **16 文件 / 4,079 行**（含后补的 `Constants.java` 与
  `util/commons/io/ProxyInputStream.java`；工具首抽 15 文件 3,846 行，javac 实测补齐后 16 文件）：
  - 领域：`TableOfContents` / `TOCReference` / `TitledResourceReference` / `ResourceReference` / `Resource` / `MediaType` / `MediaTypes`
  - util：`StringUtil` / `IOUtil` / `BOMInputStream` / `ProxyInputStream` / `ByteOrderMark` / `IOConsumer` / `XmlStreamReader` / `XmlStreamReaderException`
  - `Constants`
- `includeLoc=3463 / coupledLoc=383`（Resource 的 XmlStreamReader 字段类型）/ `unresolved` 全部 `kind=external`（java.* + android.os.Build）/ `manualExtractions` 1 条（android.os.Build）。
- **3b 去污染**：闭包内无 `tools/`、无 `cases/` 路径；prepare 每次重建闭包并显式删除 `.src-manual`（stub 只经 `--manual-extractions` 落到 gen-golden 的临时副本）。
- **3c 外部库可行性闸**：外部符号族 = `java.io 33 / java.util 22 / java.net 5 / java.nio 5 / java.text 1 / android.os 1`，全部 JDK 标准库 + 1 个 Android 符号；无 Gson/OkHttp/jsoup 语义库，闸**通过**。
- **3d 自研耦合闸**：`manualExtractions=1`（<8）、无 object 单例 / Room / KoinComponent 行为需求；`coupledLoc/includeLoc=383/3463=0.11`（<5 预警线），闸**通过**。

## 边界替身（唯一，行为等价）

| 替身 | 上游位置 | 做法 | 等价依据 | 失效范围 |
|---|---|---|---|---|
| `android.os.Build` 符号 + SDK_INT 分支 | `BOMInputStream.java:22(import)/161(分支)` | `replacements` 把 `if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N)` 改为 `if (false)`，`import android.os.Build;` 删除；另给 `android/os/Build.java` 符号 stub 供 XmlStreamReader 编译 | `List.sort` 与 `Collections.sort` 自 JDK 9 起同为 TimSort，语义恒等；JDK 27 上「直接排序」与「SDK_INT>=N 才排序」不可区分 | 若上游在 `<N` 分支另有行为（当前没有），或运行时 JDK <9（不在支持面） |

## 九阶段读数（2026-12-11 实测，cwd=仓根，工具 apk2hap-cli@0.2.1）

| 阶段 | 命令 | 读数 |
|---|---|---|
| 1 判栈 | `apk2hap port --src <upstream> --stages analyze --json` | stackGate pass=true、route=source-translate、confidence=high、blockers=`modules:rhino/baselineprofile`（不涉本案） |
| 2 闭包 | `apk2hap extract-closure --root <upstream> --entry .../TableOfContents.java --closure-mode minimal` | 16 文件（含 javac 兜底补入的 Constants/ProxyInputStream）、includeLoc 3463、closureSha256 前 16 `d71a1b4a6f58c5af` |
| 3 分诊 | `apk2hap triage-boundary --root <upstream> --json`（+ 3c/3d 手工核算） | 候选表为空（Java 文件不进 .kt 漏斗）；入口按闭包规模与消费面从 epublib 文件清单取：`domain/TableOfContents.java`（264 行，上游目录树算法唯一真源，本端 `lib/epublib/Epublib.ets` 自建同名合并实现待删） |
| 4 边界 stub | `--manual-extractions`（version 1，1 stub + 2 replacements） | kotlinc 阶段 0 未解析；javac 通过 |
| 5 golden | `apk2hap gen-golden --lang jvm --src <closure> --main <closure>/Main.java --manual-extractions cases/epub-toc-domain/manual-extractions.json --out out/case/epub-toc-domain/golden --json` | exit 0、`stable=true`、`runs=2`（javac 纯 Java）、`javaFiles=18` |
| 6 harness | `harness/Main.java`（12 场景，无时间戳/随机/绝对路径） | 12 场景 / 67 项 |
| 7 转写 | `src/epubTocDomain.ts`（类/字段/方法名逐字对齐） | 12 场景逐条对应 |
| 8 重放 | `node --experimental-strip-types cases/epub-toc-domain/src/replay.ts > actual.json` | JSON 数组 12 场景 / 67 项，同一 scenario 单 pages 追加 |
| 9 保真 | `apk2hap verify-fidelity --golden out/case/epub-toc-domain/golden/golden.json --actual out/case/epub-toc-domain/actual.json --json` | **verdict=PASS、fidelityPct=100、sameItems=67/67、sameScenarios=12/12、missingScenarios=0、noItems=false** |
| 10 适配 | `apk2hap adapt-arkts --src cases/epub-toc-domain/src/store-only --out out/case/epub-toc-domain/ets --ets --fail-on-residual` | 扫描 1 文件、**残留 0 处**、rc=0 |
| 11 diff | `apk2hap diff-gate --before cases/epub-toc-domain/src/store-only --after out/case/epub-toc-domain/ets --json` | typeOnly 0 / importPath 0 / needsReview 0 |

## 复现（golden 复算）

```bash
# cwd = 仓根（.refs 不存在时先跑 prepare）
node cases/epub-toc-domain/prepare.mjs --refs .refs/epub-toc-domain
$HOME/.local/bin/apk2hap gen-golden --lang jvm \
  --src .refs/epub-toc-domain/closure \
  --main .refs/epub-toc-domain/closure/Main.java \
  --manual-extractions cases/epub-toc-domain/manual-extractions.json \
  --out out/case/epub-toc-domain/golden --json
node --experimental-strip-types cases/epub-toc-domain/src/replay.ts > out/case/epub-toc-domain/actual.json
$HOME/.local/bin/apk2hap verify-fidelity \
  --golden out/case/epub-toc-domain/golden/golden.json \
  --actual out/case/epub-toc-domain/actual.json --json
```

golden sha256 前 12 位：`4882079944a1`（12 场景 / 67 项）。

## 覆盖面（本 case 覆盖 / 不覆盖）

**覆盖**（golden 逐项断言）：

| 上游声明 | 场景 |
|---|---|
| `TableOfContents()` / `getTocReferences` / `setTocReferences` / `addTOCReference` | s5 / s6 |
| `addSection(Resource, String path[, sep])` 与 `addSection(Resource, String[])`（建树、同名复用、占位 null、叶子 setResource） | s1 / s2 / s3 |
| `addSection(Resource, int[], prefix, sep)`（索引填充 + 自动编号标题） | s4 |
| `TOCReference` 构造族 / `addChildSection` / `setChildren` / `children` 默认空表 | s5 / s7 / s9 |
| `TitledResourceReference.getCompleteHref`（fragment 空白分支）/ `getFragmentId` / `getTitle` / `setTitle`（经构造） | s7 |
| `TitledResourceReference.getResource()` 的 title 写回副作用 / null 分支 | s8 |
| `setResource(r)` 清 fragmentId、`setResource(r, fragmentId)` | s9 |
| `TableOfContents.getAllUniqueResources`（href 去重保序、null resource 跳过、递归子层） | s10 |
| `size` / `calculateDepth`（空树 / 多层树） | s1 / s4 / s11 |
| `Resource` 的 id/title/href 存取、`MediaTypes.determineMediaType`（经 `Resource(String)` 构造） | s12 |

**不覆盖（必须登记的证据缺口）**：

| 缺口 | 原因 | 影响面 |
|---|---|---|
| `hashCode` / `equals` / `Serializable`（TableOfContents 族） | identity/JVM 语义会让 `runs=2` 不稳定（同 epub-bom 的 `hashCode` 缺口） | TS 版未实现，不要假定存在 |
| `Resource` 的 data/stream/Reader 面与 `XmlStreamReader` 编码探测 | IO 面不是本切片主体；`Resource(String href)` 构造不触 IO | TS 版 `getSize()` 恒 0 |
| `BOMInputStream` / `XmlStreamReader` / `ByteOrderMark` / `IOUtil` / `IOConsumer` / `XmlStreamReaderException` / `ProxyInputStream` 的行为 | 只作为编译闭包存在（Resource/BOM 的依赖）；行为面属 epub-bom 已证 / 未来切片 | 未转写、无 golden 覆盖 |
| `MediaTypes.isBitmapImage / isImage` 与全表逐项枚举 | 已由 `cases/epub-media-types` 368 项覆盖，不重复断言 | 引用该 case |

## 转写面（重要）

**闭包子集转写**（s-tier 步 11b）：只转被测主体（TableOfContents 族 + Resource 的 id/title/href 面 + MediaTypes 查表）。
闭包内其余文件**未转写、无 golden 覆盖**，逐条列出：

| 未转文件 | 理由 |
|---|---|
| `util/commons/io/XmlStreamReader.java`（818 行） | 编码探测 IO 面，不在被测主体；Resource 仅作字段类型引用（coupled 383 行的主体） |
| `util/commons/io/BOMInputStream.java`（383 行） | 同上；其 SDK_INT 分支替身见上表 |
| `util/commons/io/ProxyInputStream.java`（252 行） | BOMInputStream 的父类，纯 IO 委托 |
| `util/commons/io/ByteOrderMark.java`（202 行） | 已由 `cases/epub-bom` 覆盖 |
| `util/commons/io/IOConsumer.java`（59 行） / `util/commons/io/XmlStreamReaderException.java`（139 行） / `util/IOUtil.java` | 编译闭包，无被测行为 |
| `Constants.java` | 只消费 `FRAGMENT_SEPARATOR_CHAR`（已转写为同值常量） |

## 与本端自建实现的关系（替换即删除）

本切片是 epublib 批 A 的证据基座，对应面：`entry/src/main/ets/lib/epublib/Epublib.ets` 的
`TableOfContents` / `TOCReference` / `TitledResourceReference` / `ResourceReference` / `Resource` /
`MediaType` / `MediaTypes` 类（自建合并实现的目录树与引用族）。**替换不到的部分不删**：

- `Epublib.ets` 的 `Resources` / `Spine` / `Guide` / `EpubBook` / `SpineReference` 仍由装配层消费，
  其上游对应面（`Resources.java` / `Spine.java` / `Guide.java` 等）属后续批；
- 产品接线（`EpubBookAssembler` / `EpubFile` 切换消费面）由 Lead 在 m1int 统一做。

## 差异登记（arkts-three-layer-spec §5）

- **内部实现差异**：`Map.forEach` 无法提前返回，`MediaTypes.determineMediaType` 用 `for-of values()` 改写（语义等价：插入序遍历）；
  `getChildren()?.orEmpty()` Kotlin 空安全用 `?? new Array<TOCReference>()` 表达。
- **C 类替身**：仅「边界替身」表中的 `android.os.Build` 一条，可证/失效范围已写明。

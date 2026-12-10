# case: epub-epubbook（modules/book epublib 批 C：EpubBook 装配收尾 + 登记族消费面）

> **证据边界（先读这条）**：golden 由**库内上游真实** Java 源码（21 文件闭包 + harness）经 `javac` 直接编译执行，
> 边界替身共两类：`android.util.Base64` 符号与 `Resource` 的 Reader/InputStream 构造器 + `getReader` IO 面
> （零触达裁剪，见「边界替身」节）。golden 只是「这批 Java 源在 JDK 27 上的等价物」，**不等于与原 Android 实现等价**：
> ART 运行时的 locale 相关方法（如 toLowerCase）、JVM 字符串哈希、平台字符集默认值均不在本证据面（同批 A/B 证据边界口径）。
> 对外引用这句话必须一起带上。

## 上游与闭包

- 上游：`modules/book/src/main/java/me/ag2s/epublib`，`UPSTREAM.lock` pin `2e2c63c3a7d2`；
  本批被读文件与 pin blob 逐字节一致（2026-12-11 实测，口径同批 A/B）。
- 闭包 = **21 文件 / 4,328 行**（prepare.mjs 实测 files=21 / totalLines=4328；harness 与 Base64 stub 另计）：
  - 本批主体：`EpubBook`（323 行，全转写）
  - 登记族（消费面）：`Metadata` / `Author` / `Relator`（220 常量）/ `Date` / `Identifier`
  - 装配族（消费面，批 A/B 同源转写）：`Resources` / `Spine` / `SpineReference` / `Guide` / `GuideReference` /
    `TableOfContents` / `TOCReference` / `TitledResourceReference` / `ResourceReference` / `Resource` / `MediaType` / `MediaTypes`
  - util：`StringUtil` / `Constants` / `epub/PackageDocumentBase`（只消费 `dateFormat`）
- **拆分与规模裁定（超 16 文件参考线的说明）**：`extract-closure --entry EpubBook.java` 实测 26 文件 / 5,727 行
  （还漏 `Relator`——与 epub-metadata 坑 1 同款抽取器缺口，javac 才暴露）。EpubBook 的字段类型闭包
  （Metadata/Author/Relator/Date/Identifier + 装配族）**不可再缩根**：stub 内部语义类违反 s-tier 拆分条件 2
  （语义本体 stub 掉 = golden 自证）。裁掉 IO 链六文件（-2,562 行）后为 21 文件 / 4,328 行，
  仍超 #130 拆分建议的 ≤16f/4,100L 参考线约 5%——这是「EpubBook 收尾必须一次覆盖」与参考线冲突的实测结果，
  按「本批为批 A+B 已证类的消费面复证 + EpubBook 新增面」登记，不拆第二刀（拆了会互为依赖环）。
- **登记族行为面复用**：`Metadata`/`Author`/`Relator`/`Date`/`Identifier` 的**全量行为面已由
  cases/epub-metadata（15 场景 / 293 项）golden 覆盖**；本批 harness 只断言 **EpubBook 真正消费的子集**
  （getFirstTitle/addTitle/addAuthor/setRole/Date(Event)/Identifier.getBookIdIdentifier），不重复断言 220 常量表。
- **3b 去污染**：闭包内无 `tools/`、无 `cases/` 路径；prepare 每次重建闭包并显式删除 `.src-manual`。
- **3c 外部库可行性闸**：外部符号族 = JDK 标准库 + `android.util.Base64(1)`；无 xmlpull/DOM 面（IO 链已裁剪），无外移项。闸**通过**。
- **3d 自研耦合闸**：manualExtractions=1（<8）、无 object 单例 / Room / KoinComponent 行为需求；coupledLoc=0。闸**通过**。

## 边界替身（两类，与批 B 同口径）

| 替身 | 上游位置 | 做法 | 等价依据 | 失效范围 |
|---|---|---|---|---|
| `android.util.Base64` 符号 | `Resources.java` data-URI 分支 | `manual-extractions` 内联 stub（`decode` 委托 `java.util.Base64`）；**import 保留**（批 B 实测：删 import 会因同名单类解析失败） | data-URI 输入为无空白标准字母表 base64，JDK 逐位等价 | 含空白/URL-safe 变体输入 |
| `Resource` IO 面裁剪 | `Resource.java` getReader + Reader/InputStream 构造器 | prepare trim 成同签名 `throw new IOException("trimmed IO surface")`，删 `IOUtil`/`XmlStreamReader` import；六文件出闭包 | 零场景触达（10 场景不触 IO 面），行为面空集恒等 | 未来需要 IO 真实行为的场景（先过 3c） |

## 九阶段读数（2026-12-11 实测，cwd=仓根，工具 apk2hap-cli@0.2.1）

| 阶段 | 命令 | 读数 |
|---|---|---|
| 1 判栈 | 复用批 A port --stages analyze 结论（同上游树 stackGate pass=true / route=source-translate / confidence=high） | 无新增 blockers |
| 2 闭包 | prepare.mjs 21 文件清单（extract-closure EpubBook 入口 26f/5,727L 核规模 + Relator 抽取缺口补入 + IO 链裁剪） | **21 文件 / 4,328 行** |
| 3 分诊 | triage-boundary 无候选；入口按 extract-closure include 清单 + javac 缺符号实测取（Relator 不在报告里但编译必需） | 双闸通过 |
| 4 边界 stub | 1 stub（Base64）+ prepare IO 裁剪；javac 0 未解析 | javaFiles=23（21 闭包 + Main + stub） |
| 5 golden | `gen-golden --lang jvm ...` | exit 0、`stable=true`、`runs=2`、两次 stdout 逐字节一致 |
| 6 harness | `harness/Main.java` 10 场景 | 10 场景 / 81 项 |
| 7 转写 | `src/epubEpubBook.ts`（1,525 行）+ `src/relator.ts`（482 行，220 常量机械生成） | 10 场景逐条对应 |
| 8 重放 | `node --experimental-strip-types replay.ts > actual.json` | 10 场景 / 81 项 |
| 9 保真 | `verify-fidelity` | **verdict=PASS、fidelityPct=100、sameItems=81/81、sameScenarios=10/10、missingScenarios=0、noItems=false** |
| 10 适配 | `adapt-arkts --fail-on-residual` | 扫描 2 文件、**残留 0 处**（首扫 1 处 `as-const-unpaired`，删除 as const 后归零）、rc=0 |
| 11 diff | `diff-gate` | typeOnly 0 / importPath 1 / needsReview 0 / cannotPair 0（importPath=relator.ts 的相对导入，预期转换） |

## 覆盖面（本 case 覆盖 / 不覆盖）

**覆盖**（golden 逐项断言，81 项）：

| 上游声明 | 场景 |
|---|---|
| `EpubBook` 默认态（version/isEpub3/resources/spine/toc/guide/metadata.language=metadata.format/opf/ncx/coverImage/coverPage 判空） | s1 |
| `addSection(String[, fragmentId], Resource)`：resources 注册 + spine 去重（findFirstResourceById<0 才加）+ toc 挂载 + fragmentId | s2 |
| `addSection(TOCReference parent, ...)`：子章节挂载 + completeHref + children | s3 |
| `generateSpineFromTableOfContents`（重建 spine + tocResource 保留；再生成幂等） | s4 |
| `setCoverPage`（guide 置顶 + resources 反向注册 + 已存在 href 不重复注册 + null 静默）/ `setCoverImage` / coverPage 的 spine[0] 兜底 | s5 |
| 登记族经 EpubBook：`getFirstTitle`（空/空白串/非空白）、`addAuthor`、`Author.setRole`（aut/zzz 兜底 AUTHOR/EDT 大小写不敏感）、language/format | s6 |
| `setOpfResource`/`getOpfResource`/`setNcxResource`/`getNcxResource`（含置 null） | s7 |
| `getContents` 可达去重序（coverPage -> spine -> toc -> guide，href 去重保首现；cover 再次出现被去重） | s8 |
| `setResources`/`setSpine`/`setTableOfContents`/`setMetadata` 替换面 + `addResource` | s9 |
| 登记族消费面：`Date(String,Event)`/`Date(String,String)`/`Event.fromValue`（miss null）、`Identifier.toString`/`getBookIdIdentifier`（bookId 优先/首元素兜底/空集/null）、`PackageDocumentBase.dateFormat` | s10 |

**不覆盖（必须登记的证据缺口）**：

| 缺口 | 原因 | 影响面 |
|---|---|---|
| 登记族全量行为面（Metadata 20 字段/Identifier v4 UUID/Author hashCode/equals/Relator 220 表/Date 时钟构造） | **已由 cases/epub-metadata golden 覆盖（15 场景 / 293 项）**；本批只断言 EpubBook 消费子集，不重复取证 | 引用该 case |
| 装配族全量行为面（Resources id/href 修复族、Spine 查找族、Guide cover 缓存、TOC 建树、data-URI） | **已由 cases/epub-assembly-family golden 覆盖（10 场景 / 111 项）** + 批 A epub-toc-domain | 引用对应 case |
| `Resource.getReader` / Reader/InputStream 构造器 IO 行为 | IO 链裁剪替身（上表） | TS 版按同签名 throw |
| `Resource.hashCode` / `Serializable` / `serialVersionUID` | JVM identity 语义不可确定性取证（批 A/B 同口径） | TS 版未实现 |
| `EpubBook` 的 epub 读写链（readEpub/EpubReader/EpubWriter/PackageDocument*） | 不在本批族（#130 拆分建议②③，各自先过 3c） | 后续批 |

## 转写面（重要）

**闭包子集转写**（s-tier 步 11b）：

| 转写裁定 | 说明 |
|---|---|
| `EpubBook.java`（323 行） | **全转**：9 字段 + 全部公开方法（含 getContents 的 LinkedHashMap 去重序 -> Map 插入序等价） |
| `Metadata.java` / `Author.java` / `Date.java` / `Identifier.java` | **只转 EpubBook 消费面**（getFirstTitle/addTitle/addAuthor/setRole/language/format/Event/toString/getBookIdIdentifier）；全量行为面由 epub-metadata 覆盖 |
| `Relator.java`（1,143 行） | 220 常量机械生成（`out/w3/gen-relator.mjs` 读上游源码逐条抽取，源码顺序）+ byCode 大小写不敏感；同 epub-metadata 的 Relator 转写（s6 17 项） |
| 装配族 12 类 | 与批 A/B 同源转写（含 `javaHashMapOrder` JDK8+ 扰动 hash 修正版）；本批 golden 只走 EpubBook 组合路径 |
| `PackageDocumentBase.java` | 只转 `dateFormat` 常量（同 epub-metadata 口径；DCTags 等五组记号表未转） |
| `Resource` IO 面 / `IOUtil` / `XmlStreamReader` 链六文件 | 未转、无 golden 覆盖（裁剪替身见上） |

## 差异登记（arkts-three-layer-spec §5）

- **内部实现差异（语义等价）**：
  - `getContents` 的 `LinkedHashMap` -> TS `Map`（两者都是插入序，href 键去重语义一致）。
  - `HashMap` 迭代序模拟器沿用批 B 修正版（JDK8+ 扰动 hash `h ^ (h>>>16)`）。
  - `Author.hashCode` 的 `StringUtil.hashCode` 起始值 31 逐值 XOR（String.hashCode 模拟器复用）。
  - `Date` 无参/时钟构造不转（同 epub-metadata 口径：当前时钟不可确定性取证）。
  - TS 侧 `addSection` 重载合并为单实现分派（Java 四重载按首参类型分流，方法名逐字保留）。
- **C 类替身**：仅「边界替身」表两条，可证/失效范围已写明。

## 与本端自建实现的关系（替换即删除）

本切片是 epublib 批 C 的证据基座，对应面：`entry/src/main/ets/lib/epublib/Epublib.ets` 的
**`EpubBook`(:318) 类段（自建合并实现的装配收尾，约 65 行）**。

**替换不到的部分不删**：

- `Epublib.ets` 其余类段由批 A（`TableOfContents`/`TOCReference`/`TitledResourceReference`/`ResourceReference`/`Resource`/`MediaType`/`MediaTypes`，PR #130）与批 B（`SpineReference`/`Spine`/`GuideReference`/`Guide`/`Resources`，PR #131）声明替换面；
- `entry/src/main/ets/service/EpubBookParser.ets` 的对应面（upBookInfo 已由 epub-book-info 覆盖）等目录解析面批（#130 建议②）再判；
- 产品接线（`EpubBookAssembler` / `EpubFile` 调用点切换与删除）由**后续接线批统一做**，**本 PR 不碰 entry/**。

**删除：无**（证据基座批，接线批统一删旧）。

## 复现（golden 复算）

```bash
# cwd = 仓根（.refs 不存在时先跑 prepare）
mkdir -p .refs/epub-epubbook
node cases/epub-epubbook/prepare.mjs --refs .refs/epub-epubbook
$HOME/.local/bin/apk2hap gen-golden --lang jvm \
  --src .refs/epub-epubbook/closure \
  --main .refs/epub-epubbook/closure/Main.java \
  --manual-extractions cases/epub-epubbook/manual-extractions.json \
  --out out/case/epub-epubbook/golden --json
node --experimental-strip-types cases/epub-epubbook/src/replay.ts > out/case/epub-epubbook/actual.json
$HOME/.local/bin/apk2hap verify-fidelity \
  --golden cases/epub-epubbook/golden.json \
  --actual out/case/epub-epubbook/actual.json --json
```

golden sha256 前 12 位：`9ea8a21f22cd`（10 场景 / 81 项）。

## 未验证项

- **产品构建 / reach 由 Lead 攒批**：本 PR 未跑 hvigor / reachability-probe（批次内验证范围只含 golden/fidelity 自验，构建归 Lead 攒批口径）。
- golden 只证明「上游 Java 源在 JDK 27 的等价物」；ART 默认 locale、字符集默认值不在证据面（README 首节）。
- `entry/` 产品接线与旧实现删除不在本 PR（接线批统一做）。

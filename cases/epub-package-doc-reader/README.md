# case: epub-package-doc-reader（modules/book 批次 2 切片 3 · OPF 读包链）

> **证据边界（先读这条）**：本案 golden 来自库内上游 `PackageDocumentReader.java`（508 行全量）及其真实依赖（metadata 读取器、DOMUtil、Resource/IO 读链、22 个领域类、Constants，共 35 文件 / 8,575 行）在 JDK 27 的编译执行；android.util.Log/Base64/Build 与 EpubReader 参数占位由 manual-extractions 提供，写面方法在闭包内裁剪。它只证明这批源在 JDK 27 下的语义，**不等于**与原 Android 实现等价。

## 范围与闭包

- 上游入口：`modules/book/src/main/java/me/ag2s/epublib/epub/PackageDocumentReader.java`，pin `2e2c63c3a7d2`。
- 闭包实测：prepare files=35、totalLines=8575；含 PackageDocumentReader、PackageDocumentMetadataReader、DOMUtil、PackageDocumentBase、EpubProcessorSupport、ResourceUtil、URLEncodeUtil、IO 链 7 文件与 domain 22 文件。
- 闭包规模说明：PackageDocumentReader 的 XML 解析走真实 `Resource.getReader → XmlStreamReader/BOMInputStream/IOUtil` 链（不裁剪真实 IO 行为），故闭包大于 16 文件参考线；与 #135 对批 D 的 33 文件 / 7,262 行预评同一量级。
- 3b：闭包内无 tools/、cases/。3c：JDK DOM/XML + 2 个 Android 平台类，无第三方库，通过。
- 3d：manual-extractions 共 6 项（4 stubs + 2 replacements）< 8，且均为 Android 平台面/类型占位，无自研模块替身；通过。

## 写面裁剪（零场景触达）

- 闭包副本裁掉 `EpubProcessorSupport.createXmlSerializer` 两个方法及 org.xmlpull import（写面 xmlpull 不在本批读链范围）。
- 上游源文件不改；裁剪只发生在 prepare 生成的闭包里，TS 转写同样不含写面。

## 替身登记（第四档：平台替身 / 编译占位）

| 符号 | 做法 | 可证范围 | 失效范围 |
|---|---|---|---|
| android.util.Log | 空实现 stub | 仅吞日志调用，读包逻辑完全真实 | 日志输出不参与断言 |
| android.util.Base64 | decode 委托 JDK Base64 | Resources.getByHref data-URI 分支编译需要 | 含空白/URL-safe 变体未验证 |
| android.os.Build | SDK_INT=0、VERSION_CODES.N=24 stub | BOMInputStream 构造时走不排序分支 | Android API 24+ 多 BOM 排序语义未模拟；本案输入无 BOM |
| me.ag2s.epublib.epub.EpubReader | 空类占位（type-only） | PDR 的 EpubReader 参数类型编译通过；场景传 null 且方法体零触达 | 该类无任何行为；整类真实转写与 golden 见 epub-reader-chain |
| kotlin.text.Charsets→StandardCharsets（replacement） | 2 处文本替换 | URLEncodeUtil 只用 UTF_8 且逐位等价 | 若未来引用 Charsets 其它常量需重评 |
| TS XML 解析桥（replay 注入 mini parser） | ResourceUtil.getAsDocument 改走 XmlDocumentParser | 覆盖 harness 全部 OPF XML 输入 | 仅 replay 侧平台适配；产品侧走系统 XML 解析 |

## 九阶段读数（2026-01-02 实测）

| 阶段 | 读数 |
|---|---|
| 1 判栈 | 复用 modules/book 结论，无新增 blockers |
| 2 闭包 | files=35 / totalLines=8575 / stubsInClosure=false |
| 3 分诊 | triage-boundary 无候选；入口按 PackageDocumentReader |
| 4 边界 stub | manual-extractions 4 stubs + 2 replacements；javac 0 未解析 |
| 5 harness | 7 场景（全量读包、spine 自动生成、toc 解析优先级、manifest/URL 边界、静态方法、namespace 修复、guide 路径） |
| 6 golden | exit 0、stable=true、runs=2 |
| 7 转写 | epubPackageDocReader.ts 471 行 + epubDomain.ts 973 行 + DOM/metadata/URL 复用件 |
| 8 重放 | 7 场景 / 80 项 |
| 9 保真 | verdict=PASS、fidelityPct=100（80/80 项、7/7 场景）、missingScenarios=0 |
| 10 适配 | adapt-arkts --fail-on-residual 残留 0（扫描 9 文件） |

## 覆盖面（golden 断言点）

- `read`：版本号、资源/清单映射（id/href/media-type/properties）、cover 判定、metadata、spine（linear=no）、无封面时 spine[0] 兜底。
- `readManifest`：manifest 缺失、 recursos 缺失条目跳过、未知 media-type 保留由扩展名判定的类型、properties 写入、额外图片经 ensureImageInfo 补进 manifest（含 `%2F/%20` 编码往返）。
- `readGuide`：type/href 空白跳过、缺资源跳过、cover 跳过、fragment 拆分、title 原样传入。
- `readSpine`：idMapping 命中、缺失 idref 跳过、linear 忽略大小写判 no、无 spine 时按 href 大小写不敏感排序生成。
- `findTableOfContentsResource`：nav 属性优先、toc 属性 id、NCX media-type 回退、常见 id 及其大写兜底、全无返回 null。
- `findCoverHrefs`/`readCover`：meta cover 的 item href 解析与 id-as-path 回退、reference cover；`fixHrefs`：带/不带斜杠包路径。
- `read` 的 namespace 修复：`smlns` 被改写成 `xmlns` 后可正常解析（s6）。

## 转写面（重要）

- 全转：`PackageDocumentReader` 全部方法与全部私有流程；领域类 Resource/Resources/Spine/Guide/TableOfContents/EpubBook 消费面转写于 epubDomain.ts。
- 未转：`Resource.getReader`/`XmlStreamReader`/`BOMInputStream`/`IOUtil`/`EpubProcessorSupport` 的 IO 与 XML 建树实现（由 replay 注入 mini parser 替代）；`EpubReader` 类（仅类型占位）。
- 差异：Java `new URI(...).resolve`、`URLEncoder/URLDecoder` 在 TS 中以同语义助手实现（覆盖本案路径/百分号编码输入）。

## 差异登记

- TS 侧 `Resource` 以文本承载数据（java 为 byte[]）；本案 OPF/fixture 为 ASCII/UTF-8 文本，语义等价。
- `findTableOfContentsResource` 的 POSSIBLE_NCX_ITEM_IDS 大写轮转与 Java 逐项一致。
- `getNumberOf...` 无差异。

## 与产品实现关系

证据基座切片：不触碰 `entry/**`；产品接线与旧实现删除留给后续接线批（删除：无）。

## 复现

```bash
mkdir -p .tmp-work/refs/epub-package-doc-reader
node cases/epub-package-doc-reader/prepare.mjs --refs .tmp-work/refs/epub-package-doc-reader
$HOME/.local/bin/apk2hap gen-golden --lang jvm --src .tmp-work/refs/epub-package-doc-reader/closure --main .tmp-work/refs/epub-package-doc-reader/closure/Main.java --manual-extractions cases/epub-package-doc-reader/manual-extractions.json --out out/case/epub-package-doc-reader/golden --json
node --experimental-strip-types cases/epub-package-doc-reader/src/replay.ts > out/case/epub-package-doc-reader/actual.json
$HOME/.local/bin/apk2hap verify-fidelity --golden cases/epub-package-doc-reader/golden.json --actual out/case/epub-package-doc-reader/actual.json --json
```

## 固定产物（sha256）

| 文件 | 行数 | sha256 |
|---|---|---|
| cases/epub-package-doc-reader/golden.json | 1 | 9a178ec302b3f49aad2430c1567d737772f6ced24303e3d265f9a10654e4320a |
| cases/epub-package-doc-reader/harness/Main.java | 311 | ea01415c2f872665bd3da2dbba625045f215294745f8335c6ff4e1ebb581c114 |
| cases/epub-package-doc-reader/prepare.mjs | 122 | ed8e558cce7650306e40ee252259b09d3bbaac82919e4a487f7d1f2ccd7c3c8d |
| cases/epub-package-doc-reader/case.json | 117 | 87f50e990a10664a2eb106312828b303809f5f167bf12a34f76ccde955c8b1fb |
| cases/epub-package-doc-reader/manual-extractions.json | 41 | 889c31373a56bdae64376f8a47a40ecd9cafdbf1cd8309c903defaec4b5a0a9b |
| cases/epub-package-doc-reader/src/epubPackageDocReader.ts | 471 | 31624e404c4d512bdae2db8ea0f753b8b17e5c439a215c138d5b37a987009104 |
| cases/epub-package-doc-reader/src/epubDomain.ts | 973 | 9fe17ec5af617b22ef05556f791724cd41b179fd16ab995419ae6883bf6e327e |
| cases/epub-package-doc-reader/src/epubMetadataReader.ts | 181 | 93391a909c0538dab22854bb4ed240c323b035bd8af45e4448a5f9cec40f7ec1 |
| cases/epub-package-doc-reader/src/epubDomUtil.ts | 170 | 082fcc24c4cc6ee2216bb5334d28075f57239220cc036d22446ec56cb52188bc |
| cases/epub-package-doc-reader/src/epubUrlEncodeUtil.ts | 142 | 9652d35219e4fbb96f35fc56844fbc29b55a972f261b4b4bcd5865456b31d36c |
| cases/epub-package-doc-reader/src/epubResourceUtil.ts | 19 | b803ebcc24a97bb710abcf3dbb6c3668f962d6e52e28358fe5cd9a7039fd90c1 |
| cases/epub-package-doc-reader/src/epubXmlBridge.ts | 19 | 16a52dc78e169e5af352c8773bd4665af5a78887847069a3249f066e5f64fcc7 |
| cases/epub-package-doc-reader/src/metadata.ts | 852 | fc881255feaca36dc439734976416a39d32a2af496abb628771810a6ccd735ec |
| cases/epub-package-doc-reader/src/relator.ts | 291 | aebf20d9592c62f79ace36461b737a4b488794d848b7e2ac56b645aa1aa87d3e |
| cases/epub-package-doc-reader/src/replay.ts | 234 | cddd7f311980896cfc021f9a7833105516d22bbce1b69585ee32b955d7e6bb02 |
| cases/epub-package-doc-reader/src/xml.ts | 643 | b44aa29d3ad26f38a136501fb363a885b37eab86a4923d85dd4d90d96358e254 |

## 未验证项

- 构建/reachability 归 Lead 攒批，本 PR 未跑。
- 写面（NCX/PackageDocumentWriter/EpubWriter）不在本切片，零覆盖。
- `URI.resolve` 的泛化形式（query/authority/绝对 URL）仅实现本案所需相对路径解析。
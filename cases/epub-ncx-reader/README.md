# case: epub-ncx-reader（modules/book 批次 2 切片 4 · NCX/nav 目录读面）

> **证据边界（先读这条）**：golden 取自库内上游 `NCXDocumentV2.java` 与 `NCXDocumentV3.java` 读面及真实依赖（DOMUtil、Metadata/DOM 读链、Resource/IO 链、22 个领域类，闭包 33 文件 / 8,455 行）在 JDK 27 的执行结果；平台替身见下表，写面在闭包内裁剪。golden 仅证明这批源在 JDK 27 的等价物，**不等于**与原 Android 实现等价。

## 范围与闭包

- 上游入口：`epub/NCXDocumentV2.java`（344 行）与 `epub/NCXDocumentV3.java`（461 行）读面，pin `2e2c63c3a7d2`。
- 闭包实测：prepare files=33、totalLines=8455；不含 PackageDocumentReader/EpubReader/zip 族。
- 3b：闭包无 tools/、cases/。3c：JDK DOM + Android 2 类 + 占位类，无第三方库，通过。
- 3d：manual-extractions 4 项（Log/Base64/Build/EpubReader 占位）< 8，均平台面或类型占位；通过。

## 写面裁剪（零场景触达）

- 闭包副本裁掉 NCX V2/V3 的 write/createNCXResource/辅助写方法，并移除 org.xmlpull.XmlSerializer import。
- EpubProcessorSupport 裁掉 createXmlSerializer 两方法与 xmlpull import（仅保读链的 DocumentBuilder 工厂）。

## 替身登记（第四档：平台替身 / 编译占位）

| 符号 | 做法 | 可证范围 | 失效范围 |
|---|---|---|---|
| android.util.Log | 空实现 stub | 日志吞掉；NCX 解析与目录构树走真实上游 | 日志语句覆盖情况不做断言 |
| android.util.Base64 | JDK Base64 委托 stub | 编译 Resources 依赖 | data-URI 未在本切片触达 |
| android.os.Build | SDK_INT=0 stub | BOMInputStream 不排序分支可运行 | Android N+ BOM 排序行为未模拟 |
| me.ag2s.epublib.epub.EpubReader | 空类 type-only 占位 | NCXDocumentV2/V3.read 的 EpubReader 形参类型可编译（场景传 null） | 无方法体行为；真实类见 epub-reader-chain |
| TS mini XML parser（replay 注入） | XmlDocumentParser 桥 | 覆盖 NCX/nav XML 的命名空间与文本读取 | 非 harness 输入结构未验证 |

## 九阶段读数（2026-01-02 实测）

| 阶段 | 读数 |
|---|---|
| 1 判栈 | 复用批次既有判栈结论，无新增 blockers |
| 2 闭包 | files=33 / totalLines=8455 / stubsInClosure=false |
| 3 分诊 | triage-boundary 无候选；入口取 NCX V2/V3 |
| 4 边界 stub | manual-extractions 4 stubs；javac 0 未解析 |
| 5 harness | 5 场景（V2 树/V2 缺口/V2 路径与编码/V3 nav 树/V3 回退 V2） |
| 6 golden | exit 0、stable=true、runs=2 |
| 7 转写 | src/epubNcxReader.ts 363 行（V2/V3 读面）+ 复用 DOM/domain/metadata 转写 |
| 8 重放 | 5 场景 / 48 项 |
| 9 保真 | verdict=PASS、fidelityPct=100（48/48 项、5/5 场景）、missingScenarios=0 |
| 10 适配 | adapt-arkts --fail-on-residual 残留 0（扫描 8 文件） |

## 覆盖面（golden 断言点）

- V2：navMap 遍历、navPoint 局部名过滤、navLabel/text 提取、content src URL 解码、fragment 拆分、相对 toc 根拼接与 collapsePathDots（`..`/`.`）、资源缺失仍建 TOCReference、嵌套 navPoint 子节点、导航大小写/大小写无关扩展 id 回退到 V2.tocResource 缺失与 navMap 缺失返回 null、空 navMap 建空 TOC。
- V2 路径：无目录 toc（`toc.ncx`）根为空、`OEBPS/nav/toc.ncx` + `../text/...` 折叠、`%20`/`%E4%B8%AD` 解码与 `#frag%201`。
- V3：nav/ol/li 读取、a 标签 label、a 文本空白时回退 span、嵌套 ol 子目录 doToc、fragment 与缺失资源、href 以 `.ncx` 结尾回退 V2、无 nav 元素回退 V2、无 tocResource 返回 null、nav 无 ol 触发异常被 read 外层 catch（TOC 不更新）。

## 转写面（重要）

- 全转读面：`NCXDocumentV2` / `NCXDocumentV3` 的 read/readTOCReferences/readTOCReference/readNavReference/readNavLabel/doToc。
- 写面（write/createNCXResource 等）未转，留待写出批；XML 建树走 replay 注入的 mini parser。

## 差异登记

- V3 label 空白判断使用 `isNotBlank`（与上游 StringUtil.isNotBlank 同口径），不是裸 `trim`。
- V2/V3 的 localName 比较只在解析出的元素上执行；文本/注释节点过滤与上游 `getNodeType()!=ELEMENT_NODE` 一致。
- TS `DomElement.getElementsByTagNameNS` 对空串命名空间的匹配严格按 JDK（不等同 null 命名空间），null 时回退 `getElementsByTagName`，与 JDK 实测一致。

## 与产品实现关系

本切片仅提供证据，不改 `entry/**`；接线与旧目录解析删除由后续接线批统一做（删除：无）。

## 复现

```bash
mkdir -p .tmp-work/refs/epub-ncx-reader
node cases/epub-ncx-reader/prepare.mjs --refs .tmp-work/refs/epub-ncx-reader
$HOME/.local/bin/apk2hap gen-golden --lang jvm --src .tmp-work/refs/epub-ncx-reader/closure --main .tmp-work/refs/epub-ncx-reader/closure/Main.java --manual-extractions cases/epub-ncx-reader/manual-extractions.json --out out/case/epub-ncx-reader/golden --json
node --experimental-strip-types cases/epub-ncx-reader/src/replay.ts > out/case/epub-ncx-reader/actual.json
$HOME/.local/bin/apk2hap verify-fidelity --golden cases/epub-ncx-reader/golden.json --actual out/case/epub-ncx-reader/actual.json --json
```

## 固定产物（sha256）

| 文件 | 行数 | sha256 |
|---|---|---|
| cases/epub-ncx-reader/golden.json | 1 | 103772ce374911e1cee5e33c4e8428b01fb13cf326c3868f5a84fcc8ddad7efd |
| cases/epub-ncx-reader/harness/Main.java | 209 | 04b02a7fa527f54c12613e77dcf46f30264508c87b14702b84854b1bbc50165b |
| cases/epub-ncx-reader/prepare.mjs | 115 | 25b3aed1c191da4b007bfe3fbcf27f3260ed57011c6d95efb701d30fb5f8faef |
| cases/epub-ncx-reader/case.json | 118 | 8781be63fe9bf0a117945bcbe9a18781f9f3c6ebcf298f4b521067dafecbed4c |
| cases/epub-ncx-reader/manual-extractions.json | 26 | af77fb24928ac8d9ef63fa18ab4e5243fe7f6cfcd845ed63223b66d3b281c0a9 |
| cases/epub-ncx-reader/src/epubNcxReader.ts | 363 | f2f1e397708717c845be3752ff251e2f64d71f3d971b2f6f72eb0e5ac061ca81 |
| cases/epub-ncx-reader/src/epubDomain.ts | 973 | 9fe17ec5af617b22ef05556f791724cd41b179fd16ab995419ae6883bf6e327e |
| cases/epub-ncx-reader/src/epubDomUtil.ts | 170 | 082fcc24c4cc6ee2216bb5334d28075f57239220cc036d22446ec56cb52188bc |
| cases/epub-ncx-reader/src/epubResourceUtil.ts | 19 | b803ebcc24a97bb710abcf3dbb6c3668f962d6e52e28358fe5cd9a7039fd90c1 |
| cases/epub-ncx-reader/src/epubXmlBridge.ts | 19 | 16a52dc78e169e5af352c8773bd4665af5a78887847069a3249f066e5f64fcc7 |
| cases/epub-ncx-reader/src/epubPackageDocReaderTypes.ts | 3 | 4c61540ec01f1d6cff9b6aaaf1151c08680196c2ed9b6c3c4dd0685dda31a018 |
| cases/epub-ncx-reader/src/metadata.ts | 852 | fc881255feaca36dc439734976416a39d32a2af496abb628771810a6ccd735ec |
| cases/epub-ncx-reader/src/relator.ts | 291 | aebf20d9592c62f79ace36461b737a4b488794d848b7e2ac56b645aa1aa87d3e |
| cases/epub-ncx-reader/src/replay.ts | 137 | 8a33fb8a627175dd7237bd3328bd78607ec7efa0fe26b1baf8b49ad600fd8ed7 |
| cases/epub-ncx-reader/src/xml.ts | 643 | b44aa29d3ad26f38a136501fb363a885b37eab86a4923d85dd4d90d96358e254 |

## 未验证项

- 产品构建与 reachability 不在本 PR；批次内只验 golden/fidelity。
- 写面 NCX 生成/序列化零覆盖；attr/namespace 语法仅覆盖 NCX 常用形态。
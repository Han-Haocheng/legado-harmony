# case: epub-reader-chain（modules/book 批次 2 切片 6 · readEpub 全链装配）

> **证据边界（先读这条）**：golden 由上游 `EpubReader/ResourcesLoader/ResourceUtil/Resource/LazyResource/EpubResourceProvider/PackageDocumentReader/MetadataReader/DOMUtil/NCX V2+V3/zip 族/IO 链/领域类` 等 52 文件 / 11,250 行在 JDK 27 上针对两份固定 EPUB zip fixture（2.0 NCX 版与 3.0 nav 版）执行；Android 平台类全部走 manual-extractions 替身，写面与 XML/zip 平台适配见登记。golden 仅代表这批源与替身语义，**不等于**与原 Android 实现等价。

## 范围与闭包

- 上游入口：`epub/EpubReader.java` 与 `epub/ResourcesLoader.java`，pin `2e2c63c3a7d2`。
- 闭包实测：prepare files=52、totalLines=11250；包含 OPF/NCX 读面、Resource/IO 流链 7 文件、zip 族 6 文件、base 2 文件、domain 22 文件。
- 3b：闭包内无 tools/、cases/。3c：JDK XML/zip + Android 平台类，无第三方业务库，通过。
- 3d 自研耦合说明：manual-extractions 共 11 项 = 9 个 Android/AndroidX 平台类 stub + 2 条 kotlin.text.Charsets→StandardCharsets 文本替换；无任何自研模块替身，EpubReader/ResourcesLoader/ResourceUtil/OPF/NCX 全部使用真实上游源码，故按自研耦合闸口径不构成耦合命中（平台替身另在四档表逐条登记）。

## 写面裁剪（零场景触达）

- 闭包副本裁掉 NCXDocumentV2/V3 的写出方法与 EpubProcessorSupport.createXmlSerializer，同时移除对应 xmlpull import；写面归后续写出批。
- 上游源文件保持只读；裁剪仅作用于 prepare 生成的闭包副本。

## 替身登记（第四档：平台替身）

| 符号 | 做法 | 可证范围 | 失效范围 |
|---|---|---|---|
| android.util.Log / android.util.Base64 / android.os.Build / androidx.annotation.NonNull | 空实现/委托/DOS 排序关/注解 stub | 让真实上游读链在 JVM 编译运行 | 日志、base64 边角、多 BOM 排序、注解语义均无行为断言 |
| android.os.ParcelFileDescriptor + android.system.Os/OsConstants/ErrnoException/StructStat | RandomAccessFile 映射的只读 fd + lseek/fstat/read 三方法 | AndroidZipFile 读写随机访问、长度与 EOF | 写模式、IPC fd、真实 errno、并发共享偏移未证 |
| kotlin.text.Charsets→StandardCharsets | URLEncodeUtil 2 处替换 | UTF_8 常量逐位等价 | 其它 Charsets 常量未用 |
| XmlDocumentParser 桥 + mini XML parser（replay） | ResourceUtil.getAsDocument 注入 | 两份 EPUB 内 OPF/NCX/nav/container 全部 XML | 非 harness XML 子集未验 |
| ZipInputStreamLike / JdkZipFileStandin / node:zlib Inflater（replay） | 以 TS AndroidZipFile 模拟 ZipInputStream 与 java.util.zip.ZipFile，inflateRawSync 对应 Inflater(true) | 固定 fixture 的条目枚举与解压字节与 Java 一致 | 目录条目之外的流式增量语义、非 0/8 方法、Zip64 未验 |

## 九阶段读数（2026-01-02 实测）

| 阶段 | 读数 |
|---|---|
| 1 判栈 | 复用 modules/book 判栈结论，无新增 blockers |
| 2 闭包 | files=52 / totalLines=11250 / stubsInClosure=false |
| 3 分诊 | triage-boundary 无候选；入口取 EpubReader + ResourcesLoader |
| 4 边界 stub | manual-extractions 9 stubs + 2 replacements；javac 0 未解析 |
| 5 harness | 6 场景（AndroidZipFile 全 lazy、ZipInputStream、JDK ZipFile、lazy 子集、Resources 直传/回落/坏 OPF/复用 result、EPUB3 nav 链） |
| 6 golden | exit 0、stable=true、runs=2 |
| 7 转写 | epubReader.ts 252 行 + 复用 OPF/NCX/DOM/domain/metadata/zip 转写 |
| 8 重放 | 6 场景 / 156 项 |
| 9 保真 | verdict=PASS、fidelityPct=100（156/156 项、6/6 场景）、missingScenarios=0 |
| 10 适配 | adapt-arkts --fail-on-residual 残留 0（扫描 14 文件） |

## 覆盖面（golden 断言点）

- `readEpub(Resources)` 编排：handleMimeType 删除 mimetype、getPackageResourceHref 从 container.xml rootfile/full-path 取包路径与缺容器时回落 OEBPS/content.opf、processPackageResource、processNcxResource（按 isEpub3 走 V2/V3）、postProcessBook。
- `readEpubLazy(AndroidZipFile, encoding[, types])`：全量 lazy（所有媒体类型进 LazyResource）与只对 XHTML lazy 的两条分支，LazyResource 的 isInitialized 前 false 后 true、getData 经 EpubResourceProvider/ZipFileWrapper 按需读包。
- `readEpub(ZipInputStream, encoding)` 与 `readEpub(ZipFile, encoding)`：ResourcesLoader 的流式与 ZipFileWrapper 两条真实代码路径；JDK ZipFile 分支经替身驱动。
- 读包结果：版本/isEpub3、标题/作者/标识符、manifest 资源（id/mediaType/properties/类名）、spine 与 linear、tocResource、guide、coverPage/coverImage、TOC 树、opfResource/ncxResource。
- 错误与复用：坏 OPF XML 被 processPackageResource 捕获后仍返回 packageResource（opfResource 非空、其余保持默认）；传入既有 EpubBook 时返回同一实例并覆盖版本/资源/元数据/spine。
- EPUB3 fixture：properties=nav 的 nav.xhtml 优先成为 tocResource，V3 解析 nav ol/li。

## 转写面（重要）

- 全转：EpubReader 的 readEpub(resources[,result])、readEpubLazy(两类 zipFile[,types])、readEpub(ZipFile,String)、readEpub(ZipInputStream,String)、内部四步；ResourcesLoader 两路径与 shouldLoadLazy；LazyResource/EpubResourceProvider/ResourceInputStream/CollectionUtil/ResourceUtil 读方法。
- 未转：`readEpub(InputStream[,encoding])` 等 Java InputStream 直传重载（TS 侧由 ZipInputStreamLike 桥覆盖其余入口）；`Resource.getReader`/XmlStreamReader/BOMInputStream/IOUtil 的字节解码细节（replay 用 mini parser + UTF-8 解码承载）。
- TS 命名映射：Java `ResourcesLoader.loadResources(ZipInputStream,...)` → `loadResourcesStream`；`EpubReader.readEpub(Resources[,EpubBook])` 保持 `readEpub` 单签名；ZipFile/ZipInputStream 的 readEpub 重载 → `readEpubZipFile` / `readEpubZipStream`。

## 差异登记

- TS 侧 Resource.data 为字符串（Java 为 byte[]）；UTF-8 解码在 ResourceUtil.bytesToText 统一执行，两份 fixture 文本均为 ASCII/UTF-8。
- Java `LazyResource.getInputStream`、`Resource.getReader` IO 方法未在 TS 转写；LazyResource.getData 按需取字节后缓存字符串。
- TS `ZipFileWrapper`/`ZipEntryWrapper` 类型检测与 `entries()` 返回底层条目与上游保持一致（见 epub-zip-surface）。

## 与产品实现关系

证据基座切片：不改 `entry/**`，不删任何旧实现；产品接线与替换在后续批次统一收口（删除：无）。

## 复现

```bash
mkdir -p .tmp-work/refs/epub-reader-chain
node cases/epub-reader-chain/prepare.mjs --refs .tmp-work/refs/epub-reader-chain
$HOME/.local/bin/apk2hap gen-golden --lang jvm --src .tmp-work/refs/epub-reader-chain/closure --main .tmp-work/refs/epub-reader-chain/closure/Main.java --manual-extractions cases/epub-reader-chain/manual-extractions.json --out out/case/epub-reader-chain/golden --json
node --experimental-strip-types cases/epub-reader-chain/src/replay.ts > out/case/epub-reader-chain/actual.json
$HOME/.local/bin/apk2hap verify-fidelity --golden cases/epub-reader-chain/golden.json --actual out/case/epub-reader-chain/actual.json --json
```

## 固定产物（sha256）

| 文件 | 行数 | sha256 |
|---|---|---|
| cases/epub-reader-chain/golden.json | 1 | bf1318c8b9f76355ca660b88de41d68e2460a23f1157754a60004d31ee2fa6b9 |
| cases/epub-reader-chain/harness/Main.java | 300 | 6514a9171cf0b3920c7004e07d610ae8cac9434b479b5ae63065df0de93fee11 |
| cases/epub-reader-chain/prepare.mjs | 136 | bacc9fea8e8203816b74426f8455509ef7afac96ce775d4b831e103b186d08fb |
| cases/epub-reader-chain/case.json | 118 | ca74d0a0e198efd9f44e2bd3481c94458ee7a811148ad584cc4dd35aba0d0b68 |
| cases/epub-reader-chain/manual-extractions.json | 66 | 12ebac545db0a634948c2401372b80d96da32214d0f49ff8bd1e1faeb09db89e |
| cases/epub-reader-chain/src/epubReader.ts | 257 | 0882b94cd991d0db94e0776a14bb5931adccbf330805971fc93cbc317391d66a |
| cases/epub-reader-chain/src/epubResourceUtil.ts | 59 | 1cdbfd5a178728c0cf28d55c07c8d549a46dd43a941b09910c17c24bf5fe068d |
| cases/epub-reader-chain/src/epubReaderTypes.ts | 11 | d84b97536f2adc8c41cdaa23e1eb80e60f96a35c95d04a99964a8c1852599119 |
| cases/epub-reader-chain/src/epubDomain.ts | 973 | 9fe17ec5af617b22ef05556f791724cd41b179fd16ab995419ae6883bf6e327e |
| cases/epub-reader-chain/src/epubPackageDocReader.ts | 471 | 31624e404c4d512bdae2db8ea0f753b8b17e5c439a215c138d5b37a987009104 |
| cases/epub-reader-chain/src/epubMetadataReader.ts | 181 | 93391a909c0538dab22854bb4ed240c323b035bd8af45e4448a5f9cec40f7ec1 |
| cases/epub-reader-chain/src/epubNcxReader.ts | 363 | f2f1e397708717c845be3752ff251e2f64d71f3d971b2f6f72eb0e5ac061ca81 |
| cases/epub-reader-chain/src/epubZip.ts | 782 | 3f84461837c768bc439dafd94a69e68c3ee1694158f1f0ff2e260c05584d6289 |
| cases/epub-reader-chain/src/epubUrlEncodeUtil.ts | 142 | 9652d35219e4fbb96f35fc56844fbc29b55a972f261b4b4bcd5865456b31d36c |
| cases/epub-reader-chain/src/epubDomUtil.ts | 170 | 082fcc24c4cc6ee2216bb5334d28075f57239220cc036d22446ec56cb52188bc |
| cases/epub-reader-chain/src/metadata.ts | 852 | fc881255feaca36dc439734976416a39d32a2af496abb628771810a6ccd735ec |
| cases/epub-reader-chain/src/relator.ts | 291 | aebf20d9592c62f79ace36461b737a4b488794d848b7e2ac56b645aa1aa87d3e |
| cases/epub-reader-chain/src/epubXmlBridge.ts | 19 | 16a52dc78e169e5af352c8773bd4665af5a78887847069a3249f066e5f64fcc7 |
| cases/epub-reader-chain/src/epubPackageDocReaderTypes.ts | 3 | 4c61540ec01f1d6cff9b6aaaf1151c08680196c2ed9b6c3c4dd0685dda31a018 |
| cases/epub-reader-chain/src/replay.ts | 323 | e9eceea4eb5250ec875908959f586c8186f84ae76147aa01af66f07900fb9694 |
| cases/epub-reader-chain/src/xml.ts | 643 | b44aa29d3ad26f38a136501fb363a885b37eab86a4923d85dd4d90d96358e254 |

## 未验证项

- 构建/reachability 由 Lead 攒批，本 PR 未跑；本切片只提供 golden/fidelity 证据。
- 真实 Android 设备上的 ParcelFileDescriptor/Os/Inflater 行为、真 EPUB 变体（加密、Zip64、非 UTF-8 内容）未取证。
- EpubReader 的 InputStream 直传重载与 EpubWriter 系列写出面未转写/未覆盖。
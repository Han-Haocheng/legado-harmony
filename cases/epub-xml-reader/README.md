# case: epub-xml-reader（modules/book 批次 3 切片 3 · XmlStreamReader / EpubProcessorSupport）

> **证据边界（先读这条）**：golden 由上游 9 文件闭包（新增 `XmlStreamReader` 818 行 + `EpubProcessorSupport` 139 行，加 BOM/IO 链 6 文件与 `Constants`）在 JDK 27 上用 javac 编译执行；`android.util.Log` 与 `android.os.Build` 由 manual-extractions 空实现替身提供，`EpubProcessorSupport.createXmlSerializer` 两个写方法在闭包副本中裁剪（org.xmlpull 归写出批 D），DOM 工厂与 EntityResolver 由 TS 侧 `xmlDom.ts` 替身承载。因此 golden 证明的是上游读面逻辑 + 替身语义，**不等同于**原 Android 设备实现等价。

## 切片定位

- 上游入口：`util/commons/io/XmlStreamReader.java`、`epub/EpubProcessorSupport.java`，pin `2e2c63c3a7d2`。
- 新增 2 文件 / 957 行（`wc -l`：818 + 139）；依赖面 7 文件（BOMInputStream / ProxyInputStream / ByteOrderMark / XmlStreamReaderException / IOConsumer / IOUtil / Constants）随闭包一并编译。
- 四档归类：A×1（XmlStreamReader 纯 JDK 1:1）+ B×1（EpubProcessorSupport 的 Log 替身；xmlpull 写面裁 D）。

## 闭包与闸门读数

| 项 | 实测 |
|---|---|
| 闭包文件 | 9（新增 2 + BOM/IO 链 6 + Constants 13 行） |
| prepare 报数 | files=9 / totalLines=2973 / stubsInClosure=false |
| 写面裁剪 | prepare 删除 EpubProcessorSupport 两个 createXmlSerializer 与两行 org.xmlpull import，仅作用于闭包副本 |
| 3b 去污染 | 闭包内无 `tools/`、无 `cases/`；替身只经 manual-extractions 内联注入 |
| 3c 外部库闸 | JDK（javax.xml / org.xml.sax / java.net / java.nio）+ 2 个 Android 平台单符号，无第三方业务库，未命中 |
| 3d 自研耦合闸 | manualExtractions=2（Log、Build 皆平台类）< 8，未命中 |
| ROI 双门 | 门 A 不承诺自动转写；门 B body=957、evidenceCost=481+2、stubFiles=2 ≤ 2×2，通过 |

## 替身登记（第四档：平台替身）

| 符号 | 做法 | 可证范围 | 失效范围 |
|---|---|---|---|
| android.util.Log | manual-extractions 空实现 `e(tag,msg)={return 0;}` | 让 createDocumentBuilder 的 catch 分支可编译；不产生输出 | 日志内容、Log 级别与设备日志面完全不模拟 |
| android.os.Build | manual-extractions 类：SDK_INT 固定 24、VERSION_CODES.N=24 | BOMInputStream（XmlStreamReader 内部 BOM 探测）走 SDK≥24 的排序分支 | SDK<24 分支在本切片未切（由 epub-bom-proxy 取证）；真机 Build 只读字段未模拟 |
| javax.xml.parsers / org.xml.sax（TS 侧 `xmlDom.ts`） | 最小 DocumentBuilderFactory / DocumentBuilder / EntityResolver / InputSource 替身；classloader 资源表用 ClassResources 注入 | namespaceAware=true、validating=false 标志、createDocumentBuilder 非空、EntityResolver 的资源查找与上报异常、builder 经 resolver 解析 SYSTEM 外部实体（接线断言） | 真实 XML 解析树、DTD/Schema 校验、命名空间语义、文件路径解析未验证 |
| java.net.URL / URLConnection（TS 侧 `javaIo.ts`） | URL 持有 URLConnection；URLConnection 可注入 content-type 与输入流 | XmlStreamReader(URL) 与 (URLConnection, def) 构造器的分支选择与 contentType 读取 | 真实网络、HTTP 头解析、重定向未覆盖 |
| java.io 流族 + 字符集（TS 侧 `javaIo.ts`） | 手写 ByteArray* / BufferedInputStream（直通委托）/ InputStreamReader 等 | harness 触达的 mark/reset、read(buf,off,len)、编码解码与 EOF | 真实设备 I/O、畸形序列 U+FFFD 计数细节、EBCDIC CP1047 解码（isSupported 为 true 但未实现解码） |

## 九阶段读数（2026-01-02 实测）

| 阶段 | 读数 |
|---|---|
| 1 判栈 | 复用 modules/book 已有栈结论；XML 读面纯 JVM + 2 平台单符号，无 blocker |
| 2 闭包 | prepare 就位 9 文件 / totalLines=2973 |
| 3 分诊 | triage-boundary 无候选；入口取 XmlStreamReader/EpubProcessorSupport |
| 4 边界 stub | manual-extractions 2 个平台类（Log/Build）+ 闭包副本写面裁剪；javac 0 未解析 |
| 5 harness | 7 场景：原始流编码探测、calculateRawEncoding 真值表、calculateHttpEncoding 真值表、content-type 工具与 ENCODING_PATTERN、HTTP/URL 构造器、read/close/defaultEncoding、EpubProcessorSupport |
| 6 golden | gen-golden exit 0、stable=true、runs=2 |
| 7 转写 | `src/xmlStreamReader.ts` 423 行 + `src/epubProcessorSupport.ts` 82 行 + `src/xmlDom.ts` 84 行（DOM 替身层）；复用 BOM/IO 链 4 文件 |
| 8 重放 | 7 场景 / 115 项 |
| 9 保真 | verdict=PASS、fidelityPct=100（115/115 项、7/7 场景）、missingScenarios=0 |
| 10 适配 | adapt-arkts --fail-on-residual 残留 0（扫描 7 文件） |

## 覆盖面（golden 断言点）

- XmlStreamReader 原始流构造器：UTF-8（有/无 BOM）、UTF-16BE/LE、UTF-32BE/LE（有/无 BOM）的编码判定与全文读出；UTF-8 BOM 与 ISO-8859-1 prolog 冲突时非宽松抛异常、宽松回落 ISO-8859-1。
- `calculateRawEncoding` 25 组真值（含 defaultEncoding 生效、UTF-16/UTF-32 分支、CP1047 unknown BOM 的两条 RAW_EX_2 消息）。
- `calculateHttpEncoding` 25 组真值：appXml/textXml 家族判定、cTEnc 的 ISO/UTF-8/带引号/大小写、UTF-16/UTF-32 与 BOM 冲突的 HTTP_EX_1/HTTP_EX_2、非法 MIME 的 HTTP_EX_3（含 lenient 且 xmlEnc 非空短路）。
- `getContentTypeMime` / `getContentTypeEncoding` 8 组输入、`isAppXml` / `isTextXml` 10 组输入、`ENCODING_PATTERN` 5 组匹配（双引号/单引号/空格/缺 encoding/跨行不匹配）。
- 内容类型构造器：application/xml、text/xml、带 charset 的 text/xml、text/html 宽松替换、image/png 宽松回落、application/xhtml+xml、非宽松 + defaultEncoding、UTF-16 无 BOM 非宽松抛 HTTP_EX_2。
- URLConnection 与 URL 构造器：contentType=null 走 raw、带 contentType 走 http、URLStreamHandler 打开的连接；`getDefaultEncoding` 正反。
- `read(char[], off, len)` 分块（off=1,len=2）、`read(char[])` 零长返回 0、继承的 `read()` 单字符、`close()`。
- EpubProcessorSupport：静态 factory 的 namespaceAware=true/validating=false 与实例同一性、getEntityResolver 每次新实例、createDocumentBuilder 非空并成功解析 SYSTEM 外部 DTD（经替身 resolver 命中 classloader 资源）、Http 系统标识的 classloader 查找与 previousLocation 相对解析、缺失资源 RuntimeException 消息。

## 转写面（重要）

- XmlStreamReader 全转：编码常量/猜测表、doRawStream/processHttpStream/doLenientDetection、calculateRawEncoding/calculateHttpEncoding、getContentTypeMime/Encoding、isAppXml/isTextXml、getXmlProlog、ENCODING_PATTERN、getDefaultEncoding/getEncoding/read/close。
- 未转写/裁剪：`XmlStreamReader(File)` 构造器（依赖 FileInputStream 真实文件 IO，未取证）；`EpubProcessorSupport.createXmlSerializer(OutputStream/Writer)` 写面（org.xmlpull，裁 D，两个方法在 prepare 的闭包副本中删除）。
- 未覆盖分支：EBCDIC CP1047 的 XML 猜测解码（TS 字符集替身只判 isSupported，不实现 CP1047 解码）；宽松检测里 text/html 二次失败后的 ex2 覆盖路径未单独造例。
- TS 可见性放宽：上游 package-private 的 calculateRawEncoding/calculateHttpEncoding/getContentTypeMime/getContentTypeEncoding/isAppXml/isTextXml 与 ENCODING_PATTERN 在 TS 为 public（供 replay 直接对拍）。
- 构造器合并：XmlStreamReader 的 8 个 Java 重载（含 URL/URLConnection）合并为一个按 `instanceof URL`、`instanceof URLConnection`、第二参 string/boolean/缺省分派的 TS 构造器。

## 差异登记

- 上游 `CHARSET_PATTERN` 的 Java 字符类并集写法 `([.[^; "']]*)` 与 TS `([^; "']*)` 等价（已用 javac 探测确认 Java 捕获 UTF-8）。
- `ENCODING_PATTERN` 的 Java `Pattern.MULTILINE` 在本正则（无 ^/$ 锚点）下与 TS 正则等价；getXmlProlog 先按 `BufferedReader.readLine` 语义去掉 \r/\n 再匹配。
- TS `getXmlProlog` 解码取 `decodeBytes` 的 UTF-8/UTF-16/UTF-32 实现；上游 `Charset.isSupported(null)` 抛异常被 catch 的路径在 TS 侧显式返回 null。
- `EntityResolverImpl` 的 `http://host/path` 解析在 TS 用字符串拆分模拟 `new URL(systemId)`（只取 host 与 path，不解析端口/查询参数）；相对 systemId 缺 `/` 时上游 `String.substring(-1)` 抛 StringIndexOutOfBoundsException 的边角未纳入 harness。
- TS `InputSource` 只承载文本 content，对应 Java `getByteStream()` 的字节流；`DocumentBuilder.parse` 替身只处理 SYSTEM 外部实体解析，不做真实 XML 解析。

## 与产品实现关系

证据基座切片：本 PR 仅落 `cases/epub-xml-reader/`，不修改 `entry/**`，无旧实现被替换（删除：无）；产品接线与旧实现替换留待后续批。

## 复现

```bash
mkdir -p .tmp-work/refs/epub-b3/epub-xml-reader
node cases/epub-xml-reader/prepare.mjs --refs .tmp-work/refs/epub-b3/epub-xml-reader
$HOME/.local/bin/apk2hap gen-golden --lang jvm --src .tmp-work/refs/epub-b3/epub-xml-reader/closure --main .tmp-work/refs/epub-b3/epub-xml-reader/closure/Main.java --manual-extractions cases/epub-xml-reader/manual-extractions.json --out out/case/epub-xml-reader/golden --json
node --experimental-strip-types cases/epub-xml-reader/src/replay.ts > out/case/epub-xml-reader/actual.json
$HOME/.local/bin/apk2hap verify-fidelity --golden cases/epub-xml-reader/golden.json --actual out/case/epub-xml-reader/actual.json --json
```

## 固定产物（sha256）

| 文件 | 行数 | sha256 |
|---|---|---|
| cases/epub-xml-reader/golden.json | 1 | c717af9df240d8240e127622c28664d152a20fe3743f41723b615c1739790468 |
| cases/epub-xml-reader/harness/Main.java | 481 | 694b862221068a56d92284380d7028d01e4825939589a28286d1125e41235404 |
| cases/epub-xml-reader/prepare.mjs | 71 | 703e43818b90b7e673f1672a570bab890392362b44fd4aefb3ddbcbe05d7b9c7 |
| cases/epub-xml-reader/case.json | 118 | d9693f02da42bdb8a99cbab539f98101da2bf6725a6c8a2d182fa767e91b0011 |
| cases/epub-xml-reader/manual-extractions.json | 16 | 82c8b10835388391db31cc7147cfb02bcff3a9da09b6efff7ae538d1fcb29bfc |
| cases/epub-xml-reader/src/xmlStreamReader.ts | 423 | a611b8278633e99dc13f982448956bada8c62029d1c3e5055dfad3ec873c6035 |
| cases/epub-xml-reader/src/epubProcessorSupport.ts | 82 | 99cd857f858e1ec88640ed098d542c0fb3f94ed36dd584c80fe18dc9f8819ae5 |
| cases/epub-xml-reader/src/xmlDom.ts | 84 | 9524874b216b51c2d8e93b7e549ab3fbfa57156e91094465940975708df12c9e |
| cases/epub-xml-reader/src/replay.ts | 376 | ccf2cce8abd75d1582cf9ffe76af646707d873b8010e59ddf04546344f13414d |

## 未验证项

- 构建 / reachability 归 Lead 批次执行，本切片未跑。
- 真实 Android 上 Log 输出、Build 只读字段、DocumentBuilder 的真实 XML/DTD 解析与实体加载安全策略未取证。
- File 构造器、CP1047 解码、相对 systemId 缺斜杠的上游异常分支未纳入场景。

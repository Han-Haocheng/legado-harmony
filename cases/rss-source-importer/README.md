# rss-source-importer

RssSourceImporter 口径 B 第三波（Goal #183，backend-gap-audit B③）。被测对象：
RssSourceImporter.ets 真身（产品 .ets 复制为 .ts 在 Node 直跑），10 场景上游语义硬断言。构造注入为 `context`（上游 `application`）；issue #759 后 `save` 委托 `SourceHelp.insertRssSource`（边界替身记录插入序）。

## 逐接口 pin → 落点

| 上游（pin 2e2c63c3） | 本端落点 | 方法数 | 口径 |
|---|---|---|---|
| data/repository/RssSourceImporter.kt（75 行，internal class，构造注入 application） | data/repository/RssSourceImporter.ets | 2 公开（read/save）+ 3 私有（validate/readUrl/uriReadText） | 1:1+golden（导入族，不豁免） |
| utils/StringExtensions.kt:32-67（isUri/isAbsUrl/isJsonObject/isJsonArray） | RssSourceImporter.ets 内联私有静态 | 4 | 1:1 语义（前缀/大括号判断） |
| GSON.fromJsonObject/fromJsonArray<RssSource> | data/repository/RssSourceJson.ets（#550 自 ui/rss/source/RssSourceImport.ets 下移，reuse-index 族 rssSourceJson） | rssSourceFromJson | Gson 等价：缺字段回落实体默认值 |

## 场景表（10）

| # | 场景 | 断言 |
|---|---|---|
| 01 | read JSON 对象 单源解析 | sourceUrl/sourceName 逐字段命中 |
| 02 | read sourceUrls 数组逐个 readUrl | 结果顺序 s1,s2,s3 + 请求 url 序 u1\|u2（flatMap 同序） |
| 03 | readUrl #requestWithoutUA | 请求 url 去尾 + UA 头="null" |
| 04 | read JSON 数组 | 逐元素解析 + 缺字段回默认（enabled/showWebLog） |
| 05 | validate 首元素空 sourceUrl | NoStackTraceException + wrong_format 文案（资源替身） |
| 06 | read 其余输入 | 同上（分支兜底） |
| 07 | readUrl 逐项无 sourceUrl 键 | NoStackTraceException |
| 08 | file:// Uri 读文本再 read | 嵌套解析成功（fileTable 注入） |
| 09 | file Uri 缺失 | ENOENT 不吞（上游 readText 同样抛） |
| 10 | save 逐条 insert | 调用序 x1,x2（上游 SourceHelp.insertRssSource 批量插入序） |

## 文件锚（改动后必须同步更新本表）

| 文件 | sha256（前 16 位，复算命令 sha256sum） |
|---|---|
| cases/rss-source-importer/case.json | e326644c53e397a0 |
| cases/rss-source-importer/src/prepare.mjs | bebc234587e92aea |
| cases/rss-source-importer/src/scenarios.ts | 1132887645996a22 |
| cases/rss-source-importer/golden.json | 464fb201f046c13e |

## 证据边界（替身可证/失效范围）

- **help/http 替身（HttpStub）**：HttpHelper.okHttpClient/newCallResponseBody/text/decompressed/RequestBuilder/UA_NAME 按 API 面替身，fakeResponses 表注入响应、httpLog 记录请求 url+UA。可证范围 = readUrl 的请求构造（url/UA 特例）与响应解析链；失效范围 = 真实 HTTP（重定向/压缩/超时，由 OkHttpUtils 真身与 HTTP 面其他 case 承载）。
- **@kit.CoreFileKit 替身**：fileIo.readTextSync 走 fileTable 内存表；可证 = file:// 读取与 ENOENT 传播；失效范围 = content://（鸿蒙无 ContentResolver 读文本等价，known-deviations 平台替身：file:// 可证、content:// 失效抛错）。
- **@kit.AbilityKit 替身**：UIAbilityContext.resourceManager.getStringByNameSync 按名返回「格式错误(<名>)」；可证 = 按名取串链路；失效范围 = 真资源表（string.json:17692 三语已入仓，产品侧取真值）。
- **SourceHelp 替身（issue #759 接线后）**：RssSourceImporter.save 委托产品 canonical `help/source/SourceHelp.ets#insertRssSource`，replay 里用同形边界替身记录 insert 序（与 Kotlin harness 的 SourceHelp stub 同语义）；可证 = save 委托调用与批量插入序；失效范围 = SourceHelp 本体（`help-h5-source-help` 承载）与 SQL 面（RssSourceDaoImpl case 承载）。
- **18+ 清单（上游 SourceHelp.insertRssSource 的 is18Plus 分支）**：上游 assets/18PlusList.txt 本仓未携带，按上游 catch 分支 = 空清单 = 全部 insert（行为对齐）；known-deviations 平台替身：替身可证 = 清单空时放行；失效范围 = 清单非空时 18+ 拦截不生效；toast 属 UI 副作用未移植（AppWebDav 同口径）。
- **Gson 等价解析**：复用 data/repository/RssSourceJson.ets（canonical，reuse-index rssSourceJson 族）；与 Gson 的差异（类型不符回默认 vs 抛异常）在 RssSourceJson 头注登记。

## 复现

```bash
apk2hap case --case cases/rss-source-importer --json
PATH="$HOME/.local/bin:$PATH" node scripts/gate-harmony-slice.mjs --case rss-source-importer --json
node scripts/check-case-pin-drift.mjs --changed --json
node scripts/check-no-dup.mjs
```
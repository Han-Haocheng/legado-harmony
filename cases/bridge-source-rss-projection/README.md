# bridge-source-rss-projection（#788 / #785-a：书源 / RSS 源 / RSS 文章投影扩展）

来源任务卡 #788（父卡 #785，来源 #599 剩余清单 A1 + A2 + A6）。基线 `origin/main` = e1b5372；
上游 pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`。

## 被测面（纯投影，实体字段已齐）

| 契约方法 | 产品落点（entry/src/main/ets） | 行投影 | 契约依据 |
|---|---|---|---|
| `source.get` / `source.list` | `bridge/methods/SourceMethods.ets`（`sourceRow` + 6 个规则子对象行 + `sourceMethodSpecs`） | 37 键 = 实体 33 个顶层字段（键名照 `data/entities/BookSource.ets` / 上游 `BookSource.kt`）+ 兼容别名 `sourceUrl`/`name`/`group`/`type`（同 `bookSourceUrl`/`bookSourceName`/`bookSourceGroup`/`bookSourceType`）；规则子对象 `ruleExplore`/`ruleSearch`/`ruleBookInfo`/`ruleToc`/`ruleContent`/`ruleReview` 全字段（11/11/13/10/11/10），缺失为 `null` | `docs/flutter-contract-requirements.md` §书源管理/编辑/调试；Flutter `book_source_edit_page.dart` 所需 56 规则字段 + 3 开关（`enabledCookieJar`/`eventListener`/`customButton`）与基本信息 10 字段 |
| `rssSource.get` / `rssSource.list` | `bridge/methods/RssMethods.ets`（`rssSourceRow`） | 47 键 = 实体 45 个顶层字段（键名照 `data/entities/RssSource.ets` / 上游 `RssSource.kt`）+ 兼容别名 `name`/`group`（同 `sourceName`/`sourceGroup`；`sourceUrl`/`enabled` 与实体同名） | `docs/flutter-contract-requirements.md` §RSS 源 / 订阅 / 发现文章 |
| `rss.article.listByOrigin` | `bridge/methods/RssMethods.ets`（`rssArticleRow`） | 14 实体字段（键名照 `RssArticle.ets` / `BaseRssArticle.ets`）；新增 `content`/`type`/`variable`/`durPos` | 同上；上游 `RssArticle.kt:22,27,30,33` + `BaseRssArticle.kt:19` |

## 场景表（12 场景 / 331 项）

| # | 场景 | 项 | 断言 |
|---|---|---:|---|
| 01 | `source.get 全字段书源` | 98 | 键集合 37 键 + 全部叶值（实体 33 字段 + 别名 + 6 规则子对象 66 字段）与契约夹具逐项一致 |
| 02 | `source.get 未知书源返回 null` | 1 | 未命中返回 `null` |
| 03 | `source.list 全量与最小书源` | 45 | 分页信封（total/nextCursor/items）+ 首行别名/实体键/规则字段 + 最小书源完整 37 键（规则字段为 `null`、默认值正确） |
| 04 | `source.list 过滤与分页` | 12 | `filter.enabled` / `filter.group` / `limit` / `cursor=offset:N` 既有语义不变 |
| 05 | `rssSource.get 全字段订阅源` | 48 | 键集合 47 键 + 全部 47 个叶值与夹具一致 |
| 06 | `rssSource.get 未知订阅源返回 null` | 1 | 未命中返回 `null` |
| 07 | `rssSource.list 全量与最小订阅源` | 55 | 分页信封 + 别名/实体键对照 + 最小订阅源 47 键（默认值正确） |
| 08 | `rssSource.list 过滤与分页` | 15 | `filter.enabled` / `searchKey` / `group` / `limit` / `cursor` 既有语义不变 |
| 09 | `rss.article.listByOrigin 全字段文章` | 15 | 14 键 + 全部叶值；`content`/`type`/`variable`/`durPos` 在场 |
| 10 | `rss.article.listByOrigin 排序分页与默认值` | 15 | `sort` 实参透传、`limit`/`cursor` 分页、默认值文章 4 个新字段（`content=null,type=0,variable=null,durPos=0`） |
| 11 | `兼容别名与既有键保持` | 17 | 书源 4 别名与实体键等值 + 既有 7 键在位；RSS 源 2 别名等值 + 既有 4 键在位 |
| 12 | `键数（契约字段计数）` | 9 | 书源 37 / 六规则 11·11·13·10·11·10 / RSS 源 47 / RSS 文章 14 |

## 证据边界（重要）

- **golden 不是上游 Kotlin 运行产物**：本 case 的上游实体没有对应方法（`sourceRow` / `rssSourceRow` / `rssArticleRow` 是
  本仓 bridge 契约投影，上游 Android 无同构函数）。`golden.json` 由 `src/golden-gen.ts` 按
  `docs/flutter-contract-requirements.md`（#788 口径）与上游实体字段名/默认值**独立手写**生成（不 import 产品代码、不编译/运行上游 Kotlin）。
- **actual 来自产品 .ets 重放**：`prepare.mjs` 把产品 `.ets` 复制为 `.ts`，Node 以 `--experimental-strip-types` 直跑；
  `AppModule` / `RssModule` 等为内存同形边界替身。本 case 证明的是**产品行投影与契约字段清单逐项一致**、
  既有过滤/分页/别名行为不回归；**不等于** Android 运行时等价，也**不覆盖** ArkTS 编译期类型检查（由 reach 门禁覆盖）。
- **字段值唯一性**：夹具每个实体字段取互不相同的值，能抓出键映射到错字段、漏字段、多字段与默认值偏差。
- **golden 与 actual 字节相同**（sha256 见下表）是本案 `flatten.ts` 确定性格式化的预期结果；比对的是 331 项文本。

## 边界替身（仅非被测依赖）

- `di/AppModule.ts`：`bookSourceDao.all/allEnabled/allDisabled/groupSearch/getBookSource`、`rssSources.getByKey` 读 `CaseState` 内存表；其余仓储/dao 空壳（写路径不在场景内）。
- `ui/rss/RssModule.ts`：`sources.flowAll/flowDisabled/flowEnabled/flowSearch/flowGroupSearch/flowEnabledSearch/flowEnabledByGroup` + `articles.flowByOriginSort` 读 `CaseState`。
- `service/BookSourceImport`、`data/repository/RssSourceEditRepository`、`data/repository/RssSourceJson`、`RuleSub`：仅满足模块链接（对应写方法不在场景内）。
- `Cache`/`ExploreKind`/`BookSourceExtensions`/`RssReadRecord`/`RssStar`/`RuleData`/`RuleBigDataHelp`/`StringExtensions`/`CacheDao`：实体类加载所需的最小替身（相关实例方法不在场景内）。
- `@kit.BasicServicesKit`：`BusinessError` 最小替身（`BusSpec.arktsCodeOf` 的类型与 `.code` 读取面）。

## 判据读数（本分支实测）

| 项 | 读数 |
|---|---|
| 场景 / 项 | 12 场景 / 331 项 |
| fidelity | verdict=PASS、fidelityPct=100（331/331 项、12/12 场景）、missingScenarios=0、totalItems=331 |
| case | prepare / replay / fidelity 三 stage PASS |
| 产品依赖钉 | `prepare.mjs` 16 条（SourceMethods / RssMethods / BusSpec / BusPage / BookSource / RssSource / RssArticle / BaseRssArticle / 规则实体 8 文件） |
| 契约文档 | `docs/flutter-contract-requirements.md` 对应 5 行（source.list/get、rssSource.list/get、rss.article.listByOrigin）已写明字段口径 |
| registry | 仅投影字段扩展、无新增/改名方法；registry 数由 `gen-flutter-bus.mjs --check` 校验一致（不写死数字） |

## 复现

```bash
cd <repo>/
node cases/bridge-source-rss-projection/src/prepare.mjs
node --experimental-strip-types cases/bridge-source-rss-projection/src/scenarios.ts
apk2hap verify-fidelity --golden cases/bridge-source-rss-projection/golden.json --actual out/case/bridge-source-rss-projection/actual.json --json
node --experimental-strip-types cases/bridge-source-rss-projection/src/golden-gen.ts
```

`golden-gen.ts` 仅在契约夹具/字段表变更时重跑（不读产品代码）；`prepare.mjs` 的 16 条产品 sha 钉漂移即 exit 2。

## 固定产物 sha256

| 文件 | sha256 |
|---|---|
| `entry/src/main/ets/bridge/methods/SourceMethods.ets` | `1b5352b00b4e850486c1f37e751417e40bc5303d0e2f9715ef855e48093cbaa6` |
| `entry/src/main/ets/bridge/methods/RssMethods.ets` | `389b34bfe7735c2352d0fa2c513dcb79010fbd1eadca369f6357f0134b8c0944` |
| `entry/src/main/ets/bridge/BusSpec.ets` | `d831467490e791ca9bd3763fcb17cc0a2f89c3009e95ba0a81725e67953385ef` |
| `entry/src/main/ets/bridge/BusPage.ets` | `22aa5f951734fcbd7db60c70eec29f8f7aaf4da201adda75ae0cb7d8b3ac7afc` |
| `entry/src/main/ets/data/entities/BookSource.ets` | `f9de13613d6bbd6a622e86dec52aad8040d65471a4b20a179216f826b4180c6a` |
| `entry/src/main/ets/data/entities/RssSource.ets` | `adee434d929d696b3fdcf03167b5ba42daad877869e3bd85e81794872f1ac110` |
| `entry/src/main/ets/data/entities/RssArticle.ets` | `c3289dcc623097221743a3b7e9bb14846953a2a37c058f046814377e86790f4d` |
| `entry/src/main/ets/data/entities/BaseRssArticle.ets` | `6c908cb2f64bb83a2bcb01657bcd874eef5c75b914cfff320cd6df0a42f3e4f3` |
| `cases/bridge-source-rss-projection/case.json` | `37cc8deeb579000fd6233ad2664aa854039334ea6d65d8333259b9bacfa2a32c` |
| `cases/bridge-source-rss-projection/golden.json` | `70b211f34543a87e4878769bea939fa431eccde5331ab6c86bf8ccfe1e6c682b` |
| `cases/bridge-source-rss-projection/actual.json` | `70b211f34543a87e4878769bea939fa431eccde5331ab6c86bf8ccfe1e6c682b` |
| `cases/bridge-source-rss-projection/src/prepare.mjs` | `c69689b74c1cccfb265fed7e3c1410e58419aa392b64dac7fce813a2ff5e1122` |
| `cases/bridge-source-rss-projection/src/fixtures.ts` | `ede105141d9200eb1e62b593408e3b12840663e5638842d531d8d8433448957d` |
| `cases/bridge-source-rss-projection/src/flatten.ts` | `7cbca4fbcd57872e080e30e9ccf25109893c015ce3292d345106cd2f246beaef` |
| `cases/bridge-source-rss-projection/src/pages.ts` | `d1a2ac66b7ec08afd619667df3cda5c0562faa683e68a7db86b8c2598483a84c` |
| `cases/bridge-source-rss-projection/src/golden-gen.ts` | `3348a9fcd2dd13f53619b256597390bc859092bdc04da01bc4254f345cd8231f` |
| `cases/bridge-source-rss-projection/src/scenarios.ts` | `56d94051cb2657f77296e1456b95175b4e46110daf759ad2ae2102a023fa1e95` |

> 规则实体 BookListRule/SearchRule/ExploreRule/BookInfoRule/TocRule/ContentRule/ReviewRule/RuleJson 8 文件的 sha 钉与 `cases/data-d2-rule/README.md` 同源，统一在 `src/prepare.mjs` 的 `PRODUCT_PIN_SHA` 维护（本表不重抄，避免重复事实）。

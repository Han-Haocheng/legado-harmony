# data-d1-api —— data 层批 D1：api 8 件（A 档 5 件 golden + B 档 BookController + C 档 ReaderProvider/ShortCuts）

来源：任务卡 #682（承接侦察 #679 `.tmp-work/data-inventory.md` D1 批）；上游 pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`（UPSTREAM.lock）；
产品基线 `origin/main` `7d135dc`（2027-01-02）。上游前缀 `app/src/main/java/io/legado/app/`，产品前缀 `entry/src/main/ets/`。

## 证据边界

- golden 由闭包内上游 Kotlin 真身 5 文件（`api/ReturnData.kt`、`api/ReaderWebChapter.kt`、`api/controller/{ReplaceRule,BookSource,RssSource}Controller.kt`）
  经 kotlinc 编译执行产出（5 场景 / 59 项）。边界 stub 只经 `manual-extractions.json` 注入：`appDb` 假 DAO、
  `ReplaceRule/BookSource/RssSource` 实体最小字段、`GSON` + `fromJsonObject/fromJsonArray`（共享 `cases/_shared-stubs/gson`）、
  `TextUtils`、`org.jsoup.nodes.TextNode/Element`、`ReaderChapterSource`、`SourceHelp`、`utils.replace`、`stackTraceStr`、`androidx.annotation.Keep`。
- 重放跑的是产品 `.ets` 复制出的 `.ts`（Node `--experimental-strip-types`；prepare 只改 import 后缀 / 接口名转 `import type` /
  把产品 `AppModule`、`CacheManager`、`DomBridge` 换成 case 替身）；证明的是产品 ETS 语义与本案 stub 边界语义一致，
  **不等于**与原 Android 实现等价，**也不是** ArkTS 运行时等价。
- 替身可证范围：`GSON` 只覆盖本案用到的 POJO/List/Map 解析与序列化；`TextNode/Element` 只覆盖本案两个 `outerHtml` 语义；
  产品 replay 的 `Dom.ets#outerHtmlOf` 跑真实源码（`DomBridge` 解析入口未触达）。
- 替身失效范围：真实 Gson Unsafe 反射/pretty 文本字节形态（golden 只按解析后结构对比）；jsoup 其余节点/属性/父子缩进；
  真实 Room/HTTP/WebApi/KtorServer 调用方；Android `ContentProvider`/`ShortcutManager` 平台行为。
- **B 档 BookController**、**C 档 ReaderProvider/ShortCuts** 未进本 case golden，按 `docs/known-deviations.md`「data 层批 D1」节登记为未验证。

## 范围（上游 8 文件 / 924 split 行）

| # | 上游（`api/` 下） | 行 | 档 | 产品落点 | 证据 |
|---|---|---|---|---|---|
| 1 | `ReturnData.kt` | 30 | A | `api/ReturnData.ets` | golden s01（4 项） |
| 2 | `ReaderWebChapter.kt` | 47 | A | `api/ReaderWebChapter.ets` | golden s02（5 项） |
| 3 | `controller/ReplaceRuleController.kt` | 99 | A | `api/controller/ReplaceRuleController.ets` | golden s03（15 项） |
| 4 | `controller/BookSourceController.kt` | 81 | A | `api/controller/BookSourceController.ets` | golden s04（17 项） |
| 5 | `controller/RssSourceController.kt` | 78 | A | `api/controller/RssSourceController.ets` | golden s05（18 项） |
| 6 | `controller/BookController.kt` | 355 | B | `api/controller/BookController.ets` | 无 golden；窄端口替身四档登记 |
| 7 | `ReaderProvider.kt` | 165 | C | `api/ReaderProvider.ets` | 无 golden；C 档未验证登记 |
| 8 | `ShortCuts.kt` | 69 | C | `api/ShortCuts.ets` | 无 golden；C 档未验证登记 |

### A 档上游 → 产品对照

| 上游 | 产品 | 形态映射 |
|---|---|---|
| `ReturnData`（isSuccess/errorMsg/data + 两 setter） | `ReturnData` | 字段名/默认值/setter 链式返回 this 逐字对齐；`private set` 不强复制 |
| `ReaderWebChapter.fromSource` + `ReaderWebParagraph` | 同名类 + 静态 `fromSource` | `filterNot`/`map`/`filter` 顺序保留（空段先消费 block 再过滤）；jsoup 两处 outerHtml → `lib/jsoup/Dom.ets#outerHtmlOf` |
| `object ReplaceRuleController` | `ReplaceRuleController` 静态类 | `val allRules` → `async allRules()`；GSON→JSON.parse/stringify；DAO→`AppModule.replaceRules`（maxOrder/insert/delete） |
| `object BookSourceController` | `BookSourceController` | `val sources` → `async sources()`；解析→`BookSource.fromJsonArray`；`deleteSources` 委托 `help/source/SourceHelp.ets#SourceHelp.deleteBookSources`（issue #759 接线，旧内联删源已删，含 `SourceConfig.removeSource`） |
| `object RssSourceController` | `RssSourceController` | 解析→`RssSourceJson#rssSourceFromJson`；DAO→`AppModule.rssSources`（flowAll/getByKey/insertSources）；`deleteSources` 委托 `help/source/SourceHelp.ets#SourceHelp.deleteRssSources`（issue #759 接线，旧内联+clear 已删） |

### B/C 档处置（四档登记见 `docs/known-deviations.md`）

- **BookController（B）**：13 个方法按上游分支转写；平台缺口经 5 个窄端口注入（`BookCoverPort` / `BookContentCachePort` /
  `BookLocalBookPort` / `BookReadStatePort` / `BookCastLabelsPort`），正文管线走既有 `service/BookContentAdapter#createContentProcessor`，
  语义分支解析器走 `ReaderChapterSourceParser.parse`，`AndroidReaderHtmlSemanticTextResolver` → `ReaderHtmlText#htmlToReaderText`；
  **无 golden**，边界与失效范围逐条登记 known-deviations。
- **ReaderProvider（C）**：17 个 `ReaderRequestCode`（含 `SaveBookProgress` 有枚举无 URI 的上游原状）、16 条 URI 路由与
  insert/delete/query 分发、`SimpleCursor` JSON 载荷逐条保留；ContentProvider/ContentValues/UriMatcher/MatrixCursor 以本文件最小接口承接。
- **ShortCuts（C）**：3 条快捷方式（`lastRead` / `readAloud` / `bookshelf` 注册顺序、labels/icon 资源键、双 intent 与 `action=readAloud` extra）
  保留；平台写入经 `ShortCutRouterPort`/`ShortCutManagerPort` 注入，未注入时只记日志/抛错（不假装已注册）。
- **§5.1 收口**：`service/web/WebApi.ets:75 ApiResult` 是既有异名等价信封（service/web 不在本卡写域），已登记
  `docs/facts/reuse-index.json#apiReturnData`（status=migrating，deletePlan 另开卡删 ApiResult 并改 okJson/failJson 走 ReturnData）；未并行新增第二份。

## 场景表（5 场景 / 59 项）

| 场景 | 项 | 断言 |
|---|---|---|
| `s01_return_data` | 4 | 默认值 / `setErrorMsg` 链式 / `setData` 链式 / `setData` 清 errorMsg |
| `s02_reader_web_chapter` | 5 | 标题块过滤；Html/Paragraph(Text+Image) 拼接；空段先计算后过滤仍消费游标；Text 空白归一+实体转义；img src 属性转义 |
| `s03_replace_rule` | 15 | allRules 结构；saveRule null/坏 JSON/数组/自动 order=maxOrder+1/显式 order；delete null/按 id；testRule null/坏 JSON/缺 rule/字面量/正则分组/rule 为 JSON 字符串/坏正则非空 stack |
| `s04_book_source` | 17 | sources 空/非空排序；saveSource null/坏 JSON/数组/缺名/成功；saveSources null/坏 JSON/空数组/混入空白与 null；getSource 空参/未找到/命中；deleteSources null/坏 JSON/成功+缓存清理 |
| `s05_rss_source` | 18 | sources 空/非空排序；saveSource null/坏 JSON/数组/缺名/成功；saveSources null/坏 JSON/空数组/非数组/混入空白与 null；getSource 空参/未找到/命中；deleteSources null/坏 JSON/成功+缓存清理 |

## 复现

```bash
# 三 stage（prepare → replay → fidelity）
apk2hap case --case cases/data-d1-api --refs .tmp-work/refs --json --timeout 180000

# 单步（在仓根执行）
node cases/data-d1-api/src/prepare.mjs --refs .tmp-work/refs
node --experimental-strip-types cases/data-d1-api/src/scenarios.ts
apk2hap verify-fidelity --golden cases/data-d1-api/golden.json \
  --actual out/case/data-d1-api/actual.json --json
node scripts/gate-harmony-slice.mjs --no-cache
```

判据：`verdict=PASS`、`fidelityPct=100`、`missingScenarios=0`、`totalItems=59`；`apk2hap case` 三 stage PASS。

## 固定产物（sha256）

| 文件 | sha256 |
|---|---|
| `cases/data-d1-api/golden.json` | `dd5b982a8ceda2b40fba77d8a234edc343271cd7e84459c4ac855762ee775c57` |
| `cases/data-d1-api/actual.json` | `b29cf64ba7e0587d31c5ea8649425db9be356896726040fe1bd15e216b0ba4f5` |
| `cases/data-d1-api/harness/Main.kt` | `7c75b526affef53df582695ec9a5e7faaa54852cf42ec63160f1f90004b282f1` |
| `cases/data-d1-api/manual-extractions.json` | `0c9f9088beac7a6588b352e398b64471e3a5e00082c76aff8c47f9ddedb94e64` |
| `cases/data-d1-api/src/prepare.mjs` | `98c90ed54fa334bfcf0ffd50fcaca22b13da2d5aaa753b47db8f06ece1d54c1e` |
| `cases/data-d1-api/src/scenarios.ts` | `80eeb56a3f190c06257fdf46171d04fbf3c9138e786ca2bb7fd41244b3d5fe91` |
| `cases/data-d1-api/case.json` | `c4955c37a9c210f78a04dd46b579a19b7b8e3f4172de319782d536a6077e0cfd` |
| `entry/src/main/ets/api/ReturnData.ets` | `f8aae973d96310312566824e6e823ab5941b205e716869392b252b74ab5489e5` |
| `entry/src/main/ets/api/ReaderWebChapter.ets` | `d7a16355455e67ad1d879d632fc8d916515da86da7c4974dfacbf2a8038731fc` |
| `entry/src/main/ets/api/controller/ReplaceRuleController.ets` | `f566d297a0a37eb4cefee5c19425633447d0a7b050781dbb0a65f8d9889594c1` |
| `entry/src/main/ets/api/controller/BookSourceController.ets` | `8624e2048927adad22e3e8193779f742222534ba87d9a5b3a0aafa6bca500c25` |
| `entry/src/main/ets/api/controller/RssSourceController.ets` | `1870d19de9cca1ce9988f875d6d78005c45b6719021589624b56ded4830f33f1` |
| `entry/src/main/ets/api/controller/BookController.ets` | `ea7f6d4cbf16e73c8b8635409802877ded611488c5d3ea8be50aef587811027e` |
| `entry/src/main/ets/api/ReaderProvider.ets` | `774ac5f067b5fe91ef57e1263674c5cc6618606a1a8993b9feff49eb99384dd9` |
| `entry/src/main/ets/api/ShortCuts.ets` | `4fe698b5aa5b18fcf8187a8068cbcadcb795447a7272806f2870e0850ca65943` |

## 转写面（重要）

- A 档 5 文件全部落盘同路径 `.ets`，无未转文件；`ReaderWebChapter` 依赖的 `ReaderChapterSource`/`Dom.ets` 均已在产品树。
- B 档 `BookController` 13 方法均落盘但依赖 5 个注入端口 + 既有产品适配层，**未验证**（无 golden、未编译/未设备）。
- C 档 `ReaderProvider`/`ShortCuts` 静态转写已落盘，平台侧无 `ContentProvider`/`ShortcutManager` 等价物、**未验证**（无 golden、未设备）。
- 已知未覆盖：`ReplaceRuleController.testRule` 正则超时无法中断单次回溯、`@js:` 替换不支持；`BookController` 的 `Book` JSON 字段子集与 `width` 非法整数回落缺口；C 档 `update/getType` 异常与设备注册。

## 未验证风险

1. B/C 档 3 文件无 golden，产品编译与可达性由 Lead 的整树构建/门禁另测（本卡四门禁不含 build）。
2. golden 边界为 stub 语义：真实 Gson/jsoup/Room 行为与 stub 的差异不在 59 项内。
3. `ReaderProvider`/`ShortCuts` 的鸿蒙平台映射（HTTP/DataShare/快捷方式服务）尚未有对应装配卡，设备侧行为待另卡点检。
4. `BookController` 的 `Book.save()` tag 规则应用、`BookHelp.getContent` 缓存与 `ReadBook` 同步态在端口未注入时走降级分支。

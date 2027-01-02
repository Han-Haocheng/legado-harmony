# help-h5-source-extensions（逻辑层 1:1 · help 其它域批 H5：BookSourceExtensions 残项补全）

来源：任务卡 #746（侦察 #698 / `.tmp-work/help-inventory.md` §3/§4 批 H5，被测 BookSourceExtensions）；上游 pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`；
产品分支 `feat/issue-746-help-h5`，本 case 被测 BookSourceExtensions，落点 `entry/src/main/ets/help/source/`（上游 `app/src/main/java/io/legado/app/help/source/`）。

## 被测面（1 目标文件 + 2 上游依赖）

| 上游文件 | 行 | 产品 .ets | 函数与行为 |
|---|---:|---|---|
| `BookSourceExtensions.kt` | 136 | `help/source/BookSourceExtensions.ets` | getExploreInfoMap（LruCache(99)）/ exploreKinds（文本 A::B、JSON、@js:/<js> 求值 + 内存/ACache 缓存 + 每源 Mutex）/ clearExploreKindsCache / exploreKindsJson / getBookType；BookSourcePart 版本（getBookSource()!! → 可注入 lookup） |
| `CryptoUtils.kt` | 55 | —（闭包依赖，供 MD5Utils） | 上游依赖真身 |
| `utils/MD5Utils.kt` | 26 | —（闭包依赖） | 上游依赖真身（md5Encode） |

## 复用核对与收口

- 产品原有 `data/entities/BookSource.ets` 内联 exploreKinds/clearExploreKindsCache 与 6 个解析 helper；`model/webBook/WebBook.ets` / `BookList.ets` 各有一份 getBookType 私有实现；`ExploreRepository.refreshSourceExploreKinds` 记 TODO 未清缓存。
- 本批落 canonical 后同 PR 删除旧内联：BookSource 的 exploreKinds/clearExploreKindsCache 改为委托 `exploreKindsOf` / `clearExploreKindsCacheOf`；WebBook/BookList 改引 `getBookTypeOf`；ExploreRepository 补 `source.clearExploreKindsCache()`。
- `getExploreInfoMap` 复用产品 `utils/InfoMap.ets`（未重写）；`clearExploreKindsCacheOfPart` 的 `BookSourcePart.getBookSource()` 产品实体未落，收成可注入 `BookSourceLookup` 参数。

## 判据读数（本分支实测）

| 项 | 读数 |
|---|---|
| 闭包 | 3 个上游 pin 文件（BookSourceExtensions / CryptoUtils / MD5Utils），0 个 stub 在闭包内 |
| golden | `gen-golden` exit 0、`stable=true`、`runs=2`；11 场景 / 40 项 |
| golden sha256 | `f3746c912c111e8719a4c418cbedd9cb8c720db4a0cb7097fe8e43caa81a6449` |
| fidelity | `verdict=PASS`、`fidelityPct=100`（40/40 项、11/11 场景）、`missingScenarios=0`、`totalItems=40` |
| case | prepare / replay / fidelity 三 stage PASS |
| 产品依赖钉 | `prepare.mjs` 6 条（BookSourceExtensions / SourceScopeBindings / ExploreKind / FlexChildStyle / BookSourceType / BookType） |

## 场景表（11 场景 / 40 项）

| 场景 | 项 | 断言 |
|---|---:|---|
| s1_text_kinds | 3 | A::u1&&B::u2+换行C → A=u1;B=u2;C=null；count=3；二次同实例 |
| s2_json_kinds | 2 | JSON title/url 反序列化；二次同实例 |
| s3_empty_explore | 3 | exploreUrl null/空串/纯空白 → 空列表 |
| s4_text_edges | 4 | 尾随空段得空 title kind（=null）；无 url；前置 ::；多冒号取前两段 |
| s5_js_branch | 5 | @js: 去前缀得 jsStr；infoMap 内容 JSON 绑定；ACache 落 ruleStr；解析结果 J1,J2 |
| s6_js_error | 5 | 求值抛 boom → ERROR:boom；evalCalls=1；重试不再求值（缓存命中，同实例）；ACache 无写入 |
| s7_clear_json | 5 | exploreKindsJson 命中缓存；clear 后空；清后重新求值（calls=2）；JSON 规则直接返回 exploreUrl |
| s8_book_type | 6 | 0→8、1→32、2→64、3→136、4→4、99→8 |
| s9_part | 3 | Part 版本取到源并返回 P=p；清缓存后再解析；缺源抛错 |
| s10_info_map | 2 | 同源同实例+sourceUrl；Lru(99) 访问刷新保留 u0/u2、淘汰 u1 |
| s11_js_tag | 2 | <js>bar()</js> → jsStr=bar()；文本结果 TA=ua;TB=ub |

## 平台替身与证据边界（BookSourceExtensions · 平台替身档 4，登记见 `docs/known-deviations.md`「help 批 H5 四档登记」）

- `BookSourceExtensions.ets`：扩展函数→自由函数；Mutex→SourceKindMutex；ConcurrentHashMap→Map；LruCache→Map 插入序+访问刷新+超 99 删最旧；ACache→CacheManager 文件段（键=SourceScopeBindings.exploreKindsKey，与上游 md5 键形不通用）；evalJS→SourceScopeEvaluator + InfoMap 内容 JSON 绑定；GSON→JSON 字段解析；Part.getBookSource→BookSourceLookup 参数；printOnDebug→Logger.error。**可证范围**：s1–s11；**失效范围**：真实 QuickJS/Rhino 求值与 infoMap put/get 方法面、多线程并发、ERROR 项堆栈文本。
- **golden 边界**：golden 由 pin `2e2c63c3` 的上游 Kotlin 文件经 kotlinc 编译执行；边界 stub 只在 `manual-extractions.json`（rhino runScriptWithContext / BookSource·BookSourcePart·ExploreKind(entities.rule) / ACache / InfoMap / GSON.fromJsonArray / hutool Base64 / kotlinx.coroutines 与 sync / BookSourceType·BookType / androidx.collection.LruCache）。**golden 基于 stub，不等于真实 Android/Rhino 运行时等价。**
- **replay 边界**：replay 跑产品 `.ets` 复制出的 `.ts`（BookSourceExtensions/SourceScopeBindings/ExploreKind/FlexChildStyle/BookSourceType/BookType 产品真身；BookSource/BookSourcePart/CacheManager/InfoMap/SourceScopeEvaluator/AppLog 同形替身），证明的是**本矩阵逐项同值**，**不是 ArkTS 运行时等价**。

## 转写面

1/1 目标文件全部转写，无未转文件。

## 复现

```bash
node cases/help-h5-source-extensions/src/prepare.mjs --refs refs
node --experimental-strip-types cases/help-h5-source-extensions/src/scenarios.ts
apk2hap verify-fidelity --golden cases/help-h5-source-extensions/golden.json --actual out/case/help-h5-source-extensions/actual.json --json
```

## 固定产物 sha256

| 文件 | sha256 |
|---|---|
| `entry/src/main/ets/help/source/BookSourceExtensions.ets` | `400f0d8574fdc0970399167220aca821454fe5cc3b2588fbda65a7978a8c2433` |
| `cases/help-h5-source-extensions/golden.json` | `f3746c912c111e8719a4c418cbedd9cb8c720db4a0cb7097fe8e43caa81a6449` |
| `cases/help-h5-source-extensions/actual.json` | `de671eede96fd8c1977556112dd41a5b76fe0042c95866de8adc46ead338522c` |
| `cases/help-h5-source-extensions/harness/Main.kt` | `036f10effe3d06469460c53ac3e299ef6d233518267a9abfcf38b922a5fb4086` |
| `cases/help-h5-source-extensions/src/scenarios.ts` | `2f7a46c53daa0d7c9a4ecd75bf3506da20a4b798d03a2bac9c44e09ca62c0090` |
| `cases/help-h5-source-extensions/src/prepare.mjs` | `c49d39a9a4cbd20ebc599624439d11a2af533c861f1a3aeb995f42313804a69b` |

# flutter-contract-784b —— #793（#784-b）阅读器数据点契约扩展：高亮规则投影 / 章节样式区间 / 样式 10 字段

被测物（产品真身）：

| 文件 | 角色 |
|---|---|
| `entry/src/main/ets/bridge/methods/ReaderMethods.ets` | 注册表 +2（`reader.highlightRules.list` / `reader.chapter.styles`，registry 142→144）；`reader.style.get/set` 扩 10 字段（`STYLE_WRITABLE` + `stylePayload` + `applyStylePatch`）；提取共享 `ProcessedChapter` / `loadProcessedChapter` helper（`reader.chapter.content(processed=true)` 与 `reader.chapter.styles` 共用）；`highlightRuleRow` 36 字段；`characterStyleToBus` 16 字段 + `underlineToBus` 10 子字段 + `backgroundImageToBus` 14 子字段；`compiledIntervalsToBus` 区间投影 |
| `entry/src/main/ets/di/AppModule.ets` | 新增 `highlightRuleRepository` 懒建单例 getter（`new HighlightRuleRepository(AppModule.highlightRule, AppModule.castCharacters, AppModule.context)`） |
| `entry/src/main/ets/feature/reader/core/style/ReaderCharacterStyle.ets` | 新增只读访问器 `ReaderCompiledStyleRanges.intervals()` + `ReaderCompiledStyleInterval`（不改 `compile`/`resolve` 语义）；#792 case `reader-highlight-style` 产品钉已刷新 |
| `docs/flutter-contract-requirements.md` | 新增「阅读器契约扩展（#784 / #793）」节；交付现状 registry 142→144（表外 32→34）、现有 bus 面 reader 5→7（表外）、统计节同步；116 方法口径不变 |
| `docs/known-deviations.md` | 新增「阅读器数据点契约扩展（#793 / 784-b）」C 类差异 4 条（密度缺省/scaled 缺省、背景图端口 `background=null`、坐标文本与 `htmlToReaderText` 降级、case 证据边界） |
| `flutter_module/lib/bus/bus_registry.g.dart` / `bus_typed.g.dart` | 生成器产物（`node scripts/gen-flutter-bus.mjs` 重生成，非手改；registry=144） |

## 证据边界（不许夸大）

- **无 golden / 无 fidelity**：本 case 断言的是 **Flutter 契约投影字段 / 共享处理链 / 注册表与文档同步**（控制层契约面），不是 1:1 数据层/模型层等价性证据；等价性证据在 #792 的 `cases/reader-highlight-style`（6 场景 / 81 项 fidelity 100%）。
- **判据为源级静态断言**：`verify.mjs` 先去注释，再比对字段赋值、调用点与生成物字符串；它不执行产品 `.ets`，因此不构成 ArkTS 运行时行为等价的证明（PIPELINE 硬性规则 8）。
- **上游依据**（pin `2e2c63c`）：`data/entities/HighlightRule.kt:9-67` + `data/repository/HighlightRuleRepository.kt loadEnabled(configName)`；`feature/reader/core/source/ReaderChapterSource.kt:93 withTitleVisibility / :103 semanticTitle / :87 semanticContent`；`legacy/LegacyReaderChapterPaginator.kt:161-165`（`titleMode != 2 || chapter.isVolume || content.textList.isEmpty()`）；`legacy/LegacyReaderPaginationStyleFactory.kt:103-108`（`ReaderTitleSegmentation` 四字段）；`legacy/LegacyReaderStyleRangeMapper.kt:43-70`（map）；`help/config/ReadBookConfig.kt` `Config.underline*/dotted* :612-620`、`Config.bgAlpha :560`。
- **口径偏差**（详见 `docs/known-deviations.md`）：「阅读器数据点契约扩展（#793 / 784-b，2027-01-03）」节——`densityPx` 缺省走 `ReaderParagraphStyleFactory.densityPx()`、`scaledDensityPx` 缺省同 `densityPx`（fontScale=1）；`produce(..., background=null)` 不注入背景图端口；`<usehtml>` 语义文本走 `htmlToReaderText`（无 `ReaderView` 图片路径重写）；`titleText/bodyText` = `semanticTitle/semanticContent`，与 `reader.chapter.content(processed=true)` 的 `content` 在含 `<img>` / `<usehtml>` / `[newpage]` 章节不同。
- **未验证项**：未构建 / 未跑 reach / 未设备点检（由 Lead 在唯一构建树执行）；Flutter 手写页（`reader_page.dart`）按任务边界未改，样式区间消费与 9-slice 几何由 #350 前端车道另接。

## 复现

```bash
node cases/flutter-contract-784b/prepare.mjs
node cases/flutter-contract-784b/verify.mjs --json
node scripts/gen-flutter-bus.mjs --check
node scripts/gate-harmony-slice.mjs --case flutter-contract-784b --no-cache --json
```

判据：prepare exit 0；verify exit 0、`total=42 / passed=42 / failed=0 / scenarios=6`；`gen-flutter-bus --check` rc=0（registry=144）；门禁 `pass=true`、`fail=0`、`skip=0`。

## 固定产物（sha256）

| 文件 | sha256 |
|---|---|
| `cases/flutter-contract-784b/case.json` | `7835ec185048f1f599356b45d8d05579aea317480193a1fadfe2cf2f21e84c8e` |
| `cases/flutter-contract-784b/prepare.mjs` | `a8606aec1bc92cbdaebffb2959fb65557c53ac57084bdf211ccf8e4bdf4244d3` |
| `cases/flutter-contract-784b/verify.mjs` | `fc6073195bd221cb8a175421a807c54227440bed569d6890e21e2cbb6a0d5f2c` |
| `entry/src/main/ets/bridge/methods/ReaderMethods.ets` | `754d484f8e1741b719761b8b506126b220e05f06d42eeb39c5ac4d607a99c2de` |
| `entry/src/main/ets/di/AppModule.ets` | `5fb5f85ab8ed564e70588bfaf08945f919e545a2452e487b7706c0cf0443ece4` |
| `entry/src/main/ets/feature/reader/core/style/ReaderCharacterStyle.ets` | `7494de221153de3b2c94286423ced4425fb169365ba4943a1518062dc7311770` |
| `entry/src/main/ets/data/repository/ReadStyleHighlightProducer.ets` | `f49d6310b4da71015f277276a06cb8bbb939f01a8bcc047037a2dfa8dc315ff5` |
| `docs/flutter-contract-requirements.md` | `a9577bd0e811d94ce0d0737e2437a6f211260d411faa49726fc26a0b3c468d7f` |
| `docs/known-deviations.md` | `7fa3de1780a9f85baaa3efb41e5142f1b8124c0bd18a5e9fe65d0ab640556bc8` |
| `flutter_module/lib/bus/bus_registry.g.dart` | `7b66830e2faf3556bc6d55e632bbe901dde11d6e99aaf9936f068b2b4aeccb36` |
| `flutter_module/lib/bus/bus_typed.g.dart` | `619296e8fc52e196a8c253cdbe22a2596485bacc92b60e2e23508a032558a8ec` |

上表锁的是被测物与 harness 本体；产物改动即哈希变化，便于复核。`prepare.mjs` 同步钉住其中 6 个产品/生成物文件（`assertProductPins`，钉形①），产品漂移即 fail-closed 退 2。

## 断言结构（6 场景 42 项）

| 场景 | 断言内容 |
|---|---|
| s1-style-fields（7） | `stylePayload` 10 新字段直取 `config.<同名>`、总数 32；`STYLE_WRITABLE` 含 10 新字段且保留原 20 字段（总数 30）；`applyStylePatch` 10 字段类型分支（bool×3 / number×5 / string×2）与写回；别名冲突守卫保留；`reader.style.get/set` 注册表 returns 同步 10 字段且同形 |
| s2-highlight-rules（8） | `highlightRuleRow` 36 字段同名同序且直取 `rule.<同名>`（null 原样、无 `??`）；`runHighlightRulesList` 走 `AppModule.highlightRuleRepository.loadEnabled(configName)`、`configName` 缺省回退 `ReadBookConfig.durConfig().name`、payload 写 `configName/count=rules.length/rules`；代码面不碰 `HighlightTagRule`；AppModule 懒建 `HighlightRuleRepository` 单例 getter；registry 单行 params/returns |
| s3-chapter-styles（9） | 共享 processed helper（`createContentProcessor` + `getContent(raw,false)`，两方法共用）；`parseChapterSource(processed.bookContent, index, false, htmlToReaderText)`；`ReaderTitleSegmentation` 四字段取自 `config.titleSeg*`；`withTitleVisibility` 条件同上游 + `titleText/bodyText` 取 `semanticTitle/semanticContent`；`metricsFromConfig` + `produce(titleText, bodyText, config.name, metrics, null)`；参数/卷章 fail-closed；`densityPx`/`scaledDensityPx` 正数校验与缺省；禁止 token（`textBackgroundRuns`/`mergeBackgroundBounds`/`underlineRuns`/`buildRuns`/`mapRules`/`matchRanges`/`new RegExp`/`ReaderPaginator`/`page.elements`）零命中；registry 单行 params/returns |
| s4-interval-style（7） | `ReaderCharacterStyle` 16 字段同名同序；`underline` 10 子字段；`backgroundImage` 14 子字段；null 原样保留（非空才嵌套投影、无 `??`）；`compiledIntervalsToBus` 只输出非 null 项、TITLE 在 BODY 前、每行 `target/start/endExclusive/style` 4 字段；`ReaderCompiledStyleRanges.intervals()` 只读访问器（不碰 cursor、由 compile 产物派生）；`reader.chapter.styles` 返回 6 字段 |
| s5-registry-doc-sync（6） | 注册表方法总数 144 且方法名唯一；`bus_registry.g.dart` 144 行且两新方法 + style get/set returns 同步；`bus_typed.g.dart` 生成 `readerHighlightRulesList` / `readerChapterStyles` 签名 + 注释同步；契约文档新增节/两方法行/registry 144/表外 34 条/116 口径不变；`known-deviations.md` C 类节已登记；`gen-flutter-bus --check` rc=0 且 registry=144 |
| s6-boundaries（5） | `reader.chapter.content` 注册表 params/returns 未变；负载仍 6 字段且不含 styles/intervals；无新 event topic（仅 `READER_PROGRESS_TOPIC`、`publishTopic` 仍 1 处）；`STYLE_WRITABLE` ⊆ `stylePayload` 字段集；`reader.*` 注册表恰 8 个方法（只加两条） |

## 未覆盖（登记，不阻塞）

- golden / fidelity：投影契约无 Kotlin 可比产物，不产 golden（本 case 不主张等价性）；等价性证据在 #792 `cases/reader-highlight-style`。
- 构建 / 整树 reach / 设备点检：由 Lead 在唯一构建树与设备车道执行。
- Flutter 手写页面字段消费：`reader_page.dart` 未改（前端车道 #350 后续接入）。

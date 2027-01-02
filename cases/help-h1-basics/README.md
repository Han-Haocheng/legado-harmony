# help-h1-basics（逻辑层 1:1 · help 其它域批 H1：A 档基础 8 文件）

来源：任务卡 #701（侦察 #698 / `.tmp-work/help-inventory.md` §3/§4 批 H1）；上游 pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`；
产品分支 `feat/issue-701-help-h1`。上游路径前缀 `app/src/main/java/io/legado/app/help/`，产品路径前缀 `entry/src/main/ets/help/`。

## 被测面（8 文件 / 217 行）

| 上游文件 | 行 | 产品 .ets | 函数与行为 |
|---|---:|---|---|
| `book/BookContent.kt` | 19 | `help/book/BookContent.ets` | 正文处理结果数据类：sameTitleRemoved / textList / effectiveReplaceRules / effectiveContentProcesses / presentation；`toString() = textList.joinToString("\n")`。**同名异物**：`model/webBook/BookContent.ets` 对应上游 `model/webBook/BookContent.kt`（265 行 analyzeContent），不是本文件 |
| `book/ChapterImageCache.kt` | 9 | `help/book/ChapterImageCache.ets` | `isChapterImageCacheComplete(failures, filesCached): failures == 0 && filesCached` |
| `config/TagColorGenerator.kt` | 33 | `help/config/TagColorGenerator.ets` | `generateTagColors(baseColor)`：baseColor → HSL，8 个色相偏移（0/45/90/135/180/225/270/315）各产 textColor/bgColor |
| `coroutine/ActivelyCancelException.kt` | 12 | `help/coroutine/ActivelyCancelException.ets` | 主动取消异常：`fillInStackTrace()` 清空栈并返回 this |
| `IntentData.kt` | 31 | `help/IntentData.ets` | 大对象暂存 map：`put(key, data)` / `put(data)` / `get(key)`（读取后移除；null 数据不写 map 仍返回 key） |
| `ReplaceAnalyzer.kt` | 46 | `help/ReplaceAnalyzer.ets` | `jsonToReplaceRules(json)` / `jsonToReplaceRule(json)`：新格式 GSON 字段 → ReplaceRule；旧格式 id/regex/replaceSummary/replacement/isRegex/useTo/enable/serialNumber；`isValid()` 过滤 |
| `source/BaseSourceExtensions.kt` | 21 | `help/source/BaseSourceExtensions.ets` | `getShareScope(coroutineContext?)`；`getSourceType()`（BookSource→0 / RssSource→1 / 其它抛错） |
| `update/AppUpdateEndpoint.kt` | 46 | `help/update/AppUpdateEndpoint.ets` | 更新渠道 AUTO/GITHUB/MIRROR + `manifestUrls(repoPath, channel)` / `usesGitHubApi` / `of(value)`；`UPDATE_MIRROR_PREFIX` / `githubManifestUrl` / `mirrorUrl` 幂等包装 |

## 判据读数（本分支实测）

| 项 | 读数 |
|---|---|
| 闭包 | 12 个上游 pin 文件（8 目标 + `SourceType` / `ReplaceRule` / `NoStackTraceException` / `JsonExtensions`），0 个 stub 预置在闭包内 |
| golden | `gen-golden` exit 0、`stable=true`、`runs=2`（两次 stdout 逐字节一致）；9 场景 / 59 项 |
| golden sha256 | `44c6a9248dee1da5af3d7eddb63d33fb6db87f0daa467475acd50a0e0c592278` |
| fidelity | `verdict=PASS`、`fidelityPct=100`（59/59 项、9/9 场景）、`missingScenarios=0`、`totalItems=59` |
| case | `pass=true counts={pass:3,warn:0,fail:0,skip:0}`（prepare / replay / fidelity 全 PASS） |
| 产品依赖钉 | `prepare.mjs` 14 条（8 目标 + ReplaceRule / JavaRegexCompat / JsonExtensions / Models / SourceType / exception/NoStackTraceException），`check-case-pin-drift --changed` PASS |

## 场景表（9 场景 / 59 项）

| 场景 | 项 | 断言 |
|---|---:|---|
| `bookContent` | 4 | 构造与默认值（effectiveContentProcesses=[]、presentation=null）、textList 计数/连接、toString 换行（含空元素） |
| `chapterImageCache` | 6 | (failures, filesCached) = (0,true) → true；(0,false)/(1,true)/(1,false)/(-1,true)/(2,false) → false |
| `tagColor` | 9 | 9 个固定 ARGB（红/紫/黑/白/灰/绿/蓝/半透明/杂色）→ 8 组 textColor/bgColor（有符号 Int 的 8 位十六进制） |
| `activelyCancel` | 2 | 类名 ActivelyCancelException、构造及抛捕后栈为空、fillInStackTrace 返回 self |
| `intentData` | 7 | put(key,data)/get/remove/覆盖/null 数据/null key/时间戳 key（数字性断言）/boolean·number 往返 |
| `jsonToReplaceRule` | 10 | 新格式全字段、缺字段取 Kotlin 默认值、pattern 空走旧格式、旧格式全字段、旧格式无 id（不打印 id）、旧格式缺 regex → 格式不对、坏 JSON/空串 → 其它失败、`null` → 格式不对、数组文本 → 格式不对 |
| `jsonToReplaceRules` | 6 | 两条合法规则、无效规则过滤（非法正则 / 尾 `|`）、空数组、非数组根失败、旧格式条目、嵌套条目失败向上抛 |
| `baseSourceExtensions` | 8 | getShareScope 对 null/空/空白 jsLib → null；非空 → 非 null 且 jsLib 透传（BookSource / RssSource）；getSourceType 0/1/未知源抛错 |
| `appUpdateEndpoint` | 7 | 三渠道 manifestUrls 顺序与镜像前缀、usesGitHubApi true/true/false、of 匹配与回落 AUTO、githubManifestUrl 格式、mirrorUrl 幂等、value 取值 |

## 平台替身与证据边界（平台替身档 4，登记见 `docs/known-deviations.md`「help 批 H1 四档登记」）

- **TagColorGenerator**：`androidx.compose.ui.graphics.Color` → ARGB 32 位整数；`ColorUtils.colorToHSL` → 本端 `colorToHsl`（AOSP RGBToHSL 逐运算，float32）；`Color.hsl(...).toArgb()` → 本端 `hslToArgb`（Compose `hslToRgbComponent` + `(x*255f+0.5f).toInt()` 打包）；Float 运算逐位点 `Math.fround` 复现 float32 舍入。上游 `TagColorPair` 位于 `ui/config/themeConfig/ThemeConfig.kt`（未移植），本端先同文件承载（字段/默认值一致），待 ThemeConfig 落地后改引。
- **ActivelyCancelException**：上游基类 `kotlin.coroutines.cancellation.CancellationException`（JVM 上 = `java.util.concurrent.CancellationException`）→ 基类改 `Error`，`stack=""` 复现不收集栈。本仓无共享 CancellationException 基类（`data/repository/SearchContentRepository.ets` 的同名类未共享）；`is CancellationException` 类型关系与 JVM `fillInStackTrace` 机制不在本端可证范围。
- **BaseSourceExtensions**：`getShareScope` 返回 `org.mozilla.javascript.Scriptable?` → 本端无 Rhino 对象：jsLib 为 null/空白 → null；否则经 `SourceScopeEvaluator.evalSourceJs(jsLib, "", null, "")` 触发 jsLib 导入常驻 worker 共享 scope，并返回非空句柄 `SharedScopeHandle`。`coroutineContext` 仅保留签名占位。可证范围：null/非空二值契约 + jsLib 透传；失效范围：返回句柄不可用于 Rhino 式求值（求值走 SourceScopeEvaluator）。`getSourceType` 用 `instanceof`；未知源报错文本不含 Kotlin `simpleName`；上游 `constant/SourceType.kt` 常量（book=0/rss=1）在本端先就地承载（`constant/SourceType.ets` 尚未建文件）。
- **ReplaceAnalyzer**：`Result<T>` + `getOrThrow()` → 直接返回 T、失败抛错（`docs/known-deviations.md`「API 映射约定」`Result<T>` 行）；新格式 `GSON.fromJsonObject<ReplaceRule>(json.trim())` → `JSON.parse` + 逐字段绑定（缺字段取 Kotlin 默认值；非对象/坏 JSON/原始类型字段为 null → 空走旧格式）；旧格式走产品 `utils/JsonExtensions.ets#jsonPath`（`parseObject` 拆名）。**id 缺省差异**：Kotlin `ReplaceRule()` 默认 id=System.currentTimeMillis()、本端 `ReplaceRuleInit` 默认 0，缺省 id 不进入本 case 断言（仅旧格式降级路径用 Date.now() 对齐）。
- **IntentData**：重载 `put(data)` 拆名 `putData(data)`；`System.currentTimeMillis()` → `Date.now()`（c05/c06 只断言数字性与往返，不断言具体时间戳）；`@Synchronized` 在单线程事件循环下不再加锁；泛型 `get<T>` 擦除为 `Object | null`。
- **AppUpdateEndpoint**：Kotlin enum class 带成员方法/属性 → ArkTS 类 + 静态常量实例 + 实例方法/只读 getter；`internal` → `export`。
- **golden 边界**：golden 由 pin `2e2c63c3` 的上游 Kotlin 字节经 kotlinc 编译执行产出；边界符号只在 `manual-extractions.json` 内联/引用注入（50 个 stub 条目，去重后 45 条）：
  - `com.google.gson` 24 文件复用 `cases/_shared-stubs/gson/`（共享替身，非真实 Gson；POJO 反射绑定要求无参构造器——`ReplaceRule` 全默认参数生成了无参构造器，字段缺失取 Kotlin 默认值）；
  - `com.jayway.jsonpath` 5 类（本 case `stubs/com/jayway/jsonpath/`，在 utils-u5 替身基础上补 `ReadContext.read(String)`（泛型）与 `ParseContext.parse(Object)`）；
  - `android.os.Parcelable`（空接口）、`androidx.room` 注解、`kotlinx.parcelize` 注解、`android.text.TextUtils`、`io.legado.app.constant.AppLog`、`io.legado.app.R`、`splitties.init.appCtx`、`androidx.annotation.IntDef`；
  - `io.legado.app.utils.GSON` + `fromJsonObject` 内联替身（只取 `ReplaceAnalyzer` 用到的两面，复用共享 Gson stub）；
  - `BaseSource` / `BookSource` / `RssSource` / `BookContentProcess` / `ReaderLocalPresentation` / `SharedJsScope` / `org.mozilla.javascript.Scriptable` 最小替身（只覆 `BaseSourceExtensions` 与 `BookContent` 用到的字段/类型/类身份）；
  - `androidx.compose.ui.graphics.Color` + `toArgb`、`androidx.core.graphics.ColorUtils`、`io.legado.app.ui.config.themeConfig.TagColorPair`（按 AOSP/Compose 源码公式逐运算复现）。
  **golden 基于上述 stub，不等于与真实 Android/Gson/JsonPath/Compose/AndroidX 运行时逐项等价。**
- **replay 边界**：replay 跑产品 `.ets` 复制出的 `.ts`（`prepare.mjs` 只改 import 后缀；`BookSource` / `RssSource` / `SourceScopeEvaluator` 在重放树中为同形边界替身：类身份 + `jsLib` 字段 + 调用记录），证明的是**本矩阵逐项同值**，**不是 ArkTS 运行时等价**（未在 ArkTS 引擎执行；编译/可达性由产品门禁另行覆盖）。
- **转写面**：8/8 目标文件全部转写，无未转文件。辅助代码：`TagColorGenerator.ets` 内 `TagColorPair` 为上游 ThemeConfig.kt 的过渡承载；`BaseSourceExtensions.ets` 已改引 `constant/SourceType.ets`（`SOURCE_TYPE_BOOK/RSS` 内联常量删除，2027-01-02 #727 收口）；`ReplaceAnalyzer.ets` 的 NoStackTraceException 已改引 `exception/NoStackTraceException.ets`（Models 内联副本删除，同 #727）。

## 复现

```bash
node cases/help-h1-basics/src/prepare.mjs --refs refs
apk2hap gen-golden --lang jvm --src refs/help-h1-basics/closure --main refs/help-h1-basics/closure/Main.kt \
  --manual-extractions cases/help-h1-basics/manual-extractions.json --out out/case/help-h1-basics/golden --json
node --experimental-strip-types cases/help-h1-basics/src/scenarios.ts
apk2hap verify-fidelity --golden cases/help-h1-basics/golden.json --actual out/case/help-h1-basics/actual.json --json
```

## 固定产物 sha256

| 文件 | sha256 |
|---|---|
| `entry/src/main/ets/help/book/BookContent.ets` | `2f1a75602bf13fec671866e29a9d12f5836096238fabc26509638233a2770a92` |
| `entry/src/main/ets/help/book/ChapterImageCache.ets` | `cd69ca5459ddf5aec74d2d24ca43e5c62a2d03908101a230e6b7df6763014d5f` |
| `entry/src/main/ets/help/config/TagColorGenerator.ets` | `5a030113fcb9e99ffe631f575da18d43e4f733316472803dad09ec54d333017c` |
| `entry/src/main/ets/help/coroutine/ActivelyCancelException.ets` | `d828ef3ad36a26fbdf79a79e1a7bbe292c9f940776b227fe1bd1505304b48324` |
| `entry/src/main/ets/help/IntentData.ets` | `f5ece93791bcfc583dbb70ab156d18da2ab1546ced97e546b930dc9269619be3` |
| `entry/src/main/ets/help/ReplaceAnalyzer.ets` | `8ec292b2e63a0bbf45520f2ba3e46b29444d21e02b77a61818b8f3531d6f1cf9` |
| `entry/src/main/ets/help/source/BaseSourceExtensions.ets` | `13ae62877c2092d2d51875aaa906020049e5afad9510fb53e2ff9c3b6988e6c1` |
| `entry/src/main/ets/help/update/AppUpdateEndpoint.ets` | `48ef4be0fee11d29e127a54fcb9b71bda1307faa3bac42a8cc6add42e8f177dd` |
| `cases/help-h1-basics/golden.json` | `44c6a9248dee1da5af3d7eddb63d33fb6db87f0daa467475acd50a0e0c592278` |
| `cases/help-h1-basics/actual.json` | `23965b5020078ec3f872ccc17d2dff9ae7a5e3261dc8b6cfba7070befe073fd8` |
| `cases/help-h1-basics/harness/Main.kt` | `d69aca7b32c9cada6c331b4c5d21488b7b84817b74e08ab1290b24da398cf8ce` |
| `cases/help-h1-basics/src/scenarios.ts` | `94866dcc2ab5f8e99010ff2b2978c7895290d97220cb1955d86ff39eb4fd0a63` |
| `cases/help-h1-basics/src/prepare.mjs` | `7adc9de4870a1a795c55ef70fe7912c1a2ebab15f5007cab37972cfe715a2d9f` |

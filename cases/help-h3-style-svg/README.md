# help-h3-style-svg（逻辑层 1:1 · help 其它域批 H3：ReadStyleResolver + PackageSvgResourceResolver）

来源（help-h3-style-svg）：任务卡 #728（侦察 #698 / `.tmp-work/help-inventory.md` §3/§4 批 H3）；上游 pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`；
产品分支 `feat/issue-728-help-h3`（help-h3-style-svg）。上游路径前缀 `app/src/main/java/io/legado/app/help/config/`，产品路径前缀 `entry/src/main/ets/help/config/`。

## 被测面（2 目标文件 + 1 上游依赖）

| 上游文件 | 行 | 产品 .ets | 函数与行为 |
|---|---:|---|---|
| `ReadStyleResolver.kt` | 199 | `help/config/ReadStyleResolver.ets` | ReadStyleMode/ReadBackground/ReadBackgroundDrawable；currentMode/isNightTheme/withCurrentBackground/currentBackground/backgroundPath/currentBackgroundDrawable；resolveReadStyleMode |
| `PackageSvgResourceResolver.kt` | 101 | `help/config/PackageSvgResourceResolver.ets` | resolveImage（svg/raster 分支 + inSampleSize 二分降采样 + 递归同文件守卫）、resolveFont（包内字体→fallback→fontName 或 sans-serif，NORMAL/BOLD/ITALIC/BOLD_ITALIC）、isFormatSupported |
| `PackageResource.kt` | 173 | —（闭包依赖真身；重放用产品 `PackageResource.ets` 真身） | PackageResourcePolicy.resolve/TYPE_IMAGE/TYPE_FONT |

## 判据读数（本分支实测）

| 项 | 读数 |
|---|---|
| 闭包 | 3 个上游 pin 文件（ReadStyleResolver / PackageSvgResourceResolver / PackageResource），0 个 stub 在闭包内 |
| golden | `gen-golden` exit 0、`stable=true`、`runs=2`；9 场景 / 57 项 |
| golden sha256 | `b215d87100849973ac208523a630f4543f6ba151f5b17117e3d4327286992494` |
| fidelity | `verdict=PASS`、`fidelityPct=100`（57/57 项、9/9 场景）、`missingScenarios=0`、`totalItems=57` |
| case | prepare / replay / fidelity 三 stage PASS |
| 产品依赖钉 | `prepare.mjs` 6 条（ReadStyleResolver / ReadBookConfig / ReadSessionState / PackageSvgResourceResolver / PackageResource / ColorUtils） |

## 场景表（9 场景 / 57 项）

| 场景 | 项 | 断言 |
|---|---:|---|
| s1_theme_mode | 10 | themeMode 1/2/0 + 系统夜色 + appTheme=4（EInk）+ isDarkThemeOverride 覆盖 + currentMode(arg) + resolveReadStyleMode 四组合 |
| s2_current_background | 5 | Day/Night/EInk + currentBackground(config, isNightTheme) 参数分支 |
| s3_background_path | 7 | bgIndex 0/1/2、bgType!=2 → null、裸名 → <external>/bg/name、绝对路径原样、相对缺失原样 |
| s4_background_drawable | 8 | 纯色解析 → color; asset 分支（含缺图回落）；图片解码/resize（内容编码）；0 尺寸回落；非法色/缺图回落；isNightTheme 参数分支 |
| s5_with_current_background | 3 | Day/Night/EInk 三态写对应背景字段（重放经产品 ReadBookConfig.withCurBg 转发，验证替换即删除收口） |
| s6_svg_format | 1 | image/png、IMAGE/SVG+XML → true；text/plain、空串 → false |
| s7_svg_resolve_image | 11 | svg/alias/raster(inSampleSize=4)/missing/遍历/empty/wrongType/badImg/目标尺寸 0 夹取/root=null |
| s8_svg_recursion_guard | 2 | 同文件再进入返回 null，外层完成后可再次解析 |
| s9_svg_resolve_font | 10 | 包内字体优先；坏文件回落 fallback → BOLD_ITALIC/BOLD/ITALIC/NORMAL；fallback 抛错 → 原字体名或 sans-serif；root=null 回落 |

## 平台替身与证据边界（help-h3-style-svg · 平台替身档 4，登记见 `docs/known-deviations.md`「help 批 H3 四档登记」）

- `ReadStyleResolver.ets`：shell/theme gateway + `sysConfiguration.isNightMode` → 产品既有 `ReadSessionState` 快照（isNightThemeCompat/isEInkModeCompat/isNightTheme 唯一实现仍在 ReadSessionState，本类委托）；`appCtx.externalFiles` → `configure(filesDir)` 或 `AppModule.context.filesDir`；Drawable → `ReadBackgroundDrawable`（isColor/color/bitmap）；BitmapUtils/MaterialColors → `ReadStyleImagePort`（未注入时走 fallback，不伪造位图）；`String.toColorInt` → ColorUtils.parseArgb（只收 #RRGGBB/#AARRGGBB）；`FileUtils.resolveAssetFile` → 产品抛 TODO，捕获后按上游 ?: 回落原串；Kotlin 重载 → 可选参数 / `backgroundPathByType`。**可证范围**：s1–s5；**失效范围**：设置变更后宿主未重推 ReadSessionState 快照则读到旧值；未注入 imagePort 时 currentBackgroundDrawable 恒 fallback；`#RGB/#ARGB/颜色名` 按非法处理；历史相对 assets 路径不归一化。
- `PackageSvgResourceResolver.ets`：Bitmap/Typeface → `SvgBitmap(w/h/tag)` / `SvgTypeface(family/style)`；SVGExternalFileResolver / BitmapFactory / SvgUtils / Typeface.createFromFile → `PackageSvgPlatformPort`（未注入时图片解码返回 null、字体文件不加载，纯描述符回落照上游）；`File.canonicalPath` → 段规范化；`ThreadLocal<HashSet>` → 实例级 Set（单线程；失效范围：多线程并发共享守卫）；`Typeface.create(preferred/name, style)` → 本地描述符。**可证范围**：s6–s9；**失效范围**：真实 SVG 栅格化/字体渲染由 ArkUI 文本侧负责；未注入 port 时不产位图；符号链接规范化未实现。
- **golden 边界**：golden 由 pin `2e2c63c3` 的 3 个上游 Kotlin 文件经 kotlinc 编译执行；边界 stub 只在 `manual-extractions.json`（ReadBookConfig.Config / ReadSessionState / gateways / Koin GlobalContext / appCtx / Context+SharedPreferences / Drawable+Bitmap+BitmapFactory+Typeface+Color / androidx toDrawable+toColorInt / MaterialColors+R.attr / SvgUtils / SVGExternalFileResolver / BitmapUtils / FileUtils / sysConfiguration）。**golden 基于 stub，不等于真实 Android/AndroidSVG 运行时等价。**
- **replay 边界**：replay 跑产品 `.ets` 复制出的 `.ts`（@kit.CoreFileKit/@kit.ImageKit 换 node:fs/占位垫片；common/Constants、ReadStyleConfigStore、ReadSettings、AppModule、FileUtils 为同形边界替身；ReadSessionState / ReadBookConfig / PackageResource / ColorUtils 为产品真身），证明的是**本矩阵逐项同值**，**不是 ArkTS 运行时等价**。

## 转写面

2/2 目标文件全部转写，无未转文件；Drawable/Bitmap/Typeface 为平台替身（见上）。

## 复现

```bash
node cases/help-h3-style-svg/src/prepare.mjs --refs refs
node --experimental-strip-types cases/help-h3-style-svg/src/scenarios.ts
apk2hap verify-fidelity --golden cases/help-h3-style-svg/golden.json --actual out/case/help-h3-style-svg/actual.json --json
```

## 固定产物 sha256

| 文件 | sha256 |
|---|---|
| `entry/src/main/ets/help/config/ReadStyleResolver.ets` | `7f76ececaf21734b19fe0fc0aea2aaf9a471a2a66fd95e326d361c965ac5e7be` |
| `entry/src/main/ets/help/config/ReadBookConfig.ets` | `62af481d2eb291a19415c6009d3d82d67e344d97a4b54bdeb8ca95a2dc5a32aa` |
| `entry/src/main/ets/model/ReadSessionState.ets`（共享依赖） | `1049b6c60c09ba4eb4f8a9f4bcca7ccd0d16a847b24ace498890f6d623df9eb9` |
| `entry/src/main/ets/help/config/PackageSvgResourceResolver.ets` | `aa317ba74eae867b109f567715c47cdd1473042cb1d78c21b3c244f857de1cf9` |
| `entry/src/main/ets/help/config/PackageResource.ets` | `c9b2f994edb2724f71d17b02322830425e7fe76b6690d0edf5a7d38768245b0d` |
| `cases/help-h3-style-svg/golden.json` | `b215d87100849973ac208523a630f4543f6ba151f5b17117e3d4327286992494` |
| `cases/help-h3-style-svg/actual.json` | `2869a5e2a7765a560f6a6a60895de90310124479f8d0734d154d9fb60706302d` |
| `cases/help-h3-style-svg/harness/Main.kt` | `3b5014477c7b3907752b51df19019e3eb58215b29bebd454fa38843034daae1d` |
| `cases/help-h3-style-svg/src/scenarios.ts` | `36d74c65a8f6007f997d165088442797f1995495a4c1060c49031c3c28ced16b` |
| `cases/help-h3-style-svg/src/prepare.mjs` | `817ec4aaa94adb63ff687cb088a0deab9413e0d3acfe705c887cf59804700846` |
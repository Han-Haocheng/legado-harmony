# help-h3-themeconfig（逻辑层 1:1 · help 其它域批 H3：ThemeConfigStore）

来源（help-h3-themeconfig）：任务卡 #728（侦察 #698 / `.tmp-work/help-inventory.md` §3/§4 批 H3）；上游 pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`；
产品分支 `feat/issue-728-help-h3`（help-h3-themeconfig）。上游路径前缀 `app/src/main/java/io/legado/app/help/config/`，产品路径前缀 `entry/src/main/ets/help/config/`。

## 被测面（1 目标文件 + 2 上游依赖 + 嵌套 Config）

| 上游文件 | 行 | 产品 .ets | 函数与行为 |
|---|---:|---|---|
| `ThemeConfigStore.kt` | 308 | `help/config/ThemeConfigStore.ets` + `ThemeConfigStoreConfig.ets` | isNightTheme/getTheme、applyDayNight/applyDayNightLive/applyDayNightInit/initNightMode、getBgImage、upConfig/save/addConfig(json|Config)/validateConfig/getConfigs、clearBg、getDurConfig（getDayTheme/getNightTheme）、Config hashCode/equals/toMap |
| `constant/PreferKey.kt` | 543 | —（闭包依赖真身） | cPrimary/cAccent/cBackground/cBBackground/cN* 等键 |
| `constant/Theme.kt` | 8 | `ThemeConfigStore.ets` 内 `Theme` 类（类 + 静态常量实例） | Light/Dark/Auto |

## 判据读数（本分支实测）

| 项 | 读数 |
|---|---|
| 闭包 | 3 个上游 pin 文件（ThemeConfigStore / PreferKey / Theme），0 个 stub 在闭包内 |
| golden | `gen-golden` exit 0、`stable=true`、`runs=2`；8 场景 / 39 项 |
| golden sha256 | `bb378636cff2aeef249815011cfa09a87cd064cccfe3ad2006dc1fedd2a93a25` |
| fidelity | `verdict=PASS`、`fidelityPct=100`（39/39 项、8/8 场景）、`missingScenarios=0`、`totalItems=39` |
| case | prepare / replay / fidelity 三 stage PASS |
| 产品依赖钉 | `prepare.mjs` 5 条（ThemeConfigStore / ThemeConfigStoreConfig / ReadSessionState / PreferKey / ColorUtils） |

## 场景表（8 场景 / 39 项）

| 场景 | 项 | 断言 |
|---|---:|---|
| s1_theme_mode | 5 | themeMode 1/2/0/3 + 系统夜色 → isNightTheme/getTheme（Light/Dark） |
| s2_apply_day_night | 4 | applyDayNight/Live/Init：AppCompatDelegate 模式 1/2/-1 与 UpdateStyle 事件次数 |
| s3_get_dur_config | 4 | 白天/夜间 MD3-Day/MD3-Night 默认色 + prefs 覆盖色 + 背景图路径/模糊 |
| s4_config_list | 11 | 4 份默认 configList、save 文本（Gson pretty）、addConfig 新主题/同名替换不落盘/非法色/坏 JSON/数组 |
| s5_up_config | 3 | 损坏文件 no-op、合法文件新增、同名替换不落盘 |
| s6_get_bg_image | 7 | Light/Dark + 解码/blur 0/5/2 + null/空白/缺失 |
| s7_clear_bg | 1 | 两目录按当前明暗各保留对应文件、删多余 |
| s8_config_model | 4 | equals 四组合、hashCode 四个、toMap 含 null 两行 |

## 平台替身与证据边界（help-h3-themeconfig · 平台替身档 4，登记见 `docs/known-deviations.md`「help 批 H3 四档登记」）

- `ThemeConfigStore.ets`：`appCtx.filesDir/externalFiles` → `configure(filesDir)` 或 `AppModule.context.filesDir`；gateway → `SettingsGateways.appShell/theme`；`sysConfiguration.isNightMode` + themeMode → `ReadSessionState.isNightThemeCompat()`；`AppCompatDelegate.setDefaultNightMode` → `lastNightMode` + 可注入 applier；`ReadConfigUpdateBus.post` → 可注入 hook（默认只收 `[ConfigUpdateAction.UpdateStyle]`）；`R.color.md_*` → 上游 colors_material_design.xml 原值；`getPrefInt` → `compatDsInt`；`DefaultData.themeConfigs` → `DefaultData.ets` 内联重建 4 份；`Bitmap/DisplayMetrics/decodeBitmap+stackBlur` → `image.PixelMap` / `DisplayMetrics` 替身 / ImageKit createImageSource+createPixelMapSync + effectKit.blur（getBgImage 改 async）；GSON → JSON.stringify(null,2)+JSON.parse；String.toColorInt → ColorUtils.parseArgb（只收 #RRGGBB/#AARRGGBB）。**可证范围**：s1–s8；**失效范围**：未接 applier/hook 时不改真实系统夜间模式、阅读器更新总线事件不落地；getBgImage 异步化；toColorInt 不接受 #RGB/#ARGB/颜色名。
- `ThemeConfigStoreConfig.ets`：嵌套 data class → 顶层 `ThemeConfigStoreConfig`（避 DefaultData ↔ ThemeConfigStore 循环 import）；hashCode = GSON pretty JSON 的 Java String.hashCode 复刻；equals/toMap 逐字段。**可证范围**：s8 的 eq/hash/map；**失效范围**：Kotlin data class 的 componentN/copy 未提供。
- **golden 边界**：golden 由 pin `2e2c63c3` 的 3 个上游 Kotlin 文件经 kotlinc 编译执行；边界 stub 只在 `manual-extractions.json`（共享 gson Java stub + GSON/fromJson* / 为 Config 注册 JsonSerializer+JsonDeserializer 以适配共享 stub 的无参构造器限制并保持 serializeNulls=false / Context+SharedPreferences / R / gateways / AppCompatDelegate / ReadConfigUpdateBus / DefaultData.themeConfigs / BitmapUtils+Bitmap / FileUtils+File.getFile / sysConfiguration+getPrefInt+getCompatColor+externalFiles / Koin GlobalContext / appCtx / toColorInt）。**golden 基于 stub，不等于真实 Android/Gson/ImageKit 运行时等价。**
- **replay 边界**：replay 跑产品 `.ets` 复制出的 `.ts`（@kit.ImageKit/ArkGraphics2D/CoreFileKit/AbilityKit 换 node:fs/占位垫片；AppConfigStore/SettingsGateways/DefaultData/FileUtils/ConvertExtensions/AppModule 为同形边界替身；ReadSessionState/PreferKey/ColorUtils 为产品真身），证明的是**本矩阵逐项同值**，**不是 ArkTS 运行时等价**。

## 转写面

1/1 目标文件全部转写，无未转文件；`DefaultData.themeConfigs` 产品新增方法（4 份内联预设）在 golden 侧为同形 stub（`manual-extractions` 的 DefaultData / replay 的 DefaultData.ts），未直接跑产品 DefaultData.ets。

## 复现

```bash
node cases/help-h3-themeconfig/src/prepare.mjs --refs refs
node --experimental-strip-types cases/help-h3-themeconfig/src/scenarios.ts
apk2hap verify-fidelity --golden cases/help-h3-themeconfig/golden.json --actual out/case/help-h3-themeconfig/actual.json --json
```

## 固定产物 sha256

| 文件 | sha256 |
|---|---|
| `entry/src/main/ets/help/config/ThemeConfigStore.ets` | `18047e7ec86de08c42c67b8fc44764b08320f8bfb71d92cf99494fad295f2ee1` |
| `entry/src/main/ets/help/config/ThemeConfigStoreConfig.ets` | `eba0b4456510dd2d212ee60bf5d662cc49ae16dc780d874cfa36667995b0a780` |
| `entry/src/main/ets/model/ReadSessionState.ets` | `1049b6c60c09ba4eb4f8a9f4bcca7ccd0d16a847b24ace498890f6d623df9eb9` |
| `cases/help-h3-themeconfig/golden.json` | `bb378636cff2aeef249815011cfa09a87cd064cccfe3ad2006dc1fedd2a93a25` |
| `cases/help-h3-themeconfig/actual.json` | `8875978defbb18a3fc613baccb4d880de30691e5807120784ac0b5d326faf5f7` |
| `cases/help-h3-themeconfig/harness/Main.kt` | `5e9c0df18c1e07c07af8b654d5806e3a0a5b6bef042d267a8a67e5208ef14988` |
| `cases/help-h3-themeconfig/src/scenarios.ts` | `5f70be2c12a22350e1ab369b79018a87bd3a60d5ad3262da11f2a5cd34268ef7` |
| `cases/help-h3-themeconfig/src/prepare.mjs` | `2297c4abc9bb3a058391de02c7277e7105ddbd4076f0aa8222934459620ca2ba` |
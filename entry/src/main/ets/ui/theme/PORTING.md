# 主题体系移植清单（W2 新域 ui/theme/）

上游：`app/src/main/java/io/legado/app/ui/theme/`（33 文件 / 4,041 行）
本端：`harmony/entry/src/main/ets/ui/theme/`

## 1. 上游盘点与落地状态

| 上游文件 | 行数 | 本端 | 状态 |
| --- | --- | --- | --- |
| `AppThemeMode.kt` | 19 | `AppThemeMode.ets` | ✅ 14 模式，存盘值 '0'..'13' 与顺序一致，另有 labels() 供界面用 |
| `BaseColorScheme.kt` | 12 | `BaseColorScheme.ets` | ✅ lightScheme / darkScheme / getColorScheme(darkTheme) |
| `colorScheme/*.kt`（12 个预设） | 1,296 | `colorScheme/*.ets`（12 个） | ✅ **逐字照抄**：每套 47 个 M3 角色 × 日间/夜间，由脚本从 Kotlin 源生成 |
| `ThemeEngine.kt` | 157 | `ThemeEngine.ets` | ✅ resolveMode / resolveBaseColorScheme / applyAmoledIfNeeded / applyTransparentIfNeeded；Dynamic 与 Custom 两条算法路按 §2 降级 |
| `ThemeResolver.kt` | 138 | `ThemeResolver.ets` | ✅ Material 侧全部映射（模式/配色模式/引擎/配色规格/对比度/明暗解析）；Miuix 相关不搬（见 §3） |
| `LegadoTheme.kt` | 184 | — | 未做：Compose 主题包装（CompositionLocal 提供 ColorScheme/Typography/形状）。ArkUI 没有 CompositionLocal，色板由 `SettingsTheme/ThemeEngine` 直接取，等全局换肤时再做一层 |
| `ThemeComponents.kt` | 329 | — | 未做：Compose 组件封装（TopAppBar/卡片/分隔线等），等对应页面迁移时逐个搬 |
| `Typography.kt` | 153 | `Typography.ets` | ✅ TextStyle / Typography（M3 15 角色的 Compose 缺省值）/ LegadoTypography（15 × 2，Emphasized = 字重 500，同上游 `toLegadoTypography`）+ lineHeightRatio（上游 withLineHeightRatio 的算法）。Miuix 的三个映射函数不搬（无 Miuix 引擎、无字体加载） |
| `AdaptivePadding.kt` | 127 | `AdaptivePadding.ets` | ✅ 9 个函数逐条对照（horizontal / horizontalTab / vertical / horizonal / contentPadding ×3 / bookshelf），引擎分支参数化但只走 Material 支；**上游 adaptiveVerticalPadding 把垂直值当水平用，属既有 bug，照抄并注明** |
| `FadingEdge.kt` | 120 | — | 未做：列表边缘渐隐 |
| `HazeStyle.kt` + `hazeStyle/HazeLegado.kt` | 168 | — | 未做：毛玻璃（haze）效果，依赖 Compose haze 库 |
| `MiuixBarEffects.kt` / `MochiTheme.kt` / `MochiBackdropRegistry.kt` | 261 | — | 未做：Miuix / Mochi 两套引擎（本端只有 Material） |
| `ThemeColorSchemeOverride.kt` | 264 | `ThemeColorSchemeOverride.ets` | ✅ 搬了 `toLegadoColorScheme`（M3 47 角色 → LegadoColorScheme，含 cardContainer/onCardContainer/onSheetContent/cardPrimaryContainer/surfaceInput）；**没搬** ProvideColorSchemeOverride（CompositionLocalProvider + 引擎分支，ArkUI 无对应物）与 animateColorSchemeAsState（700ms 换肤动画，等实时过渡卡） |
| `UserCustomTheme.kt` | 128 | `UserCustomTheme.ets` | ✅ UserColorPalette（6 色）+ generateColorScheme（上游明暗两分支逐项赋值完全相同，合并为一份、行为不变）+ withAlpha（copy(alpha=0.8f) 的等价物） |
| `ImageSeedColorExtractor.kt` | 150 | — | 未做：从封面/图片取 seed 色（**取色可做，把 seed 展开成方案不可做**，见 §2） |
| `OpaqueColorScheme.kt` | 53 | — | 未做：透明主题在需要不透明的场景（弹窗、播放器）换成不透明方案；现在用 `ThemeEngine.getColorScheme(..., forceOpaque)` 的入参占位 |
| `ThemeOverride.kt` | 89 | — | 未做：主题包对单页的覆盖 |
| `AppBackground.kt` / `AppContentColor.kt` | 69 | — | 未做：背景图/容器背景（依赖背景图体系） |
| `AppTheme.kt` / `AppDensity.kt` / `LocalAppUiConfiguration.kt` / `ThemeColorSpec.kt` / `ComposeEngine.kt` | 218+45+12+5+8 | 部分（ComposeEngine/ThemeColorSpec 常量进了 `ThemeResolver.ets`） | 其余待页面迁移时搬 |
| `lib/theme/`（旧 View 主题） | — | — | 按说明不处理 |

## 2. 关键判断：MaterialKolor 与动态取色（结论：不可移植，按降级处理）

**判断依据（都查过 OHOS SDK 能力面，不是拍脑袋）**：

- `@ohos.graphics.colorSpaceManager`：只做**颜色空间**（sRGB / Display-P3 / AdobeRGB 等）的枚举、转换与白点计算。
  它没有「色相环 / tonal palette / CAM16 / HCT」这类概念，不能从 seed 生成 M3 的 47 个角色。
- `EffectKit`：图像滤镜与**主色提取**（`ColorPicker` 能拿到图片主色）。它能给出**一个 seed**，
  但 Material 3 的 `dynamicColorScheme` 还要 MaterialKolor 的「seed → 9 种 PaletteStyle × 2 种 ColorSpec ×
  对比度」算法（HCT 色彩空间 + tonal palettes + Material 规范映射）。这套算法本端没有等价实现。
- 结论：
  1. **12 套命名预设 → 硬编**（这是数据不是算法），已逐字照抄上游 `Color(0xFF…)`；
  2. **Dynamic（Monet 壁纸取色）→ 不支持**。上游对 Android API < 31 本来就回落到 GR 预设，
     本端沿用**同一条回落路径**（不是新造行为），并在界面上写明；
  3. **Custom（seed → 方案）→ 不支持**。上游没有回退分支，本端补回落到 GR 并显式提示（这属于**能力缺口**，
     写在 `ThemeEngine.degradationOf()` 里，界面直接展示，不伪装成已支持）；
  4. **Transparent**：色板可用（预设里有），但透明观感需要背景图 + 模糊体系（`AppBackground` / `HazeStyle`），未移植，
     因此在 `ThemeCapabilities.transparentAppearance = false`，并给出一行说明。

能力标志集中在 `ThemeEngine.capabilities()`：`dynamicColor / customSeedScheme / imageSeedColor /
transparentAppearance / miuixEngine / mochiEngine` 全为 false，界面据此如实提示。

## 3. 与设置体系（ui/config）的接线

- `ui/config/components/SettingItems.ets` 的 `SettingsTheme`：**取色源换成 `ThemeEngine`**
  （之前是 `view/Theme.ets` 的三色板）。API 未变，10 个设置页无需改动。
  解析链：`themeMode`（'1' 浅色 / '2' 深色 / 其它跟随系统）→ 明暗；`appTheme` → 预设；`isPureBlack` → 压黑四表面。
- `ui/config/ConfigHost.ets`：进入设置时把「系统是否深色」传给 `SettingsTheme.setSystemDark()`
  （`UIAbilityContext.config.colorMode == COLOR_MODE_DARK`；基类 Context 没有 config，已按 UIAbilityContext 取）。
- `ui/config/themeConfig/ThemeConfigScreen.ets`（**我自己的域，不是别人的**）：原来「主题」组只有界面类条目，
  本次在**该组原位**新增 3 行、其余布局未动：`主题模式（预设色板）`（14 项，写 `ThemeSettings.appTheme`）、
  降级说明（`ThemeEngine.degradationOf`）、`纯黑深色模式`（写 `ThemeSettings.isPureBlack`）。
  页面自身配色走 `SettingsTheme`，所以换预设/纯黑后整页立即生效。

## 4. 验证

```bash
node tools/arkts-port/cli/reachability-probe.ts --project harmony --sdk .ohos-sdk/linux --hvigor .ohos-tools/node_modules
```

最近一次：`ui/theme/**` 与 `ui/config/**` 均 **0 条 ArkTS 错误**（全项目余 24 条均在别的域）。
**注意**：probe 抓不到 ArkUI 基类属性冲突，出包前仍需 `lint-arkts`。

## 5. 需要真机验证

1. 14 个主题模式逐个切换：12 个预设应有明显不同色板；动态/自定义选中后应落到 GR 且提示文案可见；
   透明模式表面色为透明（观感不完整，属已知）。
2. `themeMode`：'1'/'2' 固定明暗；'0' 跟随系统（改系统深色后重进设置应变化——当前是**进入时取一次**，不监听运行时切换）。
3. 纯黑：深色 + 纯黑时 background/surface 应为 #000000，surfaceContainerLow #0A0A0A、surfaceContainer #121212。
4. 设置页整页配色（卡片/正文/次要文字/强调色）是否随预设切换且对比度可读。

## 6. 后续可做的卡（按依赖排序）

1. ~~`Typography.ets` + `AdaptivePadding.ets`~~ ✅ 已完成（并被 `ui/config/components/SettingItems.ets` 采用：
   行标题 titleMedium、说明 bodySmall、右值 labelMediumEmphasized、水平边距走 AdaptivePadding）。
2. ~~`ThemeColorSchemeOverride.ets` + `UserCustomTheme.ets`~~ ✅ 模块已完成；**「自定义颜色」页还没点亮**，
   卡在取色器：上游 CustomThemeScreen(282) 的 6 个颜色行都打开 `ColorPickerSheet`，本端没有取色器。
   两条路可选：①先做取色器（ArkUI 侧要自绘色板）；②页面用「十六进制输入行」替取色器（落库值一致，
   但属界面适配，需拍板再改 CustomThemeScreen 的布局）。
3. `OpaqueColorScheme.ets` + `AppBackground.ets` + `FadingEdge.ets`（透明主题与背景图体系）。
4. `HazeStyle`/毛玻璃、Miuix / Mochi 引擎（需要对应 UI 库，HO​MOS 上没有等价物，先不动）。
5. 若将来要补 Dynamic/Custom：需要用 ArkTS 实现 HCT/CAM16 + tonal palette（约 800+ 行数学），
   或引入第三方 ArkTS 实现——这是独立评估项，不在本卡。

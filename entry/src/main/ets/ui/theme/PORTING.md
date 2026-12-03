# 主题体系移植清单（W2 新域 ui/theme/）

上游：`app/src/main/java/io/legado/app/ui/theme/`（33 文件 / 4,041 行）
本端：`harmony/entry/src/main/ets/ui/theme/`

## 0. 通用规则：外部库组件先取源码，再动手（本域已立法，建议全仓遵守）

> 起因：本卡第一版色板是「按调用点契约猜」的，猜错了（行不是明度、漏了灰列），返工一次。
> Lead 拿到 Miuix sources.jar 后才发现真实算法完全不同。以下为强制流程。

遇到**外部库组件**（Miuix / Coil / Kotlin 扩展库 / 任何非本仓库内代码）时：

1. 先定位依赖版本：`gradle/libs.versions.toml`（例如 `miuix = "0.9.4"`）。
2. 从阿里云 Maven 镜像下 sources.jar：
   `https://maven.aliyun.com/repository/public/<group 路径>/<artifact>/<version>/<artifact>-<version>-sources.jar`
   例：`.../top/yukonga/miuix/kmp/miuix-ui-android/0.9.4/miuix-ui-android-0.9.4-sources.jar`
3. 解压取出源文件，放 `.refs/`（本域现有：`.refs/miuix-ColorPalette.kt`、`.refs/miuix-ColorPicker.kt`）。
4. 逐行对照后实现，文件头标注 `逐行对照 .refs/<文件名>.kt 第 N-M 行`。
5. **拿不到源码时**才允许「按调用点契约重建」，且必须在文件头显式标 `重建` + 说明缺哪一块。
   （本域曾长期把 `HsvAlphaSlider` 标为重建，拿到 ColorPicker.kt 后已改为逐行对照。）
6. 外部库源码同样受 Apache-2.0 等许可约束：`.refs/` 里的文件只作对照，不参与编译、不再分发。

## 0.1 ArkUI 能力查证方法（「不支持」是结论，必须先穷举）

> 定这条规矩的起因：本卡一度断言「ArkUI 没有 `BlendMode.DstIn` 蒙版」，于是做了个近似实现。
> 被要求复核后，在 `common.d.ts:21125` 找到 `blendMode(value, type?: BlendApplyType)`，
> `BlendApplyType.OFFSCREEN` 的 d.ts 原文就是 Compose `CompositingStrategy.Offscreen` 的等价物——
> 结论从「做不到」变成「我没找对 API」。

**在写下「ArkUI 不支持 X」之前，必须做完这四步：**

1. grep 组件通用方法表：
   `grep -n "    <方法名>(" .ohos-sdk/linux/26.0.0/ets/component/common.d.ts`
   （`CommonMethod` 是能力总表；`*.d.ts` 里的 `enums.d.ts` 查枚举取值）
2. 重点查这几族：
   - `blendMode(value, type)` + `BlendApplyType.OFFSCREEN`（离屏合成，配合 `BlendMode.DST_IN` 可做蒙版）
   - `renderGroup(isGroup)`（离屏合成优化，本身不带混合模式，但常与 blendMode 配合）
   - `mask(ProgressMask)` / `mask(shape)` / `maskShape(shape)`（只收形状，无渐变入口）
   - `effect` 系列：`backgroundEffect` / `foregroundBlur` / `linearGradientBlur` / `blur`（模糊 ≠ alpha 蒙版）
3. 记下 **文件 + 行号 + d.ts 原文**（不是凭印象的转述）。
4. **排除的候选也要记**：只写「找到了」证明不了穷举，写出「查过 A/B/C 都不行」才证明。

只有四步做完仍无路径，才允许写「ArkUI 没有等价能力」，并在文件头标注「能力缺口」+ 降级方案。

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
| `FadingEdge.kt` | 120 | **已删除**（2026-12-03） | ✅ 渐变 4 色标逐行照抄；蒙版用 ArkUI **原生等价路径**：渐变层挂 `.blendMode(BlendMode.DST_IN, BlendApplyType.OFFSCREEN)`（common.d.ts:21125，`BlendApplyType.OFFSCREEN` 的 d.ts 描述即 Compose `CompositingStrategy.Offscreen`）。已排除：`mask(ProgressMask)` / `maskShape(...)`（只收形状）、`renderGroup`（无混合模式）、`linearGradientBlur`（是模糊不是 alpha 蒙版）。**真机未验证**，失败表现与回退方案写在文件头 |
| `HazeStyle.kt` + `hazeStyle/HazeLegado.kt` | 168 | — | 未做：毛玻璃（haze）效果，依赖 Compose haze 库 |
| `MiuixBarEffects.kt` / `MochiTheme.kt` / `MochiBackdropRegistry.kt` | 261 | — | 未做：Miuix / Mochi 两套引擎（本端只有 Material） |
| `ThemeColorSchemeOverride.kt` | 264 | `ThemeColorSchemeOverride.ets` | ✅ 搬了 `toLegadoColorScheme`（M3 47 角色 → LegadoColorScheme，含 cardContainer/onCardContainer/onSheetContent/cardPrimaryContainer/surfaceInput）；**没搬** ProvideColorSchemeOverride（CompositionLocalProvider + 引擎分支，ArkUI 无对应物）与 animateColorSchemeAsState（700ms 换肤动画，等实时过渡卡） |
| `UserCustomTheme.kt` | 128 | `UserCustomTheme.ets` | ✅ UserColorPalette（6 色）+ generateColorScheme（上游明暗两分支逐项赋值完全相同，合并为一份、行为不变）+ withAlpha（copy(alpha=0.8f) 的等价物） |
| `ImageSeedColorExtractor.kt` | 150 | — | 未做：从封面/图片取 seed 色（**取色可做，把 seed 展开成方案不可做**，见 §2） |
| `OpaqueColorScheme.kt` | 53 | — | 未做：透明主题在需要不透明的场景（弹窗、播放器）换成不透明方案；现在用 `ThemeEngine.getColorScheme(..., forceOpaque)` 的入参占位 |
| `ThemeOverride.kt` | 89 | — | 未做：主题包对单页的覆盖 |
| `AppBackground.kt` | 48 | `AppBackground.ets` | ✅ 逐行对照：按明暗取 backgroundImageLight/Dark + *Blurring，有图则 Cover 铺满 + 模糊，再叠 content；Coil AsyncImage → ArkUI Image、blur(dp) → blur() 已登记 |
| `AppContentColor.kt` | 21 | — | 未做：容器内容色（等容器/卡片那组设置一起做） |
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

- `ui/common（原 config 设置组件，B2c 已删）` 的 `SettingsTheme`：**取色源是 `ui/theme/HosTokens` 的 `HosColors`**
  （全是 `$r('sys.color.*')` 系统令牌，深浅色自动跟随；API 与类名未变，10 个设置页无需改动）。
  2026-12-01（Lead 裁决 1）：原先的 `ThemeEngine.getColorScheme(appTheme, isDark, isPureBlack)` 消费点已删除——
  UI 全部走系统色板后 `appTheme`（14 套预设）/ `composeEngine` / `isPureBlack` 在 UI 侧零消费者，
  设置入口已隐藏。**本文件的 `ThemeEngine` / `ColorScheme*` 数据面保持不变**；
  口径与失效范围见 `docs/known-deviations.md` 的「UI 配色走系统色板」C 类条目。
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

## 5.1 颜色选择器（ColorPickerSheet.ets）+ 已接线的三处入口

**上游**：`ui/widget/components/dialog/ColorPickerSheet.kt`（182 行）。

**已逐行照抄**：打开重置逻辑（show/initialColor → 当前色 + 色值输入 + 清错误态）；顶栏「重置→透明 #00000000」、
「保存→先 onColorSelected(argb) 再 onDismiss」；主体顺序（色板 + 32 间隔 + 40 预览方块 + 色值输入框）；
三条色值工具函数已下沉 ui/common/theme/ColorUtils（`ColorUtils.toHex / normalize / parseArgb`，逐字等价；原 ColorHex 已删除：6 位补 FF、8 位直用、非法即错误态）。

**色板本体（ColorPalette.ets，473 行）已改为逐行对照**：源码快照在 `.refs/miuix-ColorPalette.kt`
（miuix-core 0.9.4 `top/yukonga/miuix/kmp/basic/ColorPalette.kt`，441 行，Apache-2.0，Lead 从阿里云 Maven 镜像取的 sources.jar）。
上一版按调用点猜的「行 = 明度 1.0→0.35」是错的，真实算法是 HSV 二维网格：

| 上游 | 实现 |
| --- | --- |
| `buildRowSV(rows)` | rows==7 走硬编码 sArr/vArr；其它走 `topBrightCut = min(0.34, 2/(rows-1))` + sRamp 斜坡 + `lerp(1, 0.20, k)`（ColorPickerSheet 传 rows=8，走后者）|
| `buildGrayV(rows)` | 1 → 0 线性递减 |
| `cellColor(col,row)` | 最后一列（`includeGrayColumn` 默认 **true**）是灰列 `Hsv(0,0,grayV*100)`，其余列 `h = (col*360/hueColumns)%360`，S/V 取该行 → 实际列数是 **13** 不是 12 |
| `pointToCell` | 触摸点归一化 × 行列数取整并 clamp |
| `indexOfNearestRowSV` / `indexOfNearestGrayV` | 平方距离最近邻（不是四舍五入）|
| `hsvEqualApprox` | 色相差取最短弧 ≤1.5°、s/v 差 ≤0.02 才算同色（防止父组件回传颜色把选中格弹走）|
| 选中指示器 | 白色 6vp 圆环 + 黑色 25% 辉光，直径 = indicatorRadius×2 |
| 布局 | Column(spacedBy 12) → 可选预览条 26dp → 色板 180dp → HsvAlphaSlider |

**ArkUI 差异表**（写进 `ColorPalette.ets` 文件头，逐条登记）：

| 上游 | 本端 | 原因 |
| --- | --- | --- |
| `squircleBackground` / `squircleClip`（Miuix 圆角方形） | 普通 `borderRadius` | ArkUI 没有 squircle，圆角视觉略不同，功能一致 |
| Canvas 一次性绘制 `PaletteGrid` | Column/Row 单元格铺（8×13=104 格，固定不滚动） | ArkUI Canvas 逐格绘制反而更绕；格子数固定，开销可接受 |
| RTL 镜像（`isRtl`） | 未处理 | 鸿蒙工程暂只有中文/英文布局 |
| 单 Canvas(drawWithCache) 画渐变+辉光 | 棋盘 Canvas + 渐变 Canvas + Circle 滑块 三层 | ArkUI 的 `linearGradient` 不能像 `Brush.horizontalGradient(startX, endX)` 那样内缩两端，必须走 Canvas 才能复刻「两端 clamp」 |

### 5.1.1 HsvAlphaSlider + ColorSlider（第二轮复核，已转逐行对照）

源码快照：`.refs/miuix-ColorPicker.kt`（同一 sources.jar 的 `ColorPicker.kt`，1,303 行，Apache-2.0）。

**关键发现（与上一版我的判断相反：它很简单）**：`HsvAlphaSlider` 本体只有 20 行——把 (h,s,v) 换成 baseColor，
取 `[baseColor(alpha=0), baseColor(alpha=1)]` 两个端点色交给通用 `ColorSlider`，再挂 `Modifier.drawCheckerboard()`。
**没有任何 HSV 渐变逻辑**，所以「底色由 HSV 决定」这个方向本来就对。

`ColorSlider` 的精确参数（源码常量，不是估计）：

| 项 | 值 |
| --- | --- |
| indicatorSizeDp | 20dp（滑块直径）|
| sliderHeightDp | 26dp，外形容器 clip 胶囊（半径 = 13）|
| 渐变范围 | `startX = halfSliderHeightPx = 13dp`，`endX = 宽度 - 13dp`，`TileMode.Clamp`（**两端各 13vp 是端点纯色带，不是铺满**）|
| 边框 | 0.5dp，灰色 10% 透明 |
| 滑块行程 | `centerX = value*(宽度-26) + 13`，左上角 = centerX - 10 |
| 触摸换算 | `handleSliderInteraction`：x 先 clamp 到 [13, 宽度-13]，再 `(x-13)/(宽度-26)`，最后 clamp 0..1 |
| 滑块外观 | 白 6dp 圆环 + 黑 25% 径向辉光（外扩 2dp）|
| 棋盘 | `drawCheckerboard`：3dp 格，浅 #CCCCCC / 深 #AAAAAA |

**上游用的是 HSV 还是 OkHSV（已核对，结论：HSV，我们的色板没错）**：
- legado 的 `ColorPickerSheet.kt` 第 45 行 `import top.yukonga.miuix.kmp.basic.ColorPalette`，用的是 HSV 网格 `ColorPalette`；
- 全仓 `app/src/main/java` 里 `OkHsv` 命中数 **0**；`OkHsvColorPicker` 只出现在 Miuix 自己的
  `ColorPicker(colorSpace = ColorSpace.HSV 默认)` 的 OKHSV 分支里，与 legado 无关。

**对外 API（色板，agent-2 可直接复用）**：

```ts
@Component
export struct ColorPalette {
  @Prop @Watch('onColorPropChange') color: number = 0xFF000000; // ARGB
  onColorChanged: (argb: number) => void;                       // 回调 ARGB
  @Prop rows: number = 7;
  @Prop hueColumns: number = 12;
  @Prop includeGrayColumn: boolean = true;   // 注意：默认 true，实际列数 = hueColumns + 1
  @Prop showPreview: boolean = true;
  @Prop cornerRadius: number = 16;
  @Prop indicatorRadius: number = 10;
}
export class ColorHsv {   // 换算工具
  static toHsv(argb: number): HsvColor;                          // h 0..360, s/v/a 0..1
  static toArgb(h: number, s: number, v: number, a: number): number;
  static withAlpha(argb: number, alpha: number): number;
}
```

**对外 API（转给 agent-2 复用，别再各写一份）**：

```ts
@Component
export struct ColorPickerSheet {
  @Prop show: boolean = false;              // 显隐，父组件控制
  @Prop initialColor: number = 0xFF000000;  // ARGB 整型（与上游 ColorPickerSheet.initialColor 同义）
  onDismiss: () => void;                    // 关闭（点遮罩 / 保存后都会调）
  onColorSelected: (argb: number) => void;  // 保存：先回调再 onDismiss（与上游同序）
  // 可选配色（不传 = Material 3 基线浅色）；theme 不反向依赖 ui/config，所以配色由调用方传
  @Prop surfaceColor: string = '#FFFFFBFE';
  @Prop onSurfaceColor: string = '#FF1C1B1F';
  @Prop accentColor: string = '#FF6750A4';
  @Prop containerColor: string = '#FFFFFBFE';
  @Prop outlineVariantColor: string = '#FFCAC4D0';
  @Prop errorColor: string = '#FFB3261E';
}
export class ColorUtils {                    // 见 ui/common/theme/ColorUtils.ets（原 ColorHex 已删）
  static format(argb: number): string;       // ARGB → '#AARRGGBB'
  static normalize(input: string): string;   // trim + 大写 + 单个 '#'
  static parse(input: string): number | null;// 6 位补 FF / 8 位直用，非法 null
}
```

**挂载方式（重要坑）**：ArkUI 里 @Component 自定义组件**不能直接链 `.overlay()`**
（会报 "Cannot find name 'overlay'" + "build 只能有一个根节点"）。用法是包一层内置容器：

```ts
build() {
  Column() {
    SettingsPage({ ... }) { /* 现有内容 */ }
  }
  .width('100%')
  .height('100%')
  .overlay(this.colorPickerOverlay())   // @Builder 里放 ColorPickerSheet
}
```

**已接线**：
- 封面设置 4 个颜色（日间/夜间 × 正文/阴影）→ 写 `CoverSettings.textColor/shadowColor/textColorDark/shadowColorDark`；
- 漫画设置「背景色」→ 写 `MangaSettings.background`；
- 自定义颜色页（6 个颜色）**已整块删除**（2026-12-01）：入口先隐藏、页面再按可达图删除（槽位颜色不参与渲染，UI 走系统色板），见 `docs/known-deviations.md`「UI 配色走系统色板」C 类。

落库值与上游完全一致（都是 ARGB 整型），没有改任何存储语义。

## 5.2 文案类型约定（SettingItems.ets，配合 agent-12 的 $r 迁移）

设置体系控件的文案 props 已从 `string` 放宽成 `ResourceStr`（`Resource | string`），并导出工具类：

```ts
export class SettingText {
  static isSet(value: ResourceStr): boolean;                                  // 判空
  static resolve(context: common.Context | undefined, value: ResourceStr): string; // 解析成文本
}
```

- 纯展示：直接 `Text(this.title)`，Text 接受 `ResourceStr`；
- 必须 string 的地方（`MenuElement.value`、判空、拼接）→ 走 `SettingText`；
- **下拉的类型分工是硬约定**：`displayEntries: ResourceStr[]`（可翻译）、`entryValues: string[]`（落库值，绝不翻译）。
  落库值被翻译会导致切语言后设置丢失，这条靠类型防错，不靠人记得；
- 带参格式化（`%s/%d`）暂不接多参 `$r`，等 gate-runner 真机结论，继续用模板串。

## 6. 后续可做的卡（按依赖排序）

1. ~~`Typography.ets` + `AdaptivePadding.ets`~~ ✅ 已完成（并被 `ui/common（原 config 设置组件，B2c 已删）` 采用：
   行标题 titleMedium、说明 bodySmall、右值 labelMediumEmphasized、水平边距走 AdaptivePadding）。
2. ~~`ThemeColorSchemeOverride.ets` + `UserCustomTheme.ets`~~ ✅ 模块已完成；**「自定义颜色」页已整块删除**
   （2026-12-01：入口隐藏后按可达图删文件/路由/导出）——槽位颜色不参与渲染，页面留着就是假设置。
   `ColorPickerSheet.ets` 仍服务封面 4 处与漫画背景色（见 §5.1）。
3. `OpaqueColorScheme.ets` + `AppBackground.ets`（透明主题与背景图体系）。
3b. ✅ `ColorPickerSheet.ets` 已完成并接进封面（4 处）与漫画（背景色），见 §5.1（自定义配色页已删，见上一条）。
4. `HazeStyle`/毛玻璃、Miuix / Mochi 引擎（需要对应 UI 库，HO​MOS 上没有等价物，先不动）。
5. 若将来要补 Dynamic/Custom：需要用 ArkTS 实现 HCT/CAM16 + tonal palette（约 800+ 行数学），
   或引入第三方 ArkTS 实现——这是独立评估项，不在本卡。

---

## 7. 状态更正（2026-12-01T17:15 追加；§1 历史原文不改写）

> 本节只追加状态说明。§1 的移植清单（含「✅ 逐字照抄」的 12 套预设色板）是**当时**的记录，此处不回改；但它对已删文件的口径**自本节起作废**。

**已删除：17 个文件**（commit `57affda`，标题 `chore(theme): 删除被 HosTokens 取代的 M3 主题管线 17 文件`）

| 类别 | 文件 | 数量 |
|---|---|---|
| 主题管线 | `BaseColorScheme.ets`、`ColorScheme.ets`、`ThemeColorSchemeOverride.ets`、`ThemeEngine.ets`、`UserCustomTheme.ets` | 5 |
| 12 套预设色板 | `colorScheme/{August,Carlotta,Elink,GR,Koharu,Lemon,Mujika,Phoebe,Sora,Transparent,WH,Yuuka}ColorScheme.ets` | 12 |

**为什么删**：用户裁定本仓 UI **走鸿蒙原生风格**，不复刻 MD3 / Miuix / Mochi 三套引擎；UI 取色统一由 `ui/theme/HosTokens.ets` 的 `HosColors` 承担（`$r('sys.color.*')`＋页面底色与强调色两处改绑 app 资源，见该文件头 `:30-44`），`appTheme`（14 套预设）/ `composeEngine` / `isPureBlack` 在 UI 侧零消费者，设置入口已隐藏。口径与失效范围另见 `docs/known-deviations.md`「UI 配色走系统色板」C 类条目。`colorScheme/` 目录**已不存在**。

**删除记录（2026-12-03）**：`FadingEdge.ets`（§1 表中那一行）**已整文件删除**（上游 `grep -rn FadingEdge app --include=*.kt` 排除自身 0 命中、本端 0 调用者，属死码）。原「保留说明」保留如下仅作历史：——它是**滚动渐隐组件**（渐变 4 色标 + `.blendMode(BlendMode.DST_IN, BlendApplyType.OFFSCREEN)` 蒙版，查证记录见 §0.1），**不是主题皮肤**，与 MD3 / Miuix / Mochi 无关。

**当前 `ui/theme/` 实际内容**（`ls -1 entry/src/main/ets/ui/theme/`）：`AdaptivePadding.ets`、`AppBackground.ets`、`AppThemeMode.ets`、`ColorPalette.ets`、`ColorPickerSheet.ets`、`HosTokens.ets`、`PORTING.md`、`ThemeResolver.ets`、`Typography.ets`。

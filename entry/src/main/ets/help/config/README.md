# help/config —— 配置体系（上游 help/config/ + domain/model/settings/ 的鸿蒙移植）

> 上游把"设置"拆成三层：constant/PreferKey.kt（键名）、domain/model/settings/*.kt（不可变设置实体）、
> data/repository/*SettingsRepository.kt（实体 <-> DataStore 的键映射）。鸿蒙端按同构落地：
> constant/PreferKey.ets、help/config/settings/*.ets、help/config/AppConfigStore.ets。
>
> **上游有 bug 也照抄**：上游漏读 / 漏写的字段这里同样漏（见第 3 节），不"顺手修好"。

## 1. 产物与生成方式

| 产物 | 来源（上游，只读） | 生成方式 |
|---|---|---|
| constant/PreferKey.ets（490 键） | constant/PreferKey.kt | verify/gen-settings.mjs |
| constant/LocalPreferenceKeys.ets（48 键） | data/local/preferences/LocalPreferences.kt | 同上 |
| help/config/settings/*.ets（16 个实体 / 461 字段） | domain/model/settings/*.kt + data/repository/*.kt | 同上 |
| help/config/ConfigPrefs.ets | help/config/PreferencesDsCompat.kt | 手写（类型兼容读写 + 存储端口） |
| help/config/AppConfigStore.ets | help/config/AppConfigStore.kt | 手写（快照 + pending overlay + atomicUpdate） |
| help/config/SettingsWriter.ets | help/config/SettingsWriter.kt | 手写（串行写队列） |

每个生成的实体类都带三件套，与上游一一对应：

- 字段 + 构造默认值 = 上游 data class XxxSettings(...)；
- static read(prefs) = 上游 Preferences.toXxxSettings()（键缺失时的回退值）；
- toPrefMap() = 上游 XxxSettings.toPrefMap()（字段 -> 键，update {} 的落盘边界）；
- clone() = 上游 data class copy()（逐字段赋值，集合引用共享）。

复跑：

```bash
cd <repo>
node harmony/entry/src/main/ets/help/config/verify/gen-settings.mjs      # 重新生成实体/键表/真值表
node harmony/entry/src/main/ets/help/config/verify/check-defaults.mjs    # 默认值三向一致性
node harmony/entry/src/main/ets/help/config/verify/check-store.mjs       # 读写/copy 语义
node harmony/entry/src/main/ets/help/config/verify/check-readbookconfig.mjs  # 排版配置 109 参数
node harmony/entry/src/main/ets/help/config/verify/gen-readme.mjs        # 重新生成本文件
```

## 2. 分组清单

分组是**本项目为盘点加的**，上游没有这层；归属按设置面板的语义归堆。

| 分组 | 实体 | 字段 | 读取键 | toPrefMap 键 | 缺口 |
|---|---|---|---|---|---|
| 外观 | `AppShellSettings` | 32 | 32 | 32 | — |
| 外观 | `ThemeSettings` | 75 | 75 | 73 | 未写回 customMode/bookInfoInputColor |
| 外观 | `CoverSettings` | 18 | 18 | 18 | — |
| 阅读 | `ReadSettings` | 117 | 117 | 117 | — |
| 阅读 | `ReadAloudSettings` | 36 | 36 | 36 | — |
| 阅读 | `ReadStyleState`（手写） | — | — | — | 排版列表投影（上游 ReadStyleState.kt）；无持久化，由 ReadBookConfig 组合 |
| 阅读 | `ReadBookConfig`（手写） | — | — | — | 阅读排版配置（上游 ReadBookConfig.kt 的 Config）：109 个上游参数逐个对齐，见第 4 节 |
| 书籍 | `BookshelfSettings` | 53 | 53 | 53 | — |
| 书籍 | `BookExportSettings` | 11 | 11 | 11 | — |
| 书籍 | `ImportBookSettings` | 4 | 4 | 4 | — |
| 书籍 | `ChangeSourceSettings` | 14 | 14 | 14 | — |
| 书籍 | `MangaSettings` | 46 | 47 | 46 | 未读取 chapterPrefetchCount |
| 书籍 | `HomepageSettings` | 1 | 1 | 1 | — |
| 其他 | `OtherSettings` | 27 | 27 | 27 | — |
| 其他 | `BackupSettings` | 11 | 11 | 11 | — |
| 其他 | `DownloadCacheSettings` | 8 | 8 | 8 | — |
| 其他 | `LabSettings` | 3 | 3 | 3 | — |
| 其他 | `TranslationSettings` | 5 | 5 | 5 | — |
| 其他 | `PrivateAccessSettings`（手写） | — | — | — | 私密访问设置（键在 LocalPreferenceKeys，上游不在 toPrefMap 里） |
| 其他 | `AppUiConfiguration`（手写） | — | — | — | UI 聚合（上游 AppUiConfiguration.kt）：无自有键，聚合 appShell/theme/cover + diff |

键表之外还有两个"设备级"键空间，不属于配置分组：PreferKeys 的备份忽略名单（help/storage/BackupConfig.ets）与
LocalPreferenceKeys 里的一次性 UI 状态 / 私密凭据。

## 3. 上游默认值 → 我们的默认值（逐字段对照）

两个默认值都要一致，因为它们是两套语义：

- **构造默认值**：new XxxSettings() 的值（上游 data class 默认参数），用于"从未写过盘"与实体构造；
- **读取回退值**：read(空存储) 的值（上游 compatDsValue(key, default) 的 default），用户实际看到的第一屏。

两列都用 check-defaults.mjs 实跑比对；本表由 gen-readme.mjs 从真值表生成，不手抄。

### AppShellSettings（外观）

上游：`AppShellSettings.kt`；读取：`FeatureSettingsRepositories.kt`；写回：`FeatureSettingsRepositories.kt`

| 字段 | 键 | 上游构造默认 | 上游读取回退 | 我们的值 | 一致 |
|---|---|---|---|---|---|
| `themeMode` | `themeMode` | `0` | `0` | `0` | 是 |
| `fontScale` | `fontScale` | `10` | `10` | `10` | 是 |
| `composeEngine` | `composeEngine` | `material` | `material` | `material` | 是 |
| `showHome` | `showHome` | `true` | `true` | `true` | 是 |
| `showDiscovery` | `showDiscovery` | `true` | `true` | `true` | 是 |
| `showRss` | `showRss` | `true` | `true` | `true` | 是 |
| `showStatusBar` | `showStatusBar` | `true` | `true` | `true` | 是 |
| `swipeAnimation` | `swipeAnimation` | `true` | `true` | `true` | 是 |
| `predictiveBackEnabled` | `isPredictiveBackEnabled` | `true` | `true` | `true` | 是 |
| `readerSharedElementEnabled` | `readerSharedElementEnabled` | `true` | `true` | `true` | 是 |
| `showBottomView` | `showBottomView` | `true` | `true` | `true` | 是 |
| `useFloatingBottomBar` | `useFloatingBottomBar` | `false` | `false` | `false` | 是 |
| `useFloatingBottomBarLiquidGlass` | `useFloatingBottomBarLiquidGlass` | `false` | `false` | `false` | 是 |
| `tabletInterface` | `tabletInterface` | `auto` | `auto` | `auto` | 是 |
| `multiPaneMode` | `multiPaneMode` | `auto` | `auto` | `auto` | 是 |
| `labelVisibilityMode` | `labelVisibilityMode` | `auto` | `auto` | `auto` | 是 |
| `defaultHomePage` | `defaultHomePage` | `bookshelf` | `bookshelf` | `bookshelf` | 是 |
| `mainNavigationOrder` | `mainNavigationOrder` | `home,bookshelf,explore,rss,my` | `home,bookshelf,explore,rss,my` | `home,bookshelf,explore,rss,my` | 是 |
| `navExtended` | `navExtended` | `false` | `false` | `false` | 是 |
| `navIconHome` | `navIconHome` | `` | `` | `` | 是 |
| `navIconBookshelf` | `navIconBookshelf` | `` | `` | `` | 是 |
| `navIconExplore` | `navIconExplore` | `` | `` | `` | 是 |
| `navIconRss` | `navIconRss` | `` | `` | `` | 是 |
| `navIconMy` | `navIconMy` | `` | `` | `` | 是 |
| `navIconHomeSelected` | `navIconHomeSelected` | `` | `` | `` | 是 |
| `navIconBookshelfSelected` | `navIconBookshelfSelected` | `` | `` | `` | 是 |
| `navIconExploreSelected` | `navIconExploreSelected` | `` | `` | `` | 是 |
| `navIconRssSelected` | `navIconRssSelected` | `` | `` | `` | 是 |
| `navIconMySelected` | `navIconMySelected` | `` | `` | `` | 是 |
| `launcherIcon` | `launcherIcon` | `ic_launcher` | `ic_launcher` | `ic_launcher` | 是 |
| `navigationAnimationStyle` | `navigationAnimationStyle` | `default` | `default` | `default` | 是 |
| `textAnimationLevel` | `textAnimationLevel` | `slide` | `slide` | `slide` | 是 |

### ThemeSettings（外观）

上游：`ThemeSettings.kt`；读取：`FeatureSettingsRepositories.kt`；写回：`FeatureSettingsRepositories.kt`

| 字段 | 键 | 上游构造默认 | 上游读取回退 | 我们的值 | 一致 |
|---|---|---|---|---|---|
| `appTheme` | `app_theme` | `0` | `0` | `0` | 是 |
| `useMiuixMonet` | `useMiuixMonet` | `false` | `false` | `false` | 是 |
| `isPureBlack` | `pure_black` | `false` | `false` | `false` | 是 |
| `paletteStyle` | `paletteStyle` | `tonalSpot` | `tonalSpot` | `tonalSpot` | 是 |
| `materialVersion` | `materialVersion` | `material3` | `material3` | `material3` | 是 |
| `customContrast` | `customContrast` | `Default` | `Default` | `Default` | 是 |
| `customMode` | — | `tonalSpot` | `tonalSpot` | `tonalSpot` | 是 |
| `appFontPath` | `appFontPath` | `null` | `null` | `null` | 是 |
| `customPrimary` | `colorPrimary` | `0` | `0` | `0` | 是 |
| `customNightPrimary` | `colorPrimaryNight` | `0` | `0` | `0` | 是 |
| `enableDeepPersonalization` | `enableDeepPersonalization` | `false` | `false` | `false` | 是 |
| `themeColor` | `colorMD3Primary` | `0` | `0` | `0` | 是 |
| `secondaryThemeColor` | `colorMD3Secondary` | `0` | `0` | `0` | 是 |
| `primaryTextColor` | `colorMD3OnSurface` | `0` | `0` | `0` | 是 |
| `secondaryTextColor` | `colorMD3OnPrimaryContainer` | `0` | `0` | `0` | 是 |
| `themeBackgroundColor` | `colorMD3Background` | `0` | `0` | `0` | 是 |
| `labelContainerColor` | `colorMD3SurfaceContainerLow` | `0` | `0` | `0` | 是 |
| `themeColorNight` | `colorMD3PrimaryNight` | `0` | `0` | `0` | 是 |
| `secondaryThemeColorNight` | `colorMD3SecondaryNight` | `0` | `0` | `0` | 是 |
| `primaryTextColorNight` | `colorMD3OnSurfaceNight` | `0` | `0` | `0` | 是 |
| `secondaryTextColorNight` | `colorMD3OnPrimaryContainerNight` | `0` | `0` | `0` | 是 |
| `themeBackgroundColorNight` | `colorMD3BackgroundNight` | `0` | `0` | `0` | 是 |
| `labelContainerColorNight` | `colorMD3SurfaceContainerLowNight` | `0` | `0` | `0` | 是 |
| `containerOpacity` | `containerOpacity` | `100` | `100` | `100` | 是 |
| `overrideBaseCardCornerRadius` | `overrideBaseCardCornerRadius` | `false` | `false` | `false` | 是 |
| `baseCardCornerRadius` | `baseCardCornerRadius` | `16` | `16` | `16` | 是 |
| `overrideBaseCardBorder` | `overrideBaseCardBorder` | `false` | `false` | `false` | 是 |
| `baseCardBorderWidth` | `baseCardBorderWidth` | `1` | `1` | `1` | 是 |
| `baseCardBorderColor` | `baseCardBorderColor` | `0` | `0` | `0` | 是 |
| `baseCardBorderColorNight` | `baseCardBorderColorNight` | `0` | `0` | `0` | 是 |
| `disableSplicedColumnGroupCornerRadius` | `disableSplicedColumnGroupCornerRadius` | `false` | `false` | `false` | 是 |
| `topBarOpacity` | `topBarOpacity` | `100` | `100` | `100` | 是 |
| `bottomBarOpacity` | `bottomBarOpacity` | `100` | `100` | `100` | 是 |
| `enableBlur` | `enableBlur` | `false` | `false` | `false` | 是 |
| `enableProgressiveBlur` | `enableProgressiveBlur` | `false` | `false` | `false` | 是 |
| `topBarBlurRadius` | `topBarBlurRadius` | `24` | `24` | `24` | 是 |
| `bottomBarBlurRadius` | `bottomBarBlurRadius` | `8` | `8` | `8` | 是 |
| `topBarBlurAlpha` | `topBarBlurAlpha` | `73` | `73` | `73` | 是 |
| `bottomBarBlurAlpha` | `bottomBarBlurAlpha` | `40` | `40` | `40` | 是 |
| `bottomBarLensRadius` | `bottomBarLensRadius` | `24` | `24` | `24` | 是 |
| `useFlexibleTopAppBar` | `useFlexibleTopAppBar` | `true` | `true` | `true` | 是 |
| `topBarButtonStyle` | `topBarButtonStyle` | `tonal` | `tonal` | `tonal` | 是 |
| `mergeTopBarActions` | `mergeTopBarActions` | `false` | `false` | `false` | 是 |
| `mochiTopBarLiquidGlass` | `mochiTopBarLiquidGlass` | `true` | `true` | `true` | 是 |
| `mochiScrollEdgeBlurEnabled` | `mochiScrollEdgeBlurEnabled` | `true` | `true` | `true` | 是 |
| `miuixTopBarLiquidGlass` | `miuixTopBarLiquidGlass` | `false` | `false` | `false` | 是 |
| `bookInfoFollowCoverColor` | `bookInfoFollowCoverColor` | `true` | `true` | `true` | 是 |
| `bookInfoNetworkCoverBackground` | `bookInfoNetworkCoverBackground` | `on` | `on` | `on` | 是 |
| `bookInfoDefaultCoverBackground` | `bookInfoDefaultCoverBackground` | `on` | `on` | `on` | 是 |
| `bookInfoAuthorSearchFallback` | `bookInfoAuthorSearchFallback` | `false` | `false` | `false` | 是 |
| `bookInfoInputColor` | — | `0` | `0` | `0` | 是 |
| `backgroundImageLight` | `backgroundImage` | `null` | `null` | `null` | 是 |
| `backgroundImageDark` | `backgroundImageNight` | `null` | `null` | `null` | 是 |
| `backgroundImageBlurring` | `backgroundImageBlurring` | `0` | `0` | `0` | 是 |
| `backgroundImageDarkBlurring` | `backgroundImageNightBlurring` | `0` | `0` | `0` | 是 |
| `largeContainerBackgroundImageLight` | `largeContainerBackgroundImageLight` | `null` | `null` | `null` | 是 |
| `largeContainerBackgroundImageDark` | `largeContainerBackgroundImageDark` | `null` | `null` | `null` | 是 |
| `itemBackgroundImageLight` | `itemBackgroundImageLight` | `null` | `null` | `null` | 是 |
| `itemBackgroundImageDark` | `itemBackgroundImageDark` | `null` | `null` | `null` | 是 |
| `enableContainerBackgroundImage` | `enableContainerBackgroundImage` | `false` | `false` | `false` | 是 |
| `appColumnBackgroundOpacity` | `appColumnBackgroundOpacity` | `100` | `100` | `100` | 是 |
| `glassCardBackgroundOpacity` | `glassCardBackgroundOpacity` | `100` | `100` | `100` | 是 |
| `enableItemDivider` | `enableItemDivider` | `false` | `false` | `false` | 是 |
| `itemDividerWidth` | `itemDividerWidth` | `1` | `1` | `1` | 是 |
| `itemDividerLength` | `itemDividerLength` | `80` | `80` | `80` | 是 |
| `itemDividerColor` | `itemDividerColor` | `0` | `0` | `0` | 是 |
| `eyeProtectionEnabled` | `eyeProtectionEnabled` | `false` | `false` | `false` | 是 |
| `colorTemperature` | `colorTemperature` | `50` | `50` | `50` | 是 |
| `eyeProtectionAutoNight` | `eyeProtectionAutoNight` | `false` | `false` | `false` | 是 |
| `eyeProtectionSchedule` | `eyeProtectionSchedule` | `false` | `false` | `false` | 是 |
| `eyeProtectionStartTime` | `eyeProtectionStartTime` | `22:00` | `22:00` | `22:00` | 是 |
| `eyeProtectionEndTime` | `eyeProtectionEndTime` | `07:00` | `07:00` | `07:00` | 是 |
| `showRefactorTip` | `show_theme_refactor_tip` | `true` | `true` | `true` | 是 |
| `enableCustomTagColors` | `enableCustomTagColors` | `false` | `false` | `false` | 是 |
| `customTagColorsJson` | `customTagColors` | `null` | `null` | `null` | 是 |

> 写回缺口（上游 toPrefMap 就没有这些字段，update {} 不会落盘）：`customMode`、`bookInfoInputColor`
>
> ThemeSettings 的 customMode / bookInfoInputColor 上游由 ThemePackageSettingsGateway
> 的事务路径写（主题包专用），普通 update {} 不写；这里同样不写，接主题包时补专用路径。

### CoverSettings（外观）

上游：`CoverSettings.kt`；读取：`FeatureSettingsRepositories.kt`；写回：`FeatureSettingsRepositories.kt`

| 字段 | 键 | 上游构造默认 | 上游读取回退 | 我们的值 | 一致 |
|---|---|---|---|---|---|
| `loadOnlyOnWifi` | `loadCoverOnlyWifi` | `false` | `false` | `false` | 是 |
| `useDefaultCover` | `useDefaultCover` | `false` | `false` | `false` | 是 |
| `restrictCoverRatio` | `coverRestrictRatio` | `true` | `true` | `true` | 是 |
| `showShadow` | `coverShowShadow` | `false` | `false` | `false` | 是 |
| `showStroke` | `coverShowStroke` | `true` | `true` | `true` | 是 |
| `useDefaultColor` | `coverDefaultColor` | `true` | `true` | `true` | 是 |
| `textColor` | `coverTextColor` | `-16777216` | `-16777216` | `-16777216` | 是 |
| `shadowColor` | `coverShadowColor` | `-16777216` | `-16777216` | `-16777216` | 是 |
| `showName` | `coverShowName` | `true` | `true` | `true` | 是 |
| `showAuthor` | `coverShowAuthor` | `true` | `true` | `true` | 是 |
| `textColorDark` | `coverTextColorN` | `-1` | `-1` | `-1` | 是 |
| `shadowColorDark` | `coverShadowColorN` | `-1` | `-1` | `-1` | 是 |
| `showNameDark` | `coverShowNameN` | `true` | `true` | `true` | 是 |
| `showAuthorDark` | `coverShowAuthorN` | `true` | `true` | `true` | 是 |
| `infoOrientation` | `coverInfoOrientation` | `0` | `0` | `0` | 是 |
| `exploreFilterState` | `explore_filter_state` | `0` | `0` | `0` | 是 |
| `defaultCover` | `defaultCover` | `` | `` | `` | 是 |
| `defaultCoverDark` | `defaultCoverDark` | `` | `` | `` | 是 |

### ReadSettings（阅读）

上游：`ReadSettings.kt`；读取：`ReadSettingsRepository.kt`；写回：`ReadSettingsRepository.kt`

| 字段 | 键 | 上游构造默认 | 上游读取回退 | 我们的值 | 一致 |
|---|---|---|---|---|---|
| `screenOrientation` | `screenOrientation` | `0` | `0` | `0` | 是 |
| `keepLight` | `keep_light` | `0` | `0` | `0` | 是 |
| `hideStatusBar` | `hideStatusBar` | `false` | `false` | `false` | 是 |
| `hideNavigationBar` | `hideNavigationBar` | `false` | `false` | `false` | 是 |
| `paddingDisplayCutouts` | `paddingDisplayCutouts` | `false` | `false` | `false` | 是 |
| `titleBarMode` | `titleBarMode` | `1` | `1` | `1` | 是 |
| `menuAlpha` | `menuAlpha` | `100` | `100` | `100` | 是 |
| `readBodyToLh` | `readBodyToLh` | `true` | `true` | `true` | 是 |
| `defaultSourceChangeAll` | `defaultSourceChangeAll` | `true` | `true` | `true` | 是 |
| `textFullJustify` | `textFullJustify` | `true` | `true` | `true` | 是 |
| `textBottomJustify` | `textBottomJustify` | `true` | `true` | `true` | 是 |
| `adaptSpecialStyle` | `adaptSpecialStyle` | `true` | `true` | `true` | 是 |
| `useZhLayout` | `useZhLayout` | `false` | `false` | `false` | 是 |
| `showBrightnessView` | `readBrightnessMode` | `0` | `0` | `0` | 是 |
| `brightnessVwPos` | `readBrightnessControlPosition` | `1` | `1` | `1` | 是 |
| `readBrightness` | `brightness` | `100` | `100` | `100` | 是 |
| `brightnessAuto` | `brightnessAuto` | `true` | `true` | `true` | 是 |
| `useUnderline` | `useUnderline` | `false` | `false` | `false` | 是 |
| `readSliderMode` | `read_slider_mode` | `0` | `0` | `0` | 是 |
| `doubleHorizontalPage` | `doubleHorizontalPage` | `0` | `0` | `0` | 是 |
| `progressBarBehavior` | `progressBarBehavior` | `page` | `page` | `page` | 是 |
| `mouseWheelPage` | `mouseWheelPage` | `true` | `true` | `true` | 是 |
| `volumeKeyPage` | `volumeKeyPage` | `true` | `true` | `true` | 是 |
| `volumeKeyPageOnPlay` | `volumeKeyPageOnPlay` | `true` | `true` | `true` | 是 |
| `keyPageOnLongPress` | `keyPageOnLongPress` | `false` | `false` | `false` | 是 |
| `swipeToAddBookmark` | `swipeToAddBookmark` | `false` | `false` | `false` | 是 |
| `bookmarkBadgeImage` | `bookmarkBadgeImage` | `` | `` | `` | 是 |
| `bookmarkBadgeSize` | `bookmarkBadgeSize` | `10` | `10` | `10` | 是 |
| `pageTouchSlop` | `pageTouchSlop` | `0` | `0` | `0` | 是 |
| `sliderVibrator` | `sliderVibrator` | `false` | `false` | `false` | 是 |
| `useNewTocSheet` | `useNewTocSheet` | `true` | `true` | `true` | 是 |
| `maxLengthWithNoToc` | `maxLengthWithNoToc` | `3000` | `3000` | `3000` | 是 |
| `themeGridColumns` | `themeGridColumns` | `4` | `4` | `4` | 是 |
| `selectVibrator` | `selectVibrator` | `false` | `false` | `false` | 是 |
| `autoChangeSource` | `autoChangeSource` | `true` | `true` | `true` | 是 |
| `autoSuggestDayNight` | `autoSuggestDayNight` | `false` | `false` | `false` | 是 |
| `readingAnchorEnabled` | `readingAnchorEnabled` | `true` | `true` | `true` | 是 |
| `readAloudDetachReminderEnabled` | `readAloudDetachReminderEnabled` | `false` | `false` | `false` | 是 |
| `selectText` | `selectText` | `true` | `true` | `true` | 是 |
| `noAnimScrollPage` | `noAnimScrollPage` | `false` | `false` | `false` | 是 |
| `clickImgWay` | `clickImgWay` | `2` | `2` | `2` | 是 |
| `optimizeRender` | `optimizeRender` | `false` | `false` | `false` | 是 |
| `disableReturnKey` | `disableReturnKey` | `false` | `false` | `false` | 是 |
| `expandTextMenu` | `expandTextMenu` | `false` | `false` | `false` | 是 |
| `showSelectMenuIcon` | `showSelectMenuIcon` | `true` | `true` | `true` | 是 |
| `textSelectMenuConfig` | `textSelectMenuConfig` | `` | `` | `` | 是 |
| `lastMarkingStyle` | `lastMarkingStyle` | `` | `` | `` | 是 |
| `showReadTitleAddition` | `showReadTitleAddition` | `true` | `true` | `true` | 是 |
| `autoReadSpeed` | `autoReadSpeed` | `10` | `10` | `10` | 是 |
| `systemTypefaces` | `system_typefaces` | `0` | `0` | `0` | 是 |
| `paragraphBubblePackage` | `paragraphBubblePackage` | `builtin_default` | `builtin_default` | `builtin_default` | 是 |
| `forceSoftwareParagraphBubble` | `forceSoftwareParagraphBubble` | `false` | `false` | `false` | 是 |
| `preDownloadNum` | `preDownloadNum` | `10` | `10` | `10` | 是 |
| `preDownloadNumPrev` | `preDownloadNumPrev` | `0` | `0` | `0` | 是 |
| `prevKeys` | `prevKeyCodes` | `` | `` | `` | 是 |
| `nextKeys` | `nextKeyCodes` | `` | `` | `` | 是 |
| `tocUiUseReplace` | `tocUiUseReplace` | `false` | `false` | `false` | 是 |
| `tocCountWords` | `tocCountWords` | `true` | `true` | `true` | 是 |
| `readUrlInBrowser` | `readUrlInBrowser` | `false` | `false` | `false` | 是 |
| `readStyleSelect` | `readStyleSelect` | `0` | `0` | `0` | 是 |
| `comicStyleSelect` | `comicStyleSelect` | `0` | `0` | `0` | 是 |
| `shareLayout` | `shareLayout` | `false` | `false` | `false` | 是 |
| `readBarStyleFollowPage` | `readBarStyleFollowPage` | `false` | `false` | `false` | 是 |
| `readBarStyle` | `readBarStyle` | `1` | `1` | `1` | 是 |
| `clickActionTL` | `clickActionTopLeft` | `2` | `2` | `2` | 是 |
| `clickActionTC` | `clickActionTopCenter` | `2` | `2` | `2` | 是 |
| `clickActionTR` | `clickActionTopRight` | `1` | `1` | `1` | 是 |
| `clickActionML` | `clickActionMiddleLeft` | `2` | `2` | `2` | 是 |
| `clickActionMC` | `clickActionMiddleCenter` | `0` | `0` | `0` | 是 |
| `clickActionMR` | `clickActionMiddleRight` | `1` | `1` | `1` | 是 |
| `clickActionBL` | `clickActionBottomLeft` | `2` | `2` | `2` | 是 |
| `clickActionBC` | `clickActionBottomCenter` | `1` | `1` | `1` | 是 |
| `clickActionBR` | `clickActionBottomRight` | `1` | `1` | `1` | 是 |
| `fontFolder` | `fontFolder` | `` | `` | `` | 是 |
| `readMenuBgColor` | `readMenuBgColor` | `0` | `0` | `0` | 是 |
| `readMenuAccentColor` | `readMenuAccentColor` | `0` | `0` | `0` | 是 |
| `readMenuContainerColor` | `readMenuContainerColor` | `0` | `0` | `0` | 是 |
| `readMenuBgColorNight` | `readMenuBgColorNight` | `0` | `0` | `0` | 是 |
| `readMenuAccentColorNight` | `readMenuAccentColorNight` | `0` | `0` | `0` | 是 |
| `readMenuContainerColorNight` | `readMenuContainerColorNight` | `0` | `0` | `0` | 是 |
| `readMenuTextColor` | `readMenuTextColor` | `0` | `0` | `0` | 是 |
| `readMenuTextColorNight` | `readMenuTextColorNight` | `0` | `0` | `0` | 是 |
| `readMenuColorMode` | `readMenuColorMode` | `1` | `1` | `1` | 是 |
| `readMenuIconShowText` | `readMenuIconShowText` | `false` | `false` | `false` | 是 |
| `readMenuIconStyle` | `readMenuIconStyle` | `0` | `0` | `0` | 是 |
| `titleBarIconStyle` | `titleBarIconStyle` | `0` | `0` | `0` | 是 |
| `readMenuIconItemsPerRow` | `readMenuIconItemsPerRow` | `5` | `5` | `5` | 是 |
| `readMenuIconRowCount` | `readMenuIconRowCount` | `1` | `1` | `1` | 是 |
| `readMenuBottomCornerRadius` | `readMenuBottomCornerRadius` | `32` | `32` | `32` | 是 |
| `readMenuFloatingBottomBar` | `readMenuFloatingBottomBar` | `true` | `true` | `true` | 是 |
| `readMenuTopBarBlurMode` | `readMenuTopBarBlurMode` | `0` | `0` | `0` | 是 |
| `readMenuBottomBarBlurMode` | `readMenuBottomBarBlurMode` | `0` | `0` | `0` | 是 |
| `readMenuTopBarLiquidGlassButtons` | `readMenuTopBarLiquidGlassButtons` | `false` | `false` | `false` | 是 |
| `readMenuTopBarMergeButtons` | `readMenuTopBarMergeButtons` | `false` | `false` | `false` | 是 |
| `readMenuTopBarTitleCapsule` | `readMenuTopBarTitleCapsule` | `false` | `false` | `false` | 是 |
| `readMenuBottomBarLiquidGlassButtons` | `readMenuBottomBarLiquidGlassButtons` | `false` | `false` | `false` | 是 |
| `readMenuFloatingIconLiquidGlass` | `readMenuFloatingIconLiquidGlass` | `false` | `false` | `false` | 是 |
| `readMenuTopBarBlurStyle` | `readMenuTopBarBlurStyle` | `0` | `0` | `0` | 是 |
| `readMenuBottomBarBlurStyle` | `readMenuBottomBarBlurStyle` | `0` | `0` | `0` | 是 |
| `readMenuBlurRadius` | `readMenuBlurRadius` | `24` | `24` | `24` | 是 |
| `readMenuBlurAlpha` | `readMenuBlurAlpha` | `85` | `85` | `85` | 是 |
| `readMenuBlurColor` | `readMenuBlurColor` | `0` | `0` | `0` | 是 |
| `readMenuBlurColorNight` | `readMenuBlurColorNight` | `0` | `0` | `0` | 是 |
| `readMenuPaletteStyle` | `readMenuPaletteStyle` | `` | `` | `` | 是 |
| `readMenuLensRadius` | `readMenuLensRadius` | `24` | `24` | `24` | 是 |
| `readMenuBorderWidth` | `readMenuBorderWidth` | `1` | `1` | `1` | 是 |
| `readMenuBorderColor` | `readMenuBorderColor` | `0` | `0` | `0` | 是 |
| `readMenuBorderColorNight` | `readMenuBorderColorNight` | `0` | `0` | `0` | 是 |
| `readMenuCustomIcons` | `readMenuCustomIcons` | `` | `` | `` | 是 |
| `titleBarCustomIcons` | `titleBarCustomIcons` | `` | `` | `` | 是 |
| `titleBarIconPosition` | `titleBarIconPosition` | `3` | `3` | `3` | 是 |
| `showTitleBarIcons` | `showTitleBarIcons` | `false` | `false` | `false` | 是 |
| `chineseConverterType` | `chineseConverterType` | `0` | `0` | `0` | 是 |
| `showMenuIcon` | `showMenuIcon` | `false` | `false` | `false` | 是 |
| `titleBarCompact` | `titleBarCompact` | `false` | `false` | `false` | 是 |
| `moreActionsConfig` | `moreActionsConfig` | `` | `` | `` | 是 |
| `paragraphCommentHeightPercent` | `paragraphCommentHeightPercent` | `0` | `0` | `0` | 是 |

### ReadAloudSettings（阅读）

上游：`ReadAloudSettings.kt`；读取：`ReadAloudSettingsRepository.kt`；写回：`ReadAloudSettingsRepository.kt`

| 字段 | 键 | 上游构造默认 | 上游读取回退 | 我们的值 | 一致 |
|---|---|---|---|---|---|
| `ttsEngine` | `appTtsEngine` | `null` | `null` | `null` | 是 |
| `voicePreviewText` | `voicePreviewText` | `null` | `null` | `null` | 是 |
| `ttsParagraphInterval` | `ttsParagraphInterval` | `0` | `0` | `0` | 是 |
| `audioCacheCleanTime` | `audioCacheCleanTime` | `10` | `10` | `10` | 是 |
| `ignoreAudioFocus` | `ignoreAudioFocus` | `false` | `false` | `false` | 是 |
| `mediaButtonOnExit` | `mediaButtonOnExit` | `true` | `true` | `true` | 是 |
| `readAloudByMediaButton` | `readAloudByMediaButton` | `false` | `false` | `false` | 是 |
| `pauseReadAloudWhilePhoneCalls` | `pauseReadAloudWhilePhoneCalls` | `false` | `false` | `false` | 是 |
| `readAloudWakeLock` | `readAloudWakeLock` | `false` | `false` | `false` | 是 |
| `keepReadAloudOnExit` | `keepReadAloudOnExit` | `false` | `false` | `false` | 是 |
| `showReadAloudCapsule` | `showReadAloudCapsule` | `true` | `true` | `true` | 是 |
| `capsuleAutoCollapse` | `capsuleAutoCollapse` | `true` | `true` | `true` | 是 |
| `capsuleOffsetX` | `read_aloud_capsule_offset_x` | `0` | `0` | `0` | 是 |
| `capsuleOffsetY` | `read_aloud_capsule_offset_y` | `0` | `0` | `0` | 是 |
| `mediaButtonPerNext` | `mediaButtonPerNext` | `false` | `false` | `false` | 是 |
| `readAloudByPage` | `readAloudByPage` | `false` | `false` | `false` | 是 |
| `contentSplitMode` | `readAloudContentSplitMode` | `default` | `default` | `default` | 是 |
| `contentSplitSymbols` | `readAloudContentSplitSymbols` | `[]` | `[]` | `[]` | 是 |
| `androidMediaControlEnabled` | `readAloudAndroidMediaControl` | `false` | `false` | `false` | 是 |
| `systemMediaControlCompatibilityChange` | `systemMediaControlCompatibilityChange` | `true` | `true` | `true` | 是 |
| `streamReadAloudAudio` | `streamReadAloudAudio` | `false` | `false` | `false` | 是 |
| `ttsTimer` | `ttsTimer` | `0` | `0` | `0` | 是 |
| `finishCurrentChapterAfterTimer` | `finishCurrentChapterAfterTimer` | `false` | `false` | `false` | 是 |
| `timerMode` | `readAloudTimerMode` | `minute` | `minute` | `minute` | 是 |
| `timerChapters` | `readAloudTimerChapters` | `0` | `0` | `0` | 是 |
| `ttsFollowSys` | `ttsFollowSys` | `true` | `true` | `true` | 是 |
| `ttsSpeechRate` | `ttsSpeechRate` | `5` | `5` | `5` | 是 |
| `speechAnalysisMode` | `speechAnalysisMode` | `rule` | `rule` | `rule` | 是 |
| `speechAnalysisReasoningLevel` | `speechAnalysisReasoningLevel` | `off` | `off` | `off` | 是 |
| `useMultiSpeaker` | `useMultiSpeaker` | `true` | `true` | `true` | 是 |
| `multiRoleCast` | `multiRoleCast` | `false` | `false` | `false` | 是 |
| `bgmAssign` | `bgmAssign` | `false` | `false` | `false` | 是 |
| `defaultInterface` | `defaultReadAloudInterface` | `classic` | `classic` | `classic` | 是 |
| `contentSelectSpeakMode` | `contentReadAloudMod` | `0` | `0` | `0` | 是 |
| `audioPreDownloadNum` | `audioPreDownloadNum` | `10` | `10` | `10` | 是 |
| `ttsPreSynthesisConcurrency` | `ttsPreSynthesisConcurrency` | `3` | `3` | `3` | 是 |

### BookshelfSettings（书籍）

上游：`BookshelfSettings.kt`；读取：`BookshelfSettingsRepository.kt`；写回：`BookshelfSettingsRepository.kt`

| 字段 | 键 | 上游构造默认 | 上游读取回退 | 我们的值 | 一致 |
|---|---|---|---|---|---|
| `bookGroupStyle` | `bookGroupStyle` | `0` | `0` | `0` | 是 |
| `hideEmptyGroups` | `hideEmptyGroups` | `true` | `true` | `true` | 是 |
| `bookshelfSort` | `bookshelfSort` | `0` | `0` | `0` | 是 |
| `bookshelfSortOrder` | `bookshelfSortOrder` | `1` | `1` | `1` | 是 |
| `showUnread` | `showUnread` | `true` | `true` | `true` | 是 |
| `showUnreadNew` | `showUnreadNew` | `true` | `true` | `true` | 是 |
| `showTip` | `showTip` | `false` | `false` | `false` | 是 |
| `showBookCount` | `showBookCount` | `true` | `true` | `true` | 是 |
| `showLastUpdateTime` | `showLastUpdateTime` | `false` | `false` | `false` | 是 |
| `showBookIntro` | `showBookIntro` | `false` | `false` | `false` | 是 |
| `bookshelfShowIntro` | `bookshelfShowIntro` | `true` | `true` | `true` | 是 |
| `bookshelfShowTag` | `bookshelfShowTag` | `true` | `true` | `true` | 是 |
| `bookshelfShowCustomTags` | `bookshelfShowCustomTags` | `true` | `true` | `true` | 是 |
| `bookshelfShowSourceTags` | `bookshelfShowSourceTags` | `true` | `true` | `true` | 是 |
| `bookshelfShowWordCount` | `bookshelfShowWordCount` | `true` | `true` | `true` | 是 |
| `bookshelfShowLatestChapter` | `bookshelfShowLatestChapter` | `true` | `true` | `true` | 是 |
| `bookshelfIntroMaxLines` | `bookshelfIntroMaxLines` | `0` | `0` | `0` | 是 |
| `showWaitUpCount` | `showWaitUpCount` | `false` | `false` | `false` | 是 |
| `showBookshelfFastScroller` | `showBookshelfFastScroller` | `false` | `false` | `false` | 是 |
| `shouldShowExpandButton` | `shouldShowExpandButton` | `false` | `false` | `false` | 是 |
| `bookshelfRefreshingLimit` | `bookshelfRefreshingLimit` | `0` | `0` | `0` | 是 |
| `bookshelfLayoutModePortrait` | `bookshelfLayoutPortrait` | `1` | `1` | `1` | 是 |
| `bookshelfLayoutGridPortrait` | `bookshelfLayoutGridPortrait` | `3` | `3` | `3` | 是 |
| `bookshelfLayoutModeLandscape` | `bookshelf_layout_landscape` | `1` | `1` | `1` | 是 |
| `bookshelfLayoutGridLandscape` | `bookshelfLayoutGridLandscape` | `7` | `7` | `7` | 是 |
| `bookshelfLayoutListPortrait` | `bookshelfLayoutListPortrait` | `1` | `1` | `1` | 是 |
| `bookshelfLayoutListLandscape` | `bookshelfLayoutListLandscape` | `1` | `1` | `1` | 是 |
| `bookshelfFolderLayoutModePortrait` | `bookshelfFolderLayoutModePortrait` | `1` | `1` | `1` | 是 |
| `bookshelfFolderLayoutGridPortrait` | `bookshelfFolderLayoutGridPortrait` | `3` | `3` | `3` | 是 |
| `bookshelfFolderLayoutModeLandscape` | `bookshelfFolderLayoutModeLandscape` | `1` | `1` | `1` | 是 |
| `bookshelfFolderLayoutGridLandscape` | `bookshelfFolderLayoutGridLandscape` | `7` | `7` | `7` | 是 |
| `bookshelfFolderLayoutListPortrait` | `bookshelfFolderLayoutListPortrait` | `1` | `1` | `1` | 是 |
| `bookshelfFolderLayoutListLandscape` | `bookshelfFolderLayoutListLandscape` | `1` | `1` | `1` | 是 |
| `bookshelfGridLayout` | `bookshelfGridLayout` | `0` | `0` | `0` | 是 |
| `bookshelfLayoutCompact` | `bookshelfLayoutCompact` | `false` | `false` | `false` | 是 |
| `bookshelfListCoverCenter` | `bookshelfListCoverCenter` | `true` | `true` | `true` | 是 |
| `bookshelfListIntroBelowContent` | `bookshelfListIntroBelowContent` | `false` | `false` | `false` | 是 |
| `bookshelfShowDivider` | `bookshelfShowDivider` | `true` | `true` | `true` | 是 |
| `bookshelfTitleSmallFont` | `bookshelfTitleSmallFont` | `false` | `false` | `false` | 是 |
| `bookshelfTitleCenter` | `bookshelfTitleCenter` | `true` | `true` | `true` | 是 |
| `bookshelfTitleMaxLines` | `bookshelfTitleMaxLines` | `2` | `2` | `2` | 是 |
| `bookshelfCoverShadow` | `bookshelfCoverShadow` | `false` | `false` | `false` | 是 |
| `bookshelfCardColor` | `bookshelfCardColor` | `0` | `0` | `0` | 是 |
| `bookshelfCardColorDark` | `bookshelfCardColorDark` | `0` | `0` | `0` | 是 |
| `bookshelfGroupListStyle` | `bookshelfGroupListStyle` | `0` | `0` | `0` | 是 |
| `bookshelfGroupCoverCount` | `bookshelfGroupCoverCount` | `4` | `4` | `4` | 是 |
| `bookshelfListCoverWidth` | `bookshelfListCoverWidth` | `84` | `84` | `84` | 是 |
| `bookshelfGridCoverWidth` | `bookshelfGridCoverWidth` | `120` | `120` | `120` | 是 |
| `bookshelfGridFixedColumns` | `bookshelfGridFixedColumns` | `true` | `true` | `true` | 是 |
| `bookshelfGridFixedCoverWidth` | `bookshelfGridFixedCoverWidth` | `true` | `true` | `true` | 是 |
| `bookshelfSearchActionDirectToSearch` | `bookshelfSearchActionDirectToSearch` | `true` | `true` | `true` | 是 |
| `autoRefreshBook` | `auto_refresh` | `false` | `false` | `false` | 是 |
| `saveTabPosition` | `bookshelfSelectedGroupId` | `-1` | `-1` | `-1` | 是 |

### BookExportSettings（书籍）

上游：`BookExportSettings.kt`；读取：`BookExportSettingsRepository.kt`；写回：`BookExportSettingsRepository.kt`

| 字段 | 键 | 上游构造默认 | 上游读取回退 | 我们的值 | 一致 |
|---|---|---|---|---|---|
| `bookExportFileName` | `bookExportFileName` | `null` | `null` | `null` | 是 |
| `episodeExportFileName` | `episodeExportFileName` | `` | `` | `` | 是 |
| `exportCharset` | `exportCharset` | `UTF-8` | `UTF-8` | `UTF-8` | 是 |
| `exportUseReplace` | `exportUseReplace` | `true` | `true` | `true` | 是 |
| `exportToWebDav` | `webDavCacheBackup` | `false` | `false` | `false` | 是 |
| `exportNoChapterName` | `exportNoChapterName` | `false` | `false` | `false` | 是 |
| `enableCustomExport` | `enableCustomExport` | `false` | `false` | `false` | 是 |
| `exportType` | `exportType` | `0` | `0` | `0` | 是 |
| `exportPictureFile` | `exportPictureFile` | `false` | `false` | `false` | 是 |
| `parallelExportBook` | `parallelExportBook` | `false` | `false` | `false` | 是 |
| `mangaExportFormat` | `mangaExportFormat` | `cbz` | `cbz` | `cbz` | 是 |

### ImportBookSettings（书籍）

上游：`ImportBookSettings.kt`；读取：`ImportBookSettingsRepository.kt`；写回：`ImportBookSettingsRepository.kt`

| 字段 | 键 | 上游构造默认 | 上游读取回退 | 我们的值 | 一致 |
|---|---|---|---|---|---|
| `importBookPath` | `importBookPath` | `null` | `null` | `null` | 是 |
| `bookImportFileName` | `bookImportFileName` | `null` | `null` | `null` | 是 |
| `localBookImportSort` | `localBookImportSort` | `0` | `0` | `0` | 是 |
| `remoteServerId` | `remoteServerId` | `0` | `0` | `0` | 是 |

### ChangeSourceSettings（书籍）

上游：`ChangeSourceSettings.kt`；读取：`ChangeSourceSettingsRepository.kt`；写回：`ChangeSourceSettingsRepository.kt`

| 字段 | 键 | 上游构造默认 | 上游读取回退 | 我们的值 | 一致 |
|---|---|---|---|---|---|
| `searchScope` | `changeSourceSearchScope` | `` | `` | `` | 是 |
| `checkAuthor` | `changeSourceCheckAuthor` | `false` | `false` | `false` | 是 |
| `loadInfo` | `changeSourceLoadInfo` | `false` | `false` | `false` | 是 |
| `loadToc` | `changeSourceLoadToc` | `false` | `false` | `false` | 是 |
| `loadWordCount` | `changeSourceLoadWordCount` | `false` | `false` | `false` | 是 |
| `migrateChapters` | `migrateChapters` | `true` | `true` | `true` | 是 |
| `migrateReadingProgress` | `migrateReadingProgress` | `true` | `true` | `true` | 是 |
| `migrateGroup` | `migrateGroup` | `true` | `true` | `true` | 是 |
| `migrateCover` | `migrateCover` | `true` | `true` | `true` | 是 |
| `migrateCategory` | `migrateCategory` | `true` | `true` | `true` | 是 |
| `migrateRemark` | `migrateRemark` | `true` | `true` | `true` | 是 |
| `migrateAuthor` | `migrateAuthor` | `true` | `true` | `true` | 是 |
| `migrateReadConfig` | `migrateReadConfig` | `true` | `true` | `true` | 是 |
| `deleteDownloadedChapters` | `deleteDownloadedChapters` | `false` | `false` | `false` | 是 |

### MangaSettings（书籍）

上游：`MangaSettings.kt`；读取：`MangaSettingsRepository.kt`；写回：`MangaSettingsRepository.kt`

| 字段 | 键 | 上游构造默认 | 上游读取回退 | 我们的值 | 一致 |
|---|---|---|---|---|---|
| `showMangaUi` | `showMangaUi` | `true` | `true` | `true` | 是 |
| `disableMangaScale` | `disableMangaScale` | `true` | `true` | `true` | 是 |
| `disableMangaScrollAnimation` | `disableMangaScrollAnimation` | `false` | `false` | `false` | 是 |
| `disableMangaCrossFade` | `disableMangaCrossFade` | `false` | `false` | `false` | 是 |
| `scrollMode` | `mangaScrollMode` | `4` | `4` | `4` | 是 |
| `preDownloadNum` | `mangaPreDownloadNum` | `10` | `10` | `10` | 是 |
| `chapterPrefetchCount` | `mangaChapterPrefetchCount` | `0` | `0` | `0` | 是 |
| `autoOfflineCache` | `mangaAutoOfflineCache` | `false` | `false` | `false` | 是 |
| `autoPageSpeed` | `mangaAutoPageSpeed` | `3` | `3` | `3` | 是 |
| `footerConfig` | `mangaFooterConfig` | `` | `` | `` | 是 |
| `disableClickScroll` | `disableClickScroll` | `false` | `false` | `false` | 是 |
| `longClick` | `mangaLongClick` | `true` | `true` | `true` | 是 |
| `background` | `mangaBackground` | `-16777216` | `-16777216` | `-16777216` | 是 |
| `autoBackground` | `mangaAutoBackground` | `false` | `false` | `false` | 是 |
| `pageScaleType` | `mangaPageScaleType` | `0` | `0` | `0` | 是 |
| `zoomStartPosition` | `mangaZoomStartPosition` | `0` | `0` | `0` | 是 |
| `widePageMode` | `mangaWidePageMode` | `0` | `0` | `0` | 是 |
| `doublePageMode` | `mangaDoublePageMode` | `0` | `0` | `0` | 是 |
| `doublePageCoverSingle` | `mangaDoublePageCoverSingle` | `true` | `true` | `true` | 是 |
| `doublePageInvert` | `mangaDoublePageInvert` | `false` | `false` | `false` | 是 |
| `doublePageShift` | `mangaDoublePageShift` | `false` | `false` | `false` | 是 |
| `colorFilter` | `mangaColorFilter` | `` | `` | `` | 是 |
| `hideTitle` | `hideMangaTitle` | `false` | `false` | `false` | 是 |
| `enableEInk` | `enableMangaEInk` | `false` | `false` | `false` | 是 |
| `eInkThreshold` | `mangaEInkThreshold` | `150` | `150` | `150` | 是 |
| `enableGray` | `enableMangaGray` | `false` | `false` | `false` | 是 |
| `webtoonSidePaddingDp` | `webtoonSidePaddingDp` | `0` | `0` | `0` | 是 |
| `volumeKeyPage` | `mangaVolumeKeyPage` | `false` | `false` | `false` | 是 |
| `reverseVolumeKeyPage` | `reverseVolumeKeyPage` | `false` | `false` | `false` | 是 |
| `menuTopBarLiquidGlass` | `mangaMenuTopBarLiquidGlass` | `false` | `false` | `false` | 是 |
| `menuBottomBarLiquidGlass` | `mangaMenuBottomBarLiquidGlass` | `false` | `false` | `false` | 是 |
| `menuBottomBarFloating` | `mangaMenuBottomBarFloating` | `true` | `true` | `true` | 是 |
| `menuBottomBarBlur` | `mangaMenuBottomBarBlur` | `false` | `false` | `false` | 是 |
| `menuTopBarCompact` | `mangaMenuTopBarCompact` | `false` | `false` | `false` | 是 |
| `menuColorSource` | `mangaMenuColorSource` | `0` | `0` | `0` | 是 |
| `menuSeedColor` | `mangaMenuSeedColor` | `-10006364` | `-10006364` | `-10006364` | 是 |
| `menuPaletteStyle` | `mangaMenuPaletteStyle` | `tonalSpot` | `tonalSpot` | `tonalSpot` | 是 |
| `clickActionTL` | `mangaClickActionTopLeft` | `-1` | `-1` | `-1` | 是 |
| `clickActionTC` | `mangaClickActionTopCenter` | `-1` | `-1` | `-1` | 是 |
| `clickActionTR` | `mangaClickActionTopRight` | `1` | `1` | `1` | 是 |
| `clickActionML` | `mangaClickActionMiddleLeft` | `2` | `2` | `2` | 是 |
| `clickActionMC` | `mangaClickActionMiddleCenter` | `0` | `0` | `0` | 是 |
| `clickActionMR` | `mangaClickActionMiddleRight` | `1` | `1` | `1` | 是 |
| `clickActionBL` | `mangaClickActionBottomLeft` | `2` | `2` | `2` | 是 |
| `clickActionBC` | `mangaClickActionBottomCenter` | `1` | `1` | `1` | 是 |
| `clickActionBR` | `mangaClickActionBottomRight` | `1` | `1` | `1` | 是 |

### HomepageSettings（书籍）

上游：`HomepageSettings.kt`；读取：`HomepageSettingsRepository.kt`；写回：`上游无 toPrefMap（用专用 setter 逐键写）`

| 字段 | 键 | 上游构造默认 | 上游读取回退 | 我们的值 | 一致 |
|---|---|---|---|---|---|
| `hiddenSourceUrlsJson` | `homepageSourceHidden` | `` | `` | `` | 是 |

### OtherSettings（其他）

上游：`OtherSettings.kt`；读取：`FeatureSettingsRepositories.kt`；写回：`FeatureSettingsRepositories.kt`

| 字段 | 键 | 上游构造默认 | 上游读取回退 | 我们的值 | 一致 |
|---|---|---|---|---|---|
| `updateToVariant` | `updateToVariant` | `official_version` | `official_version` | `official_version` | 是 |
| `updateEndpoint` | `updateEndpoint` | `auto` | `auto` | `auto` | 是 |
| `autoCheckUpdateOnStart` | `autoCheckUpdateOnStart` | `true` | `true` | `true` | 是 |
| `webServiceAutoStart` | `webServiceAutoStart` | `false` | `false` | `false` | 是 |
| `autoRefresh` | `auto_refresh` | `false` | `false` | `false` | 是 |
| `defaultToRead` | `defaultToRead` | `false` | `false` | `false` | 是 |
| `notificationsPost` | `notificationsPost` | `true` | `true` | `true` | 是 |
| `ignoreBatteryPermission` | `ignoreBatteryPermission` | `true` | `true` | `true` | 是 |
| `firebaseEnable` | `firebaseEnable` | `true` | `true` | `true` | 是 |
| `defaultBookTreeUri` | `defaultBookTreeUri` | `null` | `null` | `null` | 是 |
| `antiAlias` | `antiAlias` | `false` | `false` | `false` | 是 |
| `replaceEnableDefault` | `replaceEnableDefault` | `true` | `true` | `true` | 是 |
| `autoClearExpired` | `autoClearExpired` | `true` | `true` | `true` | 是 |
| `showAddToShelfAlert` | `showAddToShelfAlert` | `true` | `true` | `true` | 是 |
| `showMangaUi` | `showMangaUi` | `true` | `true` | `true` | 是 |
| `webServiceWakeLock` | `webServiceWakeLock` | `false` | `false` | `false` | 是 |
| `sourceEditMaxLine` | `sourceEditMaxLine` | `2147483647` | `2147483647` | `2147483647` | 是 |
| `webPort` | `webPort` | `1122` | `1122` | `1122` | 是 |
| `processText` | `process_text` | `true` | `true` | `true` | 是 |
| `recordLog` | `recordLog` | `false` | `false` | `false` | 是 |
| `recordHeapDump` | `recordHeapDump` | `false` | `false` | `false` | 是 |
| `audioPlayUseWakeLock` | `audioPlayWakeLock` | `false` | `false` | `false` | 是 |
| `importKeepName` | `importKeepName` | `false` | `false` | `false` | 是 |
| `importKeepGroup` | `importKeepGroup` | `false` | `false` | `false` | 是 |
| `importKeepEnable` | `importKeepEnable` | `false` | `false` | `false` | 是 |
| `fontSort` | `fontSort` | `0` | `0` | `0` | 是 |
| `blockSourceBrowser` | `blockSourceBrowser` | `false` | `false` | `false` | 是 |

### BackupSettings（其他）

上游：`BackupSettings.kt`；读取：`FeatureSettingsRepositories.kt`；写回：`FeatureSettingsRepositories.kt`

| 字段 | 键 | 上游构造默认 | 上游读取回退 | 我们的值 | 一致 |
|---|---|---|---|---|---|
| `webDavUrl` | `web_dav_url` | `` | `` | `` | 是 |
| `webDavAccount` | `web_dav_account` | `` | `` | `` | 是 |
| `webDavPassword` | `web_dav_password` | `` | `` | `` | 是 |
| `webDavDir` | `webDavDir` | `legado` | `legado` | `legado` | 是 |
| `webDavDeviceName` | `webDavDeviceName` | `` | `` | `` | 是 |
| `syncBookProgress` | `syncBookProgress` | `true` | `true` | `true` | 是 |
| `syncBookProgressPlus` | `syncBookProgressPlus` | `false` | `false` | `false` | 是 |
| `autoCheckNewBackup` | `autoCheckNewBackup` | `true` | `true` | `true` | 是 |
| `onlyLatestBackup` | `onlyLatestBackup` | `true` | `true` | `true` | 是 |
| `backupSyncMode` | `backupSyncMode` | `both` | `both` | `both` | 是 |
| `backupPath` | `backupUri` | `null` | `null` | `null` | 是 |

### DownloadCacheSettings（其他）

上游：`DownloadCacheSettings.kt`；读取：`FeatureSettingsRepositories.kt`；写回：`FeatureSettingsRepositories.kt`

| 字段 | 键 | 上游构造默认 | 上游读取回退 | 我们的值 | 一致 |
|---|---|---|---|---|---|
| `bitmapCacheSize` | `bitmapCacheSize` | `50` | `50` | `50` | 是 |
| `imageRetainNum` | `imageRetainNum` | `0` | `0` | `0` | 是 |
| `preDownloadNum` | `preDownloadNum` | `10` | `10` | `10` | 是 |
| `preDownloadNumPrev` | `preDownloadNumPrev` | `0` | `0` | `0` | 是 |
| `threadCount` | `threadCount` | `16` | `16` | `16` | 是 |
| `cacheBookThreadCount` | `cacheBookThreadCount` | `16` | `16` | `16` | 是 |
| `userAgent` | `userAgent` | `` | `Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/128.0.6613.40 Safari/537.36` | `Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/128.0.6613.40 Safari/537.36` | 是（构造≠读取，见注） |
| `cronetEnabled` | `Cronet` | `false` | `false` | `false` | 是 |

### LabSettings（其他）

上游：`LabSettings.kt`；读取：`FeatureSettingsRepositories.kt`；写回：`FeatureSettingsRepositories.kt`

| 字段 | 键 | 上游构造默认 | 上游读取回退 | 我们的值 | 一致 |
|---|---|---|---|---|---|
| `enabled` | `labEnabled` | `false` | `false` | `false` | 是 |
| `eInkDisplay` | `labEInkDisplay` | `false` | `false` | `false` | 是 |
| `eyeProtection` | `labEyeProtection` | `false` | `false` | `false` | 是 |

### TranslationSettings（其他）

上游：`TranslationSettings.kt`；读取：`FeatureSettingsRepositories.kt`；写回：`FeatureSettingsRepositories.kt`

| 字段 | 键 | 上游构造默认 | 上游读取回退 | 我们的值 | 一致 |
|---|---|---|---|---|---|
| `provider` | `llmProvider` | `google` | `google` | `google` | 是 |
| `targetLanguage` | `llmTargetLanguage` | `zh` | `zh` | `zh` | 是 |
| `maxCharsPerChunk` | `llmMaxCharsPerChunk` | `10000` | `10000` | `10000` | 是 |
| `concurrentChunks` | `llmConcurrentChunks` | `1` | `1` | `1` | 是 |
| `retryCount` | `llmRetryCount` | `2` | `2` | `2` | 是 |

### 与上游不同的默认值（全部有据可查）

| 字段 | 上游构造 | 上游读取回退 | 说明 |
|---|---|---|---|
| `DownloadCacheSettings.userAgent` | `` | `Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/128.0.6613.40 Safari/537.36` | 构造默认空串，但读取时若为空则回退到 BuildConfig.Cronet_Main_Version 拼出的 UA；我们照抄该回退（常量 DEFAULT_USER_AGENT） |

## 4. ReadBookConfig（阅读排版配置，手写）

上游 help/config/ReadBookConfig.kt（1,066 行）的 data class Config 有 **109 个构造参数**；
我们的 help/config/ReadBookConfig.ets 是同构类，另有 3 个鸿蒙侧字段（theme / chineseConverterType /
adaptSpecialStyle，后两个上游在 ReadSettings 里）。

check-readbookconfig.mjs 逐项比对，最近一次结果：

- 上游 109 个构造参数：全部存在，默认值逐项一致；
- copyOf()（上游 copy()）与 normalize()（JSON 载入）覆盖全部 112 个字段；
- 旧名别名保留在访问器上：fontSize→textSize、lineHeight→lineSpacingExtra/10、
  pagePadding→四边 padding、showChapterTitle→titleMode（2 = 隐藏）。

## 5. 读写语义（与上游逐条对齐）

| 上游 | 鸿蒙端 | 行为 |
|---|---|---|
| AppConfigStore.init(context) | AppConfigStore.init(store: ConfigPrefStore) | 启动首行调用；未 init 读写抛错 |
| 快照 + pending overlay | 同构（PendingOverlayCore） | 写后立即读得到；落盘确认前不摘 overlay，读值不回退 |
| putXxx / putAll（异步写） | putString/putInt/... / putAll | 立即对读侧生效，串行落盘 |
| atomicUpdate(read, toPrefMap, transform) | update(read, toPrefMap, transform) | 只把与旧值不同的键入队（差量） |
| SettingsWriter 串行队列 | SettingsWriter.launchWrite | 提交顺序串行；失败由提交方回滚 overlay |
| 落盘失败 | onPersistFailed | 移除 pending，读回退到已落盘状态 |
| preferencesFlow | AppConfigStore.subscribe(cb) | 变化通知（UI 自行转 @State） |

check-store.mjs 用内存 store 实跑这些不变式（默认值 / 写后立即读 / 差量落盘 / 值不变不写 /
remove 回退 / 失败回滚 / 订阅），最近一次全绿。

## 6. 边界（本轮未移植，原因逐项）

| 上游文件 | 行数 | 状态 | 原因 |
|---|---|---|---|
| `help/config/ThemePackageManager.kt` | 1254 | 未移植 | 主题包 zip 安装/导出，依赖 Android 文件、zip、assets、资源 id；属主题子系统，需要独立的包格式与资源解析设计 |
| `help/config/ThemeImportExport.kt` | 393 | 未移植 | 主题 JSON 导入导出，依赖主题包与 AssetManager |
| `help/config/ThemeConfigStore.kt` | 308 | 未移植 | 主题状态事务（ThemeStateTransaction/applyAndAwait），属 UI 主题状态机 |
| `help/config/BubblePackageManager.kt` | 513 | 未移植 | 段评气泡包（SVG/zip 资源）安装与解析，依赖 Android 资源与文件 |
| `help/config/PackageResource.kt` | 173 | 未移植 | 主题/气泡包资源寻址（assets、res id） |
| `help/config/AtomicTextFileStore.kt` | 150 | 未移植 | 原子文本文件落盘（tmp+rename），鸿蒙端文件 API 不同，接入主题包时一起做 |
| `help/config/BubblePackageArchive.kt` | 130 | 未移植 | 气泡包 zip 归档读写 |
| `help/config/PackageSvgResourceResolver.kt` | 101 | 未移植 | SVG 资源引用解析（Android 资源体系） |
| `help/config/BubbleDirectoryTransaction.kt` | 92 | 未移植 | 气泡包目录事务（覆盖安装回滚） |
| `help/config/CustomTipPlaceholder.kt` | 70 | 未移植 | 页眉页脚自定义占位符（时间/电量/进度格式化），依赖 Android 电量 API |
| `help/config/BubbleSvgPolicy.kt` | 62 | 未移植 | 气泡 SVG 安全策略（危险标签过滤），随气泡包一起接 |
| `help/config/SourceConfig.kt` | 44 | 未移植 | 书源校验配置（与书源编辑 UI 耦合） |
| `help/config/TagColorGenerator.kt` | 33 | 未移植 | 标签配色生成（UI 侧配色工具） |
| `help/config/LocalConfig.kt` | 179 | 未移植 | 本地书/漫画的目录与字体配置（文件系统 + 扫描），归本地书子系统 |
| `help/config/ReadStyleResolver.kt` | 199 | 未移植 | 把 ReadBookConfig + ReadSettings 解析成渲染用样式（依赖阅读器渲染层） |
| `help/config/AppConfig.kt` | 125 | 未移植 | 上游已 @Deprecated 的同步只读门面；鸿蒙端新代码直接注 ConfigGateway，不再引入这层 |
| `help/config/BubbleSettings.kt` | 40 | 未移植 | 气泡包设置（键 + 目录），随气泡包一起接 |

已移植但换了实现形态的：

- help/config/PreferencesDsCompat.kt → ConfigPrefs.ets：值->类型转换规则逐条照抄；上游"回退到旧 SharedPreferences"的分支不适用（鸿蒙端没有旧 SP 文件）。
- data/repository/*SettingsRepository.kt 里的 Preferences.toXxxSettings() / toPrefMap() → 生成到实体类的 read() / toPrefMap()，不再单独建 Repository 类（读写函数是纯函数，实体自带即可）。
- domain/gateway/*SettingsGateway.kt → ConfigGateway<T> 泛型门面 + SettingsGateways 单例（见第 7 节）。

## 7. 给调用方（W2 设置 UI / W4 数据层）的接口

```ts
import { AppConfigStore } from '../help/config/AppConfigStore';
import { SettingsGateways } from '../help/config/settings/SettingsGateways';

// 读
const read = SettingsGateways.read.currentSettings;

// 写：对应上游 update { current -> current.copy(...) }
SettingsGateways.read.update((current) => {
  const next = current.clone();   // 上游 copy()；transform 不要原地改入参
  next.menuAlpha = 90;
  return next;                    // 只落盘 menuAlpha 一个键
});
```

接线前置：EntryAbility.onCreate 里 await AppConfigStore.init(new AppConfigStoreDaoImpl(this.context))；
ConfigPrefStore（loadAll / persist）由数据层实现，AppConfigStoreDaoImpl 已实现该端口。

存储编码（W4 实现）：值带类型前缀 s: / n: / b:1|b:0 / a: + JSON 数组；本层只认 ConfigValue，前缀对上层不可见。

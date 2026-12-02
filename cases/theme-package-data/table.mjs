/**
 * 旧版（R8 混淆字段名）主题 JSON 的字段映射 —— 逐项转写自上游
 * ThemeImportExport.kt:296-366 parseObfuscatedThemeV1（键 = 混淆名，值 = ThemeExportData 字段名 + 类型）。
 *
 * 这份表是**独立于实现**的证据来源：run.mjs 用它生成期望值，再与产品实现
 * entry/src/main/ets/help/config/ThemeImportExport.ets 的输出逐字段比对。
 * 类型只影响夹具取值形态（str/nstr/bool/int/num），不改语义。
 */
export const LEGACY_MAP = [["a","appTheme","str"],["b","themeMode","str"],["c","isPureBlack","bool"],["d","composeEngine","str"],["e","paletteStyle","str"],["f","materialVersion","str"],["g","customMode","nstr"],["h","customContrast","str"],["i","launcherIcon","str"],["j","isPredictiveBackEnabled","bool"],["k","fontScale","int"],["l","enableDeepPersonalization","bool"],["m","cPrimary","int"],["n","cNPrimary","int"],["o","themeColor","int"],["p","secondaryThemeColor","int"],["q","primaryTextColor","int"],["r","secondaryTextColor","int"],["s","themeBackgroundColor","int"],["t","labelContainerColor","int"],["u","bookInfoInputColor","int"],["v","containerOpacity","int"],["w","enableItemDivider","bool"],["x","itemDividerWidth","num"],["y","itemDividerLength","num"],["z","itemDividerColor","int"],["A","enableBlur","bool"],["B","enableProgressiveBlur","bool"],["C","topBarBlurRadius","int"],["D","bottomBarBlurRadius","int"],["E","topBarBlurAlpha","int"],["F","bottomBarBlurAlpha","int"],["G","bottomBarLensRadius","num"],["H","topBarOpacity","int"],["I","bottomBarOpacity","int"],["J","enableCustomTagColors","bool"],["K","customTagColorsJson","nstr"],["L","showHome","bool"],["M","showDiscovery","bool"],["N","showRss","bool"],["O","showStatusBar","bool"],["P","swipeAnimation","bool"],["Q","showBottomView","bool"],["R","useFloatingBottomBar","bool"],["S","useFloatingBottomBarLiquidGlass","bool"],["T","tabletInterface","str"],["U","labelVisibilityMode","str"],["V","defaultHomePage","str"],["W","navIconHome","str"],["X","navIconBookshelf","str"],["Y","navIconExplore","str"],["Z","navIconRss","str"],["a0","navIconMy","str"],["b0","useMiuixMonet","bool"],["c0","useFlexibleTopAppBar","bool"],["d0","bgImageLight","nstr"],["e0","bgImageDark","nstr"],["f0","bgImageBlurring","int"],["g0","bgImageNBlurring","int"],["h0","appFontPath","nstr"],["i0","coverLoadOnlyWifi","bool"],["j0","coverUseDefault","bool"],["k0","coverShowShadow","bool"],["l0","coverShowStroke","bool"],["m0","coverDefaultColor","bool"],["n0","coverDefaultImage","str"],["o0","coverTextColor","int"],["p0","coverShadowColor","int"],["q0","coverShowName","bool"],["r0","coverShowAuthor","bool"],["s0","coverDefaultImageDark","str"],["t0","coverTextColorN","int"],["u0","coverShadowColorN","int"],["v0","coverShowNameN","bool"],["w0","coverShowAuthorN","bool"],["x0","coverInfoOrientation","str"]];

/** 新格式夹具：上游 parseThemeData 的第一条分支（有 appTheme + themeMode 即直读） */
export const NEW_FORMAT_SAMPLE = {
  appTheme: '3',
  themeMode: '2',
  isPureBlack: true,
  fontScale: 12,
  themeColor: 16711680,
  coverTextColor: -12345,
  mainNavigationOrder: 'bookshelf,home,explore,rss,my',
  bookInfoBackgroundBlur: 'off'
};

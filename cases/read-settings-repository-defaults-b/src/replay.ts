import { ReadSettings, type Prefs } from "./store.ts";

type Scenario = { scenario: string; pages: { text: string }[] };
const scenarios: Scenario[] = [];

function row(name: string, line: string): void {
  const existing: Scenario | undefined = scenarios.find((item: Scenario) => item.scenario === name);
  if (existing !== undefined) {
    existing.pages.push({ text: line });
    return;
  }
  scenarios.push({ scenario: name, pages: [{ text: line }] });
}

/** Kotlin Float.toString：整数值带 .0（readMenuLensRadius 在 golden 里是 24.0） */
function fmtFloat(value: number): string {
  return value % 1 === 0 ? value.toFixed(1) : String(value);
}

function prefsOf(entries: [string, string | number | boolean][]): Prefs {
  const values = new Map<string, string | number | boolean | string[]>();
  for (const [k, v] of entries) values.set(k, v);
  return { values };
}

const defaults = ReadSettings.fromPreferences(prefsOf([]));
const map = defaults.toGatewayPrefMap();
for (const [k, v] of map) {
  if (v === null) continue;
  const text = typeof v === "number" && k === "readMenuLensRadius" ? fmtFloat(v) : String(v);
  row("01 toGatewayPrefMap 全量键映射", k + "=" + text);
}

const stored: [string, string | number | boolean][] = [];
for (const [k, v] of map) {
  if (v !== null) stored.push([k, v]);
}
const back = ReadSettings.fromPreferences(prefsOf(stored));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "screenOrientation=" + String(back.screenOrientation));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "keepLight=" + String(back.keepLight));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "hideStatusBar=" + String(back.hideStatusBar));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "hideNavigationBar=" + String(back.hideNavigationBar));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "paddingDisplayCutouts=" + String(back.paddingDisplayCutouts));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "titleBarMode=" + String(back.titleBarMode));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "menuAlpha=" + String(back.menuAlpha));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readBodyToLh=" + String(back.readBodyToLh));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "defaultSourceChangeAll=" + String(back.defaultSourceChangeAll));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "textFullJustify=" + String(back.textFullJustify));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "textBottomJustify=" + String(back.textBottomJustify));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "adaptSpecialStyle=" + String(back.adaptSpecialStyle));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "useZhLayout=" + String(back.useZhLayout));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "showBrightnessView=" + String(back.showBrightnessView));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "brightnessVwPos=" + String(back.brightnessVwPos));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readBrightness=" + String(back.readBrightness));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "brightnessAuto=" + String(back.brightnessAuto));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "useUnderline=" + String(back.useUnderline));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readSliderMode=" + String(back.readSliderMode));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "doubleHorizontalPage=" + String(back.doubleHorizontalPage));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "progressBarBehavior=" + String(back.progressBarBehavior));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "mouseWheelPage=" + String(back.mouseWheelPage));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "volumeKeyPage=" + String(back.volumeKeyPage));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "volumeKeyPageOnPlay=" + String(back.volumeKeyPageOnPlay));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "keyPageOnLongPress=" + String(back.keyPageOnLongPress));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "swipeToAddBookmark=" + String(back.swipeToAddBookmark));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "bookmarkBadgeImage=" + String(back.bookmarkBadgeImage));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "bookmarkBadgeSize=" + String(back.bookmarkBadgeSize));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "pageTouchSlop=" + String(back.pageTouchSlop));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "sliderVibrator=" + String(back.sliderVibrator));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "useNewTocSheet=" + String(back.useNewTocSheet));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "maxLengthWithNoToc=" + String(back.maxLengthWithNoToc));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "themeGridColumns=" + String(back.themeGridColumns));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "selectVibrator=" + String(back.selectVibrator));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "autoChangeSource=" + String(back.autoChangeSource));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "autoSuggestDayNight=" + String(back.autoSuggestDayNight));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readingAnchorEnabled=" + String(back.readingAnchorEnabled));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readAloudDetachReminderEnabled=" + String(back.readAloudDetachReminderEnabled));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "selectText=" + String(back.selectText));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "noAnimScrollPage=" + String(back.noAnimScrollPage));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "clickImgWay=" + String(back.clickImgWay));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "optimizeRender=" + String(back.optimizeRender));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "disableReturnKey=" + String(back.disableReturnKey));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "expandTextMenu=" + String(back.expandTextMenu));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "showSelectMenuIcon=" + String(back.showSelectMenuIcon));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "textSelectMenuConfig=" + String(back.textSelectMenuConfig));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "lastMarkingStyle=" + String(back.lastMarkingStyle));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "showReadTitleAddition=" + String(back.showReadTitleAddition));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "autoReadSpeed=" + String(back.autoReadSpeed));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "systemTypefaces=" + String(back.systemTypefaces));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "paragraphBubblePackage=" + String(back.paragraphBubblePackage));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "forceSoftwareParagraphBubble=" + String(back.forceSoftwareParagraphBubble));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "preDownloadNum=" + String(back.preDownloadNum));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "preDownloadNumPrev=" + String(back.preDownloadNumPrev));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "prevKeys=" + String(back.prevKeys));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "nextKeys=" + String(back.nextKeys));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "tocUiUseReplace=" + String(back.tocUiUseReplace));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "tocCountWords=" + String(back.tocCountWords));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readUrlInBrowser=" + String(back.readUrlInBrowser));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readStyleSelect=" + String(back.readStyleSelect));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "comicStyleSelect=" + String(back.comicStyleSelect));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "shareLayout=" + String(back.shareLayout));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readBarStyleFollowPage=" + String(back.readBarStyleFollowPage));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readBarStyle=" + String(back.readBarStyle));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "clickActionTL=" + String(back.clickActionTL));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "clickActionTC=" + String(back.clickActionTC));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "clickActionTR=" + String(back.clickActionTR));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "clickActionML=" + String(back.clickActionML));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "clickActionMC=" + String(back.clickActionMC));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "clickActionMR=" + String(back.clickActionMR));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "clickActionBL=" + String(back.clickActionBL));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "clickActionBC=" + String(back.clickActionBC));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "clickActionBR=" + String(back.clickActionBR));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "fontFolder=" + String(back.fontFolder));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuBgColor=" + String(back.readMenuBgColor));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuAccentColor=" + String(back.readMenuAccentColor));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuContainerColor=" + String(back.readMenuContainerColor));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuBgColorNight=" + String(back.readMenuBgColorNight));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuAccentColorNight=" + String(back.readMenuAccentColorNight));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuContainerColorNight=" + String(back.readMenuContainerColorNight));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuTextColor=" + String(back.readMenuTextColor));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuTextColorNight=" + String(back.readMenuTextColorNight));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuColorMode=" + String(back.readMenuColorMode));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuIconShowText=" + String(back.readMenuIconShowText));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuIconStyle=" + String(back.readMenuIconStyle));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "titleBarIconStyle=" + String(back.titleBarIconStyle));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuIconItemsPerRow=" + String(back.readMenuIconItemsPerRow));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuIconRowCount=" + String(back.readMenuIconRowCount));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuBottomCornerRadius=" + String(back.readMenuBottomCornerRadius));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuFloatingBottomBar=" + String(back.readMenuFloatingBottomBar));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuTopBarBlurMode=" + String(back.readMenuTopBarBlurMode));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuBottomBarBlurMode=" + String(back.readMenuBottomBarBlurMode));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuTopBarLiquidGlassButtons=" + String(back.readMenuTopBarLiquidGlassButtons));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuTopBarMergeButtons=" + String(back.readMenuTopBarMergeButtons));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuTopBarTitleCapsule=" + String(back.readMenuTopBarTitleCapsule));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuBottomBarLiquidGlassButtons=" + String(back.readMenuBottomBarLiquidGlassButtons));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuFloatingIconLiquidGlass=" + String(back.readMenuFloatingIconLiquidGlass));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuTopBarBlurStyle=" + String(back.readMenuTopBarBlurStyle));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuBottomBarBlurStyle=" + String(back.readMenuBottomBarBlurStyle));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuBlurRadius=" + String(back.readMenuBlurRadius));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuBlurAlpha=" + String(back.readMenuBlurAlpha));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuBlurColor=" + String(back.readMenuBlurColor));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuBlurColorNight=" + String(back.readMenuBlurColorNight));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuPaletteStyle=" + String(back.readMenuPaletteStyle));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuLensRadius=" + fmtFloat(back.readMenuLensRadius));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuBorderWidth=" + String(back.readMenuBorderWidth));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuBorderColor=" + String(back.readMenuBorderColor));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuBorderColorNight=" + String(back.readMenuBorderColorNight));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuCustomIcons=" + String(back.readMenuCustomIcons));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "titleBarCustomIcons=" + String(back.titleBarCustomIcons));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "titleBarIconPosition=" + String(back.titleBarIconPosition));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "showTitleBarIcons=" + String(back.showTitleBarIcons));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "chineseConverterType=" + String(back.chineseConverterType));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "showMenuIcon=" + String(back.showMenuIcon));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "titleBarCompact=" + String(back.titleBarCompact));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "moreActionsConfig=" + String(back.moreActionsConfig));
  row("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "paragraphCommentHeightPercent=" + String(back.paragraphCommentHeightPercent));

const BF = "03 showBrightnessView 遗留回退";
row(BF, "legacyOnly=" + ReadSettings.fromPreferences(prefsOf([["showBrightnessView", "2"]])).showBrightnessView);
row(BF, "newKeyWins=" + ReadSettings.fromPreferences(prefsOf([["readBrightnessMode", "1"], ["showBrightnessView", "2"]])).showBrightnessView);
row(BF, "empty=" + ReadSettings.fromPreferences(prefsOf([])).showBrightnessView);

const BV = "04 brightnessVwPos 遗留回退";
row(BV, "legacyString=" + ReadSettings.fromPreferences(prefsOf([["brightnessVwPos", "0"]])).brightnessVwPos);
row(BV, "legacyTrue=" + ReadSettings.fromPreferences(prefsOf([["brightnessVwPos", true]])).brightnessVwPos);
row(BV, "legacyFalse=" + ReadSettings.fromPreferences(prefsOf([["brightnessVwPos", false]])).brightnessVwPos);
row(BV, "empty=" + ReadSettings.fromPreferences(prefsOf([])).brightnessVwPos);
row(BV, "newKeyWins=" + ReadSettings.fromPreferences(prefsOf([["readBrightnessControlPosition", "0"], ["brightnessVwPos", "1"]])).brightnessVwPos);

const DP = "05 依赖默认";
row(DP, "comicFromRead=" + String(ReadSettings.fromPreferences(prefsOf([["readStyleSelect", 2]])).comicStyleSelect));
row(DP, "blurStyleDefault=" + String(ReadSettings.fromPreferences(prefsOf([])).readMenuTopBarBlurStyle));

process.stdout.write(JSON.stringify(scenarios));

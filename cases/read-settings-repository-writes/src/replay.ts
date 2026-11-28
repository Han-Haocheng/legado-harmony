import { ReadSettingsRepository, type SettingsRepository } from "./store.ts";

type Scenario = { scenario: string; pages: { text: string }[] };
const scenarios: Scenario[] = [];

function push(name: string, line: string): void {
  const existing: Scenario | undefined = scenarios.find((item: Scenario) => item.scenario === name);
  if (existing !== undefined) {
    existing.pages.push({ text: line });
    return;
  }
  scenarios.push({ scenario: name, pages: [{ text: line }] });
}

/** 写入汇总替身：与 Kotlin harness 的 FakeSettings 同口径（方法(键=值)） */
class FakeSettings implements SettingsRepository {
  readonly log: string[] = [];

  putString(key: string, value: string): void {
    this.log.push("putString(" + key + "=" + value + ")");
  }

  putStrings(values: { key: string; value: string }[]): void {
    const parts: string[] = [];
    for (const item of values) parts.push(item.key + "=" + item.value);
    this.log.push("putStrings(" + parts.join(",") + ")");
  }

  putInt(key: string, value: number): void {
    this.log.push("putInt(" + key + "=" + String(value) + ")");
  }

  putBoolean(key: string, value: boolean): void {
    this.log.push("putBoolean(" + key + "=" + String(value) + ")");
  }

  putFloat(key: string, value: number): void {
    // Kotlin Float.toString()：整数值带 .0（48f -> "48.0"），其余同 JS
    const text: string = value % 1 === 0 ? value.toFixed(1) : String(value);
    this.log.push("putFloat(" + key + "=" + text + ")");
  }
}

function one(name: string, block: (repo: ReadSettingsRepository) => void): void {
  const store = new FakeSettings();
  const repo = new ReadSettingsRepository(store);
  block(repo);
  push(name, store.log.join(";"));
}

  one("01 String 型 setter 键值绑定", (repo) => repo.setScreenOrientation("v"));
  one("01 String 型 setter 键值绑定", (repo) => repo.setKeepLight("v"));
  one("01 String 型 setter 键值绑定", (repo) => repo.setTitleBarMode("v"));
  one("01 String 型 setter 键值绑定", (repo) => repo.setShowBrightnessView("v"));
  one("01 String 型 setter 键值绑定", (repo) => repo.setBrightnessVwPos("v"));
  one("01 String 型 setter 键值绑定", (repo) => repo.setReadSliderMode("v"));
  one("01 String 型 setter 键值绑定", (repo) => repo.setDoubleHorizontalPage("v"));
  one("01 String 型 setter 键值绑定", (repo) => repo.setProgressBarBehavior("v"));
  one("01 String 型 setter 键值绑定", (repo) => repo.setClickImgWay("v"));
  one("01 String 型 setter 键值绑定", (repo) => repo.setFontFolder("v"));
  one("01 String 型 setter 键值绑定", (repo) => repo.setReadMenuPaletteStyle("v"));
  one("01 String 型 setter 键值绑定", (repo) => repo.setReadMenuCustomIcons("v"));
  one("01 String 型 setter 键值绑定", (repo) => repo.setTitleBarCustomIcons("v"));
  one("02 Int 型 setter 键值绑定", (repo) => repo.setMenuAlpha(1));
  one("02 Int 型 setter 键值绑定", (repo) => repo.setReadBrightness(1));
  one("02 Int 型 setter 键值绑定", (repo) => repo.setPageTouchSlop(1));
  one("02 Int 型 setter 键值绑定", (repo) => repo.setMaxLengthWithNoToc(1));
  one("02 Int 型 setter 键值绑定", (repo) => repo.setAutoReadSpeed(1));
  one("02 Int 型 setter 键值绑定", (repo) => repo.setSystemTypefaces(1));
  one("02 Int 型 setter 键值绑定", (repo) => repo.setPreDownloadNum(1));
  one("02 Int 型 setter 键值绑定", (repo) => repo.setReadStyleSelect(1));
  one("02 Int 型 setter 键值绑定", (repo) => repo.setComicStyleSelect(1));
  one("02 Int 型 setter 键值绑定", (repo) => repo.setReadBarStyle(3));
  one("02 Int 型 setter 键值绑定", (repo) => repo.setReadMenuBgColor(1));
  one("02 Int 型 setter 键值绑定", (repo) => repo.setReadMenuAccentColor(1));
  one("02 Int 型 setter 键值绑定", (repo) => repo.setReadMenuContainerColor(1));
  one("02 Int 型 setter 键值绑定", (repo) => repo.setReadMenuBgColorNight(1));
  one("02 Int 型 setter 键值绑定", (repo) => repo.setReadMenuAccentColorNight(1));
  one("02 Int 型 setter 键值绑定", (repo) => repo.setReadMenuContainerColorNight(1));
  one("02 Int 型 setter 键值绑定", (repo) => repo.setReadMenuTextColor(1));
  one("02 Int 型 setter 键值绑定", (repo) => repo.setReadMenuTextColorNight(1));
  one("02 Int 型 setter 键值绑定", (repo) => repo.setReadMenuColorMode(2));
  one("02 Int 型 setter 键值绑定", (repo) => repo.setReadMenuIconStyle(3));
  one("02 Int 型 setter 键值绑定", (repo) => repo.setTitleBarIconStyle(3));
  one("02 Int 型 setter 键值绑定", (repo) => repo.setReadMenuIconItemsPerRow(9));
  one("02 Int 型 setter 键值绑定", (repo) => repo.setReadMenuIconRowCount(3));
  one("02 Int 型 setter 键值绑定", (repo) => repo.setReadMenuBottomCornerRadius(33));
  one("02 Int 型 setter 键值绑定", (repo) => repo.setReadMenuTopBarBlurMode(3));
  one("02 Int 型 setter 键值绑定", (repo) => repo.setReadMenuBottomBarBlurMode(3));
  one("02 Int 型 setter 键值绑定", (repo) => repo.setReadMenuTopBarBlurStyle(2));
  one("02 Int 型 setter 键值绑定", (repo) => repo.setReadMenuBottomBarBlurStyle(2));
  one("02 Int 型 setter 键值绑定", (repo) => repo.setReadMenuBlurRadius(33));
  one("02 Int 型 setter 键值绑定", (repo) => repo.setReadMenuBlurAlpha(101));
  one("02 Int 型 setter 键值绑定", (repo) => repo.setReadMenuBlurColor(1));
  one("02 Int 型 setter 键值绑定", (repo) => repo.setReadMenuBlurColorNight(1));
  one("02 Int 型 setter 键值绑定", (repo) => repo.setReadMenuBorderWidth(5));
  one("02 Int 型 setter 键值绑定", (repo) => repo.setReadMenuBorderColor(1));
  one("02 Int 型 setter 键值绑定", (repo) => repo.setReadMenuBorderColorNight(1));
  one("02 Int 型 setter 键值绑定", (repo) => repo.setTitleBarIconPosition(4));
  one("02 Int 型 setter 键值绑定", (repo) => repo.setChineseConverterType(1));
  one("03 Boolean 型 setter 键值绑定", (repo) => repo.setHideStatusBar(true));
  one("03 Boolean 型 setter 键值绑定", (repo) => repo.setHideNavigationBar(true));
  one("03 Boolean 型 setter 键值绑定", (repo) => repo.setPaddingDisplayCutouts(true));
  one("03 Boolean 型 setter 键值绑定", (repo) => repo.setReadBodyToLh(true));
  one("03 Boolean 型 setter 键值绑定", (repo) => repo.setDefaultSourceChangeAll(true));
  one("03 Boolean 型 setter 键值绑定", (repo) => repo.setTextFullJustify(true));
  one("03 Boolean 型 setter 键值绑定", (repo) => repo.setTextBottomJustify(true));
  one("03 Boolean 型 setter 键值绑定", (repo) => repo.setAdaptSpecialStyle(true));
  one("03 Boolean 型 setter 键值绑定", (repo) => repo.setUseZhLayout(true));
  one("03 Boolean 型 setter 键值绑定", (repo) => repo.setBrightnessAuto(true));
  one("03 Boolean 型 setter 键值绑定", (repo) => repo.setUseUnderline(true));
  one("03 Boolean 型 setter 键值绑定", (repo) => repo.setMouseWheelPage(true));
  one("03 Boolean 型 setter 键值绑定", (repo) => repo.setVolumeKeyPage(true));
  one("03 Boolean 型 setter 键值绑定", (repo) => repo.setVolumeKeyPageOnPlay(true));
  one("03 Boolean 型 setter 键值绑定", (repo) => repo.setKeyPageOnLongPress(true));
  one("03 Boolean 型 setter 键值绑定", (repo) => repo.setSliderVibrator(true));
  one("03 Boolean 型 setter 键值绑定", (repo) => repo.setUseNewTocSheet(true));
  one("03 Boolean 型 setter 键值绑定", (repo) => repo.setSelectVibrator(true));
  one("03 Boolean 型 setter 键值绑定", (repo) => repo.setAutoChangeSource(true));
  one("03 Boolean 型 setter 键值绑定", (repo) => repo.setAutoSuggestDayNight(true));
  one("03 Boolean 型 setter 键值绑定", (repo) => repo.setReadingAnchorEnabled(true));
  one("03 Boolean 型 setter 键值绑定", (repo) => repo.setReadAloudDetachReminderEnabled(true));
  one("03 Boolean 型 setter 键值绑定", (repo) => repo.setSelectText(true));
  one("03 Boolean 型 setter 键值绑定", (repo) => repo.setNoAnimScrollPage(true));
  one("03 Boolean 型 setter 键值绑定", (repo) => repo.setOptimizeRender(true));
  one("03 Boolean 型 setter 键值绑定", (repo) => repo.setDisableReturnKey(true));
  one("03 Boolean 型 setter 键值绑定", (repo) => repo.setExpandTextMenu(true));
  one("03 Boolean 型 setter 键值绑定", (repo) => repo.setShowSelectMenuIcon(true));
  one("03 Boolean 型 setter 键值绑定", (repo) => repo.setShowReadTitleAddition(true));
  one("03 Boolean 型 setter 键值绑定", (repo) => repo.setTocUiUseReplace(true));
  one("03 Boolean 型 setter 键值绑定", (repo) => repo.setTocCountWords(true));
  one("03 Boolean 型 setter 键值绑定", (repo) => repo.setShareLayout(true));
  one("03 Boolean 型 setter 键值绑定", (repo) => repo.setReadBarStyleFollowPage(true));
  one("03 Boolean 型 setter 键值绑定", (repo) => repo.setReadMenuIconShowText(true));
  one("03 Boolean 型 setter 键值绑定", (repo) => repo.setReadMenuFloatingBottomBar(true));
  one("03 Boolean 型 setter 键值绑定", (repo) => repo.setReadMenuTopBarLiquidGlassButtons(true));
  one("03 Boolean 型 setter 键值绑定", (repo) => repo.setReadMenuTopBarMergeButtons(true));
  one("03 Boolean 型 setter 键值绑定", (repo) => repo.setReadMenuTopBarTitleCapsule(true));
  one("03 Boolean 型 setter 键值绑定", (repo) => repo.setReadMenuBottomBarLiquidGlassButtons(true));
  one("03 Boolean 型 setter 键值绑定", (repo) => repo.setReadMenuFloatingIconLiquidGlass(true));
  one("03 Boolean 型 setter 键值绑定", (repo) => repo.setShowTitleBarIcons(true));
  one("03 Boolean 型 setter 键值绑定", (repo) => repo.setShowMenuIcon(true));
  one("03 Boolean 型 setter 键值绑定", (repo) => repo.setTitleBarCompact(true));
  one("04 Float 型 setter 键值绑定", (repo) => repo.setReadMenuLensRadius(49));
  one("05 复合写入口", (repo) => repo.setPageKeys("p", "n"));
  one("05 复合写入口", (repo) => repo.setClickAction("k", 1));
  one("05 复合写入口", (repo) => repo.setStyleSelect(false, 3));
  one("05 复合写入口", (repo) => repo.setStyleSelect(true, 3));

process.stdout.write(JSON.stringify(scenarios));

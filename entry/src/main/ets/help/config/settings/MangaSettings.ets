/**
 * 上游 domain/model/settings/MangaSettings.kt（56 行）的 Config 数据类。
 *
 * 字段名、类型、构造默认值逐项照抄上游；read() 对齐 MangaSettingsRepository.kt 的
 * Preferences.toMangaSettings()（键缺失时的回退值 = 见各字段注释）；toPrefMap() 对齐
 * toPrefMap()。
 *
 * 生成器：help/config/verify/gen-settings.mjs（重新生成会覆盖本文件，手改请改 OVERRIDES）。
 */

import {
  compatDsBoolean, compatDsInt, compatDsString
} from '../ConfigPrefs';
import type { ConfigPrefs, ConfigValue } from '../ConfigPrefs';
import { PreferKey } from '../../../constant/PreferKey';


export class MangaSettings {
  /** showMangaUi */
  showMangaUi: boolean = true;
  /** disableMangaScale */
  disableMangaScale: boolean = true;
  /** disableMangaScrollAnimation */
  disableMangaScrollAnimation: boolean = false;
  /** disableMangaCrossFade */
  disableMangaCrossFade: boolean = false;
  /** scrollMode */
  scrollMode: number = 4;
  /** preDownloadNum */
  preDownloadNum: number = 10;
  /** chapterPrefetchCount */
  chapterPrefetchCount: number = 0;
  /** autoOfflineCache */
  autoOfflineCache: boolean = false;
  /** autoPageSpeed */
  autoPageSpeed: number = 3;
  /** footerConfig */
  footerConfig: string = '';
  /** disableClickScroll */
  disableClickScroll: boolean = false;
  /** longClick */
  longClick: boolean = true;
  /** background */
  background: number = -16777216;
  /** autoBackground */
  autoBackground: boolean = false;
  /** pageScaleType */
  pageScaleType: number = 0;
  /** zoomStartPosition */
  zoomStartPosition: number = 0;
  /** widePageMode */
  widePageMode: number = 0;
  /** doublePageMode */
  doublePageMode: number = 0;
  /** doublePageCoverSingle */
  doublePageCoverSingle: boolean = true;
  /** doublePageInvert */
  doublePageInvert: boolean = false;
  /** doublePageShift */
  doublePageShift: boolean = false;
  /** colorFilter */
  colorFilter: string = '';
  /** hideTitle */
  hideTitle: boolean = false;
  /** enableEInk */
  enableEInk: boolean = false;
  /** eInkThreshold */
  eInkThreshold: number = 150;
  /** enableGray */
  enableGray: boolean = false;
  /** webtoonSidePaddingDp */
  webtoonSidePaddingDp: number = 0;
  /** volumeKeyPage */
  volumeKeyPage: boolean = false;
  /** reverseVolumeKeyPage */
  reverseVolumeKeyPage: boolean = false;
  /** menuTopBarLiquidGlass */
  menuTopBarLiquidGlass: boolean = false;
  /** menuBottomBarLiquidGlass */
  menuBottomBarLiquidGlass: boolean = false;
  /** menuBottomBarFloating */
  menuBottomBarFloating: boolean = true;
  /** menuBottomBarBlur */
  menuBottomBarBlur: boolean = false;
  /** menuTopBarCompact */
  menuTopBarCompact: boolean = false;
  /** menuColorSource */
  menuColorSource: number = 0;
  /** menuSeedColor */
  menuSeedColor: number = -10006364;
  /** menuPaletteStyle */
  menuPaletteStyle: string = 'tonalSpot';
  /** clickActionTL */
  clickActionTL: number = -1;
  /** clickActionTC */
  clickActionTC: number = -1;
  /** clickActionTR */
  clickActionTR: number = 1;
  /** clickActionML */
  clickActionML: number = 2;
  /** clickActionMC */
  clickActionMC: number = 0;
  /** clickActionMR */
  clickActionMR: number = 1;
  /** clickActionBL */
  clickActionBL: number = 2;
  /** clickActionBC */
  clickActionBC: number = 1;
  /** clickActionBR */
  clickActionBR: number = 1;

  /**
   * 上游 Preferences.toMangaSettings()：键不存在 / 存储类型漂移时回落到与构造默认值相同的值。
   * 键名与回退值逐项对齐上游，不做二次归一化。
   */
  static read(prefs: ConfigPrefs): MangaSettings {
    const s: MangaSettings = new MangaSettings();
    s.showMangaUi = compatDsBoolean(prefs, PreferKey.showMangaUi, true);
    s.disableMangaScale = compatDsBoolean(prefs, PreferKey.disableMangaScale, true);
    s.disableMangaScrollAnimation = compatDsBoolean(prefs, PreferKey.disableMangaScrollAnimation, false);
    s.disableMangaCrossFade = compatDsBoolean(prefs, PreferKey.disableMangaCrossFade, false);
    s.scrollMode = compatDsInt(prefs, PreferKey.mangaScrollMode, 4);
    s.preDownloadNum = compatDsInt(prefs, PreferKey.mangaPreDownloadNum, 10);
    // 照抄上游缺陷：toMangaSettings() 不读 mangaChapterPrefetchCount，重启后恒为构造默认值 0
    s.autoOfflineCache = compatDsBoolean(prefs, PreferKey.mangaAutoOfflineCache, false);
    s.autoPageSpeed = compatDsInt(prefs, PreferKey.mangaAutoPageSpeed, 3);
    s.footerConfig = compatDsString(prefs, PreferKey.mangaFooterConfig, '');
    s.disableClickScroll = compatDsBoolean(prefs, PreferKey.disableClickScroll, false);
    s.longClick = compatDsBoolean(prefs, PreferKey.mangaLongClick, true);
    s.background = compatDsInt(prefs, PreferKey.mangaBackground, -16777216);
    s.autoBackground = compatDsBoolean(prefs, PreferKey.mangaAutoBackground, false);
    s.pageScaleType = compatDsInt(prefs, PreferKey.mangaPageScaleType, 0);
    s.zoomStartPosition = compatDsInt(prefs, PreferKey.mangaZoomStartPosition, 0);
    s.widePageMode = compatDsInt(prefs, PreferKey.mangaWidePageMode, 0);
    s.doublePageMode = compatDsInt(prefs, PreferKey.mangaDoublePageMode, 0);
    s.doublePageCoverSingle = compatDsBoolean(prefs, PreferKey.mangaDoublePageCoverSingle, true);
    s.doublePageInvert = compatDsBoolean(prefs, PreferKey.mangaDoublePageInvert, false);
    s.doublePageShift = compatDsBoolean(prefs, PreferKey.mangaDoublePageShift, false);
    s.colorFilter = compatDsString(prefs, PreferKey.mangaColorFilter, '');
    s.hideTitle = compatDsBoolean(prefs, PreferKey.hideMangaTitle, false);
    s.enableEInk = compatDsBoolean(prefs, PreferKey.enableMangaEInk, false);
    s.eInkThreshold = compatDsInt(prefs, PreferKey.mangaEInkThreshold, 150);
    s.enableGray = compatDsBoolean(prefs, PreferKey.enableMangaGray, false);
    s.webtoonSidePaddingDp = compatDsInt(prefs, PreferKey.webtoonSidePaddingDp, 0);
    s.volumeKeyPage = compatDsBoolean(prefs, PreferKey.mangaVolumeKeyPage, false);
    s.reverseVolumeKeyPage = compatDsBoolean(prefs, PreferKey.reverseVolumeKeyPage, false);
    s.menuTopBarLiquidGlass = compatDsBoolean(prefs, PreferKey.mangaMenuTopBarLiquidGlass, false);
    s.menuBottomBarLiquidGlass = compatDsBoolean(prefs, PreferKey.mangaMenuBottomBarLiquidGlass, false);
    s.menuBottomBarFloating = compatDsBoolean(prefs, PreferKey.mangaMenuBottomBarFloating, true);
    s.menuBottomBarBlur = compatDsBoolean(prefs, PreferKey.mangaMenuBottomBarBlur, false);
    s.menuTopBarCompact = compatDsBoolean(prefs, PreferKey.mangaMenuTopBarCompact, false);
    s.menuColorSource = compatDsInt(prefs, PreferKey.mangaMenuColorSource, 0);
    s.menuSeedColor = compatDsInt(prefs, PreferKey.mangaMenuSeedColor, -10006364);
    s.menuPaletteStyle = compatDsString(prefs, PreferKey.mangaMenuPaletteStyle, 'tonalSpot');
    s.clickActionTL = compatDsInt(prefs, PreferKey.mangaClickActionTL, -1);
    s.clickActionTC = compatDsInt(prefs, PreferKey.mangaClickActionTC, -1);
    s.clickActionTR = compatDsInt(prefs, PreferKey.mangaClickActionTR, 1);
    s.clickActionML = compatDsInt(prefs, PreferKey.mangaClickActionML, 2);
    s.clickActionMC = compatDsInt(prefs, PreferKey.mangaClickActionMC, 0);
    s.clickActionMR = compatDsInt(prefs, PreferKey.mangaClickActionMR, 1);
    s.clickActionBL = compatDsInt(prefs, PreferKey.mangaClickActionBL, 2);
    s.clickActionBC = compatDsInt(prefs, PreferKey.mangaClickActionBC, 1);
    s.clickActionBR = compatDsInt(prefs, PreferKey.mangaClickActionBR, 1);
    return s;
  }

  /**
   * 上游 toPrefMap()：字段 -> 持久化键。
   * 上游表里没有的字段这里同样没有（update 时不会被写入），缺口见 README。
   */
  toPrefMap(): Map<string, ConfigValue> {
    const values: Map<string, ConfigValue> = new Map<string, ConfigValue>();
    values.set(PreferKey.showMangaUi, this.showMangaUi);
    values.set(PreferKey.disableMangaScale, this.disableMangaScale);
    values.set(PreferKey.disableMangaScrollAnimation, this.disableMangaScrollAnimation);
    values.set(PreferKey.disableMangaCrossFade, this.disableMangaCrossFade);
    values.set(PreferKey.mangaScrollMode, this.scrollMode);
    values.set(PreferKey.mangaPreDownloadNum, this.preDownloadNum);
    values.set(PreferKey.mangaChapterPrefetchCount, this.chapterPrefetchCount);
    values.set(PreferKey.mangaAutoOfflineCache, this.autoOfflineCache);
    values.set(PreferKey.mangaAutoPageSpeed, this.autoPageSpeed);
    values.set(PreferKey.mangaFooterConfig, this.footerConfig);
    values.set(PreferKey.disableClickScroll, this.disableClickScroll);
    values.set(PreferKey.mangaLongClick, this.longClick);
    values.set(PreferKey.mangaBackground, this.background);
    values.set(PreferKey.mangaAutoBackground, this.autoBackground);
    values.set(PreferKey.mangaPageScaleType, this.pageScaleType);
    values.set(PreferKey.mangaZoomStartPosition, this.zoomStartPosition);
    values.set(PreferKey.mangaWidePageMode, this.widePageMode);
    values.set(PreferKey.mangaDoublePageMode, this.doublePageMode);
    values.set(PreferKey.mangaDoublePageCoverSingle, this.doublePageCoverSingle);
    values.set(PreferKey.mangaDoublePageInvert, this.doublePageInvert);
    values.set(PreferKey.mangaDoublePageShift, this.doublePageShift);
    values.set(PreferKey.mangaColorFilter, this.colorFilter);
    values.set(PreferKey.hideMangaTitle, this.hideTitle);
    values.set(PreferKey.enableMangaEInk, this.enableEInk);
    values.set(PreferKey.mangaEInkThreshold, this.eInkThreshold);
    values.set(PreferKey.enableMangaGray, this.enableGray);
    values.set(PreferKey.webtoonSidePaddingDp, this.webtoonSidePaddingDp);
    values.set(PreferKey.mangaVolumeKeyPage, this.volumeKeyPage);
    values.set(PreferKey.reverseVolumeKeyPage, this.reverseVolumeKeyPage);
    values.set(PreferKey.mangaMenuTopBarLiquidGlass, this.menuTopBarLiquidGlass);
    values.set(PreferKey.mangaMenuBottomBarLiquidGlass, this.menuBottomBarLiquidGlass);
    values.set(PreferKey.mangaMenuBottomBarFloating, this.menuBottomBarFloating);
    values.set(PreferKey.mangaMenuBottomBarBlur, this.menuBottomBarBlur);
    values.set(PreferKey.mangaMenuTopBarCompact, this.menuTopBarCompact);
    values.set(PreferKey.mangaMenuColorSource, this.menuColorSource);
    values.set(PreferKey.mangaMenuSeedColor, this.menuSeedColor);
    values.set(PreferKey.mangaMenuPaletteStyle, this.menuPaletteStyle);
    values.set(PreferKey.mangaClickActionTL, this.clickActionTL);
    values.set(PreferKey.mangaClickActionTC, this.clickActionTC);
    values.set(PreferKey.mangaClickActionTR, this.clickActionTR);
    values.set(PreferKey.mangaClickActionML, this.clickActionML);
    values.set(PreferKey.mangaClickActionMC, this.clickActionMC);
    values.set(PreferKey.mangaClickActionMR, this.clickActionMR);
    values.set(PreferKey.mangaClickActionBL, this.clickActionBL);
    values.set(PreferKey.mangaClickActionBC, this.clickActionBC);
    values.set(PreferKey.mangaClickActionBR, this.clickActionBR);
    return values;
  }

  /** 上游 data class copy()：逐字段赋值（集合 / 对象引用共享，与上游浅拷贝一致）。 */
  clone(): MangaSettings {
    const copy: MangaSettings = new MangaSettings();
    copy.showMangaUi = this.showMangaUi;
    copy.disableMangaScale = this.disableMangaScale;
    copy.disableMangaScrollAnimation = this.disableMangaScrollAnimation;
    copy.disableMangaCrossFade = this.disableMangaCrossFade;
    copy.scrollMode = this.scrollMode;
    copy.preDownloadNum = this.preDownloadNum;
    copy.chapterPrefetchCount = this.chapterPrefetchCount;
    copy.autoOfflineCache = this.autoOfflineCache;
    copy.autoPageSpeed = this.autoPageSpeed;
    copy.footerConfig = this.footerConfig;
    copy.disableClickScroll = this.disableClickScroll;
    copy.longClick = this.longClick;
    copy.background = this.background;
    copy.autoBackground = this.autoBackground;
    copy.pageScaleType = this.pageScaleType;
    copy.zoomStartPosition = this.zoomStartPosition;
    copy.widePageMode = this.widePageMode;
    copy.doublePageMode = this.doublePageMode;
    copy.doublePageCoverSingle = this.doublePageCoverSingle;
    copy.doublePageInvert = this.doublePageInvert;
    copy.doublePageShift = this.doublePageShift;
    copy.colorFilter = this.colorFilter;
    copy.hideTitle = this.hideTitle;
    copy.enableEInk = this.enableEInk;
    copy.eInkThreshold = this.eInkThreshold;
    copy.enableGray = this.enableGray;
    copy.webtoonSidePaddingDp = this.webtoonSidePaddingDp;
    copy.volumeKeyPage = this.volumeKeyPage;
    copy.reverseVolumeKeyPage = this.reverseVolumeKeyPage;
    copy.menuTopBarLiquidGlass = this.menuTopBarLiquidGlass;
    copy.menuBottomBarLiquidGlass = this.menuBottomBarLiquidGlass;
    copy.menuBottomBarFloating = this.menuBottomBarFloating;
    copy.menuBottomBarBlur = this.menuBottomBarBlur;
    copy.menuTopBarCompact = this.menuTopBarCompact;
    copy.menuColorSource = this.menuColorSource;
    copy.menuSeedColor = this.menuSeedColor;
    copy.menuPaletteStyle = this.menuPaletteStyle;
    copy.clickActionTL = this.clickActionTL;
    copy.clickActionTC = this.clickActionTC;
    copy.clickActionTR = this.clickActionTR;
    copy.clickActionML = this.clickActionML;
    copy.clickActionMC = this.clickActionMC;
    copy.clickActionMR = this.clickActionMR;
    copy.clickActionBL = this.clickActionBL;
    copy.clickActionBC = this.clickActionBC;
    copy.clickActionBR = this.clickActionBR;
    return copy;
  }
}

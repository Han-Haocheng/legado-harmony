/**
 * 上游 domain/model/settings/AppShellSettings.kt（64 行）的 Config 数据类。
 *
 * 字段名、类型、构造默认值逐项照抄上游；read() 对齐 FeatureSettingsRepositories.kt 的
 * Preferences.toAppShellSettings()（键缺失时的回退值 = 见各字段注释）；toPrefMap() 对齐
 * toPrefMap()。
 *
 * 生成器：help/config/verify/gen-settings.mjs（重新生成会覆盖本文件，手改请改 OVERRIDES）。
 */

import {
  compatDsBoolean, compatDsInt, compatDsString, compatDsStringOrNull
} from '../ConfigPrefs';
import type { ConfigPrefs, ConfigValue } from '../ConfigPrefs';
import { PreferKey } from '../../../constant/PreferKey';
import { NavigationAnimationStyle } from './SettingsEnums';
import { TextAnimationLevel } from './SettingsEnums';


export class AppShellSettings {
  /** themeMode */
  themeMode: string = '0';
  /** fontScale */
  fontScale: number = 10;
  /** composeEngine */
  composeEngine: string = 'material';
  /** showHome */
  showHome: boolean = true;
  /** showDiscovery */
  showDiscovery: boolean = true;
  /** showRss */
  showRss: boolean = true;
  /** showStatusBar */
  showStatusBar: boolean = true;
  /** swipeAnimation */
  swipeAnimation: boolean = true;
  /** predictiveBackEnabled */
  predictiveBackEnabled: boolean = true;
  /** readerSharedElementEnabled */
  readerSharedElementEnabled: boolean = true;
  /** showBottomView */
  showBottomView: boolean = true;
  /** useFloatingBottomBar */
  useFloatingBottomBar: boolean = false;
  /** useFloatingBottomBarLiquidGlass */
  useFloatingBottomBarLiquidGlass: boolean = false;
  /** tabletInterface */
  tabletInterface: string = 'auto';
  /** multiPaneMode */
  multiPaneMode: string = 'auto';
  /** labelVisibilityMode */
  labelVisibilityMode: string = 'auto';
  /** defaultHomePage */
  defaultHomePage: string = 'bookshelf';
  /** mainNavigationOrder（上游默认含已删首页 'home'，镜像不动；历史值由读取面映射、MainDestinationTable.ordered 丢弃，#183 P1） */
  mainNavigationOrder: string = 'home,bookshelf,explore,rss,my';
  /** navExtended */
  navExtended: boolean = false;
  /** navIconHome */
  navIconHome: string = '';
  /** navIconBookshelf */
  navIconBookshelf: string = '';
  /** navIconExplore */
  navIconExplore: string = '';
  /** navIconRss */
  navIconRss: string = '';
  /** navIconMy */
  navIconMy: string = '';
  /** navIconHomeSelected */
  navIconHomeSelected: string = '';
  /** navIconBookshelfSelected */
  navIconBookshelfSelected: string = '';
  /** navIconExploreSelected */
  navIconExploreSelected: string = '';
  /** navIconRssSelected */
  navIconRssSelected: string = '';
  /** navIconMySelected */
  navIconMySelected: string = '';
  /** launcherIcon */
  launcherIcon: string = 'ic_launcher';
  /** navigationAnimationStyle */
  navigationAnimationStyle: string = 'default';
  /** textAnimationLevel */
  textAnimationLevel: string = 'slide';

  /**
   * 上游 Preferences.toAppShellSettings()：键不存在 / 存储类型漂移时回落到与构造默认值相同的值。
   * 键名与回退值逐项对齐上游，不做二次归一化。
   */
  static read(prefs: ConfigPrefs): AppShellSettings {
    const s: AppShellSettings = new AppShellSettings();
    s.themeMode = compatDsString(prefs, PreferKey.themeMode, '0');
    s.fontScale = compatDsInt(prefs, PreferKey.fontScale, 10);
    s.composeEngine = compatDsString(prefs, PreferKey.composeEngine, 'material');
    s.showHome = compatDsBoolean(prefs, PreferKey.showHome, true);
    s.showDiscovery = compatDsBoolean(prefs, PreferKey.showDiscovery, true);
    s.showRss = compatDsBoolean(prefs, PreferKey.showRss, true);
    s.showStatusBar = compatDsBoolean(prefs, PreferKey.showStatusBar, true);
    s.swipeAnimation = compatDsBoolean(prefs, PreferKey.swipeAnimation, true);
    s.predictiveBackEnabled = compatDsBoolean(prefs, PreferKey.isPredictiveBackEnabled, true);
    s.readerSharedElementEnabled = compatDsBoolean(prefs, PreferKey.readerSharedElementEnabled, true);
    s.showBottomView = compatDsBoolean(prefs, PreferKey.showBottomView, true);
    s.useFloatingBottomBar = compatDsBoolean(prefs, PreferKey.useFloatingBottomBar, false);
    s.useFloatingBottomBarLiquidGlass = compatDsBoolean(prefs, PreferKey.useFloatingBottomBarLiquidGlass, false);
    s.tabletInterface = compatDsString(prefs, PreferKey.tabletInterface, 'auto');
    s.multiPaneMode = compatDsString(prefs, PreferKey.multiPaneMode, 'auto');
    s.labelVisibilityMode = compatDsString(prefs, PreferKey.labelVisibilityMode, 'auto');
    const homePage: string = compatDsString(prefs, PreferKey.defaultHomePage, 'bookshelf');
    // 首页已删（#183 总账 8）：历史值 'home' 导入映射到书架（用户拍板 P1）
    s.defaultHomePage = homePage === 'home' ? 'bookshelf' : homePage;
    s.mainNavigationOrder = compatDsString(prefs, PreferKey.mainNavigationOrder, 'home,bookshelf,explore,rss,my');
    s.navExtended = compatDsBoolean(prefs, PreferKey.navExtended, false);
    s.navIconHome = compatDsString(prefs, PreferKey.navIconHome, '');
    s.navIconBookshelf = compatDsString(prefs, PreferKey.navIconBookshelf, '');
    s.navIconExplore = compatDsString(prefs, PreferKey.navIconExplore, '');
    s.navIconRss = compatDsString(prefs, PreferKey.navIconRss, '');
    s.navIconMy = compatDsString(prefs, PreferKey.navIconMy, '');
    s.navIconHomeSelected = compatDsString(prefs, PreferKey.navIconHomeSelected, '');
    s.navIconBookshelfSelected = compatDsString(prefs, PreferKey.navIconBookshelfSelected, '');
    s.navIconExploreSelected = compatDsString(prefs, PreferKey.navIconExploreSelected, '');
    s.navIconRssSelected = compatDsString(prefs, PreferKey.navIconRssSelected, '');
    s.navIconMySelected = compatDsString(prefs, PreferKey.navIconMySelected, '');
    s.launcherIcon = compatDsString(prefs, PreferKey.launcherIcon, 'ic_launcher');
    s.navigationAnimationStyle = NavigationAnimationStyle.fromStoredValue(compatDsStringOrNull(prefs, PreferKey.navigationAnimationStyle));
    s.textAnimationLevel = TextAnimationLevel.fromStoredValue(compatDsStringOrNull(prefs, PreferKey.textAnimationLevel));
    return s;
  }

  /**
   * 上游 toPrefMap()：字段 -> 持久化键。
   * 上游表里没有的字段这里同样没有（update 时不会被写入），缺口见 README。
   */
  toPrefMap(): Map<string, ConfigValue> {
    const values: Map<string, ConfigValue> = new Map<string, ConfigValue>();
    values.set(PreferKey.themeMode, this.themeMode);
    values.set(PreferKey.fontScale, this.fontScale);
    values.set(PreferKey.composeEngine, this.composeEngine);
    values.set(PreferKey.showHome, this.showHome);
    values.set(PreferKey.showDiscovery, this.showDiscovery);
    values.set(PreferKey.showRss, this.showRss);
    values.set(PreferKey.showStatusBar, this.showStatusBar);
    values.set(PreferKey.swipeAnimation, this.swipeAnimation);
    values.set(PreferKey.isPredictiveBackEnabled, this.predictiveBackEnabled);
    values.set(PreferKey.navigationAnimationStyle, this.navigationAnimationStyle);
    values.set(PreferKey.textAnimationLevel, this.textAnimationLevel);
    values.set(PreferKey.readerSharedElementEnabled, this.readerSharedElementEnabled);
    values.set(PreferKey.showBottomView, this.showBottomView);
    values.set(PreferKey.useFloatingBottomBar, this.useFloatingBottomBar);
    values.set(PreferKey.useFloatingBottomBarLiquidGlass, this.useFloatingBottomBarLiquidGlass);
    values.set(PreferKey.tabletInterface, this.tabletInterface);
    values.set(PreferKey.multiPaneMode, this.multiPaneMode);
    values.set(PreferKey.labelVisibilityMode, this.labelVisibilityMode);
    values.set(PreferKey.defaultHomePage, this.defaultHomePage);
    values.set(PreferKey.mainNavigationOrder, this.mainNavigationOrder);
    values.set(PreferKey.navExtended, this.navExtended);
    values.set(PreferKey.navIconHome, this.navIconHome);
    values.set(PreferKey.navIconBookshelf, this.navIconBookshelf);
    values.set(PreferKey.navIconExplore, this.navIconExplore);
    values.set(PreferKey.navIconRss, this.navIconRss);
    values.set(PreferKey.navIconMy, this.navIconMy);
    values.set(PreferKey.navIconHomeSelected, this.navIconHomeSelected);
    values.set(PreferKey.navIconBookshelfSelected, this.navIconBookshelfSelected);
    values.set(PreferKey.navIconExploreSelected, this.navIconExploreSelected);
    values.set(PreferKey.navIconRssSelected, this.navIconRssSelected);
    values.set(PreferKey.navIconMySelected, this.navIconMySelected);
    values.set(PreferKey.launcherIcon, this.launcherIcon);
    return values;
  }

  /** 上游 data class copy()：逐字段赋值（集合 / 对象引用共享，与上游浅拷贝一致）。 */
  clone(): AppShellSettings {
    const copy: AppShellSettings = new AppShellSettings();
    copy.themeMode = this.themeMode;
    copy.fontScale = this.fontScale;
    copy.composeEngine = this.composeEngine;
    copy.showHome = this.showHome;
    copy.showDiscovery = this.showDiscovery;
    copy.showRss = this.showRss;
    copy.showStatusBar = this.showStatusBar;
    copy.swipeAnimation = this.swipeAnimation;
    copy.predictiveBackEnabled = this.predictiveBackEnabled;
    copy.readerSharedElementEnabled = this.readerSharedElementEnabled;
    copy.showBottomView = this.showBottomView;
    copy.useFloatingBottomBar = this.useFloatingBottomBar;
    copy.useFloatingBottomBarLiquidGlass = this.useFloatingBottomBarLiquidGlass;
    copy.tabletInterface = this.tabletInterface;
    copy.multiPaneMode = this.multiPaneMode;
    copy.labelVisibilityMode = this.labelVisibilityMode;
    copy.defaultHomePage = this.defaultHomePage;
    copy.mainNavigationOrder = this.mainNavigationOrder;
    copy.navExtended = this.navExtended;
    copy.navIconHome = this.navIconHome;
    copy.navIconBookshelf = this.navIconBookshelf;
    copy.navIconExplore = this.navIconExplore;
    copy.navIconRss = this.navIconRss;
    copy.navIconMy = this.navIconMy;
    copy.navIconHomeSelected = this.navIconHomeSelected;
    copy.navIconBookshelfSelected = this.navIconBookshelfSelected;
    copy.navIconExploreSelected = this.navIconExploreSelected;
    copy.navIconRssSelected = this.navIconRssSelected;
    copy.navIconMySelected = this.navIconMySelected;
    copy.launcherIcon = this.launcherIcon;
    copy.navigationAnimationStyle = this.navigationAnimationStyle;
    copy.textAnimationLevel = this.textAnimationLevel;
    return copy;
  }
}

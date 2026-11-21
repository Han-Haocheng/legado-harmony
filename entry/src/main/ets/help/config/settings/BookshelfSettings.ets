/**
 * 上游 domain/model/settings/BookshelfSettings.kt（62 行）的 Config 数据类。
 *
 * 字段名、类型、构造默认值逐项照抄上游；read() 对齐 BookshelfSettingsRepository.kt 的
 * Preferences.toBookshelfSettings()（键缺失时的回退值 = 见各字段注释）；toPrefMap() 对齐
 * toPrefMap()。
 *
 * 生成器：help/config/verify/gen-settings.mjs（重新生成会覆盖本文件，手改请改 OVERRIDES）。
 */

import {
  compatDsBoolean, compatDsInt, compatDsLong, rawPrefValue
} from '../ConfigPrefs';
import type { ConfigPrefs, ConfigValue } from '../ConfigPrefs';
import { PreferKey } from '../../../constant/PreferKey';


export class BookshelfSettings {
  /** bookGroupStyle */
  bookGroupStyle: number = 0;
  /** hideEmptyGroups */
  hideEmptyGroups: boolean = true;
  /** bookshelfSort */
  bookshelfSort: number = 0;
  /** bookshelfSortOrder */
  bookshelfSortOrder: number = 1;
  /** showUnread */
  showUnread: boolean = true;
  /** showUnreadNew */
  showUnreadNew: boolean = true;
  /** showTip */
  showTip: boolean = false;
  /** showBookCount */
  showBookCount: boolean = true;
  /** showLastUpdateTime */
  showLastUpdateTime: boolean = false;
  /** showBookIntro */
  showBookIntro: boolean = false;
  /** bookshelfShowIntro */
  bookshelfShowIntro: boolean = true;
  /** bookshelfShowTag */
  bookshelfShowTag: boolean = true;
  /** bookshelfShowCustomTags */
  bookshelfShowCustomTags: boolean = true;
  /** bookshelfShowSourceTags */
  bookshelfShowSourceTags: boolean = true;
  /** bookshelfShowWordCount */
  bookshelfShowWordCount: boolean = true;
  /** bookshelfShowLatestChapter */
  bookshelfShowLatestChapter: boolean = true;
  /** bookshelfIntroMaxLines */
  bookshelfIntroMaxLines: number = 0;
  /** showWaitUpCount */
  showWaitUpCount: boolean = false;
  /** showBookshelfFastScroller */
  showBookshelfFastScroller: boolean = false;
  /** shouldShowExpandButton */
  shouldShowExpandButton: boolean = false;
  /** bookshelfRefreshingLimit */
  bookshelfRefreshingLimit: number = 0;
  /** bookshelfLayoutModePortrait */
  bookshelfLayoutModePortrait: number = 1;
  /** bookshelfLayoutGridPortrait */
  bookshelfLayoutGridPortrait: number = 3;
  /** bookshelfLayoutModeLandscape */
  bookshelfLayoutModeLandscape: number = 1;
  /** bookshelfLayoutGridLandscape */
  bookshelfLayoutGridLandscape: number = 7;
  /** bookshelfLayoutListPortrait */
  bookshelfLayoutListPortrait: number = 1;
  /** bookshelfLayoutListLandscape */
  bookshelfLayoutListLandscape: number = 1;
  /** bookshelfFolderLayoutModePortrait */
  bookshelfFolderLayoutModePortrait: number = 1;
  /** bookshelfFolderLayoutGridPortrait */
  bookshelfFolderLayoutGridPortrait: number = 3;
  /** bookshelfFolderLayoutModeLandscape */
  bookshelfFolderLayoutModeLandscape: number = 1;
  /** bookshelfFolderLayoutGridLandscape */
  bookshelfFolderLayoutGridLandscape: number = 7;
  /** bookshelfFolderLayoutListPortrait */
  bookshelfFolderLayoutListPortrait: number = 1;
  /** bookshelfFolderLayoutListLandscape */
  bookshelfFolderLayoutListLandscape: number = 1;
  /** bookshelfGridLayout */
  bookshelfGridLayout: number = 0;
  /** bookshelfLayoutCompact */
  bookshelfLayoutCompact: boolean = false;
  /** bookshelfListCoverCenter */
  bookshelfListCoverCenter: boolean = true;
  /** bookshelfListIntroBelowContent */
  bookshelfListIntroBelowContent: boolean = false;
  /** bookshelfShowDivider */
  bookshelfShowDivider: boolean = true;
  /** bookshelfTitleSmallFont */
  bookshelfTitleSmallFont: boolean = false;
  /** bookshelfTitleCenter */
  bookshelfTitleCenter: boolean = true;
  /** bookshelfTitleMaxLines */
  bookshelfTitleMaxLines: number = 2;
  /** bookshelfCoverShadow */
  bookshelfCoverShadow: boolean = false;
  /** bookshelfCardColor */
  bookshelfCardColor: number = 0;
  /** bookshelfCardColorDark */
  bookshelfCardColorDark: number = 0;
  /** bookshelfGroupListStyle */
  bookshelfGroupListStyle: number = 0;
  /** bookshelfGroupCoverCount */
  bookshelfGroupCoverCount: number = 4;
  /** bookshelfListCoverWidth */
  bookshelfListCoverWidth: number = 84;
  /** bookshelfGridCoverWidth */
  bookshelfGridCoverWidth: number = 120;
  /** 网格固定列数；关闭后列数由 [bookshelfGridCoverWidth] 推出（两者至少开一个）。 */
  bookshelfGridFixedColumns: boolean = true;
  /** 网格固定封面宽度；关闭后封面铺满列宽（两者至少开一个）。 */
  bookshelfGridFixedCoverWidth: boolean = true;
  /** bookshelfSearchActionDirectToSearch */
  bookshelfSearchActionDirectToSearch: boolean = true;
  /** autoRefreshBook */
  autoRefreshBook: boolean = false;
  /** saveTabPosition */
  saveTabPosition: number = -1;

  /**
   * 上游 Preferences.toBookshelfSettings()：键不存在 / 存储类型漂移时回落到与构造默认值相同的值。
   * 键名与回退值逐项对齐上游，不做二次归一化。
   */
  static read(prefs: ConfigPrefs): BookshelfSettings {
    const s: BookshelfSettings = new BookshelfSettings();
    s.bookGroupStyle = compatDsInt(prefs, PreferKey.bookGroupStyle, 0);
    s.hideEmptyGroups = compatDsBoolean(prefs, PreferKey.hideEmptyGroups, true);
    s.bookshelfSort = compatDsInt(prefs, PreferKey.bookshelfSort, 0);
    s.bookshelfSortOrder = compatDsInt(prefs, PreferKey.bookshelfSortOrder, 1);
    s.showUnread = compatDsBoolean(prefs, PreferKey.showUnread, true);
    s.showUnreadNew = compatDsBoolean(prefs, PreferKey.showUnreadNew, true);
    s.showTip = compatDsBoolean(prefs, PreferKey.showTip, false);
    s.showBookCount = compatDsBoolean(prefs, PreferKey.showBookCount, true);
    s.showLastUpdateTime = compatDsBoolean(prefs, PreferKey.showLastUpdateTime, false);
    s.showBookIntro = compatDsBoolean(prefs, PreferKey.showBookIntro, false);
    s.bookshelfShowIntro = compatDsBoolean(prefs, PreferKey.bookshelfShowIntro, true);
    s.bookshelfShowTag = compatDsBoolean(prefs, PreferKey.bookshelfShowTag, true);
    s.bookshelfShowCustomTags = compatDsBoolean(prefs, PreferKey.bookshelfShowCustomTags, true);
    s.bookshelfShowSourceTags = compatDsBoolean(prefs, PreferKey.bookshelfShowSourceTags, true);
    s.bookshelfShowWordCount = compatDsBoolean(prefs, PreferKey.bookshelfShowWordCount, true);
    s.bookshelfShowLatestChapter = compatDsBoolean(prefs, PreferKey.bookshelfShowLatestChapter, true);
    s.bookshelfIntroMaxLines = compatDsInt(prefs, PreferKey.bookshelfIntroMaxLines, 0);
    s.showWaitUpCount = compatDsBoolean(prefs, PreferKey.showWaitUpCount, false);
    s.showBookshelfFastScroller = compatDsBoolean(prefs, PreferKey.showBookshelfFastScroller, false);
    s.shouldShowExpandButton = compatDsBoolean(prefs, PreferKey.shouldShowExpandButton, false);
    s.bookshelfRefreshingLimit = compatDsInt(prefs, PreferKey.bookshelfRefreshingLimit, 0);
    s.bookshelfLayoutModePortrait = compatDsInt(prefs, PreferKey.bookshelfLayoutModePortrait, 1);
    s.bookshelfLayoutGridPortrait = compatDsInt(prefs, PreferKey.bookshelfLayoutGridPortrait, 3);
    s.bookshelfLayoutModeLandscape = compatDsInt(prefs, PreferKey.bookshelfLayoutModeLandscape, 1);
    s.bookshelfLayoutGridLandscape = compatDsInt(prefs, PreferKey.bookshelfLayoutGridLandscape, 7);
    s.bookshelfLayoutListPortrait = compatDsInt(prefs, PreferKey.bookshelfLayoutListPortrait, 1);
    s.bookshelfLayoutListLandscape = compatDsInt(prefs, PreferKey.bookshelfLayoutListLandscape, 1);
    s.bookshelfFolderLayoutModePortrait = compatDsInt(prefs, PreferKey.bookshelfFolderLayoutModePortrait, 1);
    s.bookshelfFolderLayoutGridPortrait = compatDsInt(prefs, PreferKey.bookshelfFolderLayoutGridPortrait, 3);
    s.bookshelfFolderLayoutModeLandscape = compatDsInt(prefs, PreferKey.bookshelfFolderLayoutModeLandscape, 1);
    s.bookshelfFolderLayoutGridLandscape = compatDsInt(prefs, PreferKey.bookshelfFolderLayoutGridLandscape, 7);
    s.bookshelfFolderLayoutListPortrait = compatDsInt(prefs, PreferKey.bookshelfFolderLayoutListPortrait, 1);
    s.bookshelfFolderLayoutListLandscape = compatDsInt(prefs, PreferKey.bookshelfFolderLayoutListLandscape, 1);
    s.bookshelfGridLayout = compatDsInt(prefs, PreferKey.bookshelfGridLayout, 0);
    s.bookshelfLayoutCompact = compatDsBoolean(prefs, PreferKey.bookshelfLayoutCompact, false);
    s.bookshelfListCoverCenter = compatDsBoolean(prefs, PreferKey.bookshelfListCoverCenter, true);
    s.bookshelfListIntroBelowContent = compatDsBoolean(prefs, PreferKey.bookshelfListIntroBelowContent, false);
    s.bookshelfShowDivider = compatDsBoolean(prefs, PreferKey.bookshelfShowDivider, true);
    s.bookshelfTitleSmallFont = compatDsBoolean(prefs, PreferKey.bookshelfTitleSmallFont, false);
    s.bookshelfTitleCenter = compatDsBoolean(prefs, PreferKey.bookshelfTitleCenter, true);
    s.bookshelfTitleMaxLines = compatDsInt(prefs, PreferKey.bookshelfTitleMaxLines, 2);
    s.bookshelfCoverShadow = compatDsBoolean(prefs, PreferKey.bookshelfCoverShadow, false);
    s.bookshelfCardColor = compatDsInt(prefs, PreferKey.bookshelfCardColor, 0);
    s.bookshelfCardColorDark = compatDsInt(prefs, PreferKey.bookshelfCardColorDark, 0);
    s.bookshelfGroupListStyle = compatDsInt(prefs, PreferKey.bookshelfGroupListStyle, 0);
    s.bookshelfGroupCoverCount = compatDsInt(prefs, PreferKey.bookshelfGroupCoverCount, 4);
    s.bookshelfListCoverWidth = compatDsInt(prefs, PreferKey.bookshelfListCoverWidth, 84);
    s.bookshelfGridCoverWidth = compatDsInt(prefs, PreferKey.bookshelfGridCoverWidth, 120);
    s.bookshelfGridFixedColumns = compatDsBoolean(prefs, PreferKey.bookshelfGridFixedColumns, true);
    s.bookshelfGridFixedCoverWidth = compatDsBoolean(prefs, PreferKey.bookshelfGridFixedCoverWidth, true);
    s.bookshelfSearchActionDirectToSearch = compatDsBoolean(prefs, PreferKey.bookshelfSearchActionDirectToSearch, true);
    s.autoRefreshBook = compatDsBoolean(prefs, PreferKey.autoRefresh, false);
    const legacyTabPosition: ConfigValue | undefined = rawPrefValue(prefs, PreferKey.saveTabPosition);
    s.saveTabPosition = compatDsLong(prefs, PreferKey.bookshelfSelectedGroupId,
      typeof legacyTabPosition === 'number' ? legacyTabPosition : -1);
    return s;
  }

  /**
   * 上游 toPrefMap()：字段 -> 持久化键。
   * 上游表里没有的字段这里同样没有（update 时不会被写入），缺口见 README。
   */
  toPrefMap(): Map<string, ConfigValue> {
    const values: Map<string, ConfigValue> = new Map<string, ConfigValue>();
    values.set(PreferKey.bookGroupStyle, this.bookGroupStyle);
    values.set(PreferKey.hideEmptyGroups, this.hideEmptyGroups);
    values.set(PreferKey.bookshelfSort, this.bookshelfSort);
    values.set(PreferKey.bookshelfSortOrder, this.bookshelfSortOrder);
    values.set(PreferKey.showUnread, this.showUnread);
    values.set(PreferKey.showUnreadNew, this.showUnreadNew);
    values.set(PreferKey.showTip, this.showTip);
    values.set(PreferKey.showBookCount, this.showBookCount);
    values.set(PreferKey.showLastUpdateTime, this.showLastUpdateTime);
    values.set(PreferKey.showBookIntro, this.showBookIntro);
    values.set(PreferKey.bookshelfShowIntro, this.bookshelfShowIntro);
    values.set(PreferKey.bookshelfShowTag, this.bookshelfShowTag);
    values.set(PreferKey.bookshelfShowCustomTags, this.bookshelfShowCustomTags);
    values.set(PreferKey.bookshelfShowSourceTags, this.bookshelfShowSourceTags);
    values.set(PreferKey.bookshelfShowWordCount, this.bookshelfShowWordCount);
    values.set(PreferKey.bookshelfShowLatestChapter, this.bookshelfShowLatestChapter);
    values.set(PreferKey.bookshelfIntroMaxLines, this.bookshelfIntroMaxLines);
    values.set(PreferKey.showWaitUpCount, this.showWaitUpCount);
    values.set(PreferKey.showBookshelfFastScroller, this.showBookshelfFastScroller);
    values.set(PreferKey.shouldShowExpandButton, this.shouldShowExpandButton);
    values.set(PreferKey.bookshelfRefreshingLimit, this.bookshelfRefreshingLimit);
    values.set(PreferKey.bookshelfLayoutModePortrait, this.bookshelfLayoutModePortrait);
    values.set(PreferKey.bookshelfLayoutGridPortrait, this.bookshelfLayoutGridPortrait);
    values.set(PreferKey.bookshelfLayoutModeLandscape, this.bookshelfLayoutModeLandscape);
    values.set(PreferKey.bookshelfLayoutGridLandscape, this.bookshelfLayoutGridLandscape);
    values.set(PreferKey.bookshelfLayoutListPortrait, this.bookshelfLayoutListPortrait);
    values.set(PreferKey.bookshelfLayoutListLandscape, this.bookshelfLayoutListLandscape);
    values.set(PreferKey.bookshelfFolderLayoutModePortrait, this.bookshelfFolderLayoutModePortrait);
    values.set(PreferKey.bookshelfFolderLayoutGridPortrait, this.bookshelfFolderLayoutGridPortrait);
    values.set(PreferKey.bookshelfFolderLayoutModeLandscape, this.bookshelfFolderLayoutModeLandscape);
    values.set(PreferKey.bookshelfFolderLayoutGridLandscape, this.bookshelfFolderLayoutGridLandscape);
    values.set(PreferKey.bookshelfFolderLayoutListPortrait, this.bookshelfFolderLayoutListPortrait);
    values.set(PreferKey.bookshelfFolderLayoutListLandscape, this.bookshelfFolderLayoutListLandscape);
    values.set(PreferKey.bookshelfGridLayout, this.bookshelfGridLayout);
    values.set(PreferKey.bookshelfLayoutCompact, this.bookshelfLayoutCompact);
    values.set(PreferKey.bookshelfListCoverCenter, this.bookshelfListCoverCenter);
    values.set(PreferKey.bookshelfListIntroBelowContent, this.bookshelfListIntroBelowContent);
    values.set(PreferKey.bookshelfShowDivider, this.bookshelfShowDivider);
    values.set(PreferKey.bookshelfTitleSmallFont, this.bookshelfTitleSmallFont);
    values.set(PreferKey.bookshelfTitleCenter, this.bookshelfTitleCenter);
    values.set(PreferKey.bookshelfTitleMaxLines, this.bookshelfTitleMaxLines);
    values.set(PreferKey.bookshelfCoverShadow, this.bookshelfCoverShadow);
    values.set(PreferKey.bookshelfCardColor, this.bookshelfCardColor);
    values.set(PreferKey.bookshelfCardColorDark, this.bookshelfCardColorDark);
    values.set(PreferKey.bookshelfGroupListStyle, this.bookshelfGroupListStyle);
    values.set(PreferKey.bookshelfGroupCoverCount, this.bookshelfGroupCoverCount);
    values.set(PreferKey.bookshelfListCoverWidth, this.bookshelfListCoverWidth);
    values.set(PreferKey.bookshelfGridCoverWidth, this.bookshelfGridCoverWidth);
    values.set(PreferKey.bookshelfGridFixedColumns, this.bookshelfGridFixedColumns);
    values.set(PreferKey.bookshelfGridFixedCoverWidth, this.bookshelfGridFixedCoverWidth);
    values.set(PreferKey.bookshelfSearchActionDirectToSearch, this.bookshelfSearchActionDirectToSearch);
    values.set(PreferKey.autoRefresh, this.autoRefreshBook);
    values.set(PreferKey.bookshelfSelectedGroupId, this.saveTabPosition);
    return values;
  }

  /** 上游 data class copy()：逐字段赋值（集合 / 对象引用共享，与上游浅拷贝一致）。 */
  clone(): BookshelfSettings {
    const copy: BookshelfSettings = new BookshelfSettings();
    copy.bookGroupStyle = this.bookGroupStyle;
    copy.hideEmptyGroups = this.hideEmptyGroups;
    copy.bookshelfSort = this.bookshelfSort;
    copy.bookshelfSortOrder = this.bookshelfSortOrder;
    copy.showUnread = this.showUnread;
    copy.showUnreadNew = this.showUnreadNew;
    copy.showTip = this.showTip;
    copy.showBookCount = this.showBookCount;
    copy.showLastUpdateTime = this.showLastUpdateTime;
    copy.showBookIntro = this.showBookIntro;
    copy.bookshelfShowIntro = this.bookshelfShowIntro;
    copy.bookshelfShowTag = this.bookshelfShowTag;
    copy.bookshelfShowCustomTags = this.bookshelfShowCustomTags;
    copy.bookshelfShowSourceTags = this.bookshelfShowSourceTags;
    copy.bookshelfShowWordCount = this.bookshelfShowWordCount;
    copy.bookshelfShowLatestChapter = this.bookshelfShowLatestChapter;
    copy.bookshelfIntroMaxLines = this.bookshelfIntroMaxLines;
    copy.showWaitUpCount = this.showWaitUpCount;
    copy.showBookshelfFastScroller = this.showBookshelfFastScroller;
    copy.shouldShowExpandButton = this.shouldShowExpandButton;
    copy.bookshelfRefreshingLimit = this.bookshelfRefreshingLimit;
    copy.bookshelfLayoutModePortrait = this.bookshelfLayoutModePortrait;
    copy.bookshelfLayoutGridPortrait = this.bookshelfLayoutGridPortrait;
    copy.bookshelfLayoutModeLandscape = this.bookshelfLayoutModeLandscape;
    copy.bookshelfLayoutGridLandscape = this.bookshelfLayoutGridLandscape;
    copy.bookshelfLayoutListPortrait = this.bookshelfLayoutListPortrait;
    copy.bookshelfLayoutListLandscape = this.bookshelfLayoutListLandscape;
    copy.bookshelfFolderLayoutModePortrait = this.bookshelfFolderLayoutModePortrait;
    copy.bookshelfFolderLayoutGridPortrait = this.bookshelfFolderLayoutGridPortrait;
    copy.bookshelfFolderLayoutModeLandscape = this.bookshelfFolderLayoutModeLandscape;
    copy.bookshelfFolderLayoutGridLandscape = this.bookshelfFolderLayoutGridLandscape;
    copy.bookshelfFolderLayoutListPortrait = this.bookshelfFolderLayoutListPortrait;
    copy.bookshelfFolderLayoutListLandscape = this.bookshelfFolderLayoutListLandscape;
    copy.bookshelfGridLayout = this.bookshelfGridLayout;
    copy.bookshelfLayoutCompact = this.bookshelfLayoutCompact;
    copy.bookshelfListCoverCenter = this.bookshelfListCoverCenter;
    copy.bookshelfListIntroBelowContent = this.bookshelfListIntroBelowContent;
    copy.bookshelfShowDivider = this.bookshelfShowDivider;
    copy.bookshelfTitleSmallFont = this.bookshelfTitleSmallFont;
    copy.bookshelfTitleCenter = this.bookshelfTitleCenter;
    copy.bookshelfTitleMaxLines = this.bookshelfTitleMaxLines;
    copy.bookshelfCoverShadow = this.bookshelfCoverShadow;
    copy.bookshelfCardColor = this.bookshelfCardColor;
    copy.bookshelfCardColorDark = this.bookshelfCardColorDark;
    copy.bookshelfGroupListStyle = this.bookshelfGroupListStyle;
    copy.bookshelfGroupCoverCount = this.bookshelfGroupCoverCount;
    copy.bookshelfListCoverWidth = this.bookshelfListCoverWidth;
    copy.bookshelfGridCoverWidth = this.bookshelfGridCoverWidth;
    copy.bookshelfGridFixedColumns = this.bookshelfGridFixedColumns;
    copy.bookshelfGridFixedCoverWidth = this.bookshelfGridFixedCoverWidth;
    copy.bookshelfSearchActionDirectToSearch = this.bookshelfSearchActionDirectToSearch;
    copy.autoRefreshBook = this.autoRefreshBook;
    copy.saveTabPosition = this.saveTabPosition;
    return copy;
  }
}

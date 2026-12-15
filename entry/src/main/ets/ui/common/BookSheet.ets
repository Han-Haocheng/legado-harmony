import { HdsListItemCard, SuffixButton } from '@kit.UIDesignKit';
import { BookChapter } from '../../data/entities/BookChapter';
import { Bookmark } from '../../data/entities/Bookmark';
import { BookMarking } from '../../data/entities/BookMarking';
import { BookMarkingCodec } from '../../data/BookMarkingCodec';
import { ConfigValue } from '../../help/config/ConfigPrefs';
import { AppConfigStore } from '../../help/config/AppConfigStore';
import { BookInfoBookUi, BookInfoSourceUi, BookInfoUiState } from '../book/info/BookInfoContract';
import { detailAuthorText, detailIntroText, detailRemarkText, detailSourceText } from '../book/info/detail/DetailBookText';
import { DetailHead } from '../book/info/detail/DetailHead';
import { DetailInfoRow } from '../book/info/detail/DetailInfoRow';
import { DetailMenuKeys, detailMenuLabel } from '../book/info/detail/DetailOverlays';
import { HosColors, HosOpacity, HosRadius, HosSizes, HosSpacing, HosType } from '../theme/HosTokens';
import { NavRow } from './settings/NavRow';
import { TocSheet } from './TocSheet';

/**
 * BookSheet —— 统一「书籍底栏」四标签（目录/书籍信息/书签/笔记；issue #284 用户令，
 * 2026-12-13 目录入口统一令的扩展：目录相关与书籍信息/书签/笔记收进同一个底栏）。
 *
 * 上游参照（UPSTREAM.lock pin 2e2c63c3）：
 *   - ui/book/read/sheet/ReaderBookSheet.kt#ReaderBookSheetTab（L115-120）：Information/Toc/
 *     Bookmarks/Marks 四页 sheet；Information 页 = ReaderBookInformation（L320-322，只读）、
 *     Toc = ReaderBookTocPage（L653-798）、Bookmarks = L1116、Marks = L1302。
 *   - ui/book/info/BookInfoScreen.kt：书籍信息内容真源（BookInfoHeader L1160 / BookInfoSummary L1575）。
 *
 * 承载形态：宿主用官方 bindSheet 半模态挂本组件（detents 两档官方值，见 TocSheet 头注释）。
 * 阅读页宿主：view/ReaderView.ets（菜单/快捷行拉起）；详情页宿主：ui/book/info/BookInfoRouteScreen.ets
 * （目录动作拉起）。两处拉起同一组件，打开默认标签=目录，记忆上次选中（AppConfigStore 持久化）。
 *
 * 数据面：props 传入，组件内不触 DB / AppModule（@Preview 可 mock）：
 *   - 目录标签 = ui/common/TocSheet 原样承载（章节列表唯一实现，reuse-index 族 tocSheet；
 *     #446 M1–M8：定位下移进菜单、字数/正倒序下移同排、展开/折叠所有卷纯 UI 态、
 *     一键缓存/TXT 目录规则经 onCacheAll/onTxtTocRule 出参待宿主接线）；
 *   - 书籍信息标签 = detail/** 共享件组装（DetailHead 作块首 + 进度徽标 + 5 条信息行
 *     [作者/书源+更换/简介/标签/备注] + 7 钮动作行 + detail/DetailOverlays 键面派生的
 *     「更多」菜单 + 底部「整页」升格入口；#424 §四 L1–L11 口径见 PORTING）；
 *   - 书签/笔记标签 = 行模型自 view/BookmarkSheet.ets / view/MarkingSheet.ets 迁入
 *     （读删走既有 bookmarks/markings 仓储，由宿主接线；原独立面板/独立页同 PR 删除，禁双实现）。
 * 持久化：上次选中标签存 AppConfigStore（键 book_sheet_last_tab，int 0-3；上游无对应键，
 * 属 issue #284 新增本地 UI 状态，不进 PreferKey/LocalPreferenceKeys 上游键空间，防生成器回写）。
 */

/** 四标签序：与上游 ReaderBookSheetTab 枚举序一致（Information/Toc/Bookmarks/Marks） */
export class BookSheetTab {
  static readonly INFO: number = 0;
  static readonly TOC: number = 1;
  static readonly BOOKMARK: number = 2;
  static readonly NOTE: number = 3;
  /** 标签总数（持久化值合法性上界） */
  static readonly COUNT: number = 4;
}

/** 上次选中标签的持久化键（AppConfigStore / settings 键空间；本端新增，无上游对应键） */
const LAST_TAB_KEY: string = 'book_sheet_last_tab';

/** 读上次选中标签：未初始化/未落过值/越界一律回默认=目录（issue #284：默认标签=目录） */
export function bookSheetLastTab(): number {
  if (!AppConfigStore.initialized) {
    return BookSheetTab.TOC;
  }
  const raw: ConfigValue | undefined = AppConfigStore.preferences.get(LAST_TAB_KEY);
  const tab: number = typeof raw === 'number' ? raw : BookSheetTab.TOC;
  return tab >= 0 && tab < BookSheetTab.COUNT ? tab : BookSheetTab.TOC;
}

/** 记上次选中标签（内存 overlay 立即生效，异步落盘；AppConfigStore 同款语义） */
export function saveBookSheetLastTab(tab: number): void {
  if (AppConfigStore.initialized) {
    AppConfigStore.putInt(LAST_TAB_KEY, tab);
  }
}

/**
 * 书目投影真源 = ui/book/info/BookInfoContract.ets 的 BookInfoBookUi（详情页契约同模型）。
 * 旧 BookSheetBookInfo 已随本批删除（替换即删除，AGENTS.md §5.1）：同一字段面只许一处，
 * 宿主把实体（阅读页 Book / 详情整页 BookInfoBookUi）映射到该模型后传入。
 */

@Component
export struct BookSheet {
  /** 订阅应用内字号倍数（与 TocSheet 同款） */
  @StorageProp('appFontScale') appFontScale: number = 1;

  /** 当前标签（宿主拉起时传入：默认目录/记忆值/快捷行指定） */
  @Prop tab: number = BookSheetTab.TOC;
  /** 标签切换回调（宿主持久化记忆） */
  onTabChange: (tab: number) => void = (_tab: number) => {};

  // ---------------- 目录标签（TocSheet 既有契约原样透传） ----------------
  /** 完整章节列表（宿主已按正/倒序排好） */
  @Prop chapters: BookChapter[] = [];
  /** 当前阅读章 index（未开卷 -1） */
  @Prop durIndex: number = -1;
  /** 当前阅读章标题 */
  @Prop durTitle: string = '';
  onChapterClick: (index: number) => void = (_index: number) => {};
  onReverse: () => void = () => {};
  onRefresh: () => void = () => {};
  onLocate: () => void = () => {};

  // ---------------- 书籍信息标签（真源 = ui/book/info/**） ----------------
  /** 书目投影（BookInfoBookUi，详情页契约同模型） */
  @Prop bookInfo: BookInfoBookUi | null = null;
  /** 章节数（详情头「共 N 章」同源入参） */
  @Prop chapterCount: number = 0;
  /** 是否已在书架（更多菜单条件位 DetailMenuKeys.visible 的输入） */
  @Prop inBookshelf: boolean = true;
  /** 当前书源能力（null = 无源；更多菜单条件位输入） */
  @Prop bookSourceUi: BookInfoSourceUi | null = null;
  /** 删除前提醒开关（更多菜单文案翻转输入） */
  @Prop deleteAlertEnabled: boolean = true;
  /** 私密标记（更多菜单文案翻转输入） */
  @Prop bookPrivate: boolean = false;
  /** 标签行（#446 L8 新增）：Book.customTag 原文；宿主映射待接（空值经 DetailInfoRow 回退 '--'） */
  @Prop customTag: string = '';

  /** 目录页 #446 M2 一键缓存：透传 TocSheet.onCacheAll，宿主接 BatchCacheDownloadUseCase 链（待接线） */
  onCacheAll: () => void = () => {};
  /** 目录页 #446 M6 TXT 目录规则：透传 TocSheet.onTxtTocRule，宿主收底栏后进 ROUTE_TXT_TOC_RULE（待接线） */
  onTxtTocRule: () => void = () => {};

  /** 动作行 7 钮回调（阅读/目录/换源/分组/编辑信息/分享 + 「更多」菜单动作） */
  onInfoRead: () => void = () => {};
  onInfoToc: () => void = () => {};
  onInfoChangeSource: () => void = () => {};
  onInfoGroup: () => void = () => {};
  onInfoEditInfo: () => void = () => {};
  onInfoShare: () => void = () => {};
  /** 「更多」菜单项动作：键 = detail/DetailOverlays.ets 的 DetailMenuKeys（全量键 + 条件位同源） */
  onInfoMenuAction: (key: string) => void = (_key: string) => {};
  /** 「整页」升格入口是否展示（详情整页自身作宿主时无升格可言，传 false） */
  @Prop showFullDetailEntry: boolean = true;
  /** 底部「整页」升格入口 → ROUTE_BOOK_INFO（整页只作为升格目的地，导航栈不变） */
  onOpenFullDetail: () => void = () => {};

  // ---------------- 书签/笔记标签（读删走既有仓储，宿主接线） ----------------
  @Prop bookmarks: Bookmark[] = [];
  @Prop markings: BookMarking[] = [];
  /** 添加动作是否可见（阅读页宿主 true；详情页宿主无「当前章」语义，false 隐藏） */
  @Prop showAddActions: boolean = true;
  onBookmarkJump: (bm: Bookmark) => void = (_bm: Bookmark) => {};
  onBookmarkDelete: (bm: Bookmark) => void = (_bm: Bookmark) => {};
  onBookmarkAdd: () => void = () => {};
  onNoteJump: (marking: BookMarking) => void = (_marking: BookMarking) => {};
  onNoteDelete: (marking: BookMarking) => void = (_marking: BookMarking) => {};
  onNoteAdd: () => void = () => {};

  /** 书签过滤词（本地 chapterName/content 匹配，空串=不过滤） */
  @State bmQuery: string = '';
  /** 笔记过滤词（本地 chapterName/摘录/note 匹配，空串=不过滤） */
  @State noteQuery: string = '';
  private tabsController: TabsController = new TabsController();

  // ---------------- 展示 helper（自 view/BookmarkSheet.ets / MarkingSheet.ets 迁入） ----------------

  /** 两位数补零 */
  private pad2(value: number): string {
    return value < 10 ? '0' + value.toString() : value.toString();
  }

  /** 毫秒时间戳格式化为 yyyy-MM-dd HH:mm */
  private formatTime(time: number): string {
    const date: Date = new Date(time);
    const day: string = date.getFullYear().toString() + '-' + this.pad2(date.getMonth() + 1) + '-'
      + this.pad2(date.getDate());
    return day + ' ' + this.pad2(date.getHours()) + ':' + this.pad2(date.getMinutes());
  }

  /** 书签章节名；空时退回「第 N 章」（N 从 1 计） */
  private bmChapterLabel(bm: Bookmark): string {
    if (bm.chapterName.length > 0) {
      return bm.chapterName;
    }
    return '第 ' + (bm.chapterIndex + 1).toString() + ' 章';
  }

  /** 笔记章节名；chapterIndex 可空（上游 BookMarking.chapterIndex: Int?） */
  private noteChapterLabel(marking: BookMarking): string {
    if (marking.chapterName.length > 0) {
      return marking.chapterName;
    }
    const index: number = marking.chapterIndex === null ? 0 : marking.chapterIndex;
    return '第 ' + (index + 1).toString() + ' 章';
  }

  /** 笔记摘录正文（anchorJson.selectedText） */
  private noteExcerpt(marking: BookMarking): string {
    return BookMarkingCodec.anchorText(marking);
  }

  private lower(text: string): string {
    return text.trim().toLowerCase();
  }

  /** 书签过滤：chapterName + content */
  private bmMatch(bm: Bookmark): boolean {
    const q: string = this.lower(this.bmQuery);
    if (q.length === 0) {
      return true;
    }
    return this.bmChapterLabel(bm).toLowerCase().indexOf(q) >= 0
      || bm.content.toLowerCase().indexOf(q) >= 0;
  }

  /** 笔记过滤：chapterName + 摘录 + 笔记正文 */
  private noteMatch(marking: BookMarking): boolean {
    const q: string = this.lower(this.noteQuery);
    if (q.length === 0) {
      return true;
    }
    return this.noteChapterLabel(marking).toLowerCase().indexOf(q) >= 0
      || this.noteExcerpt(marking).toLowerCase().indexOf(q) >= 0
      || marking.note.toLowerCase().indexOf(q) >= 0;
  }

  /** 渲染前过滤（ForEach 源不做条件渲染；@State query / @Prop 数组变化都会触发重算） */
  private filteredBookmarks(): Bookmark[] {
    return this.bookmarks.filter((bm: Bookmark): boolean => this.bmMatch(bm));
  }

  private filteredMarkings(): BookMarking[] {
    return this.markings.filter((marking: BookMarking): boolean => this.noteMatch(marking));
  }

  // ---------------- 四个标签内容 ----------------

  @Builder
  private infoTab() {
    Column() {
      Scroll() {
        Column({ space: HosSpacing.sm }) {
          // L1–L2 头部 = detail/** 共享 DetailHead（封面/书名），与详情整页同一个件（禁第二套头实现）
          DetailHead({
            book: this.bookInfo,
            chapterCount: this.chapterCount,
            isTocLoading: false,
            onIntent: (): void => {
            }
          })
          // L3 进度徽标（#446 新增；DetailHead 为三宿主共享件、本卡写域外，徽标按头部块第三元素落位）
          this.infoProgressBadge()
          // L5 作者
          DetailInfoRow({ label: '作者', value: detailAuthorText(this.bookInfo) })
          // L6 书源 + 行内「更换」按钮（#446 新增；动作复用 onInfoChangeSource 单源）
          this.infoSourceRow()
          // L7 简介
          DetailInfoRow({ label: '简介', value: detailIntroText(this.bookInfo) })
          // L8 标签（#446 新增；数据面 Book.customTag，宿主映射待接，空值回退 '--'）
          DetailInfoRow({ label: '标签', value: this.customTag })
          // L9 备注（#446 下移：简介/标签之后，不删）
          DetailInfoRow({ label: '备注', value: detailRemarkText(this.bookInfo) })
          // L10 动作行 7 钮（#446 下移，不删）：阅读/目录/换源/分组/编辑信息/分享/更多
          this.infoActionRow()
        }
        .width('100%')
        .padding({ left: HosSpacing.lg, right: HosSpacing.lg, top: HosSpacing.md, bottom: HosSpacing.md })
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Auto)
      .align(Alignment.Top)

      // 底部「整页」升格入口（独立详情页只作为升格目的地；导航栈不变）
      if (this.showFullDetailEntry) {
        Column() {
          this.openFullDetailEntry()
        }
        .width('100%')
        .padding({ left: HosSpacing.lg, right: HosSpacing.lg, bottom: HosSpacing.md })
      }
    }
    .width('100%')
    .height('100%')
  }

  /**
   * L3 进度徽标（#424 §4.2）：HDS 无徽标容器件（kit 导出清单仅 HdsListItemCard 的
   * Prefix/SuffixBadge 列表项红点槽，语义不符），自研 Text + radius + border。
   * 取值 = 上游徽标口径（章节序号/总章数：(durChapterIndex ?: -1)+1 / totalChapterNum，
   * total<=0 显示 '--'，ReaderBookSheet.kt:378-379/:439）；durIndex 为宿主实时传入的当前章，
   * 换章即随 @Prop 刷新（阅读页宿主 durIndex=chapterIndex 实时值）。
   */
  @Builder
  private infoProgressBadge() {
    Text(this.progressBadgeText())
      .fontSize(HosType.caption)
      .fontWeight(FontWeight.Medium)
      .fontColor(HosColors.textSecondary)
      .padding({ left: HosSpacing.sm, right: HosSpacing.sm, top: HosSpacing.xs, bottom: HosSpacing.xs })
      .borderRadius(HosRadius.icon)
      .border({ width: 1, color: HosColors.separator })
      .backgroundColor(HosColors.surfaceContainerLow)
      .accessibilityText('阅读进度 ' + this.progressBadgeText())
  }

  /** 徽标文案：total = chapterCount（0 退 bookInfo.totalChapterNum）；total<=0 → '--'；未开卷 durIndex=-1 → 0 */
  private progressBadgeText(): string {
    const total: number = this.chapterCount > 0 ? this.chapterCount
      : (this.bookInfo !== null ? this.bookInfo.totalChapterNum : 0);
    if (total <= 0) {
      return '--';
    }
    return (this.durIndex + 1).toString() + ' / ' + total.toString();
  }

  /** 书源行展示值（DetailInfoRow 同款空值回退；本行因需行内按钮直组 HdsListItemCard） */
  private sourceValueText(): string {
    const source: string = detailSourceText(this.bookInfo);
    return source.length > 0 ? source : '--';
  }

  /** L6 书源行（保留）+ 行内「更换」按钮（#446 新增）：SuffixButton 官方槽位，动作复用 onInfoChangeSource 单源 */
  @Builder
  private infoSourceRow() {
    HdsListItemCard({
      textItem: {
        primaryText: { text: '书源' },
        secondaryText: { text: this.sourceValueText() }
      },
      suffixItem: new SuffixButton({
        text: '更换',
        onClick: (): void => {
          this.onInfoChangeSource();
        },
        buttonId: 'info_source_change',
        accessibilityOptions: {
          accessibilityText: '更换书源'
        }
      }),
      accessibilityOptions: {
        accessibilityText: '书源，' + this.sourceValueText()
      }
    })
  }

  /**
   * 动作行 7 钮（上游详情页 ActionRow 的并入面）。横向可滚：7 钮在手机宽度内放不下。
   * 承载形态自建说明见 ui/book/info/PORTING.md notPorted：HDS 侧只有图标型 HdsActionBar
   * （ActionBarButtonOptions 仅 baseIcon/altIcon，无文案钮），本 SDK 无 HdsButton。
   */
  @Builder
  private infoActionRow() {
    Scroll() {
      Row({ space: HosSpacing.sm }) {
        this.infoActionButton('阅读', true, (): void => {
          this.onInfoRead();
        })
        this.infoActionButton('目录', false, (): void => {
          this.onInfoToc();
        })
        this.infoActionButton('换源', false, (): void => {
          this.onInfoChangeSource();
        })
        this.infoActionButton('分组', false, (): void => {
          this.onInfoGroup();
        })
        this.infoActionButton('编辑信息', false, (): void => {
          this.onInfoEditInfo();
        })
        this.infoActionButton('分享', false, (): void => {
          this.onInfoShare();
        })
        this.infoMoreButton()
      }
      .width('100%')
      .justifyContent(FlexAlign.Start)
      .padding({ top: HosSpacing.md })
    }
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .width('100%')
  }

  @Builder
  private infoActionButton(label: string, emphasize: boolean, onAction: () => void) {
    Button() {
      Text(label)
        .fontSize(HosType.body3)
        .fontColor(emphasize ? HosColors.onEmphasize : HosColors.textPrimary)
    }
    .type(ButtonType.Capsule)
    .backgroundColor(emphasize ? HosColors.emphasize : HosColors.componentNormal)
    .constraintSize({ minWidth: 88 })
    .height(36)
    .accessibilityText(label)
    .onClick(() => {
      onAction();
    })
  }

  /** 「更多」钮：菜单项由 detail/DetailOverlays.ets 键面单源派生（禁止第二套菜单实现） */
  @Builder
  private infoMoreButton() {
    Button() {
      Text('更多')
        .fontSize(HosType.body3)
        .fontColor(HosColors.textPrimary)
    }
    .type(ButtonType.Capsule)
    .backgroundColor(HosColors.componentNormal)
    .constraintSize({ minWidth: 88 })
    .height(36)
    .accessibilityText('更多')
    .bindMenu(this.infoMenuElements())
  }

  /**
   * 「更多」菜单项数组 = DetailMenuKeys.ALL 全量键过 DetailMenuKeys.visible 条件位。
   * 键面/条件位/文案全部取自 detail/DetailOverlays.ets 单源（本地书多出 SYNC_REMOTE/UPLOAD 两条）。
   */
  private infoMenuElements(): MenuElement[] {
    const state: BookInfoUiState = this.infoMenuState();
    const keys: string[] = DetailMenuKeys.ALL;
    const out: MenuElement[] = [];
    for (let i: number = 0; i < keys.length; i++) {
      const key: string = keys[i];
      if (!DetailMenuKeys.visible(key, state)) {
        continue;
      }
      out.push({
        value: detailMenuLabel(key, state),
        action: (): void => {
          this.onInfoMenuAction(key);
        }
      });
    }
    return out;
  }

  /** 菜单条件位/文案的输入快照（BookInfoUiState 同模型，只填本面板有真值的字段） */
  private infoMenuState(): BookInfoUiState {
    const state: BookInfoUiState = new BookInfoUiState();
    state.book = this.bookInfo;
    state.inBookshelf = this.inBookshelf;
    state.bookSourceUi = this.bookSourceUi;
    state.deleteAlertEnabled = this.deleteAlertEnabled;
    state.bookPrivate = this.bookPrivate;
    return state;
  }

  /** 底部「整页」升格入口：复用 ui/common 既有 HDS 导航行 NavRow（不另造行件） */
  @Builder
  private openFullDetailEntry() {
    NavRow({
      title: '整页',
      description: '打开完整书籍详情页',
      onClickAction: (): void => {
        this.onOpenFullDetail();
      }
    })
  }

  @Builder
  private tocTab() {
    TocSheet({
      chapters: this.chapters,
      durIndex: this.durIndex,
      durTitle: this.durTitle,
      isLocal: this.bookInfo !== null && this.bookInfo.isLocal,
      onChapterClick: (index: number): void => {
        this.onChapterClick(index);
      },
      onReverse: (): void => {
        this.onReverse();
      },
      onRefresh: (): void => {
        this.onRefresh();
      },
      onLocate: (): void => {
        this.onLocate();
      },
      onCacheAll: (): void => {
        this.onCacheAll();
      },
      onTxtTocRule: (): void => {
        this.onTxtTocRule();
      },
      onMenuAction: (key: string): void => {
        // #446 M7 拆分超长章节：键面 DetailMenuKeys 单源，宿主经既有 onInfoMenuAction 分派（三宿主已接线）
        this.onInfoMenuAction(key);
      }
    })
  }

  /** 空态占位（官方列表规范空态口径，与 TocSheet 空态同款） */
  @Builder
  private listEmpty(hint: string) {
    Column() {
      Text(hint)
        .fontSize(HosType.body2)
        .fontColor(HosColors.textTertiary)
    }
    .width('100%')
    .constraintSize({ minHeight: 120 })
    .justifyContent(FlexAlign.Center)
  }

  /** 添加动作文字位（showAddActions=false 时不渲染；搜索框在各标签内联 $$ 绑定各自 @State） */
  @Builder
  private addActionText(addLabel: string, onAdd: () => void) {
    if (this.showAddActions) {
      Text(addLabel)
        .fontSize(HosType.body3)
        .fontColor(HosColors.emphasize)
        .padding({ left: HosSpacing.sm, right: HosSpacing.xs, top: HosSpacing.sm, bottom: HosSpacing.sm })
        .accessibilityText(addLabel)
        .onClick(() => {
          onAdd();
        })
    }
  }

  /** 书签行卡片（自 view/BookmarkSheet.ets 迁入；抽 @Builder 使嵌套变浅，同 TocSheet.tocRow 口径） */
  @Builder
  private bmRow(bm: Bookmark) {
    Column({ space: 4 }) {
      Row() {
        Text(this.bmChapterLabel(bm))
          .fontSize(HosType.body2)
          .fontWeight(FontWeight.Medium)
          .fontColor(HosColors.textPrimary)
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.formatTime(bm.time))
          .fontSize(HosType.caption)
          .fontColor(HosColors.textTertiary)
      }
      .width('100%')
      Text(bm.content.length > 0 ? bm.content : '（无摘录）')
        .fontSize(HosType.caption)
        .fontColor(HosColors.textSecondary)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ top: HosSpacing.sm, bottom: HosSpacing.sm })
    .onClick(() => {
      this.onBookmarkJump(bm);
    })
    .gesture(LongPressGesture().onAction(() => {
      this.confirmDelete('删除书签', '确定删除「' + this.bmChapterLabel(bm) + '」的书签吗？', (): void => {
        this.onBookmarkDelete(bm);
      });
    }))
  }

  /** 笔记行卡片（自 view/MarkingSheet.ets 迁入；摘录 + 可选笔记正文，跳转/长按删除同书签行） */
  @Builder
  private noteRow(marking: BookMarking) {
    Column({ space: 4 }) {
      Row() {
        Text(this.noteChapterLabel(marking))
          .fontSize(HosType.body2)
          .fontWeight(FontWeight.Medium)
          .fontColor(HosColors.textPrimary)
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.formatTime(marking.createdAt))
          .fontSize(HosType.caption)
          .fontColor(HosColors.textTertiary)
      }
      .width('100%')
      Text(this.noteExcerpt(marking).length > 0 ? this.noteExcerpt(marking) : '（无摘录）')
        .fontSize(HosType.body3)
        .fontColor(this.noteExcerpt(marking).length > 0 ? HosColors.textPrimary : HosColors.textTertiary)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
      if (marking.note.length > 0) {
        Text('笔记：' + marking.note)
          .fontSize(HosType.caption)
          .fontColor(HosColors.textSecondary)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ top: HosSpacing.sm, bottom: HosSpacing.sm })
    .onClick(() => {
      this.onNoteJump(marking);
    })
    .gesture(LongPressGesture().onAction(() => {
      this.confirmDelete('删除划线', '确定删除「' + this.noteChapterLabel(marking) + '」的划线吗？', (): void => {
        this.onNoteDelete(marking);
      });
    }))
  }

  /** 删除二次确认（同 view/BookmarkSheet 旧弹窗写法；删除不可撤销） */
  private confirmDelete(title: string, message: string, onDelete: () => void): void {
    const params: AlertDialogParamWithButtons = {
      title: title,
      message: message,
      autoCancel: true,
      primaryButton: {
        value: '取消',
        action: () => {
        }
      },
      secondaryButton: {
        value: '删除',
        fontColor: HosColors.warning,
        action: () => {
          onDelete();
        }
      }
    };
    this.getUIContext().showAlertDialog(params);
  }

  @Builder
  private bookmarkTab() {
    Column() {
      // L1 搜索框（独占一行）：官方 Search（与 TocSheet 同源；docs/ui-baseline.md §3.5 明禁 TextInput 搭搜索框）
      Row() {
        Search({ value: $$this.bmQuery, placeholder: '搜索书签' })
          .layoutWeight(1)
          .height(HosSizes.touchTarget)
          .backgroundColor(HosColors.textFieldBackground)
          .borderRadius(HosRadius.textField)
          .accessibilityText('搜索书签')
      }
      .width('100%')
      .padding({ left: HosSpacing.lg, right: HosSpacing.lg, top: HosSpacing.sm, bottom: HosSpacing.sm })
      // L2 功能按钮占位（禁用态，裁决 8a：内容未定，不接导出）+ L4 添加书签（下移并入占位旁）
      Row({ space: HosSpacing.sm }) {
        Button() {
          Text('功能')
            .fontSize(HosType.body3)
            .fontColor(HosColors.textPrimary)
        }
        .type(ButtonType.Capsule)
        .height(HosSizes.touchTarget)
        .constraintSize({ minWidth: HosSizes.touchTarget })
        .backgroundColor(HosColors.componentNormal)
        .padding({ left: HosSpacing.md, right: HosSpacing.md })
        .enabled(false)
        .opacity(HosOpacity.disabled)
        .accessibilityText('功能（暂未开放）')
        this.addActionText('添加书签', (): void => {
          this.onBookmarkAdd();
        })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .padding({ left: HosSpacing.lg, right: HosSpacing.lg, bottom: HosSpacing.sm })
      // L3 书签列表 + 空态（保留）
      if (this.filteredBookmarks().length === 0) {
        this.listEmpty(this.bmQuery.length > 0 ? '没有匹配的书签' : '还没有书签')
      } else {
        List() {
          ForEach(this.filteredBookmarks(), (bm: Bookmark) => {
            ListItem() {
              this.bmRow(bm)
            }
          }, (bm: Bookmark) => bm.time.toString() + '|' + bm.chapterName + '|' + bm.content)
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Auto)
        .divider({
          strokeWidth: 0.5,
          color: HosColors.separator,
          startMargin: HosSpacing.lg,
          endMargin: HosSpacing.lg
        })
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  private noteTab() {
    Column() {
      Row() {
        TextInput({ text: $$this.noteQuery, placeholder: '搜索笔记' })
          .layoutWeight(1)
          .height(36)
          .backgroundColor(HosColors.textFieldBackground)
          .borderRadius(HosRadius.textField)
          .padding({ left: HosSpacing.lg, right: HosSpacing.lg })
        this.addActionText('划线本章', (): void => {
          this.onNoteAdd();
        })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .padding({ left: HosSpacing.lg, right: HosSpacing.lg, top: HosSpacing.sm, bottom: HosSpacing.sm })
      if (this.filteredMarkings().length === 0) {
        this.listEmpty(this.noteQuery.length > 0 ? '没有匹配的笔记' : '还没有划线笔记')
      } else {
        List() {
          ForEach(this.filteredMarkings(), (marking: BookMarking) => {
            ListItem() {
              this.noteRow(marking)
            }
          }, (marking: BookMarking) => marking.id + '|' + marking.chapterName + '|' + this.noteExcerpt(marking) + '|' + marking.note)
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Auto)
        .divider({
          strokeWidth: 0.5,
          color: HosColors.separator,
          startMargin: HosSpacing.lg,
          endMargin: HosSpacing.lg
        })
      }
    }
    .width('100%')
    .height('100%')
  }

  build() {
    Column() {
      Tabs({ barPosition: BarPosition.Start, index: this.tab, controller: this.tabsController }) {
        TabContent() {
          this.infoTab()
        }
        .tabBar('书籍信息')

        TabContent() {
          this.tocTab()
        }
        .tabBar('目录')

        TabContent() {
          this.bookmarkTab()
        }
        .tabBar('书签')

        TabContent() {
          this.noteTab()
        }
        .tabBar('笔记')
      }
      .barMode(BarMode.Fixed)
      .onChange((index: number) => {
        this.onTabChange(index);
      })
      .layoutWeight(1)
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .backgroundColor(HosColors.dialogBackground)
  }
}

// ------------------------------ 预览（@Preview 专段；mock 数据，不依赖 AppModule） ------------------------------

function previewSheetChapters(): BookChapter[] {
  const out: BookChapter[] = [];
  out.push(new BookChapter('/book/vol1', '第一卷 起源', true, 0));
  for (let i: number = 1; i <= 19; i++) {
    out.push(new BookChapter(`/book/c${i}`, `第${i}章 示例章节标题`, false, 0, '/book', '/book', i));
  }
  return out;
}

function previewBookmark(): Bookmark {
  const bm: Bookmark = new Bookmark();
  bm.time = 1765000000000;
  bm.chapterIndex = 4;
  bm.chapterName = '第5章 示例章节标题';
  bm.content = '示例书签摘录文本';
  return bm;
}

function previewMarking(): BookMarking {
  const marking: BookMarking = new BookMarking();
  marking.id = 'demo-1';
  marking.createdAt = 1765000000000;
  marking.chapterIndex = 4;
  marking.chapterName = '第5章 示例章节标题';
  marking.anchorJson = JSON.stringify({ chapterIndex: 4, selectedText: '示例划线摘录文本' });
  marking.note = '示例笔记';
  return marking;
}

function previewBookInfo(): BookInfoBookUi {
  const info: BookInfoBookUi = new BookInfoBookUi();
  info.name = '诡秘之主';
  info.author = '爱潜水的乌贼';
  info.originName = '示例书源';
  info.intro = '这是一本示例书籍的简介文本，用于 @Preview 展示。';
  info.remark = '示例备注';
  info.durChapterTitle = '第5章 示例章节标题';
  info.totalChapterNum = 20;
  return info;
}

@Preview({ title: 'BookSheet', deviceType: 'phone', width: 1080, height: 2340, colorMode: 'light' })
@Component
struct BookSheetPreview {
  build() {
    Column() {
      BookSheet({
        tab: BookSheetTab.TOC,
        chapters: previewSheetChapters(),
        durIndex: 4,
        durTitle: '第5章 示例章节标题',
        chapterCount: 20,
        bookInfo: previewBookInfo(),
        bookmarks: [previewBookmark()],
        markings: [previewMarking()]
      })
    }
    .backgroundColor(HosColors.dialogBackground)
  }
}

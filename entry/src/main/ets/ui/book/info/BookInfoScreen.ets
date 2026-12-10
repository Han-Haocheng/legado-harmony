import { fileUri } from '@kit.CoreFileKit';
import { BookGroup } from '../../../data/entities/BookGroup';
import { BookSource } from '../../../data/entities/BookSource';
import { BookType } from '../../../constant/BookType';
import { SearchBook } from '../../../service/source/schedule/SourceScheduler';
import {
  BookInfoBookUi,
  BookInfoIntent,
  BookInfoIntentKind,
  BookInfoMenuAction,
  BookInfoSheetKind,
  BookInfoUiState
} from './BookInfoContract';
import { BookInfoViewModel } from './BookInfoViewModel';
import {
  BookInfoCoverSheet,
  BookInfoGroupSheet,
  BookInfoShelfDeleteSheet,
  BookInfoSourceSheet
} from './BookInfoSheets';
import { HosColors, HosType, HosRadius, HosSizes, HosShadow } from '../../theme/HosTokens';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

/** 无封面时的色块候选，与书架/详情页既有实现一致 */
const COVER_COLORS: string[] = ['#C0633F', '#4A7C8C', '#7A6BAE', '#5C8C5C', '#B2833F', '#A3556E'];
const TOP_BAR_HEIGHT: number = 52;

/**
 * 书籍详情页。上游：ui/book/info/BookInfoScreen.kt（2551 行）
 *
 * 页面骨架与上游一一对应：
 *   BookInfoTransparentTopAppBar + BookInfoTopBarActions + BookInfoOverflowMenu → 顶栏与菜单
 *   BookInfoBackdrop（封面取色背景）                                        → 顶部封面背景区
 *   BookInfoHeader（封面 / 书名 / 作者 / 书源 / 分类 / 最新章节）             → detailHeader
 *   BookInfoActions（阅读 / 书架 / 目录 / 换源）                             → detailActions
 *   BookInfoSummary（字数 / 章节 / 分组 / 最近更新）                          → detailSummary
 *   BookInfoIntro（简介）                                                   → detailIntro
 *   BookInfoSheets / BookInfoDialogs                                        → bindSheet + 备注弹层
 *
 * 未移植区块（上游有、本页没有，见页尾「未移植」卡片）：AI 角色/知识/事件、相关推荐、
 * 私密解锁、网页书文件与压缩包导入、书源变量编辑、简介 WebView（本页按纯文本渲染）。
 *
 * 组件形态说明：本组件不持有业务状态，state 由 BookInfoViewModel 持有，
 * 用 version 触发重建（@Prop 深拷贝会丢掉类实例原型，所以这里传 vm + version，
 * 与 ui/main 里各页面的写法保持一致）。
 */
@Component
export struct BookInfoScreen {
  @StorageProp('md3.revision') kitRevision: number = 0;
  vm: BookInfoViewModel | null = null;
  /** 每次 ViewModel 状态变化由宿主 +1，驱动本组件重建 */
  @Prop version: number = 0;
  @Prop theme: number = 0;
  onIntent: (intent: BookInfoIntent) => void = () => {};
  onBack: () => void = () => {};
  onSearchInSource: (sourceUrl: string, keyword: string) => Promise<SearchBook[]> =
    () => Promise.resolve(new Array<SearchBook>());

  /**
   * 取当前 ViewModel 快照。
   *
   * 第一行的 markVersion 不是摆设：vm 是普通成员（@Prop 深拷贝会丢类原型，见类注释），ArkUI
   * 观察不到它内部字段，只认「本帧 update 回调里读过的状态变量」。不在这里读一次 @Prop version，
   * 宿主把 version +1 之后本组件一个元素都不会重渲染——实测症状是详情页永远停在首帧：
   * initData 还没返回（book 为 null）时画的那一版空壳（封面「书」、「佚名 · 」、章节—、来源—，
   * 只有点「阅读」能跳走，因为跳转用的是 vm 里的真实 book），其余按钮全无反馈。
   */
  private state(): BookInfoUiState {
    BookInfoScreen.markVersion(this.version);
    if (this.vm === null) {
      return new BookInfoUiState();
    }
    return this.vm.snapshot();
  }

  /**
   * 只为在渲染帧里读一次 @Prop version、把调用方登记到 version 的依赖表上（函数体故意为空）。
   * 写成方法而不是 local 变量赋值，是为了不触发未使用变量告警，且让用途可检索。
   */
  private static markVersion(version: number): void {
  }

  private book(): BookInfoBookUi | null {
    return this.state().book;
  }

  private groups(): BookGroup[] {
    return this.vm === null ? [] : this.vm.groupsSnapshot();
  }

  private sources(): BookSource[] {
    return this.vm === null ? [] : this.vm.sourcesSnapshot();
  }

  // ---------------------------------------------------------------- 展示helper

  // 浅色/深色两档改由系统令牌表达（sys.color.* 自带 dark 分区，系统切深色时自动跟随），
  // 这里只保留护眼主题（theme === 2）这一显式例外：系统色板没有护眼绿档。
  private textColor(): ResourceColor {
    return this.theme === 2 ? '#2B3A2B' : KitTheme.scheme(this.kitRevision).onSurface;
  }

  private subColor(): ResourceColor {
    return this.theme === 2 ? '#5F6E5F' : KitTheme.scheme(this.kitRevision).onSurfaceVariant;
  }

  private bgColor(): ResourceColor {
    return this.theme === 2 ? '#CCE8CF' : KitTheme.scheme(this.kitRevision).background;
  }

  private cardColor(): ResourceColor {
    return this.theme === 2 ? '#DBEFDE' : KitTheme.scheme(this.kitRevision).surface;
  }

  /** 封面地址：本地缓存路径转 file URI，网络地址原样用 */
  private coverSource(): string {
    const book: BookInfoBookUi | null = this.book();
    if (book === null || book.coverPath === null || book.coverPath.length === 0) {
      return '';
    }
    if (book.coverPath.startsWith('http')) {
      return book.coverPath;
    }
    try {
      return fileUri.getUriFromPath(book.coverPath);
    } catch (err) {
      return '';
    }
  }

  private initial(): string {
    const book: BookInfoBookUi | null = this.book();
    if (book === null || book.name.length === 0) {
      return '书';
    }
    return book.name.substring(0, 1);
  }

  private coverColor(): string {
    const book: BookInfoBookUi | null = this.book();
    if (book === null) {
      return COVER_COLORS[0];
    }
    let hash: number = 0;
    for (let i: number = 0; i < book.name.length; i++) {
      hash = hash * 31 + book.name.charCodeAt(i);
    }
    return COVER_COLORS[Math.abs(hash) % COVER_COLORS.length];
  }

  private authorText(): string {
    const book: BookInfoBookUi | null = this.book();
    if (book === null || book.author.length === 0) {
      return '佚名';
    }
    return book.author;
  }

  private sourceText(): string {
    const book: BookInfoBookUi | null = this.book();
    if (book === null) {
      return '';
    }
    if (book.isLocal) {
      return '本地书籍';
    }
    return book.originName;
  }

  /** 是否本地书（本地书不能换源 / 没有书源可登录） */
  private isLocalBook(): boolean {
    const book: BookInfoBookUi | null = this.book();
    return book !== null && book.isLocal;
  }

  /** 备注展示文案 */
  private remarkText(): string {
    const book: BookInfoBookUi | null = this.book();
    if (book === null || book.remark === null || book.remark.length === 0) {
      return '无';
    }
    return book.remark;
  }

  /** 备注编辑初值 */
  private remarkDraftText(): string {
    const book: BookInfoBookUi | null = this.book();
    if (book === null || book.remark === null) {
      return '';
    }
    return book.remark;
  }

  /** 当前展示封面地址（自定义优先，由实体 displayCover 语义保证） */
  private currentCoverPath(): string {
    const book: BookInfoBookUi | null = this.book();
    if (book === null || book.coverPath === null) {
      return '';
    }
    return book.coverPath;
  }

  /** 当前分组（分组面板初值） */
  private currentGroup(): number {
    const book: BookInfoBookUi | null = this.book();
    return book === null ? 0 : book.group;
  }

  private currentName(): string {
    const book: BookInfoBookUi | null = this.book();
    return book === null ? '' : book.name;
  }

  /**
   * 章节数。读 UiState.chapterCount（书籍行列 + 本次读到的目录长度已在 ViewModel 里合并），
   * 不在渲染期直接读 book.totalChapterNum：本地书导入时该列常常是 0，而目录已经解析出来了。
   */
  private chapterCountText(): string {
    const count: number = this.state().chapterCount;
    if (count > 0) {
      return '共 ' + count.toString() + ' 章';
    }
    return '章节数未知';
  }

  private progressText(): string {
    const book: BookInfoBookUi | null = this.book();
    if (book === null) {
      return '';
    }
    if (book.durChapterTitle !== null && book.durChapterTitle.length > 0) {
      return '读到：' + book.durChapterTitle;
    }
    return '';
  }

  /**
   * 载体类型标签。本地书再按文件后缀细化（EPUB/PDF/UMD/MOBI/AZW3…）：
   * 上游 Book 没有 format 列，格式在导入解析侧；前端面只做展示，不碰解析，所以从 bookUrl 后缀读。
   */
  private typeText(): string {
    const book: BookInfoBookUi | null = this.book();
    if (book === null) {
      return '';
    }
    if ((book.type & BookType.audio) !== 0) {
      return '有声';
    }
    if ((book.type & BookType.image) !== 0) {
      return '漫画';
    }
    if ((book.type & BookType.video) !== 0) {
      return '视频';
    }
    if (book.isLocal) {
      return this.formatText(book.bookUrl);
    }
    return '文本';
  }

  /** 从 bookUrl 后缀取格式标签；认不出就回落「文本」 */
  private formatText(bookUrl: string): string {
    const lower: string = bookUrl.toLowerCase();
    const dot: number = lower.lastIndexOf('.');
    if (dot < 0) {
      return '文本';
    }
    const ext: string = lower.substring(dot);
    if (ext === '.epub') {
      return 'EPUB';
    }
    if (ext === '.pdf') {
      return 'PDF';
    }
    if (ext === '.umd') {
      return 'UMD';
    }
    if (ext === '.mobi') {
      return 'MOBI';
    }
    if (ext === '.azw3' || ext === '.azw') {
      return 'AZW3';
    }
    if (ext === '.cbz') {
      return 'CBZ';
    }
    if (ext === '.zip') {
      return '压缩包';
    }
    if (ext === '.txt') {
      return 'TXT';
    }
    return '文本';
  }

  private groupText(): string {
    const state: BookInfoUiState = this.state();
    if (state.groupNames !== null && state.groupNames.length > 0) {
      return state.groupNames;
    }
    return '无分组';
  }

  // ---------------------------------------------------------------- 菜单

  private menuItems(): MenuElement[] {
    const state: BookInfoUiState = this.state();
    const items: MenuElement[] = [];
    items.push({
      value: '编辑书籍信息',
      action: () => {
        this.onIntent(BookInfoIntent.menu(BookInfoMenuAction.EDIT));
      }
    });
    items.push({
      value: '刷新目录',
      action: () => {
        this.onIntent(BookInfoIntent.of(BookInfoIntentKind.REFRESH_BOOK));
      }
    });
    items.push({
      value: '换源',
      action: () => {
        this.onIntent(BookInfoIntent.of(BookInfoIntentKind.CHANGE_SOURCE_CLICK));
      }
    });
    items.push({
      value: '分享/复制书目',
      action: () => {
        this.onIntent(BookInfoIntent.menu(BookInfoMenuAction.SHARE));
      }
    });
    items.push({
      value: '复制书籍地址',
      action: () => {
        this.onIntent(BookInfoIntent.menu(BookInfoMenuAction.COPY_BOOK_URL));
      }
    });
    items.push({
      value: '复制目录地址',
      action: () => {
        this.onIntent(BookInfoIntent.menu(BookInfoMenuAction.COPY_TOC_URL));
      }
    });
    items.push({
      value: '清除章节缓存',
      action: () => {
        this.onIntent(BookInfoIntent.menu(BookInfoMenuAction.CLEAR_CACHE));
      }
    });
    items.push({
      value: state.book !== null && !state.book.isLocal ? '书源登录' : '书源登录（本地书无书源）',
      action: () => {
        this.onIntent(BookInfoIntent.menu(BookInfoMenuAction.LOGIN));
      }
    });
    items.push({
      value: state.book !== null && state.book.canUpdate ? '禁止更新目录' : '允许更新目录',
      action: () => {
        this.onIntent(BookInfoIntent.menu(BookInfoMenuAction.TOGGLE_CAN_UPDATE));
      }
    });
    items.push({
      value: state.book !== null && state.book.disableReadRecord ? '开启阅读记录' : '关闭阅读记录',
      action: () => {
        this.onIntent(BookInfoIntent.menu(BookInfoMenuAction.TOGGLE_READ_RECORD_DISABLED));
      }
    });
    items.push({
      value: state.deleteAlertEnabled ? '删除前不再提醒' : '删除前提醒',
      action: () => {
        this.onIntent(BookInfoIntent.menu(BookInfoMenuAction.TOGGLE_DELETE_ALERT));
      }
    });
    items.push({
      value: '置顶本书',
      action: () => {
        this.onIntent(BookInfoIntent.menu(BookInfoMenuAction.TOP));
      }
    });
    items.push({
      value: '阅读记录',
      action: () => {
        this.onIntent(BookInfoIntent.menu(BookInfoMenuAction.READ_RECORD));
      }
    });
    // 集成接线（agent-4）：上游「书籍知识」入口在编辑页的知识卡片里
    // （BookInfoEditScreen.kt:302-340，四个按钮：角色列表/角色网络/知识库/事件列表）；
    // 本端编辑页未移植，入口先落在详情页菜单，落到同一个知识页（页内再分角色/事件/知识）。
    items.push({
      value: '书籍知识',
      action: () => {
        this.onIntent(BookInfoIntent.openKnowledge());
      }
    });
    return items;
  }

  // ---------------------------------------------------------------- 组件

  @Builder
  topBar() {
    Row() {
      Text('返回')
        .width(56)
        .textAlign(TextAlign.Center)
        .fontSize(HosType.subtitle1)
        .fontColor(this.textColor())
        .padding({ top: 10, bottom: 10 })
        .accessibilityText('返回书架')
        .onClick(() => {
          this.onBack();
        })
      Text(this.book() === null ? '' : (this.book() as BookInfoBookUi).name)
        .layoutWeight(1)
        .textAlign(TextAlign.Center)
        .fontSize(HosType.subtitle1)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .fontColor(this.textColor())
      Text('菜单')
        .width(56)
        .textAlign(TextAlign.Center)
        .fontSize(HosType.subtitle1)
        .fontColor(this.textColor())
        .padding({ top: 10, bottom: 10 })
        .accessibilityText('更多操作')
        .bindMenu(this.menuItems())
    }
    .width('100%')
    .height(TOP_BAR_HEIGHT)
  }

  @Builder
  coverBlock() {
    Stack({ alignContent: Alignment.Center }) {
      if (this.coverSource().length > 0) {
        Image(this.coverSource())
          .width(104)
          .height(146)
          .borderRadius(KitTheme.radius.md)
          .objectFit(ImageFit.Cover)
          .alt('')
      } else {
        Text(this.initial())
          .fontSize(HosType.display)
          .fontColor(KitTheme.scheme(this.kitRevision).onPrimary)
          .width(104)
          .height(146)
          .textAlign(TextAlign.Center)
          .backgroundColor(this.coverColor())
          .borderRadius(KitTheme.radius.md)
      }
      if (this.state().isTocLoading) {
        LoadingProgress()
          .width(24)
          .height(24)
          .color(KitTheme.scheme(this.kitRevision).onPrimary)
      }
    }
    .width(104)
    .height(146)
    .borderRadius(KitTheme.radius.md)
    .shadow(HosShadow.card)
    .accessibilityText('封面')
    .onClick(() => {
      this.onIntent(BookInfoIntent.of(BookInfoIntentKind.COVER_CLICK));
    })
  }

  @Builder
  detailHeader() {
    Row({ space: 16 }) {
      this.coverBlock()

      Column({ space: KitTheme.spacing.sm }) {
        Text(this.book() === null ? '' : (this.book() as BookInfoBookUi).name)
          .fontSize(HosType.title3)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.textColor())
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .textAlign(TextAlign.Start)

        Text(this.authorText() + ' · ' + this.typeText())
          .fontSize(HosType.body2)
          .fontColor(this.subColor())
          .width('100%')
          .textAlign(TextAlign.Start)

        Text(this.sourceText())
          .fontSize(HosType.body3)
          .fontColor(this.subColor())
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .textAlign(TextAlign.Start)

        if (this.progressText().length > 0) {
          Text(this.progressText())
            .fontSize(HosType.body3)
            .fontColor(KitTheme.scheme(this.kitRevision).primary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
            .textAlign(TextAlign.Start)
        }

        Blank()
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .height(146)
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 8 })
  }

  /**
   * 动作行里的单个动作块。
   *
   * 载体用 Button：docs/ui-baseline.md §5.5 的设备实测结论是 Row + focusable(true) 在本 SDK 上
   * 不产生 TAB 停靠点，可交互块必须用 Button/ListItem/MenuItem 承载整块，并给 accessibilityText。
   * 尺寸全走 HosTokens；minHeight 取触控热区下限（HDS §2.3，40vp），比原来的 32vp 更耐点。
   */
  @Builder
  actionChip(label: string, enabled: boolean, onTap: () => void) {
    Button({ type: ButtonType.Normal, stateEffect: false }) {
      Text(label)
        .fontSize(HosType.body2)
        .fontColor(enabled ? KitTheme.scheme(this.kitRevision).onPrimary : KitTheme.scheme(this.kitRevision).outline)
        .maxLines(1)
    }
    .backgroundColor(enabled ? KitTheme.scheme(this.kitRevision).primary : HosColors.componentNormal)
    .borderRadius(HosRadius.card)
    .padding({ left: KitTheme.spacing.sm, right: KitTheme.spacing.sm, top: KitTheme.spacing.md, bottom: KitTheme.spacing.md })
    .constraintSize({ minHeight: HosSizes.touchTarget })
    .margin({ right: KitTheme.spacing.sm, bottom: KitTheme.spacing.xs })
    .accessibilityText(label)
    .onClick(() => {
      onTap();
    })
  }

  /**
   * 动作行：阅读 / 加入书架 / 目录 / 换源 / 分组。
   *
   * 上游形态（BookInfoScreen.kt:1477-1533）：fillMaxWidth 的单行 Row + 4 个 weight(1f) 的
   * BookInfoActionCard（:1536-1572，图标 + 最多 2 行标签），左右 16dp、间距 8dp，**不滚动也不换行**；
   * 上游的「分组」不是独立按钮，而是长按书架卡触发（:1503 onLongClick = onGroupClick）。
   *
   * 本端缺陷（2026-12-01 设备实测，1256px / 3.5 = 360vp 屏）：原实现是单行 Row + 5 个自适应宽 chip，
   * 内容宽只有 328vp，五个 chip 合计约 342vp（「已入架」态），第 5 个「分组」被右边界裁掉约 13vp，
   * 裁切区也点不到。本端比上游多两个动作（阅读、分组各占一个 chip），单行等分会在 360vp 上把
   * 4 字标签压成 1 字/行，因此保留上游「单行优先」的形态、用 Flex 换行兜底：
   * 默认字体一行放得下（约 288vp），系统字体放大后自动折行，不裁、不丢、全部可点。
   */
  @Builder
  detailActions() {
    Flex({ wrap: FlexWrap.Wrap }) {
      this.actionChip('阅读', true, () => {
        this.onIntent(BookInfoIntent.of(BookInfoIntentKind.READ_CLICK));
      })
      this.actionChip(this.state().inBookshelf ? '已入架' : '加入书架', true, () => {
        this.onIntent(BookInfoIntent.of(BookInfoIntentKind.SHELF_CLICK));
      })
      this.actionChip('目录', this.state().hasChapters, () => {
        this.onIntent(BookInfoIntent.of(BookInfoIntentKind.TOC_CLICK));
      })
      this.actionChip('换源', !this.isLocalBook(), () => {
        this.onIntent(BookInfoIntent.of(BookInfoIntentKind.CHANGE_SOURCE_CLICK));
      })
      this.actionChip('分组', true, () => {
        this.onIntent(BookInfoIntent.of(BookInfoIntentKind.GROUP_CLICK));
      })
    }
    .width('100%')
    .padding({ left: KitTheme.spacing.lg, right: KitTheme.spacing.lg, top: KitTheme.spacing.md })
  }

  /**
   * 本地书源文件读不到的显式状态（备份恢复只带回书籍行）。
   * 不伪造目录/正文：这里只说明「为什么读不了」和「怎么办」。
   */
  @Builder
  localFileMissingNote() {
    Column({ space: KitTheme.spacing.xs }) {
      Text('本地文件缺失')
        .fontSize(HosType.body2)
        .fontWeight(FontWeight.Medium)
        .fontColor(HosColors.warning)
        .width('100%')
        .textAlign(TextAlign.Start)
      Text('这本书只剩书架记录，源文件已不在本机（备份恢复不携带书籍文件）。'
        + '重新导入同一个文件即可接着读，分组与进度会接回原记录。')
        .fontSize(HosType.caption)
        .fontColor(this.subColor())
        .width('100%')
        .textAlign(TextAlign.Start)
    }
    .width('100%')
    .padding(12)
    .margin({ left: 16, right: 16, top: 12 })
    .borderRadius(HosRadius.card)
    .backgroundColor(KitTheme.scheme(this.kitRevision).errorContainer)
    .border({ width: 1, color: KitTheme.scheme(this.kitRevision).outlineVariant })
  }

  @Builder
  summaryCell(label: string, value: string) {
    Column({ space: KitTheme.spacing.xs }) {
      Text(label)
        .fontSize(HosType.caption)
        .fontColor(this.subColor())
        .width('100%')
        .textAlign(TextAlign.Start)
      Text(value.length > 0 ? value : '—')
        .fontSize(HosType.body2)
        .fontColor(this.textColor())
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
        .textAlign(TextAlign.Start)
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  detailIntro() {
    Column({ space: KitTheme.spacing.sm }) {
      Row() {
        Text('简介')
          .fontSize(HosType.subtitle1)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.textColor())
        Blank()
        Text('编辑备注')
          .fontSize(HosType.body3)
          .fontColor(KitTheme.scheme(this.kitRevision).primary)
          .accessibilityText('编辑备注')
          .onClick(() => {
            this.onIntent(BookInfoIntent.of(BookInfoIntentKind.REMARK_CLICK));
          })
      }
      .width('100%')

      Text(this.state().introText.length > 0 ? this.state().introText : '暂无简介')
        .fontSize(HosType.body2)
        .lineHeight(20)
        .fontColor(this.state().introText.length > 0 ? this.textColor() : this.subColor())
        .width('100%')
        .textAlign(TextAlign.Start)
    }
    .width('100%')
    .padding(12)
    .backgroundColor(this.cardColor())
    .borderRadius(HosRadius.card)
    .margin({ left: 16, right: 16 })
  }

  /** 明确写出这一页还没搬过来的上游区块，避免用户以为功能丢了 */
  @Builder
  notPortedNote() {
    Column({ space: KitTheme.spacing.xs }) {
      Text('本页尚未移植的上游区块')
        .fontSize(HosType.body3)
        .fontColor(this.subColor())
        .width('100%')
        .textAlign(TextAlign.Start)
      Text('角色 / 知识 / 事件（AI 侧）、相关推荐、私密解锁、网页书文件与压缩包导入、'
        + '书源变量编辑、简介 WebView 渲染（当前按纯文本展示）。')
        .fontSize(HosType.caption)
        .fontColor(this.subColor())
        .width('100%')
        .textAlign(TextAlign.Start)
    }
    .width('100%')
    .padding(12)
    .margin({ left: 16, right: 16, top: 12 })
    .borderRadius(HosRadius.card)
    .border({ width: 1, color: KitTheme.scheme(this.kitRevision).outlineVariant })
  }

  /** 备注编辑弹层（上游 BookInfoDialog.EditRemark 是 Material 对话框，这里用页内浮层） */
  @Builder
  remarkOverlay() {
    Column() {
      Column({ space: KitTheme.spacing.md }) {
        Text('编辑备注')
          .fontSize(HosType.subtitle1)
          .fontWeight(FontWeight.Medium)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          .width('100%')
        TextInput({
          placeholder: '备注（仅自己可见）',
          text: this.remarkDraftText()
        })
          .constraintSize({ minHeight: 44 })
          .onChange((value: string) => {
            this.remarkDraft = value;
          })
        Row({ space: KitTheme.spacing.md }) {
          Button('取消')
            .layoutWeight(1)
            .constraintSize({ minHeight: 42 })
            .backgroundColor(HosColors.componentNormal)
            .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
            .onClick(() => {
              this.onIntent(BookInfoIntent.of(BookInfoIntentKind.DISMISS_DIALOG));
            })
          Button('保存')
            .layoutWeight(1)
            .constraintSize({ minHeight: 42 })
            .onClick(() => {
              this.onIntent(BookInfoIntent.updateRemark(this.remarkDraft));
            })
        }
        .width('100%')
      }
      .width('86%')
      .padding(20)
      .backgroundColor(KitTheme.scheme(this.kitRevision).surface)
      .borderRadius(HosRadius.card)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor(HosColors.maskLight)
  }

  @State remarkDraft: string = '';

  @Builder
  remarkCell() {
    Column({ space: KitTheme.spacing.xs }) {
      Text('备注').fontSize(HosType.caption).fontColor(this.subColor()).width('100%').textAlign(TextAlign.Start)
      Text(this.remarkText().length > 0 ? this.remarkText() : '—')
        .fontSize(HosType.body2).fontColor(this.textColor()).width('100%').textAlign(TextAlign.Start)
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  sourceCell() {
    Column({ space: KitTheme.spacing.xs }) {
      Text('来源').fontSize(HosType.caption).fontColor(this.subColor()).width('100%').textAlign(TextAlign.Start)
      Text(this.sourceText().length > 0 ? this.sourceText() : '—')
        .fontSize(HosType.body2).fontColor(this.textColor()).width('100%').textAlign(TextAlign.Start)
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  groupCell() {
    Column({ space: KitTheme.spacing.xs }) {
      Text('分组').fontSize(HosType.caption).fontColor(this.subColor()).width('100%').textAlign(TextAlign.Start)
      Text(this.groupText().length > 0 ? this.groupText() : '—')
        .fontSize(HosType.body2).fontColor(this.textColor()).width('100%').textAlign(TextAlign.Start)
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  chapterCell() {
    Column({ space: KitTheme.spacing.xs }) {
      Text('章节').fontSize(HosType.caption).fontColor(this.subColor()).width('100%').textAlign(TextAlign.Start)
      Text(this.chapterCountText().length > 0 ? this.chapterCountText() : '—')
        .fontSize(HosType.body2).fontColor(this.textColor()).width('100%').textAlign(TextAlign.Start)
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Start)
  }

  build() {
    Stack() {
      Column() {
        this.topBar()

        Scroll() {
          Column() {
            this.detailHeader()
            this.detailActions()
            if (this.state().localFileMissing) {
              this.localFileMissingNote()
            }
            // 汇总四格拆成无参 @Builder（chapterCell/groupCell/sourceCell/remarkCell）：
            // 它们直接读 this.xxx()，不吃「按值传参」（实测那种写法停在首帧的「—」）。
            Column({ space: KitTheme.spacing.sm }) {
              Row() {
                this.chapterCell()
                this.groupCell()
              }
              .width('100%')
              Row() {
                this.sourceCell()
                this.remarkCell()
              }
              .width('100%')
            }
            .width('100%')
            .padding(12)
            .backgroundColor(this.cardColor())
            .borderRadius(HosRadius.card)
            .margin({ left: 16, right: 16, top: 12 })
            Column().height(8)
            this.detailIntro()
            this.notPortedNote()
            Column().height(80)
          }
          .width('100%')
        }
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .align(Alignment.Top)
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.bgColor())

      if (this.state().dialog === 1) {
        this.remarkOverlay()
      }
    }
    .width('100%')
    .height('100%')
    .bindSheet(this.state().sheet !== BookInfoSheetKind.NONE, this.sheetContent(), {
      height: this.sheetHeight(),
      dragBar: true,
      showClose: false,
      onDisappear: () => {
        this.onIntent(BookInfoIntent.of(BookInfoIntentKind.DISMISS_SHEET));
      }
    })
  }

  private sheetHeight(): number {
    if (this.state().sheet === BookInfoSheetKind.SOURCE_PICKER) {
      return 620;
    }
    if (this.state().sheet === BookInfoSheetKind.COVER_PICKER) {
      return 360;
    }
    if (this.state().sheet === BookInfoSheetKind.GROUP_PICKER) {
      return 420;
    }
    return 260;
  }

  @Builder
  sheetContent() {
    if (this.state().sheet === BookInfoSheetKind.GROUP_PICKER) {
      BookInfoGroupSheet({
        groups: this.groups(),
        currentGroup: this.currentGroup(),
        onConfirm: (groupId: number) => {
          this.onIntent(BookInfoIntent.selectGroup(groupId));
        },
        onDismiss: () => {
          this.onIntent(BookInfoIntent.of(BookInfoIntentKind.DISMISS_SHEET));
        }
      })
    } else if (this.state().sheet === BookInfoSheetKind.COVER_PICKER) {
      BookInfoCoverSheet({
        currentCover: this.currentCoverPath(),
        bookName: this.currentName(),
        onSelect: (coverUrl: string) => {
          this.onIntent(BookInfoIntent.selectCover(coverUrl));
        },
        onDismiss: () => {
          this.onIntent(BookInfoIntent.of(BookInfoIntentKind.DISMISS_SHEET));
        }
      })
    } else if (this.state().sheet === BookInfoSheetKind.SOURCE_PICKER) {
      BookInfoSourceSheet({
        sources: this.sources(),
        initialKeyword: this.currentName(),
        onSearch: (sourceUrl: string, keyword: string) => {
          return this.onSearchInSource(sourceUrl, keyword);
        },
        onReplace: (intent: BookInfoIntent) => {
          this.onIntent(intent);
        },
        onAddAsNewBook: (intent: BookInfoIntent) => {
          this.onIntent(intent);
        },
        onDismiss: () => {
          this.onIntent(BookInfoIntent.of(BookInfoIntentKind.DISMISS_SHEET));
        }
      })
    } else if (this.state().sheet === BookInfoSheetKind.SHELF_DELETE) {
      BookInfoShelfDeleteSheet({
        bookName: this.currentName(),
        deleteOriginal: this.state().deleteOriginal,
        onConfirm: (deleteOriginal: boolean) => {
          const intent: BookInfoIntent = BookInfoIntent.of(BookInfoIntentKind.SHELF_DELETE_CONFIRM);
          intent.deleteOriginal = deleteOriginal;
          this.onIntent(intent);
        },
        onDismiss: () => {
          this.onIntent(BookInfoIntent.of(BookInfoIntentKind.DISMISS_SHEET));
        }
      })
    }
  }
}
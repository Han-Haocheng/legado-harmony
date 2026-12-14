import { BookChapter } from '../../data/entities/BookChapter';
import { Bookmark } from '../../data/entities/Bookmark';
import { BookMarking } from '../../data/entities/BookMarking';
import { BookMarkingCodec } from '../../data/BookMarkingCodec';
import { ConfigValue } from '../../help/config/ConfigPrefs';
import { AppConfigStore } from '../../help/config/AppConfigStore';
import { HosColors, HosRadius, HosSpacing, HosType } from '../theme/HosTokens';
import { BookCoverView } from '../widget/components/BookCoverView';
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
 *   - 目录标签 = ui/common/TocSheet 原样承载（章节列表唯一实现，reuse-index 族 tocSheet）；
 *   - 书籍信息标签 = 迁移面裁剪版（封面/书名/作者/简介/进度/章节数；交互态动作行只有
 *     阅读/换源/编辑备注——编辑书籍信息/分组/分享仍留在详情页本体，裁剪口径见 PORTING）；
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
 * 书籍信息标签的展示模型：宿主从各自的实体（阅读页 Book / 详情页 BookInfoBookUi）映射出
 * 同一字段面，组件不感知宿主实体形状（两个宿主的实体类不同源，字段面收敛在这里）。
 */
export class BookSheetBookInfo {
  name: string = '';
  author: string = '';
  /** 书源展示名：本地书=「本地书籍」，在线书=originName（宿主映射，上游 getOriginName 语义） */
  sourceText: string = '';
  /** 封面（http 地址或本地缓存路径，BookCoverView 自适应两种） */
  coverPath: string = '';
  /** 简介纯文本（详情页宿主传 vm 的 introText 去标签版；阅读页宿主传 book.intro 原文） */
  intro: string = '';
  remark: string = '';
  /** 进度行（「读到：章节名」；空串=不显示） */
  progressText: string = '';
  /** 章节数行（「共 N 章」；空串=不显示） */
  chapterCountText: string = '';
}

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

  // ---------------- 书籍信息标签（迁移面裁剪版） ----------------
  @Prop bookInfo: BookSheetBookInfo = new BookSheetBookInfo();
  /** 交互态：true=显示 阅读/换源/编辑备注 动作行（详情页宿主）；false=只读（阅读页宿主，=上游 ReaderBookInformation） */
  @Prop infoInteractive: boolean = false;
  onInfoRead: () => void = () => {};
  onInfoChangeSource: () => void = () => {};
  onInfoEditRemark: () => void = () => {};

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
    Scroll() {
      Column({ space: HosSpacing.md }) {
        Row({ space: HosSpacing.md }) {
          BookCoverView({
            name: this.bookInfo.name,
            coverSource: this.bookInfo.coverPath,
            coverWidth: 84,
            coverHeight: 120
          })
          Column({ space: HosSpacing.xs }) {
            Text(this.bookInfo.name)
              .fontSize(HosType.subtitle1)
              .fontWeight(FontWeight.Bold)
              .fontColor(HosColors.textPrimary)
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
              .textAlign(TextAlign.Start)
            Text(this.bookInfo.author.length > 0 ? this.bookInfo.author : '佚名')
              .fontSize(HosType.body3)
              .fontColor(HosColors.textSecondary)
              .width('100%')
              .textAlign(TextAlign.Start)
            if (this.bookInfo.sourceText.length > 0) {
              Text(this.bookInfo.sourceText)
                .fontSize(HosType.caption)
                .fontColor(HosColors.textTertiary)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .width('100%')
                .textAlign(TextAlign.Start)
            }
            if (this.bookInfo.progressText.length > 0) {
              Text(this.bookInfo.progressText)
                .fontSize(HosType.caption)
                .fontColor(HosColors.emphasize)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .width('100%')
                .textAlign(TextAlign.Start)
            }
            if (this.bookInfo.chapterCountText.length > 0) {
              Text(this.bookInfo.chapterCountText)
                .fontSize(HosType.caption)
                .fontColor(HosColors.textTertiary)
                .width('100%')
                .textAlign(TextAlign.Start)
            }
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)

        Column({ space: HosSpacing.xs }) {
          Text('简介')
            .fontSize(HosType.body3)
            .fontWeight(FontWeight.Medium)
            .fontColor(HosColors.textPrimary)
            .width('100%')
            .textAlign(TextAlign.Start)
          Text(this.bookInfo.intro.length > 0 ? this.bookInfo.intro : '暂无简介')
            .fontSize(HosType.body3)
            .lineHeight(20)
            .fontColor(this.bookInfo.intro.length > 0 ? HosColors.textPrimary : HosColors.textTertiary)
            .width('100%')
            .textAlign(TextAlign.Start)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)

        if (this.bookInfo.remark.length > 0) {
          Text('备注：' + this.bookInfo.remark)
            .fontSize(HosType.caption)
            .fontColor(HosColors.textTertiary)
            .width('100%')
            .textAlign(TextAlign.Start)
        }

        if (this.infoInteractive) {
          // 动作行=迁移面裁剪：阅读/换源/编辑备注（编辑书籍信息/分组/分享仍在详情页本体）
          Row({ space: HosSpacing.sm }) {
            Button() {
              Text('阅读').fontSize(HosType.body3).fontColor(HosColors.onEmphasize)
            }
            .type(ButtonType.Capsule)
            .backgroundColor(HosColors.emphasize)
            .constraintSize({ minWidth: 88 })
            .height(36)
            .accessibilityText('继续阅读')
            .onClick(() => {
              this.onInfoRead();
            })
            Button() {
              Text('换源').fontSize(HosType.body3).fontColor(HosColors.textPrimary)
            }
            .type(ButtonType.Capsule)
            .backgroundColor(HosColors.componentNormal)
            .constraintSize({ minWidth: 88 })
            .height(36)
            .accessibilityText('换源')
            .onClick(() => {
              this.onInfoChangeSource();
            })
            Button() {
              Text('编辑备注').fontSize(HosType.body3).fontColor(HosColors.textPrimary)
            }
            .type(ButtonType.Capsule)
            .backgroundColor(HosColors.componentNormal)
            .constraintSize({ minWidth: 88 })
            .height(36)
            .accessibilityText('编辑备注')
            .onClick(() => {
              this.onInfoEditRemark();
            })
          }
          .width('100%')
          .justifyContent(FlexAlign.Start)
        }
      }
      .width('100%')
      .padding({ left: HosSpacing.lg, right: HosSpacing.lg, top: HosSpacing.md, bottom: HosSpacing.lg })
    }
    .layoutWeight(1)
    .width('100%')
    .scrollBar(BarState.Auto)
    .align(Alignment.Top)
  }

  @Builder
  private tocTab() {
    TocSheet({
      chapters: this.chapters,
      durIndex: this.durIndex,
      durTitle: this.durTitle,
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
      Row() {
        TextInput({ text: $$this.bmQuery, placeholder: '搜索书签' })
          .layoutWeight(1)
          .height(36)
          .backgroundColor(HosColors.textFieldBackground)
          .borderRadius(HosRadius.textField)
          .padding({ left: HosSpacing.lg, right: HosSpacing.lg })
        this.addActionText('添加书签', (): void => {
          this.onBookmarkAdd();
        })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .padding({ left: HosSpacing.lg, right: HosSpacing.lg, top: HosSpacing.sm, bottom: HosSpacing.sm })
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

function previewBookInfo(): BookSheetBookInfo {
  const info: BookSheetBookInfo = new BookSheetBookInfo();
  info.name = '诡秘之主';
  info.author = '爱潜水的乌贼';
  info.sourceText = '示例书源';
  info.intro = '这是一本示例书籍的简介文本，用于 @Preview 展示。';
  info.progressText = '读到：第5章 示例章节标题';
  info.chapterCountText = '共 20 章';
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
        bookInfo: previewBookInfo(),
        bookmarks: [previewBookmark()],
        markings: [previewMarking()]
      })
    }
    .backgroundColor(HosColors.dialogBackground)
  }
}

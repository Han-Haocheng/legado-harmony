import { ReadTheme } from '../../../common/Constants';
import { AppModule } from '../../../di/AppModule';
import { Book } from '../../../data/entities/Book';
import { MainNavigator } from '../MainNavigator';
import { ROUTE_READ_BOOK, ROUTE_SETTINGS_BACKUP, ReadBookParam } from '../MainNavKey';
import { Logger } from '../../../utils/AppLog';
import { ListDataSource } from '../routes/ListDataSource';
import { HosColors, HosType, HosRadius } from '../../theme/HosTokens';
import { WidgetColors } from '../../widget/WidgetTheme';

/**
 * 首页（Tab 目的地，body）。上游：ui/main/home/HomeScreen.kt（1,434 行）
 *   HomeDashboardContent → RecentBookCard / StatisticCard / RecentBooksRow / ReadingGoalCard / WebDavBackupCard
 *
 * 组件映射：Scaffold+TopAppBar → 页内 Row 顶栏（Tab 页由 MainScreen 承载，不走 NavDestination）；
 * LazyColumn 卡片流 → List + ListItem；LazyRow 最近在读 → List.listDirection(Axis.Horizontal)；
 * 下拉刷新 → Refresh；区块显示设置 ModalBottomSheet → bindSheet。
 *
 * 数据口径（见 PORTING.md「首页/发现」清单）：
 *   - 最近阅读、最近在读横排：AppModule.books.getAll() 按 durChapterTime 倒序（真实数据）
 *   - 统计两格：书架口径（全部 / 已读完），**不是**上游的阅读记录累计口径，卡片上写明
 *   - 阅读时长与阅读目标：明示不可用（需阅读时段统计 readRecordSession，端上数据层未提供）
 *   - WebDAV 备份：明示不可用（端上无 WebDAV 客户端），给真实可用的「备份与恢复」入口
 */

/** 首页卡片开关（PersistentStorage 键） */
const SECTIONS_KEY: string = 'homeHiddenSections';

class HomeRecent {
  bookUrl: string = '';
  name: string = '';
  author: string = '';
  chapterTitle: string = '';
  chapterIndex: number = 0;
  totalChapterNum: number = 0;
  lastTime: number = 0;

  static of(book: Book): HomeRecent {
    const item: HomeRecent = new HomeRecent();
    item.bookUrl = book.bookUrl;
    item.name = book.name;
    item.author = book.author;
    item.chapterTitle = book.durChapterTitle === null || book.durChapterTitle === undefined ? '' : book.durChapterTitle;
    item.chapterIndex = book.durChapterIndex;
    item.totalChapterNum = book.totalChapterNum;
    item.lastTime = book.durChapterTime;
    return item;
  }

  percent(): number {
    if (this.totalChapterNum <= 0) {
      return 0;
    }
    const value: number = (this.chapterIndex + 1) / this.totalChapterNum;
    return value > 1 ? 1 : value;
  }
}

@Component
export struct HomeRouteScreen {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @State loading: boolean = true;
  @State loadError: string = '';
  @State shelfCount: number = 0;
  @State finishedCount: number = 0;
  @State recent: HomeRecent | null = null;
  @State recentBooks: HomeRecent[] = [];
  @State refreshing: boolean = false;
  @State sheetVisible: boolean = false;
  @State hidden: string = '';

  private listSource: ListDataSource = new ListDataSource([]);

  aboutToAppear(): void {
    PersistentStorage.persistProp(SECTIONS_KEY, '');
    const saved: string | undefined = AppStorage.get<string>(SECTIONS_KEY);
    this.hidden = saved === undefined ? '' : saved;
    this.loadAll();
  }

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  private textColor(): ResourceColor {
    return this.colors().text;
  }

  private subColor(): ResourceColor {
    return this.colors().subText;
  }

  private bg(): ResourceColor {
    return this.colors().background;
  }

  private surface(): ResourceColor {
    return this.colors().surface;
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2000 });
  }

  /** 区块是否显示（hidden 里是逗号分隔的隐藏键） */
  private visible(key: string): boolean {
    return this.hidden.split(',').indexOf(key) < 0;
  }

  private toggleSection(key: string): void {
    const keys: string[] = this.hidden.length === 0 ? [] : this.hidden.split(',');
    const at: number = keys.indexOf(key);
    if (at >= 0) {
      keys.splice(at, 1);
    } else {
      keys.push(key);
    }
    this.hidden = keys.join(',');
    AppStorage.setOrCreate(SECTIONS_KEY, this.hidden);
  }

  private async loadAll(): Promise<void> {
    try {
      const books: Book[] = await AppModule.books.getAll();
      this.shelfCount = books.length;
      let finished: number = 0;
      const recents: HomeRecent[] = [];
      for (const book of books) {
        const total: number = book.totalChapterNum;
        if (total > 0 && book.durChapterIndex >= total - 1) {
          finished = finished + 1;
        }
        if (book.durChapterTime > 0 && book.durChapterTitle !== null && book.durChapterTitle !== undefined) {
          recents.push(HomeRecent.of(book));
        }
      }
      recents.sort((a: HomeRecent, b: HomeRecent): number => b.lastTime - a.lastTime);
      this.finishedCount = finished;
      this.recent = recents.length > 0 ? recents[0] : null;
      this.recentBooks = recents.slice(0, 8);
      this.listSource.reset(this.recentBooks as Object[]);
      this.loadError = '';
    } catch (err) {
      const message: string = (err as Error).message;
      Logger.error('HomeRouteScreen.load failed: ' + message);
      this.loadError = '读取书架失败：' + message;
    } finally {
      this.loading = false;
      this.refreshing = false;
    }
  }

  private openBook(bookUrl: string): void {
    if (bookUrl.length === 0) {
      return;
    }
    const param: ReadBookParam = new ReadBookParam();
    param.bookUrl = bookUrl;
    MainNavigator.navigateToRoute(ROUTE_READ_BOOK, param);
  }

  private openBackup(): void {
    MainNavigator.navigateToRoute(ROUTE_SETTINGS_BACKUP, new Object());
  }

  private timeText(time: number): string {
    if (time <= 0) {
      return '';
    }
    const date: Date = new Date(time);
    const month: string = (date.getMonth() + 1 < 10 ? '0' : '') + (date.getMonth() + 1).toString();
    const day: string = (date.getDate() < 10 ? '0' : '') + date.getDate().toString();
    const hour: string = (date.getHours() < 10 ? '0' : '') + date.getHours().toString();
    const minute: string = (date.getMinutes() < 10 ? '0' : '') + date.getMinutes().toString();
    return month + '-' + day + ' ' + hour + ':' + minute;
  }

  @Builder
  sectionTitle(text: string) {
    Text(text)
      .fontSize(HosType.body2)
      .fontWeight(FontWeight.Medium)
      .fontColor(this.subColor())
      .width('100%')
      .padding({ left: 4, top: 4, bottom: 6 })
  }

  @Builder
  card(title: string, body: string, hint: string) {
    Column() {
      Text(title)
        .fontSize(HosType.body2)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.textColor())
        .width('100%')
      Text(body)
        .fontSize(HosType.body3)
        .fontColor(this.subColor())
        .width('100%')
        .margin({ top: 6 })
        .lineHeight(18)
      if (hint.length > 0) {
        Text(hint)
          .fontSize(HosType.caption)
          .fontColor(HosColors.emphasize)
          .width('100%')
          .margin({ top: 6 })
          .lineHeight(16)
      }
    }
    .width('100%')
    .padding(14)
    .margin({ left: 12, right: 12, bottom: 10 })
    .backgroundColor(this.surface())
    .borderRadius(HosRadius.card)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  recentCard() {
    Column() {
      Text('最近阅读')
        .fontSize(HosType.body2)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.subColor())
        .width('100%')
      if (this.recent === null) {
        Text('书架里还没有阅读进度')
          .fontSize(HosType.body2)
          .fontColor(this.textColor())
          .width('100%')
          .margin({ top: 8 })
        Text('打开一本书开始阅读后，这里会显示上次读到的章节')
          .fontSize(HosType.caption)
          .fontColor(this.subColor())
          .width('100%')
          .margin({ top: 4 })
      } else {
        Text(this.recent.name)
          .fontSize(HosType.title4)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.textColor())
          .width('100%')
          .margin({ top: 6 })
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.recent.author + ' · ' + this.recent.chapterTitle)
          .fontSize(HosType.body3)
          .fontColor(this.subColor())
          .width('100%')
          .margin({ top: 4 })
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Progress({ value: this.recent.percent() * 100, total: 100, type: ProgressType.Linear })
          .width('100%')
          .margin({ top: 10 })
        Text('第 ' + (this.recent.chapterIndex + 1).toString() + ' / ' + this.recent.totalChapterNum.toString()
          + ' 章 · ' + this.timeText(this.recent.lastTime))
          .fontSize(HosType.caption)
          .fontColor(this.subColor())
          .width('100%')
          .margin({ top: 6 })
      }
    }
    .width('100%')
    .padding(14)
    .margin({ left: 12, right: 12, bottom: 10 })
    .backgroundColor(this.surface())
    .borderRadius(HosRadius.card)
    .alignItems(HorizontalAlign.Start)
    .accessibilityText(this.recent === null ? '最近阅读：暂无阅读进度'
      : '最近阅读：' + this.recent.name + '，第 ' + (this.recent.chapterIndex + 1).toString() + ' 章，点按继续阅读')
    .onClick(() => {
      if (this.recent !== null) {
        this.openBook(this.recent.bookUrl);
      }
    })
  }

  @Builder
  statCard(title: string, value: string, note: string) {
    Column() {
      Text(title)
        .fontSize(HosType.body3)
        .fontColor(this.subColor())
        .width('100%')
      Text(value)
        .fontSize(HosType.title2)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.textColor())
        .width('100%')
        .margin({ top: 4 })
      Text(note)
        .fontSize(HosType.caption)
        .fontColor(this.subColor())
        .width('100%')
        .margin({ top: 2 })
    }
    .layoutWeight(1)
    .padding(14)
    .backgroundColor(this.surface())
    .borderRadius(HosRadius.card)
    .alignItems(HorizontalAlign.Start)
    .accessibilityText(title + '：' + value + '，' + note)
  }

  @Builder
  recentRow(item: Object) {
    ListItem() {
      Column() {
        Text((item as HomeRecent).name)
          .fontSize(HosType.body2)
          .fontColor(this.textColor())
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        Text((item as HomeRecent).chapterTitle)
          .fontSize(HosType.caption)
          .fontColor(this.subColor())
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .margin({ top: 4 })
      }
      .width(120)
      .padding(10)
      .margin({ right: 8 })
      .backgroundColor(this.surface())
      .borderRadius(HosRadius.grid)
      .alignItems(HorizontalAlign.Start)
      .accessibilityText((item as HomeRecent).name + '，' + (item as HomeRecent).chapterTitle + '，点按继续阅读')
      .onClick(() => {
        this.openBook((item as HomeRecent).bookUrl);
      })
    }
  }

  @Builder
  sheetContent() {
    Column() {
      Text('首页卡片')
        .fontSize(HosType.subtitle1)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.textColor())
        .width('100%')
        .margin({ bottom: 8 })
      Text('关掉的卡片不会删除数据，只影响首页展示')
        .fontSize(HosType.caption)
        .fontColor(this.subColor())
        .width('100%')
        .margin({ bottom: 8 })
      this.sectionToggle('最近阅读', 'recent')
      this.sectionToggle('书架统计', 'stat')
      this.sectionToggle('最近在读', 'recentRow')
      this.sectionToggle('阅读时长（当前不可用）', 'time')
      this.sectionToggle('WebDAV 备份（当前不可用）', 'webdav')
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 16, bottom: 24 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  sectionToggle(label: string, key: string) {
    Row() {
      Text(label)
        .fontSize(HosType.subtitle1)
        .fontColor(this.textColor())
        .layoutWeight(1)
      Toggle({ type: ToggleType.Switch, isOn: this.visible(key) })
        .onChange((isOn: boolean) => {
          const shown: boolean = this.visible(key);
          if (isOn !== shown) {
            this.toggleSection(key);
          }
        })
    }
    .width('100%')
    .padding({ top: 8, bottom: 8 })
  }

  build() {
    Column() {
      Row() {
        Text('首页')
          .fontSize(HosType.title2)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.textColor())
          .layoutWeight(1)
        Text('卡片')
          .fontSize(HosType.body2)
          .fontColor(this.subColor())
          .padding({ left: 10, right: 6, top: 6, bottom: 6 })
          .accessibilityText('选择首页显示哪些卡片')
          .onClick(() => {
            this.sheetVisible = true;
          })
      }
      .width('100%')
      .padding({ left: 16, right: 12, top: 12, bottom: 6 })
      .bindSheet(this.sheetVisible, this.sheetContent(), {
        height: SheetSize.MEDIUM,
        dragBar: true,
        onDisappear: () => {
          this.sheetVisible = false;
        }
      })

      if (this.loading) {
        Column() {
          LoadingProgress().width(36).height(36)
          Text('正在读取书架…')
            .fontSize(HosType.body2)
            .fontColor(this.subColor())
            .margin({ top: 8 })
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        Refresh({ refreshing: this.refreshing }) {
          List() {
            if (this.loadError.length > 0) {
              ListItem() {
                this.card('书架读不出来', this.loadError, '')
              }
            }
            if (this.visible('recent')) {
              ListItem() {
                this.recentCard()
              }
            }
            if (this.visible('stat')) {
              ListItem() {
                Row() {
                  this.statCard('书架书籍', this.shelfCount.toString(), '端上口径：书架总数')
                  Column().width(10)
                  this.statCard('已读完', this.finishedCount.toString(), '端上口径：进度到最后一章')
                }
                .width('100%')
                .padding({ left: 12, right: 12, bottom: 10 })
              }
            }
            if (this.visible('recentRow')) {
              ListItem() {
                Column() {
                  this.sectionTitle('最近在读')
                  if (this.recentBooks.length === 0) {
                    Text('还没有读过任何书')
                      .fontSize(HosType.body2)
                      .fontColor(this.subColor())
                      .width('100%')
                      .padding({ left: 4, bottom: 10 })
                  } else {
                    List() {
                      LazyForEach(this.listSource, (item: Object) => {
                        this.recentRow(item)
                      }, (item: Object) => 'r_' + (item as HomeRecent).bookUrl)
                    }
                    .listDirection(Axis.Horizontal)
                    .height(96)
                    .scrollBar(BarState.Off)
                    .width('100%')
                  }
                }
                .width('100%')
                .padding({ left: 12, right: 12 })
              }
            }
            if (this.visible('time')) {
              ListItem() {
                this.card('今日阅读时长', '端上没有阅读时段统计：明示不可用。',
                  '原因：上游用阅读记录（readRecordSession）累计今日时长，本端数据层还没有该表与查询口，'
                    + '因此不显示 0 小时这类假数据。')
              }
            }
            if (this.visible('webdav')) {
              ListItem() {
                Column() {
                  Text('WebDAV 备份')
                    .fontSize(HosType.body2)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.textColor())
                    .width('100%')
                  Text('端上没有 WebDAV 客户端：明示不可用。')
                    .fontSize(HosType.body3)
                    .fontColor(HosColors.emphasize)
                    .width('100%')
                    .margin({ top: 6 })
                  Text('本地备份与恢复已可用，点下面按钮进入')
                    .fontSize(HosType.caption)
                    .fontColor(this.subColor())
                    .width('100%')
                    .margin({ top: 4 })
                  Button('备份与恢复')
                    .fontSize(HosType.body2)
                    .constraintSize({ minHeight: 32 })
                    .margin({ top: 10 })
                    .backgroundColor(HosColors.emphasize)
                    .fontColor(HosColors.onEmphasize)
                    .accessibilityText('打开备份与恢复')
                    .onClick(() => {
                      this.openBackup();
                    })
                }
                .width('100%')
                .padding(14)
                .margin({ left: 12, right: 12, bottom: 10 })
                .backgroundColor(this.surface())
                .borderRadius(HosRadius.card)
                .alignItems(HorizontalAlign.Start)
              }
            }
            ListItem() {
              Column().height(24)
            }
          }
          .width('100%')
          .height('100%')
          .scrollBar(BarState.Off)
        }
        .layoutWeight(1)
        .width('100%')
        .onRefreshing(() => {
          this.refreshing = true;
          this.loadAll();
        })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.bg())
  }
}

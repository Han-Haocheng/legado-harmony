import { Book } from '../../../../data/entities/Book';
import { BookChapter } from '../../../../data/entities/BookChapter';
import { BookChapterCacheInfo } from '../../../../data/model/BookChapterCacheInfo';
import { BookCacheMaintenanceRepository } from '../../../../data/repository/BookCacheMaintenanceRepository';
import { ClearBookCacheUseCase } from '../../../../domain/usecase/ClearBookCacheUseCase';
import { AppModule } from '../../../../di/AppModule';
import { isAudio, isLocal } from '../../../../help/book/BookExtensions';
import { Logger } from '../../../../utils/AppLog';
import { HosColors, HosRadius, HosType } from '../../../theme/HosTokens';
import { AppToast } from '../../../common';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

/** 列表行：对应上游 ui/book/cache/manage/BookCacheManageViewModel.kt 的 BookCacheBookItem（只保留本端能算的字段） */
class CacheBookRow {
  bookUrl: string;
  name: string;
  author: string;
  totalCount: number;
  cachedCount: number;
  cachedFileCount: number;
  bytes: number;

  constructor(bookUrl: string, name: string, author: string, totalCount: number,
    cachedCount: number, cachedFileCount: number, bytes: number) {
    this.bookUrl = bookUrl;
    this.name = name;
    this.author = author;
    this.totalCount = totalCount;
    this.cachedCount = cachedCount;
    this.cachedFileCount = cachedFileCount;
    this.bytes = bytes;
  }
}

/** 章节行：对应上游 BookCacheChapterItem（isWaiting/isDownloading/isPaused/isError 恒 false，见文件头） */
class CacheChapterRow {
  bookUrl: string;
  index: number;
  title: string;
  isCached: boolean;
  isVolume: boolean;

  constructor(bookUrl: string, index: number, title: string, isCached: boolean, isVolume: boolean) {
    this.bookUrl = bookUrl;
    this.index = index;
    this.title = title;
    this.isCached = isCached;
    this.isVolume = isVolume;
  }
}

/**
 * 缓存管理页。上游 ui/book/cache/manage/BookCacheManageScreen.kt（685 行）+ ViewModel（895 行）。
 *
 * 本端能做的（都是真数据，见每个 action 的实现）：
 *   · 按书列出「已缓存章节数 / 总章数」与进度条（上游 BookCacheBookItem.progress）
 *   · 列出每本书的缓存文件数与缓存目录占用字节
 *   · 展开某本书逐章看「已缓存 / 未缓存」，并删单章缓存
 *   · 删除整本缓存（删 <book_cache>/<书目录>）
 *   · 刷新
 *
 * 本端做不到、故**不摆按钮**的（顶部提示条如实写明）：
 *   · 开始/停止整本或单章下载、全部下载/全部停止：上游靠 model/cache/CacheBookModel（CacheBook）；
 *     产品 model/cache/CacheDownloadRepository.ets 只有 BookCachePort / ContentDownloadPort 两个端口，
 *     没有实现（di/AppModule.ets:207 注释同样写明），排队/进度/暂停/失败态都无从产生。
 *   · 排队/下载中/暂停/失败角标：同上，本端无运行时下载态。
 *   · 缓存维护页入口：上游 CacheMaintenanceScreen（本端无该页）。
 *
 * 章节「已缓存」判据偏差（C 类）：上游用 BookHelp.isChapterCacheComplete —— 非本地书看
 * 「图片缓存是否齐全」；本端图片缓存面未移植，按 BookHelp.hasContent（正文文件存在）判定，
 * 故漫画/图片书可能显示「未缓存」而其实已有图片目录。正文书完全一致。
 */
@Component
export struct BookCacheManageScreen {
  @StorageProp('md3.revision') kitRevision: number = 0;
  onBack: () => void = () => {};
  /** 上游 CacheMaintenanceScreen 入口（本端由宿主导航；不传则按钮不显示） */
  onOpenMaintenance: () => void = () => {};

  @State private loading: boolean = false;
  @State private books: CacheBookRow[] = [];
  @State private expandedUrls: string[] = [];
  @State private chapters: CacheChapterRow[] = [];

  private bookMap: Map<string, Book> = new Map<string, Book>();
  private cleanup: ClearBookCacheUseCase | null = null;

  aboutToAppear(): void {
    this.cleanup = new ClearBookCacheUseCase(AppModule.bookCacheCleanupRepository);
    this.reload();
  }

  private maintenance(): BookCacheMaintenanceRepository {
    return AppModule.bookCacheMaintenanceRepository;
  }


  /** 上游 AppAlertDialog(sure_del)：删除类操作先二次确认，确认才真删 */
  private confirm(title: string, action: () => void): void {
    const params: AlertDialogParamWithButtons = {
      title: title,
      message: '是否确认删除?',
      autoCancel: true,
      primaryButton: { value: '取消', action: () => {} },
      secondaryButton: { value: '确认', action: () => { action(); } }
    };
    this.getUIContext().showAlertDialog(params);
  }

  /** 上游 reloadAll：bookDao 全量 → 过滤本地/音频/视频 → 逐本算 cacheFiles 与章数 */
  private async reload(): Promise<void> {
    this.loading = true;
    try {
      const all: Book[] = await AppModule.book.all();
      const rows: CacheBookRow[] = [];
      const map: Map<string, Book> = new Map<string, Book>();
      const maintenance: BookCacheMaintenanceRepository = this.maintenance();
      for (const book of all) {
        if (isLocal(book) || isAudio(book) || Book.isVideo(book)) {
          continue;
        }
        const fileNames: string[] = await maintenance.getCachedFileNames(book);
        let nbCount: number = 0;
        for (const name of fileNames) {
          if (name.endsWith('.nb')) {
            nbCount++;
          }
        }
        // 上游 shouldShowItem = cachedFileCount > 0 || hasDownloadTask || errorCount > 0；
        // 本端没有下载任务也没有错误态，只剩「磁盘上真有缓存文件」这一条，与上游同义。
        if (nbCount === 0) {
          continue;
        }
        const totalCount: number = await AppModule.bookCacheManageRepository.getChapterCount(book.bookUrl);
        const cachedCount: number = Math.min(await maintenance.countCachedChapters(book), totalCount);
        rows.push(new CacheBookRow(book.bookUrl, book.name, book.author, totalCount, cachedCount,
          nbCount, maintenance.bookCacheBytes(book)));
        map.set(book.bookUrl, book);
      }
      // 上游 sortBookCacheItems 在没有下载顺序时 = thenByDescending(cachedCount).thenBy(name)
      rows.sort((left: CacheBookRow, right: CacheBookRow): number => {
        if (left.cachedCount !== right.cachedCount) {
          return right.cachedCount - left.cachedCount;
        }
        return left.name < right.name ? -1 : (left.name > right.name ? 1 : 0);
      });
      this.bookMap = map;
      this.books = rows;
      const kept: string[] = [];
      for (const url of this.expandedUrls) {
        if (map.has(url)) {
          kept.push(url);
        }
      }
      this.expandedUrls = kept;
      this.chapters = this.chapters.filter((row: CacheChapterRow): boolean => map.has(row.bookUrl));
    } catch (err) {
      Logger.error('BookCacheManageScreen.reload failed: ' + (err as Error).message);
      AppToast.show('读取缓存失败：' + (err as Error).message);
    } finally {
      this.loading = false;
    }
  }

  /** 上游 toggleBookExpanded + buildChapterItems：展开时按章读缓存状态 */
  private async toggleExpand(bookUrl: string): Promise<void> {
    const index: number = this.expandedUrls.indexOf(bookUrl);
    if (index >= 0) {
      const next: string[] = this.expandedUrls.slice();
      next.splice(index, 1);
      this.expandedUrls = next;
      return;
    }
    const book: Book | undefined = this.bookMap.get(bookUrl);
    if (book === undefined) {
      return;
    }
    const next: string[] = this.expandedUrls.slice();
    next.push(bookUrl);
    this.expandedUrls = next;
    try {
      const infos: BookChapterCacheInfo[] = await AppModule.bookCacheManageRepository.getChapterCacheInfo(bookUrl);
      const maintenance: BookCacheMaintenanceRepository = this.maintenance();
      const rows: CacheChapterRow[] = [];
      for (const info of infos) {
        const chapter: BookChapter = new BookChapter();
        chapter.bookUrl = bookUrl;
        chapter.url = info.url;
        chapter.title = info.title;
        chapter.index = info.index;
        chapter.isVolume = info.isVolume;
        // 卷标题上游恒算已缓存（BookHelp.hasContent 的卷分支），否则看正文文件
        const cached: boolean = info.isVolume || maintenance.isChapterContentCached(book, chapter);
        rows.push(new CacheChapterRow(bookUrl, info.index, info.title, cached, info.isVolume));
      }
      this.chapters = this.chapters.filter((row: CacheChapterRow): boolean => row.bookUrl !== bookUrl).concat(rows);
    } catch (err) {
      Logger.error('BookCacheManageScreen.toggleExpand failed: ' + (err as Error).message);
      AppToast.show('读取章节缓存失败：' + (err as Error).message);
    }
  }

  /** 上游 deleteBookCache：CacheBook.removeAwait + clearBookCacheUseCase.execute(bookUrl) */
  private deleteBookCache(bookUrl: string): void {
    const row: CacheBookRow | undefined = this.books.find((item: CacheBookRow): boolean => item.bookUrl === bookUrl);
    const title: string = row === undefined ? '删除缓存' : '删除《' + row.name + '》的缓存';
    this.confirm(title, (): void => {
      this.doDeleteBookCache(bookUrl);
    });
  }

  private async doDeleteBookCache(bookUrl: string): Promise<void> {
    const useCase: ClearBookCacheUseCase | null = this.cleanup;
    if (useCase === null) {
      return;
    }
    this.loading = true;
    try {
      const cleared: string | null = await useCase.execute(bookUrl);
      AppToast.show(cleared === null ? '没有可删除的缓存' : '缓存已删除');
    } catch (err) {
      Logger.error('BookCacheManageScreen.deleteBookCache failed: ' + (err as Error).message);
      AppToast.show('删除缓存失败：' + (err as Error).message);
    } finally {
      this.loading = false;
    }
    await this.reload();
  }

  /** 上游 deleteChapterCache：BookHelp.delContent(book, chapter) */
  private deleteChapterCache(row: CacheChapterRow): void {
    this.confirm('删除《' + row.title + '》的缓存', (): void => {
      this.doDeleteChapterCache(row);
    });
  }

  private async doDeleteChapterCache(row: CacheChapterRow): Promise<void> {
    const book: Book | undefined = this.bookMap.get(row.bookUrl);
    if (book === undefined) {
      return;
    }
    const chapter: BookChapter = new BookChapter();
    chapter.bookUrl = row.bookUrl;
    chapter.index = row.index;
    chapter.title = row.title;
    chapter.isVolume = row.isVolume;
    this.loading = true;
    try {
      const deleted: boolean = this.maintenance().deleteChapterContent(book, chapter);
      AppToast.show(deleted ? '章节缓存已删除' : '该章没有可删除的正文缓存');
    } catch (err) {
      Logger.error('BookCacheManageScreen.deleteChapterCache failed: ' + (err as Error).message);
      AppToast.show('删除章节缓存失败：' + (err as Error).message);
    } finally {
      this.loading = false;
    }
    await this.reload();
  }

  private chaptersOf(bookUrl: string): CacheChapterRow[] {
    return this.chapters.filter((row: CacheChapterRow): boolean => row.bookUrl === bookUrl);
  }

  private isExpanded(bookUrl: string): boolean {
    return this.expandedUrls.indexOf(bookUrl) >= 0;
  }

  /** 上游 progress = cachedCount / totalCount */
  private progressOf(row: CacheBookRow): number {
    return row.totalCount === 0 ? 0 : row.cachedCount / row.totalCount;
  }

  private sizeText(bytes: number): string {
    if (bytes >= 1024 * 1024) {
      return (bytes / (1024 * 1024)).toFixed(1) + ' MB';
    }
    if (bytes >= 1024) {
      return (bytes / 1024).toFixed(1) + ' KB';
    }
    return bytes.toString() + ' B';
  }

  @Builder
  noticeBar() {
    Column({ space: KitTheme.spacing.xs }) {
      Text('下载 / 排队 / 暂停未移植')
        .fontSize(HosType.body3)
        .fontColor(HosColors.warning)
        .width('100%')
        .textAlign(TextAlign.Start)
      Text('端上没有下载引擎（CacheBook / BookCacheDownloadPort 无实现），本页只做「看缓存、删缓存」；'
        + '排队与下载进度不会出现。')
        .fontSize(HosType.body3)
        .fontColor(KitTheme.scheme(this.kitRevision).outline)
        .width('100%')
        .textAlign(TextAlign.Start)
    }
    .width('100%')
    .padding(KitTheme.spacing.md)
    .backgroundColor(KitTheme.scheme(this.kitRevision).surfaceContainerLow)
    .borderRadius(HosRadius.card)
    .margin({ left: 12, right: 12, bottom: 8 })
  }

  @Builder
  bookCard(row: CacheBookRow) {
    Column({ space: KitTheme.spacing.xs }) {
      Row() {
        Column({ space: KitTheme.spacing.xs }) {
          Text(row.name)
            .fontSize(HosType.subtitle1)
            .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
            .textAlign(TextAlign.Start)
          Text(row.author)
            .fontSize(HosType.body3)
            .fontColor(KitTheme.scheme(this.kitRevision).outline)
            .width('100%')
            .textAlign(TextAlign.Start)
        }
        .layoutWeight(1)
        Text(this.isExpanded(row.bookUrl) ? '收起' : '展开')
          .fontSize(HosType.body3)
          .fontColor(KitTheme.scheme(this.kitRevision).primary)
          .onClick(() => {
            this.toggleExpand(row.bookUrl);
          })
      }
      .width('100%')

      Progress({ value: row.cachedCount, total: row.totalCount === 0 ? 1 : row.totalCount, type: ProgressType.Linear })
        .width('100%')
        .height(4)
        .color(KitTheme.scheme(this.kitRevision).primary)

      Text('已缓存 ' + row.cachedCount.toString() + ' / ' + row.totalCount.toString() + ' 章 · '
        + row.cachedFileCount.toString() + ' 个文件 · ' + this.sizeText(row.bytes))
        .fontSize(HosType.body3)
        .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
        .width('100%')
        .textAlign(TextAlign.Start)

      Row() {
        Button('删除整本缓存')
          .fontSize(HosType.body3)
          .constraintSize({ minHeight: 32 })
          .backgroundColor(HosColors.componentNormal)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          .onClick(() => {
            this.deleteBookCache(row.bookUrl);
          })
      }
      .width('100%')
      .justifyContent(FlexAlign.End)

      if (this.isExpanded(row.bookUrl)) {
        Column() {
          ForEach(this.chaptersOf(row.bookUrl), (chapter: CacheChapterRow) => {
            Row({ space: KitTheme.spacing.xs }) {
              Text(chapter.title)
                .fontSize(HosType.body3)
                .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
                .layoutWeight(1)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .textAlign(TextAlign.Start)
              Text(chapter.isCached ? '已缓存' : '未缓存')
                .fontSize(HosType.body3)
                .fontColor(chapter.isCached ? KitTheme.scheme(this.kitRevision).onSurface : KitTheme.scheme(this.kitRevision).outline)
              if (chapter.isCached) {
                Button('删除')
                  .fontSize(HosType.body3)
                  .constraintSize({ minHeight: 28 })
                  .backgroundColor(HosColors.componentNormal)
                  .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
                  .onClick(() => {
                    this.deleteChapterCache(chapter);
                  })
              }
            }
            .width('100%')
            .padding({ top: 6, bottom: 6 })
          }, (chapter: CacheChapterRow) => chapter.bookUrl + '#' + chapter.index.toString())
        }
        .width('100%')
        .padding({ left: 8, right: 8 })
        .backgroundColor(KitTheme.scheme(this.kitRevision).surfaceContainerLow)
        .borderRadius(HosRadius.card)
      }
    }
    .width('100%')
    .padding(KitTheme.spacing.md)
    .backgroundColor(KitTheme.scheme(this.kitRevision).surface)
    .borderRadius(HosRadius.card)
  }

  build() {
    Stack() {
      Column() {
        Row({ space: KitTheme.spacing.xs }) {
          Button('返回')
            .fontSize(HosType.body2)
            .constraintSize({ minHeight: 36 })
            .backgroundColor(HosColors.componentNormal)
            .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
            .onClick(() => {
              this.onBack();
            })
          Text('缓存管理')
            .fontSize(HosType.title4)
            .fontWeight(FontWeight.Medium)
            .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
            .layoutWeight(1)
            .textAlign(TextAlign.Center)
          Button('维护')
            .fontSize(HosType.body2)
            .constraintSize({ minHeight: 36 })
            .backgroundColor(HosColors.componentNormal)
            .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
            .onClick(() => {
              this.onOpenMaintenance();
            })
          Button('刷新')
            .fontSize(HosType.body2)
            .constraintSize({ minHeight: 36 })
            .backgroundColor(HosColors.componentNormal)
            .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
            .onClick(() => {
              this.reload();
            })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 8, bottom: 8 })

        this.noticeBar()

        if (!this.loading && this.books.length === 0) {
          Column() {
            Text('没有已缓存的书籍')
              .fontSize(HosType.body2)
              .fontColor(KitTheme.scheme(this.kitRevision).outline)
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
        } else {
          List({ space: KitTheme.spacing.sm }) {
            ForEach(this.books, (row: CacheBookRow) => {
              ListItem() {
                this.bookCard(row)
              }
            }, (row: CacheBookRow) => row.bookUrl)
          }
          .width('100%')
          .layoutWeight(1)
          .padding({ left: 12, right: 12, bottom: 12 })
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(KitTheme.scheme(this.kitRevision).background)

      if (this.loading) {
        Column() {
          LoadingProgress()
            .width(40)
            .height(40)
            .color(KitTheme.scheme(this.kitRevision).primary)
          Text('处理中…')
            .fontSize(HosType.body2)
            .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
            .margin({ top: 8 })
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor(HosColors.maskLight)
      }
    }
    .width('100%')
    .height('100%')
  }
}
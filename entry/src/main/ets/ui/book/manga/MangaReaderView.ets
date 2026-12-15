/**
 * 漫画阅读页 —— 上游 ui/book/manga/MangaReaderScreen.kt（2,493 行）的 ArkUI 子集实现，
 * 规格与边界见同目录 PORTING.md。
 *
 * 已实现（可做且本端基础就绪）：
 *  - 单页模式：左到右 / 右到左（数组倒序 + 索引映射）/ 上到下（Swiper 纵向）；
 *  - 条漫模式：纵向 List（Webtoon / Webtoon 有空隙）；
 *  - 缩放：双指捏合（1x-4x）+ 放大后单指平移 + 双击切换 1x/2.5x；缩放时禁掉 Swiper 滑动；
 *  - 点击区域：左 1/3 上一页、右 1/3 下一页、中间呼出/收起菜单；章首页/章末页自动翻章；
 *  - 顶栏：返回、书名/章节名、目录、设置、自动阅读；
 *  - 底栏：上一章/下一章、可拖动进度条、页码、章节名（按设置项隐藏）；
 *  - 加载/错误态：整章加载失败可重试；单页失败可重试（重建 Image）；
 *  - 过滤器：灰度/墨水屏/颜色矩阵通过 drawing.ColorFilter 真实作用于图片。
 *
 * 未实现（PORTING.md「未实现」逐条原因）：
 *  - 翻译叠加层 / 气泡遮罩修复 / OCR（ONNX Runtime + ML Kit 不具备）；
 *  - 双页拼版在列表里的混合布局（PageSpread 纯函数已移植并有单页/双页切换入口，
 *    但横屏双页的 spread 渲染留到下一批）；
 *  - Coil 式渐进加载、边色自动背景、跨章预合成、缓存下载、换源/书源操作弹层；
 *  - 音量键翻页（ArkUI 无按键事件直通，需 EntryAbility 转发）。
 */
import { drawing } from '@kit.ArkGraphics2D';
import { ReadTheme } from '../../../common/Constants';
import { BookChapterDao } from '../../../data/dao/BookChapterDao';
import { BookRepository } from '../../../data/repository/BookRepository';
import { AppModule } from '../../../di/AppModule';
import { Logger } from '../../../utils/AppLog';
import { AppTheme, ThemeColors } from '../../../view/Theme';
import { mangaColorMatrix } from './MangaColorMatrix';
import { MangaCatalogView } from './MangaCatalogView';
import { MangaSettingsView } from './MangaSettingsView';
import {
  MangaChapterItem,
  MangaPageItem,
  MangaPageLoadState,
  MangaReaderSettings,
  MangaReaderSettingsCategory,
  MangaReaderSheet,
  MangaReaderUiState,
  MangaSourceChoice
} from './MangaReaderContract';
import { MangaReaderModel } from './MangaReaderModel';
import { MangaCacheActionsView } from './MangaCacheActionsView';
import { MangaSourceActionsView } from './MangaSourceActionsView';
import { MangaScrollMode } from './config/MangaReaderConfig';
import { HosColors, HosSpacing, HosType } from '../../theme/HosTokens';

const TOP_BAR_HEIGHT: number = 52;
const BOTTOM_BAR_HEIGHT: number = 64;
const MAX_ZOOM: number = 4;
const DOUBLE_TAP_ZOOM: number = 2.5;

@Component
export struct MangaReaderView {
  @Prop theme: number = ReadTheme.LIGHT;
  @Prop bookUrl: string = '';
  /** -1 = 从书里的 durChapterIndex 继续 */
  @Prop chapterIndex: number = -1;
  onExit: () => void = () => {};

  @State bookName: string = '';
  @State chapterName: string = '';
  @State chapterCount: number = 0;
  @State pages: MangaPageItem[] = [];
  @State currentPage: number = 0;
  @State menuVisible: boolean = false;
  @State activeSheet: number = MangaReaderSheet.NONE;
  @State settingsCategory: number = MangaReaderSettingsCategory.READING;
  @State settings: MangaReaderSettings = new MangaReaderSettings();
  @State loading: boolean = true;
  @State chapterLoading: boolean = false;
  @State errorMessage: string = '';
  @State autoReadEnabled: boolean = false;
  /** #353 PR2：换源面板 / 缓存面板需要的会话字段（模型 state 的同名快照） */
  @State sourceName: string = '';
  @State currentChapterIndex: number = 0;
  @State sourceChoices: MangaSourceChoice[] = [];
  @State changeSourceLoading: boolean = false;
  @State changeSourceMessage: string = '';
  @State pageRevision: number = 0;
  @State zoom: number = 1;
  @State panX: number = 0;
  @State panY: number = 0;
  @State viewWidth: number = 360;
  @State viewHeight: number = 640;

  private model: MangaReaderModel | null = null;
  private chapters: MangaChapterItem[] = [];
  private autoTimer: number = -1;
  private zoomBase: number = 1;
  private panStartX: number = 0;
  private panStartY: number = 0;

  aboutToAppear(): void {
    try {
      const books: BookRepository = AppModule.books;
      const chapters: BookChapterDao = AppModule.chapters;
      this.model = new MangaReaderModel(books, chapters, AppModule.mangaReaderDataRepository,
        (state: MangaReaderUiState): void => {
        this.bookName = state.bookName;
        this.chapterName = state.chapterName;
        this.chapterCount = state.chapterCount;
        this.pages = state.pages;
        this.currentPage = state.currentPage;
        this.menuVisible = state.menuVisible;
        this.activeSheet = state.activeSheet;
        this.settingsCategory = state.settingsCategory;
        this.settings = state.settings;
        this.loading = state.loading;
        this.chapterLoading = state.chapterLoading;
        this.errorMessage = state.errorMessage;
        this.autoReadEnabled = state.autoReadEnabled;
        this.sourceName = state.sourceName;
        this.currentChapterIndex = state.chapterIndex;
        this.sourceChoices = state.sourceChoices;
        this.changeSourceLoading = state.changeSourceLoading;
        this.changeSourceMessage = state.changeSourceMessage;
        this.chapters = (this.model as MangaReaderModel).chapters();
      });
      this.model.init(this.bookUrl, this.chapterIndex);
    } catch (err) {
      this.loading = false;
      this.errorMessage = '数据层未就绪：' + (err as Error).message;
    }
  }

  aboutToDisappear(): void {
    this.stopAutoRead();
    const model: MangaReaderModel | null = this.model;
    if (model !== null) {
      model.dispose();
    }
  }

  private colors(): ThemeColors {
    return AppTheme.colorsOf(this.theme);
  }


  private isWebtoon(): boolean {
    return MangaScrollMode.isWebtoon(this.settings.scrollMode);
  }

  private isRightToLeft(): boolean {
    return this.settings.scrollMode === MangaScrollMode.PAGE_RIGHT_TO_LEFT;
  }

  private isTopToBottom(): boolean {
    return this.settings.scrollMode === MangaScrollMode.PAGE_TOP_TO_BOTTOM;
  }

  /** 显示顺序：右到左把数组倒序（Swiper 没有 reverse 属性） */
  private displayPages(): MangaPageItem[] {
    if (!this.isRightToLeft()) {
      return this.pages;
    }
    return this.pages.slice(0).reverse();
  }

  private displayIndex(): number {
    if (!this.isRightToLeft()) {
      return this.currentPage;
    }
    return Math.max(0, this.pages.length - 1 - this.currentPage);
  }

  private realIndex(displayIndex: number): number {
    if (!this.isRightToLeft()) {
      return displayIndex;
    }
    return Math.max(0, this.pages.length - 1 - displayIndex);
  }

  private backgroundNumber(): number {
    return this.settings.autoBackground ? 0xFF000000 : this.settings.backgroundColor;
  }

  private backgroundColorString(): string {
    const value: number = this.backgroundNumber();
    const argb: number = value >>> 0;
    const hex: string = argb.toString(16).padStart(8, '0');
    return '#' + hex;
  }

  private imageFit(): ImageFit {
    if (this.settings.pageScaleType === 1) {
      return ImageFit.Fill;
    }
    if (this.settings.pageScaleType === 4) {
      return ImageFit.None;
    }
    if (this.settings.pageScaleType === 5) {
      return ImageFit.Auto;
    }
    return ImageFit.Contain;
  }

  private colorFilter(): drawing.ColorFilter {
    return drawing.ColorFilter.createMatrixColorFilter(mangaColorMatrix(this.settings));
  }

  private saveProgress(): void {
    const model: MangaReaderModel | null = this.model;
    if (model !== null) {
      model.saveProgress();
    }
  }

  // ------------------------------------------------------------ 手势

  private resetZoom(): void {
    this.zoom = 1;
    this.panX = 0;
    this.panY = 0;
  }

  private toggleZoom(): void {
    if (this.settings.disableScale) {
      return;
    }
    if (this.zoom > 1.01) {
      this.resetZoom();
      return;
    }
    this.zoom = DOUBLE_TAP_ZOOM;
    // 缩放起始位置：自动时按翻页方向贴边（与上游 zoomStartOffset 的意图一致）
    const maxX: number = (this.viewWidth * (DOUBLE_TAP_ZOOM - 1)) / 2;
    if (this.settings.zoomStartPosition === 1) {
      this.panX = maxX;
    } else if (this.settings.zoomStartPosition === 2) {
      this.panX = -maxX;
    } else if (this.settings.zoomStartPosition === 3) {
      this.panX = 0;
    } else {
      this.panX = this.isRightToLeft() ? -maxX : maxX;
    }
  }

  private onPinchStart(): void {
    this.zoomBase = this.zoom;
  }

  private onPinchUpdate(event: GestureEvent): void {
    if (this.settings.disableScale) {
      return;
    }
    this.zoom = Math.min(MAX_ZOOM, Math.max(1, this.zoomBase * event.scale));
    if (this.zoom <= 1.01) {
      this.panX = 0;
      this.panY = 0;
    }
  }

  private onPanStart(): void {
    this.panStartX = this.panX;
    this.panStartY = this.panY;
  }

  private onPanUpdate(event: GestureEvent): void {
    if (this.zoom <= 1.01) {
      return;
    }
    const maxX: number = (this.viewWidth * (this.zoom - 1)) / 2;
    const maxY: number = (this.viewHeight * (this.zoom - 1)) / 2;
    this.panX = Math.min(maxX, Math.max(-maxX, this.panStartX + event.offsetX));
    this.panY = Math.min(maxY, Math.max(-maxY, this.panStartY + event.offsetY));
  }

  private handleTap(event: GestureEvent): void {
    if (this.menuVisible) {
      this.closeOverlays();
      return;
    }
    if (this.settings.disableClickScroll) {
      this.toggleMenu();
      return;
    }
    let x: number = 0;
    if (event.fingerList.length > 0) {
      x = event.fingerList[0].localX;
    }
    const third: number = this.viewWidth / 3;
    if (x < third) {
      this.stepPage(-1);
    } else if (x > third * 2) {
      this.stepPage(1);
    } else {
      this.toggleMenu();
    }
  }

  private toggleMenu(): void {
    const model: MangaReaderModel | null = this.model;
    if (model !== null) {
      model.toggleMenu();
    }
  }

  private closeOverlays(): void {
    const model: MangaReaderModel | null = this.model;
    if (model !== null) {
      model.closeSheet();
      if (this.menuVisible) {
        model.toggleMenu();
      }
    }
  }

  /** 单页翻页；到边界自动翻章 */
  private stepPage(direction: number): void {
    const model: MangaReaderModel | null = this.model;
    if (model === null) {
      return;
    }
    const target: number = this.currentPage + direction;
    if (target >= 0 && target < this.pages.length) {
      this.resetZoom();
      model.setCurrentPage(target);
      return;
    }
    this.resetZoom();
    if (direction > 0) {
      model.nextChapter();
    } else {
      model.previousChapter();
    }
  }

  // ------------------------------------------------------------ 自动阅读

  private toggleAutoRead(): void {
    if (this.autoReadEnabled) {
      this.stopAutoRead();
    } else {
      this.startAutoRead();
    }
  }

  private startAutoRead(): void {
    const model: MangaReaderModel | null = this.model;
    if (model === null) {
      return;
    }
    model.toggleAutoRead();
    this.stopTimer();
    const seconds: number = Math.max(1, this.settings.autoReadSpeed);
    this.autoTimer = setInterval(() => {
      if (!this.autoReadEnabled) {
        this.stopReaderTimer();
        return;
      }
      this.stepPage(1);
    }, seconds * 1000);
  }

  private stopAutoRead(): void {
    const model: MangaReaderModel | null = this.model;
    if (model !== null && this.autoReadEnabled) {
      model.toggleAutoRead();
    }
    this.stopTimer();
  }

  private stopTimer(): void {
    if (this.autoTimer >= 0) {
      clearInterval(this.autoTimer);
      this.autoTimer = -1;
    }
  }

  private stopReaderTimer(): void {
    this.stopTimer();
    const model: MangaReaderModel | null = this.model;
    if (model !== null && this.autoReadEnabled) {
      model.toggleAutoRead();
    }
  }

  // ------------------------------------------------------------ 设置分发

  private onBool(key: string, value: boolean): void {
    const model: MangaReaderModel | null = this.model;
    if (model !== null) {
      model.updateBoolSetting(key, value);
    }
  }

  private onNumber(key: string, value: number): void {
    const model: MangaReaderModel | null = this.model;
    if (model !== null) {
      model.updateNumberSetting(key, value);
    }
  }

  private openSheet(sheet: number): void {
    const model: MangaReaderModel | null = this.model;
    if (model !== null) {
      model.openSheet(sheet);
    }
  }

  /** #353 PR2：源操作 / 缓存两个 sheet 走模型的上游 Intent 入口（MangaReaderIntent.OpenSourceActions / OpenCacheActions） */
  private openSourceActions(): void {
    const model: MangaReaderModel | null = this.model;
    if (model !== null) {
      model.openSourceActions();
    }
  }

  private openCacheActions(): void {
    const model: MangaReaderModel | null = this.model;
    if (model !== null) {
      model.openCacheActions();
    }
  }

  private openCategory(category: number): void {
    const model: MangaReaderModel | null = this.model;
    if (model !== null) {
      model.openSettings(category);
    }
  }

  private closeSheet(): void {
    const model: MangaReaderModel | null = this.model;
    if (model !== null) {
      model.closeSheet();
    }
  }

  private selectChapter(index: number): void {
    const model: MangaReaderModel | null = this.model;
    if (model !== null) {
      model.closeSheet();
      this.resetZoom();
      model.openChapter(index, 0);
    }
  }

  private retryChapter(): void {
    const model: MangaReaderModel | null = this.model;
    if (model !== null) {
      model.reloadContent();
    }
  }

  private async retryPage(page: MangaPageItem): Promise<void> {
    const model: MangaReaderModel | null = this.model;
    if (model !== null) {
      model.retryPage(page.pageIndex);
      this.pageRevision = this.pageRevision + 1;
    }
  }

  // ------------------------------------------------------------ UI

  @Builder
  pageImage(page: MangaPageItem) {
    Stack() {
      if (page.loadState === MangaPageLoadState.FAILED) {
        Column() {
          Text('图片加载失败')
            .fontSize(HosType.body2)
            .fontColor(HosColors.onEmphasize)
          Text(page.imageUrl)
            .fontSize(HosType.caption)
            .fontColor('#AAFFFFFF')
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .margin({ top: 4, bottom: 8 })
          Button('重试')
            .fontSize(HosType.body3)
            .constraintSize({ minHeight: 30 })
            .backgroundColor(this.colors().accent)
            .onClick(() => {
              this.retryPage(page);
            })
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .padding(24)
      } else {
        Image(page.imageUrl)
          .width('100%')
          .height('100%')
          .objectFit(this.imageFit())
          .colorFilter(this.colorFilter())
          .onComplete(() => {
            const model: MangaReaderModel | null = this.model;
            if (model !== null && page.loadState !== MangaPageLoadState.READY) {
              model.markPageState(page.pageIndex, MangaPageLoadState.READY, '');
            }
          })
          .onError(() => {
            const model: MangaReaderModel | null = this.model;
            if (model !== null) {
              model.markPageState(page.pageIndex, MangaPageLoadState.FAILED, '图片加载失败');
            }
          })
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  zoomablePage(page: MangaPageItem) {
    Stack() {
      this.pageImage(page)
    }
    .width('100%')
    .height('100%')
    .scale({ x: this.zoom, y: this.zoom, centerX: '50%', centerY: '50%' })
    .translate({ x: this.panX, y: this.panY })
  }

  @Builder
  webtoonItem(page: MangaPageItem) {
    Column() {
      if (page.loadState === MangaPageLoadState.FAILED) {
        Column() {
          Text('图片加载失败')
            .fontSize(HosType.body2)
            .fontColor(HosColors.onEmphasize)
          Button('重试')
            .fontSize(HosType.body3)
            .constraintSize({ minHeight: 30 })
            .margin({ top: 8 })
            .backgroundColor(this.colors().accent)
            .onClick(() => {
              this.retryPage(page);
            })
        }
        .width('100%')
        .height(200)
        .justifyContent(FlexAlign.Center)
      } else {
        Image(page.imageUrl)
          .width('100%')
          .objectFit(ImageFit.Contain)
          .colorFilter(this.colorFilter())
          .onError(() => {
            const model: MangaReaderModel | null = this.model;
            if (model !== null) {
              model.markPageState(page.pageIndex, MangaPageLoadState.FAILED, '图片加载失败');
            }
          })
      }
    }
    .width('100%')
    .padding({
      left: this.settings.sidePaddingPercent,
      right: this.settings.sidePaddingPercent
    })
    .margin({ bottom: this.settings.scrollMode === MangaScrollMode.WEBTOON_WITH_GAP ? 8 : 0 })
  }

  @Builder
  pageArea() {
    Stack() {
      if (this.loading) {
        LoadingProgress()
          .width(40)
          .height(40)
          .color(HosColors.onEmphasize)
      } else if (this.errorMessage.length > 0) {
        Column() {
          Text(this.errorMessage)
            .fontSize(HosType.body2)
            .fontColor(HosColors.onEmphasize)
            .textAlign(TextAlign.Center)
            .padding({ left: 32, right: 32 })
          Row({ space: 20 }) {
            Text('返回')
              .fontSize(HosType.body2)
              .fontColor(HosColors.separator)
              .onClick(() => {
                this.onExit();
              })
            Text('重试')
              .fontSize(HosType.body2)
              .fontColor(this.colors().accent)
              .onClick(() => {
                this.retryChapter();
              })
          }
          .margin({ top: 16 })
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
      } else if (this.chapterLoading) {
        LoadingProgress()
          .width(40)
          .height(40)
          .color(HosColors.onEmphasize)
      } else if (this.pages.length === 0) {
        Text('本章没有图片')
          .fontSize(HosType.body2)
          .fontColor(HosColors.onEmphasize)
      } else if (this.isWebtoon()) {
        List() {
          ForEach(this.pages, (page: MangaPageItem) => {
            ListItem() {
              this.webtoonItem(page)
            }
          }, (page: MangaPageItem) => page.key + '|' + this.pageRevision.toString())
        }
        .width('100%')
        .height('100%')
        .scrollBar(BarState.Off)
        .onScrollIndex((first: number) => {
          const model: MangaReaderModel | null = this.model;
          if (model !== null) {
            model.setCurrentPage(first);
          }
        })
      } else {
        Swiper() {
          ForEach(this.displayPages(), (page: MangaPageItem) => {
            this.zoomablePage(page)
          }, (page: MangaPageItem) => page.key + '|' + this.pageRevision.toString())
        }
        .index(this.displayIndex())
        .indicator(false)
        .loop(false)
        .vertical(this.isTopToBottom())
        .disableSwipe(this.zoom > 1.01)
        .layoutWeight(1)
        .width('100%')
        .height('100%')
        .onChange((index: number) => {
          this.resetZoom();
          const model: MangaReaderModel | null = this.model;
          if (model !== null) {
            model.setCurrentPage(this.realIndex(index));
          }
        })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.backgroundColorString())
  }

  @Builder
  topBar() {
    Row() {
      Text('返回')
        .width(52)
        .textAlign(TextAlign.Center)
        .fontSize(HosType.body2)
        .fontColor(HosColors.onEmphasize)
        .padding({ top: 10, bottom: 10 })
        .accessibilityText('返回')
        .onClick(() => {
          this.onExit();
        })
      Column() {
        Text(this.settings.hideMangaTitle || this.bookName.length === 0 ? this.chapterName : this.bookName)
          .width('100%')
          .textAlign(TextAlign.Center)
          .fontSize(HosType.subtitle1)
          .fontWeight(FontWeight.Medium)
          .fontColor(HosColors.onEmphasize)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (!this.settings.hideMangaTitle) {
          Text(this.chapterName)
            .width('100%')
            .textAlign(TextAlign.Center)
            .fontSize(HosType.caption)
            .fontColor('#CCFFFFFF')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .layoutWeight(1)
      Row({ space: HosSpacing.xs }) {
        Text(this.autoReadEnabled ? '自动中' : '自动')
          .fontSize(HosType.caption)
          .fontColor(this.autoReadEnabled ? this.colors().accent : HosColors.onEmphasize)
          .padding(6)
          .accessibilityText(this.autoReadEnabled ? '关闭自动阅读' : '开启自动阅读')
          .onClick(() => {
            this.toggleAutoRead();
          })
        Text('换源')
          .fontSize(HosType.caption)
          .fontColor(HosColors.onEmphasize)
          .padding(6)
          .accessibilityText('打开源操作')
          .onClick(() => {
            this.openSourceActions();
          })
        Text('缓存')
          .fontSize(HosType.caption)
          .fontColor(HosColors.onEmphasize)
          .padding(6)
          .accessibilityText('打开缓存操作')
          .onClick(() => {
            this.openCacheActions();
          })
        Text('目录')
          .fontSize(HosType.caption)
          .fontColor(HosColors.onEmphasize)
          .padding(6)
          .accessibilityText('打开目录')
          .onClick(() => {
            this.openSheet(MangaReaderSheet.CATALOG);
          })
        Text('设置')
          .fontSize(HosType.caption)
          .fontColor(HosColors.onEmphasize)
          .padding(6)
          .accessibilityText('打开设置')
          .onClick(() => {
            this.openCategory(MangaReaderSettingsCategory.READING);
          })
      }
      .width(210)
      .justifyContent(FlexAlign.End)
    }
    .width('100%')
    .height(TOP_BAR_HEIGHT)
    .padding({ left: 6, right: 8 })
    .backgroundColor(HosColors.maskThick)
  }

  @Builder
  bottomBar() {
    Column() {
      Row({ space: HosSpacing.md }) {
        Text('上一章')
          .fontSize(HosType.caption)
          .fontColor(HosColors.onEmphasize)
          .onClick(() => {
            const model: MangaReaderModel | null = this.model;
            if (model !== null) {
              this.resetZoom();
              model.previousChapter();
            }
          })
        Slider({
          value: this.currentPage,
          min: 0,
          max: Math.max(0, this.pages.length - 1),
          step: 1,
          style: SliderStyle.OutSet
        })
          .layoutWeight(1)
          .selectedColor(this.colors().accent)
          .trackColor('#55FFFFFF')
          .accessibilityText('阅读进度')
          .onChange((value: number) => {
            const model: MangaReaderModel | null = this.model;
            if (model !== null) {
              this.resetZoom();
              model.setCurrentPage(Math.round(value));
            }
          })
        Text('下一章')
          .fontSize(HosType.caption)
          .fontColor(HosColors.onEmphasize)
          .onClick(() => {
            const model: MangaReaderModel | null = this.model;
            if (model !== null) {
              this.resetZoom();
              model.nextChapter();
            }
          })
      }
      .width('100%')

      Row() {
        if (!this.settings.hideChapterName) {
          Text(this.chapterName)
            .fontSize(HosType.caption)
            .fontColor('#BBFFFFFF')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
        } else {
          Blank()
        }
        if (!this.settings.hidePageNumber) {
          Text((this.currentPage + 1).toString() + '/' + this.pages.length.toString())
            .fontSize(HosType.caption)
            .fontColor('#BBFFFFFF')
            .margin({ left: 12 })
        }
        if (this.chapterCount > 0) {
          Text('章 ' + (this.chapterIndexInList() + 1).toString() + '/' + this.chapterCount.toString())
            .fontSize(HosType.caption)
            .fontColor('#99FFFFFF')
            .margin({ left: 12 })
        }
      }
      .width('100%')
      .margin({ top: 2 })
    }
    .width('100%')
    .height(BOTTOM_BAR_HEIGHT)
    .padding({ left: 14, right: 14, top: 6 })
    .backgroundColor(HosColors.maskThick)
  }

  /** 底栏展示用：当前章在目录里的位置（模型里没有直接暴露 chapterIndex，这里按标题反查） */
  private chapterIndexInList(): number {
    for (let i = 0; i < this.chapters.length; i++) {
      if (this.chapters[i].title === this.chapterName) {
        return i;
      }
    }
    return 0;
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        this.pageArea()
      }
      .width('100%')
      .height('100%')
      .gesture(
        GestureGroup(GestureMode.Exclusive,
          TapGesture({ count: 2 })
            .onAction(() => {
              this.toggleZoom();
            }),
          GestureGroup(GestureMode.Parallel,
            TapGesture({ count: 1 })
              .onAction((event: GestureEvent) => {
                this.handleTap(event);
              }),
            PinchGesture({ fingers: 2 })
              .onActionStart(() => {
                this.onPinchStart();
              })
              .onActionUpdate((event: GestureEvent) => {
                this.onPinchUpdate(event);
              }),
            PanGesture({ fingers: 1 })
              .onActionStart(() => {
                this.onPanStart();
              })
              .onActionUpdate((event: GestureEvent) => {
                this.onPanUpdate(event);
              })
          )
        )
      )

      if (this.menuVisible) {
        Column() {
          this.topBar()
          Blank()
          this.bottomBar()
        }
        .width('100%')
        .height('100%')
        .hitTestBehavior(HitTestMode.Transparent)
      }

      if (this.activeSheet === MangaReaderSheet.CATALOG) {
        Column() {
          MangaCatalogView({
            theme: this.theme,
            chapters: this.chapters,
            currentIndex: this.chapterIndexInList(),
            currentTitle: this.chapterName,
            onSelect: (chapterIndex: number): void => {
              this.selectChapter(chapterIndex);
            },
            onClose: (): void => {
              this.closeSheet();
            }
          })
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.End)
        .backgroundColor(HosColors.maskRegular)
      }

      if (this.activeSheet === MangaReaderSheet.SETTINGS) {
        Column() {
          MangaSettingsView({
            theme: this.theme,
            settings: this.settings,
            category: this.settingsCategory,
            onCategory: (category: number): void => {
              this.openCategory(category);
            },
            onBool: (key: string, value: boolean): void => {
              this.onBool(key, value);
            },
            onNumber: (key: string, value: number): void => {
              this.onNumber(key, value);
            },
            onClose: (): void => {
              this.closeSheet();
            }
          })
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.End)
        .backgroundColor(HosColors.maskRegular)
      }

      if (this.activeSheet === MangaReaderSheet.SOURCE_ACTIONS) {
        Column() {
          MangaSourceActionsView({
            theme: this.theme,
            sourceName: this.sourceName,
            choices: this.sourceChoices,
            loading: this.changeSourceLoading,
            message: this.changeSourceMessage,
            onRefreshChapter: (): void => {
              const model: MangaReaderModel | null = this.model;
              if (model !== null) {
                model.refreshChapter();
              }
            },
            onOpenPicker: (): void => {
              const model: MangaReaderModel | null = this.model;
              if (model !== null) {
                model.loadSourceChoices();
              }
            },
            onPickSource: (sourceUrl: string): void => {
              const model: MangaReaderModel | null = this.model;
              if (model !== null) {
                model.changeSourceTo(sourceUrl);
              }
            },
            onClose: (): void => {
              this.closeSheet();
            }
          })
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.End)
        .backgroundColor(HosColors.maskRegular)
      }

      if (this.activeSheet === MangaReaderSheet.CACHE_ACTIONS) {
        Column() {
          MangaCacheActionsView({
            theme: this.theme,
            chapterIndex: this.currentChapterIndex,
            chapterCount: this.chapterCount,
            message: this.errorMessage,
            onCache: (selection: number): void => {
              const model: MangaReaderModel | null = this.model;
              if (model !== null) {
                model.cacheChapters(selection);
              }
            },
            onClose: (): void => {
              this.closeSheet();
            }
          })
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.End)
        .backgroundColor(HosColors.maskRegular)
      }
    }
    .width('100%')
    .height('100%')
    .onAreaChange((oldArea: Area, newArea: Area) => {
      const width: number = parseFloat(newArea.width.toString());
      const height: number = parseFloat(newArea.height.toString());
      if (!Number.isNaN(width) && width > 0) {
        this.viewWidth = width;
      }
      if (!Number.isNaN(height) && height > 0) {
        this.viewHeight = height;
      }
    })
  }
}
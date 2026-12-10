/**
 * 视频播放。上游：ui/book/video/VideoPlayerScreen.kt（1481 行）。
 *
 * 组件映射：
 *   Scaffold + 顶栏（返回 / 书名）              → 页内顶栏 Row
 *   Android VideoView / ExoPlayer（play/pause/seek）→ ArkUI Video + VideoController
 *   倍速菜单（0.5x-2x）                        → 内联动作行
 *   章节列表（Drawer）                          → bindSheet + List
 *   字幕 / 弹幕 / 画中画 / 小窗                  → 不可用（见清单 8-11）
 *
 * 功能点清单：
 *   [x] 1. 加载书与章节（AppModule.books.getBook / AppModule.chapters 取章节列表）
 *   [x] 2. 播放 / 暂停（VideoController.start / pause）
 *   [x] 3. 进度（onUpdate 回调 → 当前秒 / 总秒）
 *   [x] 4. 倍速（0.5 / 1 / 1.5 / 2）：Video 构造参数 currentProgressRate
 *          （video.d.ts:377；VideoAttribute 无 speed 方法，运行期改倍速靠参数随状态重算）
 *   [x] 5. 章节切换（bindSheet 列表，选中后换 src 重播）
 *   [x] 6. 自动播下一章（onFinish → 下一章）
 *   [ ] 7. 字幕（外挂 srt/ass）：不可用 —— 端上没有字幕解析与叠加层（help/subtitle 未移植）
 *   [ ] 8. 弹幕：不可用 —— 上游接的是书源弹幕接口，本端无对应数据面
 *   [ ] 9. 画中画 / 后台小窗（VideoFloatingWindow）：不可用 —— 鸿蒙侧需 PiP 能力与
 *          长时任务声明，本批不申请权限，不摆假开关
 *   [ ] 10. 手势调节亮度/音量/进度：不可用 —— 上游用窗口亮度接口，本端未接
 *   [ ] 11. 投屏（Cast）：不可用 —— 端上无投屏通道
 *
 * 数据：AppModule.books（data/dao/BookDao.ets:146 video 查询）、AppModule.chapters；
 *       书类型位 constant/BookType.ets:8 video = 0b100。
 */
import { AppModule } from '../../../di/AppModule';
import { Book } from '../../../data/entities/Book';
import { BookChapter } from '../../../data/entities/BookChapter';
import { HosColors, HosRadius, HosSizes, HosType } from '../../theme/HosTokens';
import { Logger } from '../../../utils/AppLog';
import { AppToast } from '../../common';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

const SPEEDS: number[] = [0.5, 1, 1.5, 2];

@Component
export struct VideoPlayerScreen {
  @StorageProp('md3.revision') kitRevision: number = 0;
  @Prop bookUrl: string = '';
  onBack: () => void = () => {};

  @State private bookName: string = '';
  @State private chapters: BookChapter[] = [];
  @State private chapterIndex: number = 0;
  @State private src: string = '';
  @State private playing: boolean = false;
  @State private positionSec: number = 0;
  @State private durationSec: number = 0;
  @State private speedIndex: number = 1;
  @State private showChapters: boolean = false;
  @State private loaded: boolean = false;

  private controller: VideoController = new VideoController();

  aboutToAppear(): void {
    this.load();
  }


  private async load(): Promise<void> {
    try {
      const book: Book | null = await AppModule.books.getBook(this.bookUrl);
      if (book !== null) {
        this.bookName = book.name;
        this.chapterIndex = book.durChapterIndex;
      }
      const list: BookChapter[] = await AppModule.chapters.getChapterList(this.bookUrl);
      this.chapters = list;
      if (list.length > 0) {
        const index: number = this.chapterIndex >= 0 && this.chapterIndex < list.length ? this.chapterIndex : 0;
        this.chapterIndex = index;
        this.src = list[index].url;
      }
      this.loaded = true;
    } catch (error) {
      this.loaded = true;
      Logger.error('VideoPlayerScreen.load failed: ' + (error as Error).message);
      AppToast.show('读取视频失败：' + (error as Error).message);
    }
  }

  private togglePlay(): void {
    if (this.playing) {
      this.controller.pause();
      this.playing = false;
      return;
    }
    this.controller.start();
    this.playing = true;
  }

  private playChapter(index: number): void {
    if (index < 0 || index >= this.chapters.length) {
      return;
    }
    this.chapterIndex = index;
    this.src = this.chapters[index].url;
    this.positionSec = 0;
    this.playing = true;
  }

  private formatTime(seconds: number): string {
    const total: number = seconds < 0 ? 0 : Math.floor(seconds);
    const minutes: number = Math.floor(total / 60);
    const rest: number = total % 60;
    return minutes.toString() + ':' + (rest < 10 ? '0' : '') + rest.toString();
  }

  @Builder
  chapterSheet() {
    Column() {
      Text('章节（共 ' + this.chapters.length.toString() + ' 章）')
        .fontSize(HosType.subtitle1)
        .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
        .padding(KitTheme.spacing.md)
      List({ space: KitTheme.spacing.xs }) {
        ForEach(this.chapters, (chapter: BookChapter, index: number) => {
          ListItem() {
            Text(chapter.title)
              .fontSize(HosType.body3)
              .fontColor(index === this.chapterIndex ? KitTheme.scheme(this.kitRevision).primary : KitTheme.scheme(this.kitRevision).onSurface)
              .width('100%')
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .padding({ left: KitTheme.spacing.lg, right: KitTheme.spacing.lg, top: KitTheme.spacing.sm, bottom: KitTheme.spacing.sm })
              .onClick(() => {
                this.playChapter(index);
                this.showChapters = false;
              })
          }
        }, (chapter: BookChapter) => chapter.url)
      }
      .width('100%')
      .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
  }

  build() {
    Column() {
      Row() {
        Text('返回')
          .fontSize(HosType.body2)
          .fontColor(KitTheme.scheme(this.kitRevision).primary)
          .height(HosSizes.topBarHeight)
          .padding({ left: KitTheme.spacing.lg, right: KitTheme.spacing.sm })
          .onClick(() => {
            this.onBack();
          })
        Text(this.bookName.length > 0 ? this.bookName : '视频')
          .fontSize(HosType.subtitle1)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text('目录')
          .fontSize(HosType.body2)
          .fontColor(KitTheme.scheme(this.kitRevision).primary)
          .height(HosSizes.topBarHeight)
          .padding({ left: KitTheme.spacing.sm, right: KitTheme.spacing.lg })
          .onClick(() => {
            this.showChapters = true;
          })
      }
      .width('100%')
      .height(HosSizes.topBarHeight)
      .backgroundColor(KitTheme.scheme(this.kitRevision).background)

      if (!this.loaded) {
        Text('正在读取视频信息…')
          .fontSize(HosType.body2)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
          .layoutWeight(1)
          .padding(KitTheme.spacing.lg)
      } else if (this.src.length === 0) {
        Column() {
          Text('没有可播放的章节地址')
            .fontSize(HosType.body2)
            .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          Text('本书章节列表为空，或章节 url 不是本地/网络视频地址。')
            .fontSize(HosType.body3)
            .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
            .margin({ top: KitTheme.spacing.sm })
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        Video({
          src: this.src,
          controller: this.controller,
          // 倍速只能作为构造参数传：video.d.ts:377 currentProgressRate?: number | string | PlaybackSpeed
          // （VideoAttribute 上没有 speed 方法；运行期改倍速靠本参数随 @State 重算）
          currentProgressRate: SPEEDS[this.speedIndex]
        })
          .width('100%')
          .layoutWeight(1)
          .autoPlay(false)
          .controls(false)
          .onUpdate((event: PlaybackInfo): void => {
            // PlaybackInfo 只有 time（video.d.ts:268）；总时长由 onPrepared 的 PreparedInfo 给
            if (event) {
              this.positionSec = event.time;
            }
          })
          .onPrepared((event: PreparedInfo): void => {
            this.durationSec = event.duration;
          })
          .onFinish((): void => {
            this.playChapter(this.chapterIndex + 1);
          })
          .onError((): void => {
            AppToast.show('视频加载失败：' + this.src);
          })
      }

      Row() {
        Text(this.playing ? '暂停' : '播放')
          .fontSize(HosType.body2)
          .fontColor(KitTheme.scheme(this.kitRevision).onPrimary)
          .height(HosSizes.mediumButton)
          .padding({ left: KitTheme.spacing.lg, right: KitTheme.spacing.lg })
          .backgroundColor(KitTheme.scheme(this.kitRevision).primary)
          .borderRadius(HosRadius.button)
          .onClick(() => {
            this.togglePlay();
          })
        Text(this.formatTime(this.positionSec) + ' / ' + this.formatTime(this.durationSec))
          .fontSize(HosType.caption)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
          .padding({ left: KitTheme.spacing.md })
        Blank()
        Text(SPEEDS[this.speedIndex].toString() + 'x')
          .fontSize(HosType.body3)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          .height(HosSizes.mediumButton)
          .padding({ left: KitTheme.spacing.md, right: KitTheme.spacing.md })
          .backgroundColor(HosColors.componentNormal)
          .borderRadius(HosRadius.smallButton)
          .onClick(() => {
            this.speedIndex = (this.speedIndex + 1) % SPEEDS.length;
          })
      }
      .width('100%')
      .padding(KitTheme.spacing.md)
      .border({ width: { top: 1 }, color: KitTheme.scheme(this.kitRevision).outlineVariant })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(KitTheme.scheme(this.kitRevision).background)
    .bindSheet(this.showChapters, this.chapterSheet(), {
      height: SheetSize.LARGE,
      onDisappear: () => {
        this.showChapters = false;
      }
    })
  }
}
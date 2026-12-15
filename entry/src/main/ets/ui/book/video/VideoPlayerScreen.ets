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
 *   [x] 1. 加载书与章节（AppModule.books.getBook / AppModule.chapters 取章节列表；tocUrl 为空先拉详情、
 *          库中无目录再按上游 model/VideoPlay.kt:208-219 用 AppModule.videoContentRepository 拉目录并落库）
 *   [x] 2. 播放 / 暂停（VideoController.start / pause）
 *   [x] 3. 进度（onUpdate 回调 → 当前秒 / 总秒）
 *   [x] 4. 倍速（0.5 / 1 / 1.5 / 2）：Video 构造参数 currentProgressRate
 *          （video.d.ts:377；VideoAttribute 无 speed 方法，运行期改倍速靠参数随状态重算）；
 *          档位落 PreferKey.videoPlaySpeed（上游 model/VideoPlay.kt:181-183 的 int 百分数口径，100 = 1x），
 *          会话初值同键读回（读不到 = 1x）
 *   [x] 5. 章节切换（bindSheet 列表，选中后换 src 重播）
 *   [x] 6. 自动播下一章（onFinish → 下一章）
 *   [ ] 7. 字幕（外挂 srt/ass）：不可用 —— 端上没有字幕解析与叠加层（help/subtitle 未移植）
 *   [ ] 8. 弹幕：不可用 —— 上游取 VideoContentRepository.loadMedia 返回的 VideoMedia.danmaku；
 *          本端 loadMedia / resolvePlayUrl 未实现（缺播放器层 MediaItem），数据面仍缺
 *   [ ] 9. 画中画 / 后台小窗（VideoFloatingWindow）：不可用 —— 鸿蒙侧需 PiP 能力与
 *          长时任务声明，本批不申请权限，本屏不摆入口；设置面板只落 PreferKey.videoFloatingEnabled
 *          偏好（VideoSettingsPanel.ets），消费点待 PiP 能力卡
 *   [ ] 10. 手势调节亮度/音量/进度：不可用 —— 上游用窗口亮度接口，本端未接
 *   [ ] 11. 投屏（Cast）：不可用 —— 端上无投屏通道
 *
 * 残留（本次接线只落了「取目录」这一半）：
 *   1. 上游 playCurrent 走 VideoContentRepository.loadMedia（规则解析真实 playUrl + headers），本端未实现，
 *      故 src 仍是章节行的 url；取链（loadMedia / resolvePlayUrl）需另开卡。
 *   2. 上游 BookRepository.replaceChaptersAndUpdateBook 是一次事务 + 换 bookUrl 时迁移旧行；本端没有该口，
 *      按 canonical 入口分两步落库且不迁移旧行；无书源时上游 error(source_not_found)，本屏退化为只用库中目录。
 *
 * 设置面板（#434 设置半边，VideoSettingsPanel.ets）：五个既有键（videoPlaySpeed / videoAutoPlay /
 *   videoStartFull / videoDanmakuShow / videoFloatingEnabled）；本屏只接 speedIndex -> videoPlaySpeed
 *   一个消费点，其余四个键先只落偏好（消费点归 #434 主体区）。面板入口留桩：showVideoSettings +
 *   videoSettingsSheet() 挂在控制行上，由 C6b 的视频形态下栏置 true（本卡不碰 ui/reader/**）。
 *
 * 数据：AppModule.books（data/dao/BookDao.ets:146 video 查询）、AppModule.chapters、
 *       AppModule.videoContentRepository（装配见 di/AppModule.ets）；书类型位 constant/BookType.ets:8 video = 0b100。
 */
import { AppModule } from '../../../di/AppModule';
import { Book } from '../../../data/entities/Book';
import { BookChapter } from '../../../data/entities/BookChapter';
import { BookSource } from '../../../data/entities/BookSource';
import { HosColors, HosRadius, HosSizes, HosSpacing, HosType } from '../../theme/HosTokens';
import { Logger } from '../../../utils/AppLog';
import { AppToast } from '../../common';
import {
  VIDEO_SPEED_OPTIONS,
  VideoSettingsPanel,
  readVideoSpeedIndex,
  videoSpeedLabel,
  writeVideoSpeedIndex
} from './VideoSettingsPanel';

@Component
export struct VideoPlayerScreen {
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
  /**
   * 视频设置面板挂点（C6b #434 主体并入时由视频形态下栏置 true）。
   * 本卡只留桩：置 true 即弹出 VideoSettingsPanel；下栏入口按钮归 C6b，本卡不碰 ui/reader/**。
   */
  @State private showVideoSettings: boolean = false;
  @State private loaded: boolean = false;

  private controller: VideoController = new VideoController();

  aboutToAppear(): void {
    // 会话初值来自 PreferKey.videoPlaySpeed（上游 model/VideoPlay.kt:181-183 getInt ?: 100 的本端写法）
    this.speedIndex = readVideoSpeedIndex();
    this.load();
  }

  aboutToDisappear(): void {
    // 上游 model/VideoPlay.kt:569 在模型释放时 launch(Dispatchers.IO) { contentRepository.clearTempFiles() }；
    // 本端没有常驻 VideoPlay 模型，释放点取本屏销毁（生命周期替身：清空 video_temp 内容、保留目录本身）；
    // 与上游一致地不阻塞，失败只记日志。
    AppModule.videoContentRepository.clearTempFiles().catch((error: Error) => {
      Logger.error('VideoPlayerScreen.clearTempFiles failed: ' + error.message);
    });
  }


  private async load(): Promise<void> {
    try {
      const book: Book | null = await AppModule.books.getBook(this.bookUrl);
      let list: BookChapter[] = [];
      if (book !== null) {
        this.bookName = book.name;
        this.chapterIndex = book.durChapterIndex;
        // 上游 model/VideoPlay.kt:204 书源缺失即 error(source_not_found)；本屏是本地/在线视频共用入口
        // （ui/main/MainShell.ets:479-484 按 BookType.video 位分派，origin 可以是本地标签），
        // 无书源时退化为只用库中目录，不按上游报错（差异见类头「残留」段）。
        const source: BookSource | null = await AppModule.bookSources.getBookSource(book.origin);
        // 上游 :209-211「书架直开视频书时可能还没有详情和目录（AddToBookshelfUseCase 只插书）」：tocUrl 为空先拉详情
        if (source !== null && book.tocUrl.length === 0) {
          await AppModule.videoContentRepository.loadBookInfo(source, book);
        }
        list = await AppModule.chapters.getChapterList(book.bookUrl);
        if (source !== null && list.length === 0) {
          list = await AppModule.videoContentRepository.loadChapters(source, book);
          // 上游 :215-216「目录主键带 index，规则返回的顺序即最终顺序」
          for (let i: number = 0; i < list.length; i++) {
            list[i].index = i;
          }
          // 上游 :217 bookRepository.replaceChaptersAndUpdateBook(book, chapters, oldBookUrl)：本端没有该事务口，
          // 按 canonical 入口分两步落库（先目录覆盖写、再书籍行）；loadBookInfo 改写 bookUrl 时（上游 :206-207
          // 先取 oldBookUrl）本端不做旧行迁移。
          await AppModule.books.insertChapters(book.bookUrl, list);
          await AppModule.books.update(book);
        }
      }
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

  /** 倍速点一下前进一档（行为不变：四档循环）；同时落 PreferKey.videoPlaySpeed（上游 playSpeed setter 口径） */
  private cycleSpeed(): void {
    const next: number = (this.speedIndex + 1) % VIDEO_SPEED_OPTIONS.length;
    this.speedIndex = next;
    writeVideoSpeedIndex(next);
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
        .fontColor(HosColors.textPrimary)
        .padding(HosSpacing.md)
      List({ space: HosSpacing.xs }) {
        ForEach(this.chapters, (chapter: BookChapter, index: number) => {
          ListItem() {
            Text(chapter.title)
              .fontSize(HosType.body3)
              .fontColor(index === this.chapterIndex ? HosColors.emphasize : HosColors.textPrimary)
              .width('100%')
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .padding({ left: HosSpacing.lg, right: HosSpacing.lg, top: HosSpacing.sm, bottom: HosSpacing.sm })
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

  /** 视频设置面板（入口挂点见 showVideoSettings；本卡只留桩，不自绘入口按钮） */
  @Builder
  videoSettingsSheet() {
    VideoSettingsPanel({
      onSpeedIndexChange: (index: number): void => {
        // 面板改档 -> 本屏内存态跟着走（持久化已由面板写 PreferKey.videoPlaySpeed）
        this.speedIndex = index;
      }
    })
  }

  build() {
    Column() {
      Row() {
        Text('返回')
          .fontSize(HosType.body2)
          .fontColor(HosColors.emphasize)
          .height(HosSizes.topBarHeight)
          .padding({ left: HosSpacing.lg, right: HosSpacing.sm })
          .onClick(() => {
            this.onBack();
          })
        Text(this.bookName.length > 0 ? this.bookName : '视频')
          .fontSize(HosType.subtitle1)
          .fontColor(HosColors.textPrimary)
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text('目录')
          .fontSize(HosType.body2)
          .fontColor(HosColors.emphasize)
          .height(HosSizes.topBarHeight)
          .padding({ left: HosSpacing.sm, right: HosSpacing.lg })
          .onClick(() => {
            this.showChapters = true;
          })
      }
      .width('100%')
      .height(HosSizes.topBarHeight)
      .backgroundColor(HosColors.background)

      if (!this.loaded) {
        Text('正在读取视频信息…')
          .fontSize(HosType.body2)
          .fontColor(HosColors.textSecondary)
          .layoutWeight(1)
          .padding(HosSpacing.lg)
      } else if (this.src.length === 0) {
        Column() {
          Text('没有可播放的章节地址')
            .fontSize(HosType.body2)
            .fontColor(HosColors.textPrimary)
          Text('本书章节列表为空，或章节 url 不是本地/网络视频地址。')
            .fontSize(HosType.body3)
            .fontColor(HosColors.textSecondary)
            .margin({ top: HosSpacing.sm })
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
          currentProgressRate: VIDEO_SPEED_OPTIONS[this.speedIndex]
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
          .fontColor(HosColors.onEmphasize)
          .height(HosSizes.mediumButton)
          .padding({ left: HosSpacing.lg, right: HosSpacing.lg })
          .backgroundColor(HosColors.emphasize)
          .borderRadius(HosRadius.button)
          .onClick(() => {
            this.togglePlay();
          })
        Text(this.formatTime(this.positionSec) + ' / ' + this.formatTime(this.durationSec))
          .fontSize(HosType.caption)
          .fontColor(HosColors.textSecondary)
          .padding({ left: HosSpacing.md })
        Blank()
        Text(videoSpeedLabel(this.speedIndex))
          .fontSize(HosType.body3)
          .fontColor(HosColors.textPrimary)
          .height(HosSizes.mediumButton)
          .padding({ left: HosSpacing.md, right: HosSpacing.md })
          .backgroundColor(HosColors.componentNormal)
          .borderRadius(HosRadius.smallButton)
          .onClick(() => {
            this.cycleSpeed();
          })
      }
      .width('100%')
      .padding(HosSpacing.md)
      .border({ width: { top: 1 }, color: HosColors.separator })
      // 视频设置面板挂点（C6b #434 从视频形态下栏置 showVideoSettings = true）；
      // 与目录 sheet 分挂两个节点，避免同一节点两次 bindSheet 互相覆盖
      .bindSheet(this.showVideoSettings, this.videoSettingsSheet(), {
        height: SheetSize.MEDIUM,
        onDisappear: () => {
          this.showVideoSettings = false;
        }
      })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(HosColors.background)
    .bindSheet(this.showChapters, this.chapterSheet(), {
      height: SheetSize.LARGE,
      onDisappear: () => {
        this.showChapters = false;
      }
    })
  }
}
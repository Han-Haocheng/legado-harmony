/**
 * 视频播放。上游：ui/book/video/VideoPlayerScreen.kt（1481 行）。
 *
 * 组件映射（#434 C6 后的现状态）：
 *   Scaffold（顶栏/底栏）                        → 统一阅读壳（上栏 HdsNavigation 标题栏 + 下栏 ReaderBottomBar）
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
 *   [x] 6. 播完去向（onFinish）：videoLoopEnabled 开 → 回 0 重播本片（读出口 readVideoLoop）；关 → 自动播下一章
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
 * #434 C6 主体并入统一阅读壳（形态先例 = #433 C5 漫画，95383bf）：
 *   挂载链 = MainNavGraph（ROUTE_READ_VIDEO）→ ReaderShell bodySlot（contentForm=video 分支）→ 本组件；
 *   上栏 = 壳的 HdsNavigation 标题栏（书名/章名），本屏自绘顶栏（返回/书名/目录）已整体删除；
 *   下栏 = 壳尾槽 ReaderBottomBar 的 video 形态（行1 播放/暂停 + 进度；行2 目录/速度/全屏），
 *   命令走壳→芯单槽 ReaderBottomActionJump + bottomActionSeq（定式同 ReaderView / MangaReaderView）。
 *   上行：主体点按 onChromeToggle（上下栏显隐归壳 chromeVisible）、章名 onChapterChange、
 *   下栏读数 onBottomStateChange(进度文本, 播放中)（本形态两参，不套文本/漫画芯的三参出口）。
 *   本屏自绘控制行（播放/暂停 + 时间 + 倍速）已删除：承接面 = 下栏行1（播放/暂停、进度）与行2（速度面板）。
 *
 * 设置面板（#434 设置半边，VideoSettingsPanel.ets）：五个既有键（videoPlaySpeed / videoAutoPlay /
 *   videoStartFull / videoDanmakuShow / videoFloatingEnabled）。消费点（#434 C6b 补齐）：
 *   videoPlaySpeed → 本屏 Video 构造参数 currentProgressRate；videoAutoPlay → onPrepared 后起播；
 *   videoStartFull → 本屏首次准备完成后 requestFullscreen(true)；
 *   videoDanmakuShow / videoFloatingEnabled 仍只落偏好（弹幕数据面未移植、悬浮窗需 PiP 能力）。
 *   面板入口 = 下栏行2「速度」置 showVideoSettings = true（bindSheet 已备，#474）。
 *
 * 数据：AppModule.books（data/dao/BookDao.ets:146 video 查询）、AppModule.chapters、
 *       AppModule.videoContentRepository（装配见 di/AppModule.ets）；书类型位 constant/BookType.ets:8 video = 0b100。
 */
import { AppModule } from '../../../di/AppModule';
import { Book } from '../../../data/entities/Book';
import { BookChapter } from '../../../data/entities/BookChapter';
import { BookSource } from '../../../data/entities/BookSource';
import { HosColors, HosSpacing, HosType } from '../../theme/HosTokens';
import { Logger } from '../../../utils/AppLog';
import { AppToast } from '../../common';
import { ReaderActionId, ReaderMenuActionId, ReaderBottomActionJump } from '../../reader/ReaderMenuDefs';
import {
  VIDEO_SPEED_OPTIONS,
  VideoSettingsPanel,
  readVideoAutoPlay,
  readVideoLoop,
  readVideoSpeedIndex,
  readVideoStartFull
} from './VideoSettingsPanel';

/** #434 C6：视频芯在统一壳 bodySlot 的组件树读数句柄（壳的 READER_VIEW_ID 只证明「芯已挂载」，
 *  本 id 用于把「挂的是视频芯」与文本/漫画芯区分开——卡面「组件树读数」判据）。 */
export const VIDEO_PLAYER_VIEW_ID: string = 'video_player_view';

@Component
export struct VideoPlayerScreen {
  @Prop bookUrl: string = '';
  /** #434 C6：壳→芯命令投递（seq 自增触发 @Watch，载荷从 ReaderBottomActionJump 单槽取一次） */
  @Prop @Watch('onBottomActionSeqChange') bottomActionSeq: number = 0;
  /** #434 C6：主体点按上行 → 壳 toggleChrome（上下栏显隐唯一入口，形态同 ReaderView / MangaReaderView） */
  onChromeToggle: () => void = () => {};
  /** #434 C6：上栏 subTitle 数据源（壳 HdsNavigation 标题栏的章名） */
  onChapterChange: (chapterTitle: string) => void = (_chapterTitle: string) => {};
  /** #434 C6：下栏读数上行唯一出口（进度文本 / 播放中状态位）；本形态两参，不套文本/漫画芯的三参出口 */
  onBottomStateChange: (progressText: string, playing: boolean) => void =
    (_progressText: string, _playing: boolean) => {};
  // 本屏无错误态返回按钮（退出走壳的 HdsNavDestination 返回/系统返回），故不收 onExit 回调

  @State private chapters: BookChapter[] = [];
  @State private chapterIndex: number = 0;
  @State private src: string = '';
  @State private playing: boolean = false;
  @State private positionSec: number = 0;
  @State private durationSec: number = 0;
  @State private speedIndex: number = 1;
  @State private showChapters: boolean = false;
  /** #434 C6：设置面板挂点——下栏行2「速度」命令置 true（bindSheet 挂在本屏内层节点） */
  @State private showVideoSettings: boolean = false;
  @State private loaded: boolean = false;
  /** #434 C6：videoAutoPlay / videoStartFull 两个既有键的会话快照（aboutToAppear 各读一次） */
  @State private autoPlayOn: boolean = false;
  @State private startFullOn: boolean = false;
  /** #434 C6：全屏状态（Video.onFullscreenChange 上报，video.d.ts:842 / FullscreenInfo video.d.ts:209） */
  @State private isFullscreen: boolean = false;

  private controller: VideoController = new VideoController();
  /** #434 C6：起始全屏只在本次进屏的首次准备完成后请求一次（换章重进 onPrepared 不再重复） */
  private startFullApplied: boolean = false;
  /** #434 C6：下栏读数去抖键（进度文本 + 播放位；onUpdate 每 250ms 打到回调，相同即不重复上行） */
  private lastBottomKey: string = '';

  aboutToAppear(): void {
    // 会话初值来自 PreferKey.videoPlaySpeed（上游 model/VideoPlay.kt:181-183 getInt ?: 100 的本端写法）
    this.speedIndex = readVideoSpeedIndex();
    // #434 C6：两个「先只落偏好」的键转真实消费——读取走 VideoSettingsPanel 的既有读出口（不新起第二份读法）
    this.autoPlayOn = readVideoAutoPlay();
    this.startFullOn = readVideoStartFull();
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
        // #434 C6：上栏章名初值（壳 subTitle 的首次上行；换章后由 playChapter 再上行）
        this.onChapterChange(this.chapters[index].title);
      }
      this.loaded = true;
      this.notifyBottomState();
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
      this.notifyBottomState();
      return;
    }
    this.controller.start();
    this.playing = true;
    this.notifyBottomState();
  }

  // ------------------------------------------------------------ 壳→芯命令（#434 C6）

  /** #434 C6：统一壳命令投递（下栏行1/行2 共用一条单槽）。
   *  形态同 ReaderView / MangaReaderView.onBottomActionSeqChange：seq 触发 + 载荷只取一次，空载荷直接返回。
   *  各动作落到的既有实现：
   *    行1 播放/暂停 → togglePlay（VideoController.start / pause，与旧控制行同一个方法）
   *    行2 目录     → showChapters = true（本屏既有章节 List 弹层，选中即换章重播）
   *    行2 速度     → showVideoSettings = true（既有 VideoSettingsPanel 挂点，#474 已备 bindSheet）
   *    行2 全屏     → VideoController.requestFullscreen / exitFullscreen（video.d.ts:540 / :550，@since 7）；
   *                  状态由 onFullscreenChange 回填 isFullscreen，故键面语义是「全屏 ⇄ 退出全屏」切换 */
  private onBottomActionSeqChange(): void {
    const actionId: string = ReaderBottomActionJump.take();
    if (actionId.length === 0) {
      return;
    }
    if (actionId === ReaderActionId.VIDEO_PLAY_PAUSE) {
      this.togglePlay();
      return;
    }
    if (actionId === ReaderMenuActionId.TOC) {
      this.showChapters = true;
      return;
    }
    if (actionId === ReaderMenuActionId.INTERFACE) {
      this.showVideoSettings = true;
      return;
    }
    if (actionId === ReaderMenuActionId.VIDEO_FULLSCREEN) {
      if (this.isFullscreen) {
        this.controller.exitFullscreen();
      } else {
        this.controller.requestFullscreen(true);
      }
    }
  }

  /** #434 C6：下栏数据上行唯一出口（进度文本 + 播放中状态位）；去抖键相同即不重复上行。 */
  private notifyBottomState(): void {
    const text: string = this.progressText();
    const key: string = text + (this.playing ? '|1' : '|0');
    if (key === this.lastBottomKey) {
      return;
    }
    this.lastBottomKey = key;
    this.onBottomStateChange(text, this.playing);
  }

  /** #434 C6：下栏行1 中列读数（mm:ss / mm:ss；时长未知时 formatTime 归零）。 */
  private progressText(): string {
    return this.formatTime(this.positionSec) + ' / ' + this.formatTime(this.durationSec);
  }

  private playChapter(index: number): void {
    if (index < 0 || index >= this.chapters.length) {
      return;
    }
    this.chapterIndex = index;
    this.src = this.chapters[index].url;
    this.positionSec = 0;
    this.playing = true;
    // #434 C6：换章同步上栏章名与下栏读数（进度归零；新 src 的 durationSec 待 onPrepared 刷新）
    this.onChapterChange(this.chapters[index].title);
    this.notifyBottomState();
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

  /** 视频设置面板（#434 C6 起由下栏行2「速度」置 showVideoSettings 开；本屏不自绘入口按钮） */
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
    // #434 C6：主体并壳后本屏不再自绘上下栏（上栏 = 壳 HdsNavigation 标题栏，下栏 = 壳尾槽 ReaderBottomBar）。
    // 根节点挂目录 sheet；内层节点挂设置 sheet（#474 的 bindSheet 从已删除的控制行迁到本节点）。
    Column() {
      Column() {
        if (!this.loaded) {
          Column() {
            Text('正在读取视频信息…')
              .fontSize(HosType.body2)
              .fontColor(HosColors.textSecondary)
              .padding(HosSpacing.lg)
          }
          .width('100%')
          .height('100%')
          .justifyContent(FlexAlign.Center)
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
          .height('100%')
          .justifyContent(FlexAlign.Center)
        } else {
          Video({
            src: this.src,
            controller: this.controller,
            // 倍速只能作为构造参数传：video.d.ts:377 currentProgressRate?: number | string | PlaybackSpeed
            // （VideoAttribute 上没有 speed 方法；运行期改倍速靠本参数随 @State 重算，改档入口 = 下栏行2「速度」面板）
            currentProgressRate: VIDEO_SPEED_OPTIONS[this.speedIndex]
          })
            .width('100%')
            .height('100%')
            .autoPlay(false)
            .controls(false)
            // #434 C6：主体点按上行壳 toggleChrome（上下栏显隐唯一入口；控条由壳承载，故本屏 controls(false)）
            .onClick(() => {
              this.onChromeToggle();
            })
            .onUpdate((event: PlaybackInfo): void => {
              // PlaybackInfo 只有 time（video.d.ts:268）；总时长由 onPrepared 的 PreparedInfo 给
              if (event) {
                this.positionSec = event.time;
                this.notifyBottomState();
              }
            })
            .onPrepared((event: PreparedInfo): void => {
              this.durationSec = event.duration;
              // #434 C6：videoAutoPlay 转真实消费——上游 VideoPlay.kt:262/327/419 在准备完成后才起播
              if (this.autoPlayOn && !this.playing) {
                this.controller.start();
                this.playing = true;
              }
              // #434 C6：videoStartFull 转真实消费——上游 VideoPlayerContract.kt:28-33 的 state.isFullscreen 初值；
              // 只在本屏首次准备完成后请求一次（换章重进 onPrepared 不再重复）
              if (this.startFullOn && !this.startFullApplied) {
                this.startFullApplied = true;
                this.controller.requestFullscreen(true);
              }
              this.notifyBottomState();
            })
            .onFinish((): void => {
              // #434 循环消费点（本端新增键 videoLoopEnabled 的唯一消费点）：读到 true 回 0 重播本片，
              // false 走既有「自动播下一章」——非循环路径逐字不动。
              // 用 controller 归零而非重载源：src 值不变时重设 @State 不触发 Video 重载；
              // 签名 video.d.ts:528 setCurrentTime(value) / :488 start()（本版控制器无 seek）。
              if (readVideoLoop()) {
                this.positionSec = 0;
                this.playing = true;
                this.controller.setCurrentTime(0);
                this.controller.start();
                this.notifyBottomState();
                return;
              }
              this.playChapter(this.chapterIndex + 1);
            })
            .onError((): void => {
              AppToast.show('视频加载失败：' + this.src);
            })
            // #434 C6：全屏状态回落（requestFullscreen / exitFullscreen 与用户经组件自带控制器退出的路径都上报）
            .onFullscreenChange((info: FullscreenInfo): void => {
              this.isFullscreen = info.fullscreen;
            })
        }
      }
      .width('100%')
      .layoutWeight(1)
      // 视频设置面板挂点（#434 C6：下栏行2「速度」命令置 showVideoSettings = true）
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
    // 目录 sheet 仍挂根节点（与设置 sheet 分挂两个节点，避免同一节点两次 bindSheet 互相覆盖）
    .bindSheet(this.showChapters, this.chapterSheet(), {
      height: SheetSize.LARGE,
      onDisappear: () => {
        this.showChapters = false;
      }
    })
    .id(VIDEO_PLAYER_VIEW_ID)
  }
}
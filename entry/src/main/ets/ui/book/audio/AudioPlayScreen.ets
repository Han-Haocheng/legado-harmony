/**
 * 听书播放。上游：ui/book/audio/AudioPlayScreen.kt（870 行，pin 2e2c63c）。
 *
 * 导航形态：上游由 MainNavGraph.kt:2031-2131 的 AudioPlayerMorphOverlay（DisposableEffect +
 *   AudioPlay.register）以形变 overlay 呈现；本端用 NavDestination 路由承载（ROUTE_AUDIO_PLAY）。
 *   差异属导航形态，不影响功能点与操作结果；形变动画本端不做。
 *
 * 本屏只发 intent + 渲染 state，状态机在 feature/audio/AudioPlayViewModel.ets（26 意图 / 15 动作）。
 *
 * 组件映射：
 *   Scaffold + 顶栏（返回 / 书名 / more）→ 页内顶栏 Row + bindSheet 菜单
 *   PlayerProgressSlider                  → Slider
 *   PlayerAdjustmentSlider（增益）         → Slider（在增益 sheet 内）
 *   AppModalBottomSheet / OptionSheet      → bindSheet（目录 / 速度 / 定时 / 增益 / 片头片尾 / 封面比例）
 *   RoundDropdownMenu                      → 「更多」bindSheet 列表
 *
 * 功能点清单（1-13、16、17 可做；14/15/18 项存在但点了给原因，理由带上游行号）：
 *   [x] 1. 播放/暂停（TOGGLE_PLAY）
 *   [x] 2. 上一章 / 下一章（PREVIOUS_CHAPTER / NEXT_CHAPTER，canPrevious/canNext 控制禁用）
 *   [x] 3. 进度拖动（SEEK_TO，Slider onChange End）
 *   [x] 4. 倍速（SET_SPEED + OPEN_SHEET(SPEED)）
 *   [x] 5. 定时停止（SET_TIMER + OPEN_SHEET(TIMER)）
 *   [x] 6. 播放模式（CHANGE_PLAY_MODE，state.playMode 四态）
 *   [x] 7. 片头/片尾跳转（SET_OPEN_CREDITS / SET_CLOSE_CREDITS + OPEN_SHEET(SKIP_CREDITS)）
 *   [x] 8. 增益（SET_AUDIO_GAIN + OPEN_SHEET(GAIN)）
 *   [x] 9. 目录 sheet（chapters + SELECT_CHAPTER）
 *   [x] 10. 歌词区（lyricLines，按 position 高亮当前行）
 *   [x] 11. 封面 / 书名 / 作者 / 章节标题
 *   [x] 12. 复制播放地址（COPY_PLAY_URL effect → pasteboard）
 *   [x] 13. 编辑书源（EDIT_SOURCE effect → ROUTE_BOOK_SOURCE_EDIT）
 *   [x] 16. 封面裁剪比例（SET_COVER_RATIO + OPEN_SHEET(COVER_RATIO_OPTIONS)）
 *   [x] 17. 唤醒锁 / 媒体控制（TOGGLE_WAKE_LOCK / TOGGLE_MEDIA_CONTROL）：鸿蒙无 WakeLock 等价物，
 *          由长时任务 service/audio/AudioPlayBackgroundTask.ets + AVSession 覆盖
 *   [ ] 14. 换源：项存在，点了提示「换源页未移植」——上游 AudioPlayScreen.kt:189-199 change_origin
 *   [ ] 15. 登录：项存在，点了提示「书源登录页未移植」——上游 :200-210 login
 *   [ ] 18. 媒体控制兼容 / 日志 sheet：项存在，点了提示「日志面板未移植」——上游 :274-300 log
 *
 * 数据：AppModule.buildAudioPlayViewModel()（di/AppModule.ets:206）、audioPlayBookLookup(:203)。
 */
import { AppModule } from '../../../di/AppModule';
import { AudioPlayViewModel } from '../../../feature/audio/AudioPlayViewModel';
import {
  AudioLyricLine,
  AudioPlayChapterUi,
  AudioPlayEffect,
  AudioPlayEffectType,
  AudioPlayIntent,
  AudioPlayIntentType,
  AudioPlaySheetType,
  AudioPlayUiState
} from '../../../feature/audio/AudioPlayContract';
import { PlayMode } from '../../../model/audio/AudioPlay';
import { HosRadius, HosSizes, HosSpacing, HosType } from '../../theme/HosTokens';
import { BookSourceEditParam, ROUTE_BOOK_SOURCE_EDIT } from '../../main/MainNavKey';
import { MainNavigator } from '../../main/MainNavigator';
import { pasteboard } from '@kit.BasicServicesKit';
import { AppToast } from '../../common';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

const SPEEDS: number[] = [0.5, 0.75, 1, 1.25, 1.5, 2];
const TIMERS: number[] = [0, 15, 30, 60, 90];

@Component
export struct AudioPlayScreen {
  @StorageProp('md3.revision') kitRevision: number = 0;
  @Prop bookUrl: string = '';
  onBack: () => void = () => {};

  @State private ui: AudioPlayUiState = new AudioPlayUiState();
  @State private showChapters: boolean = false;
  @State private showMore: boolean = false;

  private vm: AudioPlayViewModel = AppModule.buildAudioPlayViewModel();
  private unsubscribeState: (() => void) | null = null;
  private unsubscribeEffects: (() => void) | null = null;

  aboutToAppear(): void {
    this.unsubscribeState = this.vm.subscribeState((state: AudioPlayUiState): void => {
      this.ui = state;
    });
    this.unsubscribeEffects = this.vm.subscribeEffects((effect: AudioPlayEffect): void => {
      this.onEffect(effect);
    });
    this.vm.onIntent(AudioPlayIntent.init(this.bookUrl, false));
  }

  aboutToDisappear(): void {
    if (this.unsubscribeState !== null) {
      this.unsubscribeState();
      this.unsubscribeState = null;
    }
    if (this.unsubscribeEffects !== null) {
      this.unsubscribeEffects();
      this.unsubscribeEffects = null;
    }
  }


  private onEffect(effect: AudioPlayEffect): void {
    if (effect.type === AudioPlayEffectType.FINISH) {
      this.onBack();
      return;
    }
    if (effect.type === AudioPlayEffectType.SHOW_TOAST) {
      AppToast.show(effect.message);
      return;
    }
    if (effect.type === AudioPlayEffectType.COPY_PLAY_URL) {
      const data: pasteboard.PasteData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, effect.message);
      pasteboard.getSystemPasteboard().setData(data).then(() => {
        AppToast.show('播放地址已复制');
      }).catch(() => {
        AppToast.show('复制失败');
      });
      return;
    }
    if (effect.type === AudioPlayEffectType.OPEN_EDIT_SOURCE) {
      const editParam: BookSourceEditParam = new BookSourceEditParam();
      editParam.sourceUrl = effect.sourceUrl;
      MainNavigator.navigateToRoute(ROUTE_BOOK_SOURCE_EDIT, editParam);
      return;
    }
    if (effect.type === AudioPlayEffectType.OPEN_CHANGE_SOURCE) {
      // 上游 AudioPlayScreen.kt:189-199 change_origin → ChangeSourceScreen（本端无对应页）
      AppToast.show('换源页未移植（上游 ui/book/changeSource/ChangeSourceScreen.kt）');
      return;
    }
    if (effect.type === AudioPlayEffectType.OPEN_LOGIN) {
      // 上游 :200-210 login → SourceLoginActivity（本端 ROUTE_SOURCE_LOGIN 仍是占位页）
      AppToast.show('书源登录页未移植（上游 ROUTE_SOURCE_LOGIN 仍为占位）');
      return;
    }
    if (effect.type === AudioPlayEffectType.OPEN_BOOK_READER) {
      AppToast.show('阅读页跳转待接（上游 :264-272 从播放器进正文）');
    }
  }

  private modeLabel(mode: PlayMode): string {
    if (mode === PlayMode.SINGLE_LOOP) {
      return '单章循环';
    }
    if (mode === PlayMode.RANDOM) {
      return '随机';
    }
    if (mode === PlayMode.LIST_LOOP) {
      return '列表循环';
    }
    return '播完停止';
  }

  private formatTime(ms: number): string {
    const total: number = ms <= 0 ? 0 : Math.floor(ms / 1000);
    const minutes: number = Math.floor(total / 60);
    const rest: number = total % 60;
    return minutes.toString() + ':' + (rest < 10 ? '0' : '') + rest.toString();
  }

  private currentLyricIndex(): number {
    let index: number = -1;
    for (let i = 0; i < this.ui.lyricLines.length; i++) {
      if (this.ui.lyricLines[i].timestampMs <= this.ui.position) {
        index = i;
      } else {
        break;
      }
    }
    return index;
  }

  private applySeek(seconds: number): void {
    this.vm.onIntent(AudioPlayIntent.seekTo(Math.floor(seconds * 1000)));
  }

  @Builder
  chapterSheet() {
    Column() {
      Text('目录（共 ' + this.ui.chapters.length.toString() + ' 章）')
        .fontSize(HosType.subtitle1)
        .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
        .padding(KitTheme.spacing.md)
      List({ space: KitTheme.spacing.xs }) {
        ForEach(this.ui.chapters, (chapter: AudioPlayChapterUi) => {
          ListItem() {
            Text(chapter.title)
              .fontSize(HosType.body3)
              .fontColor(chapter.index === this.ui.chapterIndex ? KitTheme.scheme(this.kitRevision).primary : KitTheme.scheme(this.kitRevision).onSurface)
              .width('100%')
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .padding({ left: KitTheme.spacing.lg, right: KitTheme.spacing.lg, top: KitTheme.spacing.sm, bottom: KitTheme.spacing.sm })
              .onClick(() => {
                this.vm.onIntent(AudioPlayIntent.selectChapter(chapter.index));
                this.showChapters = false;
              })
          }
        }, (chapter: AudioPlayChapterUi) => chapter.index.toString())
      }
      .width('100%')
      .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  moreSheet() {
    Column() {
      Text('更多')
        .fontSize(HosType.subtitle1)
        .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
        .padding(KitTheme.spacing.md)
      this.moreItem('片头片尾', '跳过片头 ' + this.ui.openCredits.toString() + 's / 片尾 ' + this.ui.closeCredits.toString() + 's',
        (): void => { this.vm.onIntent(AudioPlayIntent.openSheet(AudioPlaySheetType.SKIP_CREDITS)); })
      this.moreItem('增益', this.ui.audioGain.toString() + ' dB',
        (): void => { this.vm.onIntent(AudioPlayIntent.openSheet(AudioPlaySheetType.GAIN)); })
      this.moreItem('封面比例', this.ui.coverRatio.toString(),
        (): void => { this.vm.onIntent(AudioPlayIntent.openSheet(AudioPlaySheetType.COVER_RATIO_OPTIONS)); })
      this.moreItem('唤醒锁', this.ui.wakeLockEnabled ? '开（长时任务 + AVSession）' : '关',
        (): void => { this.vm.onIntent(AudioPlayIntent.simple(AudioPlayIntentType.TOGGLE_WAKE_LOCK)); })
      this.moreItem('媒体控制兼容', this.ui.mediaControlEnabled ? '开' : '关',
        (): void => { this.vm.onIntent(AudioPlayIntent.simple(AudioPlayIntentType.TOGGLE_MEDIA_CONTROL)); })
      this.moreItem('换源', '换源页未移植', (): void => { this.vm.onIntent(AudioPlayIntent.simple(AudioPlayIntentType.CHANGE_SOURCE)); })
      this.moreItem('登录', '书源登录页未移植', (): void => { this.vm.onIntent(AudioPlayIntent.simple(AudioPlayIntentType.LOGIN)); })
      this.moreItem('复制播放地址', '复制当前章节播放地址',
        (): void => { this.vm.onIntent(AudioPlayIntent.simple(AudioPlayIntentType.COPY_PLAY_URL)); })
      this.moreItem('编辑书源', '打开当前书源编辑', (): void => { this.vm.onIntent(AudioPlayIntent.simple(AudioPlayIntentType.EDIT_SOURCE)); })
      this.moreItem('日志', '日志面板未移植', (): void => { this.vm.onIntent(AudioPlayIntent.openSheet(AudioPlaySheetType.LOG)); })
      Blank()
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  moreItem(title: string, description: string, action: () => void) {
    Row() {
      Column() {
        Text(title)
          .fontSize(HosType.body2)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
        Text(description)
          .fontSize(HosType.caption)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
          .margin({ top: KitTheme.spacing.xs })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      Blank()
    }
    .width('100%')
    .padding({ left: KitTheme.spacing.lg, right: KitTheme.spacing.lg, top: KitTheme.spacing.md, bottom: KitTheme.spacing.md })
    .onClick(() => {
      action();
    })
  }

  @Builder
  optionSheet() {
    Column() {
      if (this.ui.activeSheet === AudioPlaySheetType.SPEED) {
        Text('倍速')
          .fontSize(HosType.subtitle1)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          .padding(KitTheme.spacing.md)
        ForEach(SPEEDS, (speed: number) => {
          Text(speed.toString() + 'x')
            .fontSize(HosType.body2)
            .fontColor(speed === this.ui.speed ? KitTheme.scheme(this.kitRevision).primary : KitTheme.scheme(this.kitRevision).onSurface)
            .width('100%')
            .padding(KitTheme.spacing.md)
            .onClick(() => {
              this.vm.onIntent(AudioPlayIntent.setSpeed(speed));
            })
        }, (speed: number) => speed.toString())
      } else if (this.ui.activeSheet === AudioPlaySheetType.TIMER) {
        Text('定时停止（分钟，0 = 关闭）')
          .fontSize(HosType.subtitle1)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          .padding(KitTheme.spacing.md)
        ForEach(TIMERS, (minutes: number) => {
          Text(minutes === 0 ? '关闭' : minutes.toString() + ' 分钟')
            .fontSize(HosType.body2)
            .fontColor(minutes === this.ui.timerMinutes ? KitTheme.scheme(this.kitRevision).primary : KitTheme.scheme(this.kitRevision).onSurface)
            .width('100%')
            .padding(KitTheme.spacing.md)
            .onClick(() => {
              this.vm.onIntent(AudioPlayIntent.setTimer(minutes));
            })
        }, (minutes: number) => minutes.toString())
      } else if (this.ui.activeSheet === AudioPlaySheetType.GAIN) {
        Text('增益：' + this.ui.audioGain.toString() + ' dB')
          .fontSize(HosType.subtitle1)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          .padding(KitTheme.spacing.md)
        Slider({ value: this.ui.audioGain, min: -20, max: 20, step: 1, style: SliderStyle.OutSet })
          .width('90%')
          .onChange((value: number, mode: SliderChangeMode): void => {
            if (mode === SliderChangeMode.End) {
              this.vm.onIntent(AudioPlayIntent.setAudioGain(Math.round(value)));
            }
          })
      } else if (this.ui.activeSheet === AudioPlaySheetType.SKIP_CREDITS) {
        Text('片头跳转：' + this.ui.openCredits.toString() + 's')
          .fontSize(HosType.body2)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          .padding(KitTheme.spacing.md)
        Slider({ value: this.ui.openCredits, min: 0, max: 120, step: 5, style: SliderStyle.OutSet })
          .width('90%')
          .onChange((value: number, mode: SliderChangeMode): void => {
            if (mode === SliderChangeMode.End) {
              this.vm.onIntent(AudioPlayIntent.setOpenCredits(Math.round(value)));
            }
          })
        Text('片尾跳转：' + this.ui.closeCredits.toString() + 's')
          .fontSize(HosType.body2)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          .padding(KitTheme.spacing.md)
        Slider({ value: this.ui.closeCredits, min: 0, max: 120, step: 5, style: SliderStyle.OutSet })
          .width('90%')
          .onChange((value: number, mode: SliderChangeMode): void => {
            if (mode === SliderChangeMode.End) {
              this.vm.onIntent(AudioPlayIntent.setCloseCredits(Math.round(value)));
            }
          })
      } else if (this.ui.activeSheet === AudioPlaySheetType.COVER_RATIO_OPTIONS) {
        Text('封面比例：' + this.ui.coverRatio.toString())
          .fontSize(HosType.subtitle1)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          .padding(KitTheme.spacing.md)
        Slider({ value: this.ui.coverRatio, min: 0, max: 3, step: 1, style: SliderStyle.OutSet })
          .width('90%')
          .onChange((value: number, mode: SliderChangeMode): void => {
            if (mode === SliderChangeMode.End) {
              this.vm.onIntent(AudioPlayIntent.setCoverRatio(Math.round(value)));
            }
          })
      } else {
        Text('日志面板未移植（上游 AudioPlayScreen.kt:274-300 AppLogSheet）：本端无日志缓冲出口。')
          .fontSize(HosType.body3)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
          .padding(KitTheme.spacing.lg)
      }
      Blank()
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
        Text(this.ui.bookName.length > 0 ? this.ui.bookName : '听书')
          .fontSize(HosType.subtitle1)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text('更多')
          .fontSize(HosType.body2)
          .fontColor(KitTheme.scheme(this.kitRevision).primary)
          .height(HosSizes.topBarHeight)
          .padding({ left: KitTheme.spacing.sm, right: KitTheme.spacing.lg })
          .onClick(() => {
            this.showMore = true;
          })
      }
      .width('100%')
      .height(HosSizes.topBarHeight)
      .backgroundColor(KitTheme.scheme(this.kitRevision).background)

      Row() {
        if (this.ui.coverPath !== null) {
          Image(this.ui.coverPath)
            // 尺寸自适应：HosSizes 无封面档，用父容器百分比 + 1:1 比例（不新增令牌）
            .width('26%')
            .aspectRatio(1)
            .borderRadius(HosRadius.card)
            .objectFit(ImageFit.Cover)
        }
        Column() {
          Text(this.ui.chapterTitle)
            .fontSize(HosType.title4)
            .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(this.ui.author)
            .fontSize(HosType.caption)
            .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
            .margin({ top: KitTheme.spacing.xs })
          Text(this.modeLabel(this.ui.playMode) + (this.ui.timerMinutes > 0 ? ' · 定时 ' + this.ui.timerMinutes.toString() + ' 分钟' : ''))
            .fontSize(HosType.caption)
            .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
            .margin({ top: KitTheme.spacing.xs })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        .padding({ left: KitTheme.spacing.md })
      }
      .width('100%')
      .padding(KitTheme.spacing.lg)

      if (this.ui.lyricLines.length > 0) {
        List({ space: KitTheme.spacing.sm }) {
          ForEach(this.ui.lyricLines, (line: AudioLyricLine, index: number) => {
            ListItem() {
              Text(line.text)
                .fontSize(index === this.currentLyricIndex() ? HosType.body2 : HosType.body3)
                .fontColor(index === this.currentLyricIndex() ? KitTheme.scheme(this.kitRevision).primary : KitTheme.scheme(this.kitRevision).onSurfaceVariant)
                .width('100%')
                .textAlign(TextAlign.Center)
            }
          }, (line: AudioLyricLine, index: number) => index.toString() + line.timestampMs.toString())
        }
        .width('100%')
        .layoutWeight(1)
        .padding({ left: KitTheme.spacing.lg, right: KitTheme.spacing.lg })
      } else {
        Column() {
          Text('暂无歌词')
            .fontSize(HosType.body3)
            .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      }

      Row() {
        Text(this.formatTime(this.ui.position))
          .fontSize(HosType.caption)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
        Slider({ value: this.ui.position / 1000, min: 0, max: this.ui.duration > 0 ? this.ui.duration / 1000 : 1, style: SliderStyle.OutSet })
          .layoutWeight(1)
          .onChange((value: number, mode: SliderChangeMode): void => {
            if (mode === SliderChangeMode.End) {
              this.applySeek(value);
            }
          })
        Text(this.formatTime(this.ui.duration))
          .fontSize(HosType.caption)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
      }
      .width('100%')
      .padding({ left: KitTheme.spacing.md, right: KitTheme.spacing.md })

      Row({ space: KitTheme.spacing.lg }) {
        Text('上一章')
          .fontSize(HosType.body3)
          .fontColor(this.ui.canPrevious ? KitTheme.scheme(this.kitRevision).onSurface : KitTheme.scheme(this.kitRevision).onSurfaceVariant)
          .onClick(() => {
            if (this.ui.canPrevious) {
              this.vm.onIntent(AudioPlayIntent.simple(AudioPlayIntentType.PREVIOUS_CHAPTER));
            }
          })
        Text(this.ui.isPlaying() ? '暂停' : '播放')
          .fontSize(HosType.body2)
          .fontColor(KitTheme.scheme(this.kitRevision).onPrimary)
          .height(HosSizes.mediumButton)
          .padding({ left: HosSpacing.xxl, right: HosSpacing.xxl })
          .backgroundColor(KitTheme.scheme(this.kitRevision).primary)
          .borderRadius(HosRadius.button)
          .onClick(() => {
            this.vm.onIntent(AudioPlayIntent.simple(AudioPlayIntentType.TOGGLE_PLAY));
          })
        Text('下一章')
          .fontSize(HosType.body3)
          .fontColor(this.ui.canNext ? KitTheme.scheme(this.kitRevision).onSurface : KitTheme.scheme(this.kitRevision).onSurfaceVariant)
          .onClick(() => {
            if (this.ui.canNext) {
              this.vm.onIntent(AudioPlayIntent.simple(AudioPlayIntentType.NEXT_CHAPTER));
            }
          })
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)
      .padding(KitTheme.spacing.md)

      Row({ space: KitTheme.spacing.md }) {
        Text('目录')
          .fontSize(HosType.body3)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          .onClick(() => {
            this.showChapters = true;
          })
        Text(this.ui.speed.toString() + 'x')
          .fontSize(HosType.body3)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          .onClick(() => {
            this.vm.onIntent(AudioPlayIntent.openSheet(AudioPlaySheetType.SPEED));
          })
        Text('定时')
          .fontSize(HosType.body3)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          .onClick(() => {
            this.vm.onIntent(AudioPlayIntent.openSheet(AudioPlaySheetType.TIMER));
          })
        Text(this.modeLabel(this.ui.playMode))
          .fontSize(HosType.body3)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          .onClick(() => {
            this.vm.onIntent(AudioPlayIntent.simple(AudioPlayIntentType.CHANGE_PLAY_MODE));
          })
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceEvenly)
      .padding({ top: KitTheme.spacing.sm, bottom: KitTheme.spacing.lg })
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
    .bindSheet(this.showMore, this.moreSheet(), {
      height: SheetSize.MEDIUM,
      onDisappear: () => {
        this.showMore = false;
      }
    })
    .bindSheet(this.ui.activeSheet !== null, this.optionSheet(), {
      height: SheetSize.MEDIUM,
      onDisappear: () => {
        this.vm.onIntent(AudioPlayIntent.simple(AudioPlayIntentType.DISMISS_SHEET));
      }
    })
  }
}
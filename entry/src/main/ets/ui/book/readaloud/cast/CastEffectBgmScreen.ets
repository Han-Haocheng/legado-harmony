/**
 * 变声器预设 + 背景音乐场景（两个「数据能管、播放不可用」的小节）。
 *
 * 上游对照：
 *   cast/VoiceEffectScreen.kt 468 · VoiceEffectContract.kt 55 · VoiceEffectViewModel.kt 153
 *   cast/BgmPoolScreen.kt 690 · BgmPoolContract.kt 181 · BgmPoolViewModel.kt 606
 * 数据：VoiceEffectDao（表 voice_effect_presets）· BgmSceneDao（表 bgm_scene_marks）
 *
 * 能力边界（页面顶部横幅写明，不做假开关）：
 *   1. 变声器的混响/金属感是挂在**我们的播放器音频会话**上的平台 AudioEffect；
 *      本端 AVPlayer 没有对应接入（help/readaloud/effect 未移植），预设只能存与展示，听感不变。
 *      上游对此同样是「系统 TTS 直读时整层丢弃」的处理（见 ReadAloud.supportsSessionAudioEffect）。
 *   2. BGM 是并行第二音轨（ReadAloudBgmPlayer 308 行，未移植），场景标记可管理，播放不发生。
 */
import { ReadTheme } from '../../../../common/Constants';
import { AppTheme, ThemeColors } from '../../../../view/Theme';
import { AppModule } from '../../../../di/AppModule';
import { VoiceEffectDao } from '../../../../data/dao/VoiceEffectDao';
import { BgmSceneDao } from '../../../../data/dao/BgmSceneDao';
import { VoiceEffectPreset } from '../../../../data/entities/VoiceEffectPreset';
import { BgmSceneMark } from '../../../../data/entities/BgmSceneMark';
import { Logger } from '../../../../utils/AppLog';
import { HosType, HosRadius } from '../../../theme/HosTokens';
import { AppToast } from '../../../common';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

@Component
export struct CastEffectBgmScreen {
  @StorageProp('md3.revision') kitRevision: number = 0;
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop bookUrl: string = '';
  @Prop chapterIndex: number = -1;
  /** 'bgm' / 'effect'：设置侧 hub 的两个上游入口共用本页时的焦点（空 = 两段都展示） */
  @Prop focus: string = '';
  @State effects: VoiceEffectPreset[] = [];
  @State marks: BgmSceneMark[] = [];
  @State effectReady: boolean = false;
  @State bgmReady: boolean = false;
  @State loading: boolean = false;
  onBack: () => void = () => {};

  aboutToAppear(): void {
    this.reload();
  }

  private colors(): ThemeColors {
    return AppTheme.colorsOf(this.theme);
  }


  private async reload(): Promise<void> {
    const effectDao: VoiceEffectDao | null = this.effectDao();
    const bgmDao: BgmSceneDao | null = this.bgmDao();
    this.effectReady = effectDao !== null;
    this.bgmReady = bgmDao !== null;
    this.loading = true;
    try {
      if (effectDao !== null) {
        this.effects = await effectDao.getAll();
      }
      if (bgmDao !== null && this.bookUrl.length > 0 && this.chapterIndex >= 0) {
        this.marks = await bgmDao.getChapter(this.bookUrl, this.chapterIndex);
      } else {
        this.marks = [];
      }
    } catch (e) {
      Logger.error('CastEffectBgm reload: ' + (e as Error).message);
      AppToast.show('加载失败');
    }
    this.loading = false;
  }

  /** DAO 一律走 AppModule（UI 不 new 实现）。 */
  private effectDao(): VoiceEffectDao | null {
    try {
      return AppModule.voiceEffects;
    } catch (e) {
      return null;
    }
  }

  private bgmDao(): BgmSceneDao | null {
    try {
      return AppModule.bgmScenes;
    } catch (e) {
      return null;
    }
  }

  private async setEffectEnabled(preset: VoiceEffectPreset, enabled: boolean): Promise<void> {
    const dao: VoiceEffectDao | null = this.effectDao();
    if (dao === null) {
      return;
    }
    preset.enabled = enabled;
    preset.updatedAt = Date.now();
    try {
      await dao.update(preset);
      await this.reload();
    } catch (e) {
      Logger.error('CastEffectBgm setEffectEnabled: ' + (e as Error).message);
      AppToast.show('保存失败');
    }
  }

  private effectSummary(preset: VoiceEffectPreset): string {
    const parts: string[] = [];
    parts.push('音高 ' + preset.pitch.toFixed(2));
    parts.push('语速 ' + preset.speed.toFixed(2));
    parts.push('混响 ' + preset.reverbPreset.toString());
    parts.push(preset.metal ? '金属感 开' : '金属感 关');
    return parts.join(' · ');
  }

  build() {
    Column() {
      Row() {
        Button('返回')
          .fontSize(HosType.body2)
          .constraintSize({ minHeight: 36 })
          .backgroundColor(this.colors().surface)
          .fontColor(this.colors().text)
          .onClick(() => {
            this.onBack();
          })
        Text(this.focus === 'bgm' ? '背景音乐池' : (this.focus === 'effect' ? '变声器' : '变声器与背景音乐'))
          .fontSize(HosType.title4)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.colors().text)
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
        Blank().width(56)
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 8, bottom: 8 })

      Scroll() {
        Column({ space: KitTheme.spacing.md }) {
          this.banner()
          this.effectCard()
          this.bgmCard()
          Blank().height(24)
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 8 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.colors().background)
  }

  @Builder
  banner() {
    Column({ space: KitTheme.spacing.xs }) {
      Text('能管理数据，但当前不改变听感')
        .fontSize(HosType.body3)
        .fontWeight(FontWeight.Medium)
        .fontColor(KitTheme.scheme(this.kitRevision).error)
        .width('100%')
      Text('变声器需要挂在播放器音频会话上的 AudioEffect（help/readaloud/effect 未移植）；本端只能存预设，不生效。')
        .fontSize(HosType.caption)
        .fontColor(KitTheme.scheme(this.kitRevision).error)
        .width('100%')
      Text('背景音乐是并行第二音轨（ReadAloudBgmPlayer 未移植）；场景标记可管理，播放不发生。')
        .fontSize(HosType.caption)
        .fontColor(KitTheme.scheme(this.kitRevision).error)
        .width('100%')
    }
    .width('100%')
    .padding(12)
    .backgroundColor(KitTheme.scheme(this.kitRevision).surfaceContainerLow)
    .borderRadius(KitTheme.radius.md)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  effectCard() {
    Column({ space: KitTheme.spacing.xs }) {
      Row() {
        Text('变声器预设（' + this.effects.length.toString() + '）')
          .fontSize(HosType.body2)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.colors().text)
          .layoutWeight(1)
        if (this.loading) {
          Text('加载中…')
            .fontSize(HosType.caption)
            .fontColor(this.colors().subText)
        }
      }
      .width('100%')
      if (this.effects.length === 0) {
        Text(this.effectReady ? '还没有变声器预设。' : '数据层未接线：AppModule 未初始化')
          .fontSize(HosType.caption)
          .fontColor(this.colors().subText)
          .width('100%')
      } else {
        ForEach(this.effects, (item: VoiceEffectPreset) => {
          Column({ space: KitTheme.spacing.xs }) {
            Row() {
              Column({ space: KitTheme.spacing.xs }) {
                Text(item.name.length > 0 ? item.name : '未命名预设')
                  .fontSize(HosType.body2)
                  .fontColor(item.enabled ? this.colors().text : this.colors().subText)
                Text(this.effectSummary(item)
                  + (item.builtin ? ' · 内置' : '')
                  + ' · 本端不生效')
                  .fontSize(HosType.caption)
                  .fontColor(this.colors().subText)
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
            }
            .width('100%')
            Row({ space: KitTheme.spacing.xs }) {
              Text('启用')
                .fontSize(HosType.caption)
                .fontColor(this.colors().text)
              Toggle({ type: ToggleType.Switch, isOn: item.enabled })
                .onChange((isOn: boolean) => {
                  this.setEffectEnabled(item, isOn);
                })
              Blank()
            }
            .width('100%')
          }
          .width('100%')
          .padding({ top: 8, bottom: 8 })
          .border({ width: { bottom: 0.5 }, color: KitTheme.scheme(this.kitRevision).outlineVariant })
          .alignItems(HorizontalAlign.Start)
        }, (item: VoiceEffectPreset) => item.name)
      }
    }
    .width('100%')
    .padding(12)
    .backgroundColor(this.colors().surface)
    .borderRadius(HosRadius.card)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  bgmCard() {
    Column({ space: KitTheme.spacing.xs }) {
      Text('背景音乐场景（本章 ' + this.marks.length.toString() + ' 条）')
        .fontSize(HosType.body2)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.colors().text)
        .width('100%')
      if (this.bookUrl.length === 0 || this.chapterIndex < 0) {
        Text('需要从阅读页带着书与章号进入，才能看本章的配乐标记。')
          .fontSize(HosType.caption)
          .fontColor(this.colors().subText)
          .width('100%')
      } else if (this.marks.length === 0) {
        Text(this.bgmReady ? '本章还没有配乐标记。' : '数据层未接线：AppModule 未初始化')
          .fontSize(HosType.caption)
          .fontColor(this.colors().subText)
          .width('100%')
      } else {
        ForEach(this.marks, (item: BgmSceneMark) => {
          Row() {
            Column({ space: KitTheme.spacing.xs }) {
              Text('第 ' + (item.paragraphOrdinal + 1).toString() + ' 段 · ' + item.trackName)
                .fontSize(HosType.body3)
                .fontColor(this.colors().text)
              Text('池：' + item.poolName + ' · 音量 ' + item.volume.toFixed(2)
                + (item.enabled ? '' : ' · 已停用') + ' · 不生效')
                .fontSize(HosType.caption)
                .fontColor(this.colors().subText)
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')
          .padding({ top: 6, bottom: 6 })
          .border({ width: { bottom: 0.5 }, color: KitTheme.scheme(this.kitRevision).outlineVariant })
        }, (item: BgmSceneMark) => item.paragraphOrdinal.toString() + ':' + item.trackName)
      }
    }
    .width('100%')
    .padding(12)
    .backgroundColor(this.colors().surface)
    .borderRadius(HosRadius.card)
    .alignItems(HorizontalAlign.Start)
  }
}
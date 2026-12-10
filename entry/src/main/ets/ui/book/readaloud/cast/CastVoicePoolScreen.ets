/**
 * 音色池（按引擎分组的音色管理）。
 *
 * 上游对照：cast/VoicePoolScreen.kt 460 · cast/CastPoolTree.kt 177 ·
 *   cast/CastPoolWidgets.kt 1,034（池树/成员行/启用与排除）。
 * 数据：ReadAloudVoiceDao（表 read_aloud_voices：enabled / available / excluded 三态）。
 *
 * 三态语义照抄上游：
 *   enabled  = 是否参与朗读候选；
 *   available= 运行时是否可用（源的音色模型是否就绪）；
 *   excluded = 用户主动排除（行保留，不进候选）。
 * 本端 no-op 边界：系统音色恒不可用（本 SDK 无 TTS API），页面上按不可用渲染，不隐藏。
 * 上游的「池分组/移池/试听」依赖 help/readaloud/cast（未移植），本页只做单音色级管理。
 */
import { ReadTheme } from '../../../../common/Constants';
import { AppTheme, ThemeColors } from '../../../../view/Theme';
import { AppModule } from '../../../../di/AppModule';
import { ReadAloudVoiceDao } from '../../../../data/dao/ReadAloudVoiceDao';
import { ReadAloudVoiceEntity } from '../../../../data/entities/ReadAloudVoiceEntity';
import { Logger } from '../../../../utils/AppLog';
import { HosColors, HosType, HosRadius } from '../../../theme/HosTokens';
import { MainNavigator } from '../../../main/MainNavigator';
import { ROUTE_TTS_CACHE, TtsCacheParam } from '../../../main/MainNavKey';
import { ReadAloudConfigContent } from '../config/ReadAloudConfigContent';
import { AppToast } from '../../../common';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

@Component
export struct CastVoicePoolScreen {
  @StorageProp('md3.revision') kitRevision: number = 0;
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @State voices: ReadAloudVoiceEntity[] = [];
  @State ready: boolean = false;
  @State loading: boolean = false;
  onBack: () => void = () => {};

  aboutToAppear(): void {
    this.reload();
  }

  private colors(): ThemeColors {
    return AppTheme.colorsOf(this.theme);
  }


  private async reload(): Promise<void> {
    const dao: ReadAloudVoiceDao | null = this.voiceDao();
    this.ready = dao !== null;
    if (dao === null) {
      this.voices = [];
      return;
    }
    this.loading = true;
    try {
      this.voices = await dao.getVoices();
    } catch (e) {
      Logger.error('CastVoicePool reload: ' + (e as Error).message);
      AppToast.show('音色加载失败');
    }
    this.loading = false;
  }

  private engineLabel(voice: ReadAloudVoiceEntity): string {
    if (voice.engineType === 'http') {
      return 'HTTP 源 ' + voice.engineId;
    }
    if (voice.engineType === 'cloud_tts') {
      return '云端引擎 ' + voice.engineId;
    }
    if (voice.engineType === 'system') {
      return '系统音色（本 SDK 不可用）';
    }
    return voice.engineType;
  }

  private stateLabel(voice: ReadAloudVoiceEntity): string {
    if (voice.excluded) {
      return '已排除';
    }
    if (!voice.available) {
      return '不可用';
    }
    if (!voice.enabled) {
      return '已停用';
    }
    return '可用';
  }

  /** DAO 一律走 AppModule（UI 不 new 实现）。 */
  private voiceDao(): ReadAloudVoiceDao | null {
    try {
      return AppModule.readAloudVoices;
    } catch (e) {
      return null;
    }
  }

  private async save(voice: ReadAloudVoiceEntity): Promise<void> {
    const dao: ReadAloudVoiceDao | null = this.voiceDao();
    if (dao === null) {
      AppToast.show('数据层未接线');
      return;
    }
    voice.updatedAt = Date.now();
    try {
      await dao.upsertVoice(voice);
      await this.reload();
    } catch (e) {
      Logger.error('CastVoicePool save: ' + (e as Error).message);
      AppToast.show('保存失败');
    }
  }

  private async toggleEnabled(voice: ReadAloudVoiceEntity, enabled: boolean): Promise<void> {
    voice.enabled = enabled;
    await this.save(voice);
  }

  private async toggleExcluded(voice: ReadAloudVoiceEntity, excluded: boolean): Promise<void> {
    voice.excluded = excluded;
    await this.save(voice);
  }

  private async remove(voice: ReadAloudVoiceEntity): Promise<void> {
    const dao: ReadAloudVoiceDao | null = this.voiceDao();
    if (dao === null) {
      return;
    }
    if (voice.engineType === 'system') {
      AppToast.show('系统音色行不可删除（仅记录）');
      return;
    }
    try {
      await dao.deleteVoice(voice);
      await this.reload();
      AppToast.show('已删除');
    } catch (e) {
      Logger.error('CastVoicePool remove: ' + (e as Error).message);
      AppToast.show('删除失败');
    }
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
        Text('音色池')
          .fontSize(HosType.title4)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.colors().text)
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
        Text('TTS 缓存')
          .fontSize(HosType.body2)
          .fontColor(this.colors().text)
          .padding({ left: KitTheme.spacing.sm, right: KitTheme.spacing.sm })
          .onClick(() => {
            MainNavigator.navigateToRoute(ROUTE_TTS_CACHE, new TtsCacheParam());
          })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 8, bottom: 8 })

      Scroll() {
        Column({ space: KitTheme.spacing.md }) {
          ReadAloudConfigContent()
          this.banner()
          this.voiceCard()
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
      Text('音色池：按引擎分组的音色管理')
        .fontSize(HosType.body3)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.colors().text)
        .width('100%')
      Text('启用 = 进朗读候选；排除 = 用户主动排除（行保留）；不可用 = 源音色模型未就绪。')
        .fontSize(HosType.caption)
        .fontColor(this.colors().subText)
        .width('100%')
      Text('试听与「移池」依赖未移植的 help/readaloud/cast，本页不提供，避免假成功。')
        .fontSize(HosType.caption)
        .fontColor(this.colors().subText)
        .width('100%')
    }
    .width('100%')
    .padding(12)
    .backgroundColor(this.colors().surface)
    .borderRadius(KitTheme.radius.md)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  voiceCard() {
    Column({ space: KitTheme.spacing.xs }) {
      Row() {
        Text('全部音色（' + this.voices.length.toString() + '）')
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
      if (this.voices.length === 0) {
        Text(this.ready ? '还没有音色。导入 HTTP TTS 源后会带出它的音色目录。'
          : '数据层未接线：AppModule 未初始化')
          .fontSize(HosType.caption)
          .fontColor(this.colors().subText)
          .width('100%')
      } else {
        ForEach(this.voices, (item: ReadAloudVoiceEntity) => {
          Column({ space: KitTheme.spacing.xs }) {
            Row() {
              Column({ space: KitTheme.spacing.xs }) {
                Text(item.displayName.length > 0 ? item.displayName : item.id)
                  .fontSize(HosType.body2)
                  .fontColor(item.available && !item.excluded
                    ? this.colors().text : this.colors().subText)
                Text(this.engineLabel(item) + ' · ' + this.stateLabel(item)
                  + (item.speakerId.length > 0 ? (' · ' + item.speakerId) : ''))
                  .fontSize(HosType.caption)
                  .fontColor(this.colors().subText)
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
              if (item.engineType !== 'system') {
                Text('删除')
                  .fontSize(HosType.caption)
                  .fontColor(HosColors.warning)
                  .onClick(() => {
                    this.remove(item);
                  })
              }
            }
            .width('100%')
            Row({ space: KitTheme.spacing.md }) {
              Row({ space: KitTheme.spacing.xs }) {
                Text('启用')
                  .fontSize(HosType.caption)
                  .fontColor(this.colors().text)
                Toggle({ type: ToggleType.Switch, isOn: item.enabled })
                  .onChange((isOn: boolean) => {
                    this.toggleEnabled(item, isOn);
                  })
              }
              Row({ space: KitTheme.spacing.xs }) {
                Text('排除')
                  .fontSize(HosType.caption)
                  .fontColor(this.colors().text)
                Toggle({ type: ToggleType.Switch, isOn: item.excluded })
                  .onChange((isOn: boolean) => {
                    this.toggleExcluded(item, isOn);
                  })
              }
              Blank()
            }
            .width('100%')
          }
          .width('100%')
          .padding({ top: 8, bottom: 8 })
          .border({ width: { bottom: 0.5 }, color: KitTheme.scheme(this.kitRevision).outlineVariant })
          .alignItems(HorizontalAlign.Start)
        }, (item: ReadAloudVoiceEntity) => item.id)
      }
    }
    .width('100%')
    .padding(12)
    .backgroundColor(this.colors().surface)
    .borderRadius(HosRadius.card)
    .alignItems(HorizontalAlign.Start)
  }
}
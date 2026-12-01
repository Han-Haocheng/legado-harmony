/**
 * 云端 TTS 引擎管理（列表 / 启用 / 删除；凭据只读）。
 *
 * 上游对照：cloudtts/CloudTtsScreen.kt 1,338 · CloudTtsContract.kt 224 ·
 *   CloudTtsViewModel.kt 1,324（引擎 + 凭据 + 音色目录的完整管理页）。
 * 数据：CloudTtsEngineDao（表 cloud_tts_engines）。
 *
 * 本页只做有后端支撑的动作：列引擎、启用/停用、删除。
 * 为什么不给「填 API Key」的输入框：
 *   上游把 apiKey/secretKey 经 `data/security/CloudTtsCredentialCipher` 加密后落库；
 *   本端该 cipher 未移植，直接写明文会把「加密存储」的语义悄悄降级——按纪律宁可不提供。
 *   所以凭据区只显示「已配置/未配置」，不显示、不回显、不修改。
 * 为什么引擎即使启用也播不出来：云端朗读服务（CloudTtsAudioSynthesizer + 6 家 provider，
 *   help/readaloud/playback 未移植）不存在；页面顶部横幅直接写明。
 */
import { ReadTheme } from '../../../../common/Constants';
import { AppTheme, ThemeColors } from '../../../../view/Theme';
import { AppModule } from '../../../../di/AppModule';
import { CloudTtsEngineDao } from '../../../../data/dao/CloudTtsEngineDao';
import { CloudTtsEngineEntity } from '../../../../data/entities/CloudTtsEngineEntity';
import { Logger } from '../../../../utils/AppLog';
import { HosColors, HosType, HosRadius, HosSpacing } from '../../../theme/HosTokens';

@Component
export struct CloudTtsEngineScreen {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @State engines: CloudTtsEngineEntity[] = [];
  @State ready: boolean = false;
  @State loading: boolean = false;
  onBack: () => void = () => {};

  aboutToAppear(): void {
    this.reload();
  }

  private colors(): ThemeColors {
    return AppTheme.colorsOf(this.theme);
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 1800 });
  }

  private async reload(): Promise<void> {
    const dao: CloudTtsEngineDao | null = this.engineDao();
    this.ready = dao !== null;
    if (dao === null) {
      this.engines = [];
      return;
    }
    this.loading = true;
    try {
      this.engines = await dao.getAll();
    } catch (e) {
      Logger.error('CloudTtsEngine reload: ' + (e as Error).message);
      this.toast('引擎加载失败');
    }
    this.loading = false;
  }

  private credentialLabel(engine: CloudTtsEngineEntity): string {
    const configured: boolean = engine.apiKey.length > 0 || engine.secretKey.length > 0
      || engine.appId.length > 0;
    return configured ? '凭据：已配置（不显示值）' : '凭据：未配置';
  }

  /** DAO 一律走 AppModule（UI 不 new 实现）。 */
  private engineDao(): CloudTtsEngineDao | null {
    try {
      return AppModule.cloudTtsEngines;
    } catch (e) {
      return null;
    }
  }

  private async setEnabled(engine: CloudTtsEngineEntity, enabled: boolean): Promise<void> {
    const dao: CloudTtsEngineDao | null = this.engineDao();
    if (dao === null) {
      return;
    }
    engine.enabled = enabled;
    engine.updatedAt = Date.now();
    try {
      await dao.upsert(engine);
      await this.reload();
    } catch (e) {
      Logger.error('CloudTtsEngine setEnabled: ' + (e as Error).message);
      this.toast('保存失败');
    }
  }

  private async remove(engine: CloudTtsEngineEntity): Promise<void> {
    const dao: CloudTtsEngineDao | null = this.engineDao();
    if (dao === null) {
      return;
    }
    try {
      await dao.delete(engine);
      await this.reload();
      this.toast('已删除');
    } catch (e) {
      Logger.error('CloudTtsEngine remove: ' + (e as Error).message);
      this.toast('删除失败');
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
        Text('云端 TTS 引擎')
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
        Column({ space: HosSpacing.md }) {
          this.banner()
          this.engineCard()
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
    Column({ space: HosSpacing.xs }) {
      Text('云端 TTS：配置可管，朗读与密钥保存未移植')
        .fontSize(HosType.body3)
        .fontWeight(FontWeight.Medium)
        .fontColor(HosColors.alert)
        .width('100%')
      Text('云端合成器与各厂商 provider（help/readaloud/playback）未移植，启用引擎也不会参与朗读。')
        .fontSize(HosType.caption)
        .fontColor(HosColors.alert)
        .width('100%')
      Text('凭据加密（CloudTtsCredentialCipher）未移植，所以本页不提供填写/修改 API Key，避免明文落库。')
        .fontSize(HosType.caption)
        .fontColor(HosColors.alert)
        .width('100%')
    }
    .width('100%')
    .padding(12)
    .backgroundColor(HosColors.surfaceContainerLow)
    .borderRadius(HosRadius.grid)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  engineCard() {
    Column({ space: HosSpacing.xs }) {
      Row() {
        Text('引擎（' + this.engines.length.toString() + '）')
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
      if (this.engines.length === 0) {
        Text(this.ready ? '还没有云端引擎配置。' : '数据层未接线：AppModule 未初始化')
          .fontSize(HosType.caption)
          .fontColor(this.colors().subText)
          .width('100%')
      } else {
        ForEach(this.engines, (item: CloudTtsEngineEntity) => {
          Column({ space: HosSpacing.xs }) {
            Row() {
              Column({ space: HosSpacing.xs }) {
                Text(item.name.length > 0 ? item.name : item.id)
                  .fontSize(HosType.body2)
                  .fontColor(item.enabled ? this.colors().text : this.colors().subText)
                Text(item.provider + (item.model.length > 0 ? (' · ' + item.model) : '')
                  + (item.region.length > 0 ? (' · ' + item.region) : ''))
                  .fontSize(HosType.caption)
                  .fontColor(this.colors().subText)
                Text(this.credentialLabel(item) + ' · 引擎不参与朗读')
                  .fontSize(HosType.caption)
                  .fontColor(this.colors().subText)
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
              Text('删除')
                .fontSize(HosType.caption)
                .fontColor(HosColors.warning)
                .onClick(() => {
                  this.remove(item);
                })
            }
            .width('100%')
            Row({ space: HosSpacing.xs }) {
              Text('启用')
                .fontSize(HosType.caption)
                .fontColor(this.colors().text)
              Toggle({ type: ToggleType.Switch, isOn: item.enabled })
                .onChange((isOn: boolean) => {
                  this.setEnabled(item, isOn);
                })
              Blank()
            }
            .width('100%')
          }
          .width('100%')
          .padding({ top: 8, bottom: 8 })
          .border({ width: { bottom: 0.5 }, color: HosColors.separator })
          .alignItems(HorizontalAlign.Start)
        }, (item: CloudTtsEngineEntity) => item.id)
      }
    }
    .width('100%')
    .padding(12)
    .backgroundColor(this.colors().surface)
    .borderRadius(HosRadius.card)
    .alignItems(HorizontalAlign.Start)
  }
}

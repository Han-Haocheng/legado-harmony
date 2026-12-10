/**
 * 云端 TTS 引擎管理（列表 / 启用 / 删除；凭据只读）。
 *
 * 上游对照：cloudtts/CloudTtsScreen.kt 1,338 · CloudTtsContract.kt 224 ·
 *   CloudTtsViewModel.kt 1,324（引擎 + 凭据 + 音色目录的完整管理页）。
 * 数据：CloudTtsEngineRepository（表 cloud_tts_engines；implements CloudTtsEngineGateway）。
 *   上游 CloudTtsViewModel 吃的就是 gateway，本页与上游同层，不再直连 DAO。
 *
 * 本页只做有后端支撑的动作：列引擎、启用/停用、删除。
 * 为什么不给「填 API Key」的输入框：
 *   加密链路已就位（AppModule 装配 CloudTtsCredentialCipher，upsert 必经加密），
 *   缺的是上游那套编辑表单（CloudTtsScreen.kt 同页 sheet）；表单未移植前不单做了半截输入框，
 *   所以凭据区只显示「已配置/未配置」，不显示、不回显、不修改。
 * 为什么引擎即使启用也播不出来：云端朗读服务（CloudTtsAudioSynthesizer + 6 家 provider，
 *   help/readaloud/playback 未移植）不存在；页面顶部横幅直接写明。
 */
import { ReadTheme } from '../../../../common/Constants';
import { AppTheme, ThemeColors } from '../../../../view/Theme';
import { AppModule } from '../../../../di/AppModule';
import { CloudTtsEngineRepository } from '../../../../data/repository/CloudTtsEngineRepository';
import { CloudTtsEngine } from '../../../../domain/model/readaloud/CloudTtsModels';
import { Logger } from '../../../../utils/AppLog';
import { HosColors, HosType, HosRadius } from '../../../theme/HosTokens';
import { AppToast } from '../../../common';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

@Component
export struct CloudTtsEngineScreen {
  @StorageProp('md3.revision') kitRevision: number = 0;
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @State engines: CloudTtsEngine[] = [];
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
    const repository: CloudTtsEngineRepository | null = this.engineRepo();
    this.ready = repository !== null;
    if (repository === null) {
      this.engines = [];
      return;
    }
    this.loading = true;
    try {
      this.engines = await repository.getAll();
    } catch (e) {
      Logger.error('CloudTtsEngine reload: ' + (e as Error).message);
      AppToast.show('引擎加载失败');
    }
    this.loading = false;
  }

  private credentialLabel(engine: CloudTtsEngine): string {
    const configured: boolean = engine.apiKey.length > 0 || engine.secretKey.length > 0
      || engine.appId.length > 0;
    return configured ? '凭据：已配置（不显示值）' : '凭据：未配置';
  }

  /** 仓储一律走 AppModule（UI 不 new 实现，与上游 ViewModel 只认 gateway 同层）。 */
  private engineRepo(): CloudTtsEngineRepository | null {
    try {
      return AppModule.cloudTtsEngineRepository;
    } catch (e) {
      return null;
    }
  }

  /** 上游 `engine.copy(enabled = …)`：本端 domain 模型字段只读，按同值复制出新实例再落库。 */
  private withEnabled(engine: CloudTtsEngine, enabled: boolean): CloudTtsEngine {
    return new CloudTtsEngine(engine.id, engine.name, engine.provider, engine.baseUrl, engine.apiKey,
      engine.secretKey, engine.region, engine.appId, engine.model, engine.optionsJson, enabled,
      engine.createdAt, Date.now());
  }

  private async setEnabled(engine: CloudTtsEngine, enabled: boolean): Promise<void> {
    const repository: CloudTtsEngineRepository | null = this.engineRepo();
    if (repository === null) {
      return;
    }
    try {
      await repository.upsert(this.withEnabled(engine, enabled));
      await this.reload();
    } catch (e) {
      Logger.error('CloudTtsEngine setEnabled: ' + (e as Error).message);
      AppToast.show('保存失败');
    }
  }

  private async remove(engine: CloudTtsEngine): Promise<void> {
    const repository: CloudTtsEngineRepository | null = this.engineRepo();
    if (repository === null) {
      return;
    }
    try {
      await repository.delete(engine);
      await this.reload();
      AppToast.show('已删除');
    } catch (e) {
      Logger.error('CloudTtsEngine remove: ' + (e as Error).message);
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
        Column({ space: KitTheme.spacing.md }) {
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
    Column({ space: KitTheme.spacing.xs }) {
      Text('云端 TTS：配置可管，朗读未移植')
        .fontSize(HosType.body3)
        .fontWeight(FontWeight.Medium)
        .fontColor(KitTheme.scheme(this.kitRevision).error)
        .width('100%')
      Text('云端合成器与各厂商 provider（help/readaloud/playback）未移植，启用引擎也不会参与朗读。')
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
  engineCard() {
    Column({ space: KitTheme.spacing.xs }) {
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
        ForEach(this.engines, (item: CloudTtsEngine) => {
          Column({ space: KitTheme.spacing.xs }) {
            Row() {
              Column({ space: KitTheme.spacing.xs }) {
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
            Row({ space: KitTheme.spacing.xs }) {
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
          .border({ width: { bottom: 0.5 }, color: KitTheme.scheme(this.kitRevision).outlineVariant })
          .alignItems(HorizontalAlign.Start)
        }, (item: CloudTtsEngine) => item.id)
      }
    }
    .width('100%')
    .padding(12)
    .backgroundColor(this.colors().surface)
    .borderRadius(HosRadius.card)
    .alignItems(HorizontalAlign.Start)
  }
}
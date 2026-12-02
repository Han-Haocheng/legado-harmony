import { ClickableSettingItem, SettingsGroup, SettingsHintText, SettingsPage } from '../components/SettingItems';
import { ConfigNav, ConfigRoutes } from '../ConfigNav';
import { AiConfigData, AiConfigSnapshot, AiModelRow, AiProviderRow } from './AiConfigData';
import { SettingSpec } from '../search/SettingSpec';
import { Logger } from '../../../utils/AppLog';
import { HosFontPx, HosSpacing } from '../../theme/HosTokens';

/**
 * AI 设置（一级页）。上游：ui/config/ai/AiConfigScreen.kt（214 行）+ AiConfigViewModel.kt。
 *
 * 组件映射（按 docs/ui-baseline.md）：
 *   AppScaffold + GlassMediumFlexibleTopAppBar  → SettingsPage（含返回键与标题）
 *   SplicedColumnGroup × 4（供应商 / 模型 / 任务 / AI 技能）→ SettingsGroup + ClickableSettingItem
 *   AppModalBottomSheet（选择模型）              → bindSheet + List/ListItem
 *   SnackbarHost                                → promptAction.showToast
 *
 * 功能点与本职实现：
 *   ① 供应商列表（名称/BaseURL/协议/模型数）→ AiConfigData.loadSnapshot 逐条渲染，点击进编辑页
 *   ② 新增供应商 → 进编辑页（providerId 为空 = 新建，上游 onNavigateToProviderEdit(null)）
 *   ③ 当前模型（名称 + 未配置文案）→ 有可文本模型就弹「选择模型」，否则去新建供应商（上游同判断）
 *   ④ 选择模型弹层 → setDefaultModel(modelProfileId) 写默认预设，成功后刷新并提示
 *   ⑤ 任务三行：翻译设置 / 章节梗概 / 提示词设置 → 各自路由
 *   ⑥ AI 技能入口 → 明示不可用（上游这行 onClick = {}，且本端无 AiSkill 仓库）
 */
@Component
export struct AiConfigScreen {
  onBack: () => void = () => {};
  @State private snapshot: AiConfigSnapshot = new AiConfigSnapshot();
  @State private loading: boolean = true;
  @State private showModelSheet: boolean = false;

  aboutToAppear(): void {
    this.reload();
  }

  private async reload(): Promise<void> {
    try {
      this.snapshot = await AiConfigData.loadSnapshot();
      this.loading = false;
    } catch (error) {
      this.loading = false;
      Logger.error('AiConfigScreen.reload failed: ' + (error as Error).message);
      this.toast('读取 AI 配置失败：' + (error as Error).message);
    }
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2500 });
  }

  /** 上游 state.models.none { it.text && it.enabled } 的等价判断 */
  private hasSelectableTextModel(): boolean {
    for (const model of this.snapshot.models) {
      if (model.text && model.enabled) {
        return true;
      }
    }
    return false;
  }

  private setDefaultModel(modelProfileId: string): void {
    AiConfigData.repository().setDefaultModel(modelProfileId).then(() => {
      this.showModelSheet = false;
      this.toast('已保存默认 AI 模型');
      this.reload();
    }).catch((error: Error) => {
      Logger.error('AiConfigScreen.setDefaultModel failed: ' + error.message);
      this.toast('保存失败：' + error.message);
    });
  }

  private openModelPicker(): void {
    if (!this.hasSelectableTextModel()) {
      ConfigNav.openAiProvider('');
      return;
    }
    this.showModelSheet = true;
  }

  @Builder
  modelSheet() {
    Column() {
      Text('选择模型')
        .fontSize(HosFontPx.title4)
        .fontWeight(FontWeight.Medium)
        .width('100%')
        .padding({ left: 16, right: 16, top: 12, bottom: 8 })

      List({ space: HosSpacing.xs }) {
        ForEach(this.snapshot.providers, (provider: AiProviderRow) => {
          ListItem() {
            Text(provider.providerName)
              .fontSize(HosFontPx.body3)
              .width('100%')
              .padding({ left: 16, right: 16, top: 8, bottom: 4 })
          }
          ForEach(this.textModelsOf(provider), (model: AiModelRow) => {
            ListItem() {
              Row() {
                Column() {
                  Text(model.modelName).fontSize(HosFontPx.body1).maxLines(1)
                  Text(model.modelId).fontSize(HosFontPx.body3).maxLines(1)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)

                if (model.isCurrent) {
                  Text('当前').fontSize(HosFontPx.body3)
                }
              }
              .width('100%')
              .padding({ left: 16, right: 16, top: 10, bottom: 10 })
            }
            .onClick(() => {
              this.setDefaultModel(model.modelProfileId);
            })
          }, (model: AiModelRow) => model.modelProfileId)
        }, (provider: AiProviderRow) => provider.providerId)
      }
      .layoutWeight(1)
      .width('100%')
    }
    .width('100%')
    .height('100%')
  }

  /** 上游 provider.models.filter { it.text && it.enabled } */
  private textModelsOf(provider: AiProviderRow): AiModelRow[] {
    const rows: AiModelRow[] = [];
    for (const model of provider.models) {
      if (model.text && model.enabled) {
        rows.push(model);
      }
    }
    return rows;
  }

  build() {
    Column() {
      SettingsPage({ title: 'AI 设置', onBack: () => { this.onBack(); } }) {
        SettingsGroup({ title: '供应商' }) {
          ForEach(this.snapshot.providers, (provider: AiProviderRow) => {
            ClickableSettingItem({
              title: provider.providerName,
              description: provider.baseUrl,
              option: provider.protocol + ' / ' + provider.modelCount.toString(),
              onClickAction: () => {
                ConfigNav.openAiProvider(provider.providerId);
              }
            })
          }, (provider: AiProviderRow) => provider.providerId)
          ClickableSettingItem({
            title: '新增供应商',
            onClickAction: () => {
              ConfigNav.openAiProvider('');
            }
          })
        }

        if (this.snapshot.providers.length === 0 && !this.loading) {
          SettingsHintText({ text: '还没有 AI 供应商：先在上面「新增供应商」里填服务地址与 API Key，再导入或手动添加模型。' })
        }

        SettingsGroup({ title: '模型' }) {
          ClickableSettingItem({
            title: '当前模型',
            description: this.snapshot.currentModelName.length > 0 ? this.snapshot.currentModelName : '尚未配置模型',
            onClickAction: () => {
              this.openModelPicker();
            }
          })
        }

        SettingsGroup({ title: '任务' }) {
          ClickableSettingItem({
            title: '翻译设置',
            onClickAction: () => {
              ConfigNav.push(ConfigRoutes.TRANSLATION);
            }
          })
          ClickableSettingItem({
            title: '章节梗概',
            onClickAction: () => {
              ConfigNav.push(ConfigRoutes.AI_SUMMARY);
            }
          })
          ClickableSettingItem({
            title: '提示词设置',
            description: '编辑各 AI 工具的提示词',
            onClickAction: () => {
              ConfigNav.push(ConfigRoutes.AI_PROMPT);
            }
          })
        }

        SettingsGroup({ title: 'AI 技能' }) {
          ClickableSettingItem({
            title: '新增技能',
            description: '不可用：上游这一行本身是空动作，且技能库（AiSkill）在本端无对应仓储',
            onClickAction: () => {
              this.toast('不可用：AI 技能库尚未移植（上游 AiSkill 无本端对应物）');
            }
          })
        }
      }
    }
    .width('100%')
    .height('100%')
    .bindSheet(this.showModelSheet, this.modelSheet(), {
      height: 560,
      dragBar: true,
      showClose: true,
      onDisappear: () => {
        this.showModelSheet = false;
      }
    })
  }
}

/** 本页设置项清单（设置搜索索引的唯一来源；与上游 catalog 的 ai.* 五条逐字一致，目的地改为真页） */
export const AI_SETTING_SPECS: SettingSpec[] = [
  new SettingSpec('ai.ai_new_provider', '新建供应商', '供应商', ''),
  new SettingSpec('ai.ai_current_model', '当前模型', '模型', ''),
  new SettingSpec('ai.translation_config', '翻译设置', '任务', ''),
  new SettingSpec('ai.ai_chapter_summary', '章节梗概', '任务', ''),
  new SettingSpec('ai.ai_prompt_config', '提示词设置', '任务', '编辑各 AI 工具的提示词')
];

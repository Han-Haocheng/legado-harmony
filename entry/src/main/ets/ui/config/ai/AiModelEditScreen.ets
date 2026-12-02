import { ClickableSettingItem, DropdownSettingItem, InputSettingItem, SettingsGroup, SettingsHintText, SettingsPage, SliderSettingItem } from '../components/SettingItems';
import { AiConfigData } from './AiConfigData';
import { AiModelDraft, AiProfileRepository } from '../../../data/repository/AiProfileRepository';
import { AiReasoningLevel } from '../../../domain/model/AiModels';
import { TranslationConstants } from '../../../domain/model/TranslationConstants';
import { AiModelProfile } from '../../../data/entities/AiModelProfile';
import { AiProviderProfile } from '../../../data/entities/AiProviderProfile';
import { Logger } from '../../../utils/AppLog';

/** 模型 defaultParamsJson 的解析目标（上游 AiGenerationParams 的存储字段） */
class StoredModelParams {
  temperature: number | null = null;
  maxOutputTokens: number | null = null;
  topP: number | null = null;
  reasoningLevel: string = AiReasoningLevel.AUTO;
}

/** 上游 buildLimitOptions 的返回结构（displayEntries / entryValues 一一对应） */
class TokenLimitOptions {
  displayEntries: string[] = [];
  entryValues: string[] = [];
}

/**
 * 模型编辑。上游：ui/config/ai/AiModelEditScreen.kt（259 行）+ AiModelEditViewModel.kt。
 *
 * 组件映射：AppScaffold+TopAppBar → SettingsPage；SplicedColumnGroup → SettingsGroup；
 *   DropdownListSettingItem → DropdownSettingItem；InputSettingItem → InputSettingItem；
 *   SliderSettingItem（温度，steps=19、decimal）→ SliderSettingItem；FAB 保存 → 页尾整行 Button。
 *
 * 功能点：①供应商下拉（显示「名称 / 协议」）②模型名称 ③模型 ID ④上下文窗口（K/M 档位 + 当前自定义值）
 * ⑤最大输出（同上）⑥思考强度（LOW..MAX，上游 modelConfigEntries）⑦温度（0–2 步进 0.1）⑧保存
 * 上游「测试连接」属于供应商页；本页无额外不可用项。
 */
@Component
export struct AiModelEditScreen {
  onBack: () => void = () => {};
  /** 由路由带过来（ConfigNav.openAiModel） */
  @Prop providerId: string = '';
  @Prop modelProfileId: string = '';

  @State private providers: AiProviderProfile[] = [];
  @State private providerValue: string = '';
  @State private modelName: string = '';
  @State private modelIdText: string = '';
  @State private contextWindow: number = 0;
  @State private maxOutputTokens: number = 0;
  @State private reasoningLevel: string = AiReasoningLevel.AUTO;
  @State private temperature: number = TranslationConstants.DEFAULT_TEMPERATURE;

  aboutToAppear(): void {
    this.reload();
  }

  private async reload(): Promise<void> {
    const repo: AiProfileRepository = AiConfigData.repository();
    try {
      this.providers = await repo.observeProviders();
      this.providerValue = this.providerId;
      if (this.modelProfileId.length === 0) {
        return;
      }
      const model: AiModelProfile | null = await repo.getModel(this.modelProfileId);
      if (model === null) {
        this.toast('模型不存在或已删除');
        return;
      }
      this.providerValue = model.providerId;
      this.modelName = model.displayName;
      this.modelIdText = model.modelId;
      this.contextWindow = model.contextWindow;
      this.maxOutputTokens = model.maxOutputTokens;
      this.applyParams(model.defaultParamsJson);
    } catch (error) {
      Logger.error('AiModelEditScreen.reload failed: ' + (error as Error).message);
      this.toast('读取模型失败：' + (error as Error).message);
    }
  }

  /** 上游 model.defaultParams（temperature / reasoningLevel 两字段） */
  private applyParams(json: string | null): void {
    if (json === null || json.length === 0) {
      return;
    }
    try {
      const parsed: StoredModelParams = JSON.parse(json) as StoredModelParams;
      if (parsed.temperature !== null && parsed.temperature !== undefined) {
        this.temperature = parsed.temperature;
      }
      if (parsed.reasoningLevel !== null && parsed.reasoningLevel !== undefined
        && parsed.reasoningLevel.length > 0) {
        this.reasoningLevel = parsed.reasoningLevel;
      }
    } catch (error) {
      Logger.error('AiModelEditScreen.applyParams failed: ' + (error as Error).message);
    }
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2500 });
  }

  /** 上游 formatTokenLimit：1M / 1K / 原值 */
  private formatTokenLimit(value: number): string {
    if (value <= 0) {
      return '0';
    }
    if (value >= 1000000 && value % 1000000 === 0) {
      return (value / 1000000).toString() + 'M';
    }
    if (value >= 1000 && value % 1000 === 0) {
      return (value / 1000).toString() + 'K';
    }
    return value.toString();
  }

  /** 上游 buildLimitOptions：档位 + 当前值不在档位时补一项 */
  private buildLimitOptions(base: number[], currentValue: number): TokenLimitOptions {
    const values: number[] = [];
    for (const value of base) {
      values.push(value);
    }
    let appended: boolean = false;
    for (const value of base) {
      if (value === currentValue) {
        appended = true;
      }
    }
    if (currentValue > 0 && !appended) {
      values.push(currentValue);
    }
    const options: TokenLimitOptions = new TokenLimitOptions();
    for (const value of values) {
      options.entryValues.push(value.toString());
      if (value === 0) {
        options.displayEntries.push('未设置');
      } else if (value === currentValue) {
        options.displayEntries.push(this.formatTokenLimit(value) + '（当前值）');
      } else {
        options.displayEntries.push(this.formatTokenLimit(value));
      }
    }
    return options;
  }

  private contextWindowOptions(): TokenLimitOptions {
    return this.buildLimitOptions([0, 8000, 16000, 32000, 64000, 128000, 200000, 256000, 512000, 1000000, 2000000],
      this.contextWindow);
  }

  private maxOutputOptions(): TokenLimitOptions {
    return this.buildLimitOptions([0, 1000, 2000, 4000, 8000, 16000, 32000, 64000, 128000], this.maxOutputTokens);
  }

  private providerLabels(): string[] {
    const labels: string[] = [];
    for (const provider of this.providers) {
      labels.push(provider.name + ' / ' + provider.protocol);
    }
    return labels;
  }

  private providerValues(): string[] {
    const values: string[] = [];
    for (const provider of this.providers) {
      values.push(provider.id);
    }
    return values;
  }

  private save(): void {
    const draft: AiModelDraft = new AiModelDraft();
    draft.modelProfileId = this.modelProfileId.length > 0 ? this.modelProfileId : null;
    draft.providerId = this.providerValue;
    draft.modelId = this.modelIdText;
    draft.modelName = this.modelName;
    draft.contextWindow = this.contextWindow;
    draft.maxOutputTokens = this.maxOutputTokens;
    draft.temperature = this.temperature;
    draft.reasoningLevel = this.reasoningLevel;
    draft.capabilities = null;
    AiConfigData.repository().saveModel(draft).then((model: AiModelProfile) => {
      this.toast('模型已保存');
      this.modelProfileId = model.id;
      this.onBack();
    }).catch((error: Error) => {
      Logger.error('AiModelEditScreen.save failed: ' + error.message);
      this.toast('保存失败：' + error.message);
    });
  }

  build() {
    Column() {
      SettingsPage({ title: '模型配置', onBack: () => { this.onBack(); } }) {
        SettingsGroup({ title: '模型配置' }) {
          if (this.providers.length === 0) {
            ClickableSettingItem({
              title: '供应商',
              description: '还没有供应商：先回上一页新建一个',
              onClickAction: () => {
                this.toast('先新建供应商');
              }
            })
          } else {
            DropdownSettingItem({
              title: '供应商',
              selectedValue: this.providerValue,
              displayEntries: this.providerLabels(),
              entryValues: this.providerValues(),
              onValueChange: (value: string) => {
                this.providerValue = value;
              }
            })
          }
          InputSettingItem({
            title: '模型名称',
            value: this.modelName,
            onConfirm: (value: string) => {
              this.modelName = value;
            }
          })
          InputSettingItem({
            title: '模型 ID',
            value: this.modelIdText,
            onConfirm: (value: string) => {
              this.modelIdText = value;
            }
          })
          DropdownSettingItem({
            title: '上下文窗口',
            selectedValue: this.contextWindow.toString(),
            displayEntries: this.contextWindowOptions().displayEntries,
            entryValues: this.contextWindowOptions().entryValues,
            onValueChange: (value: string) => {
              this.contextWindow = Number.parseInt(value, 10);
            }
          })
          DropdownSettingItem({
            title: '最大输出',
            selectedValue: this.maxOutputTokens.toString(),
            displayEntries: this.maxOutputOptions().displayEntries,
            entryValues: this.maxOutputOptions().entryValues,
            onValueChange: (value: string) => {
              this.maxOutputTokens = Number.parseInt(value, 10);
            }
          })
          DropdownSettingItem({
            title: '思考强度',
            selectedValue: this.reasoningLevel,
            displayEntries: ['低', '中', '高', '极高', '最高'],
            entryValues: AiReasoningLevel.CONFIG_ENTRIES,
            onValueChange: (value: string) => {
              this.reasoningLevel = value;
            }
          })
          SliderSettingItem({
            title: '温度',
            description: this.temperature.toString(),
            value: this.temperature,
            defaultValue: TranslationConstants.DEFAULT_TEMPERATURE,
            min: TranslationConstants.MIN_TEMPERATURE,
            max: TranslationConstants.MAX_TEMPERATURE,
            step: 0.1,
            formatValue: (value: number): string => value.toFixed(1),
            onValueChange: (value: number) => {
              this.temperature = value;
            }
          })
          SettingsHintText({ text: '上下文窗口与最大输出留「未设置」时按协议默认值处理。' })
        }

        SettingsGroup() {
          Button('保存模型')
            .width('100%')
            .height(48)
            .onClick(() => {
              this.save();
            })
        }
      }
    }
    .width('100%')
    .height('100%')
  }
}

import { AiConfigData } from './AiConfigData';
import { SettingSpec } from '../search/SettingSpec';
import { AiTaskPresetConfig, AiTaskType } from '../../../domain/model/AiModels';
import { TranslationConstants } from '../../../domain/model/TranslationConstants';
import { Logger } from '../../../utils/AppLog';
import { HosFontPx, HosSpacing } from '../../theme/HosTokens';
import { SecondaryPage, SettingsGroup, SettingsHintText, NavRow, InputRow, SliderRow, AppToast } from '../../common';

/**
 * 章节梗概配置。上游：ui/config/ai/summary/AiSummaryConfigScreen.kt（197 行）+ AiSummaryConfigViewModel.kt。
 *
 * 组件映射：AppScaffold+TopAppBar → SecondaryPage；SplicedColumnGroup → SettingsGroup；
 *   NavRow（自定义提示词 / 重置提示词）→ NavRow；
 *   SliderRow（温度，19 步）→ SliderRow；InputRow（最大输出）→ InputRow（numeric）；
 *   AppAlertDialog（编辑提示词）→ bindSheet + TextArea；FAB 保存 → 页尾整行 Button。
 *
 * 功能点：①自定义提示词（弹层编辑并保存）②重置提示词为默认 ③温度 ④最大输出 token ⑤保存
 * 数据：AiProfileRepository.getTaskPreset(SUMMARIZE_CHAPTER) 读；saveTaskPreset(SUMMARIZE_CHAPTER, …) 写，
 *   与上游 UpdateTemperature / UpdateMaxOutputTokens / Save 三个 intent 一一对应。
 */
@Component
export struct AiSummaryConfigScreen {
  onBack: () => void = () => {};
  @State private prompt: string = '';
  @State private temperature: number = TranslationConstants.DEFAULT_TEMPERATURE;
  @State private maxOutputTokens: number = 0;
  @State private sheetOpen: boolean = false;
  @State private draft: string = '';

  aboutToAppear(): void {
    this.reload();
  }

  private async reload(): Promise<void> {
    try {
      const preset: AiTaskPresetConfig | null =
        await AiConfigData.repository().getTaskPreset(AiTaskType.SUMMARIZE_CHAPTER);
      if (preset === null) {
        return;
      }
      this.prompt = preset.promptTemplate;
      if (preset.params.temperature !== null) {
        this.temperature = preset.params.temperature;
      }
      if (preset.params.maxOutputTokens !== null) {
        this.maxOutputTokens = preset.params.maxOutputTokens;
      }
    } catch (error) {
      Logger.error('AiSummaryConfigScreen.reload failed: ' + (error as Error).message);
      AppToast.show('读取梗概配置失败：' + (error as Error).message);
    }
  }


  private openEditor(): void {
    this.draft = this.prompt;
    this.sheetOpen = true;
  }

  private savePromptOnly(promptText: string): void {
    AiConfigData.repository().saveTaskPreset(AiTaskType.SUMMARIZE_CHAPTER, promptText,
      this.temperature, this.maxOutputTokens > 0 ? this.maxOutputTokens : null).then(() => {
      this.sheetOpen = false;
      AppToast.show('提示词已保存');
      this.reload();
    }).catch((error: Error) => {
      Logger.error('AiSummaryConfigScreen.savePromptOnly failed: ' + error.message);
      AppToast.show('保存失败：' + error.message);
    });
  }

  private saveAll(): void {
    AiConfigData.repository().saveTaskPreset(AiTaskType.SUMMARIZE_CHAPTER, this.prompt,
      this.temperature, this.maxOutputTokens > 0 ? this.maxOutputTokens : null).then(() => {
      AppToast.show('配置已保存');
      this.onBack();
    }).catch((error: Error) => {
      Logger.error('AiSummaryConfigScreen.saveAll failed: ' + error.message);
      AppToast.show('保存失败：' + error.message);
    });
  }

  private resetPrompt(): void {
    AiConfigData.repository().saveTaskPreset(AiTaskType.SUMMARIZE_CHAPTER, '',
      this.temperature, this.maxOutputTokens > 0 ? this.maxOutputTokens : null).then(() => {
      AppToast.show('提示词已重置为默认');
      this.reload();
    }).catch((error: Error) => {
      Logger.error('AiSummaryConfigScreen.resetPrompt failed: ' + error.message);
      AppToast.show('重置失败：' + error.message);
    });
  }

  private promptSummary(): string {
    if (this.prompt.length === 0) {
      return '默认';
    }
    if (this.prompt.length > 48) {
      return this.prompt.substring(0, 48) + '…';
    }
    return this.prompt;
  }

  @Builder
  editorSheet() {
    Column() {
      Text('编辑提示词').fontSize(HosFontPx.title4).fontWeight(FontWeight.Medium).width('100%')
        .padding({ left: 16, right: 16, top: 12, bottom: 8 })
      TextArea({ text: $$this.draft, placeholder: '留空则使用默认提示词' })
        .width('100%')
        .height(280)
        .margin({ left: 16, right: 16 })
        .onChange((value: string) => {
          this.draft = value;
        })
      Row({ space: HosSpacing.md }) {
        Button('取消')
          .layoutWeight(1)
          .onClick(() => {
            this.sheetOpen = false;
          })
        Button('保存')
          .layoutWeight(1)
          .onClick(() => {
            this.savePromptOnly(this.draft);
          })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12 })
    }
    .width('100%')
    .height('100%')
  }

  build() {
    Column() {
      SecondaryPage({ title: '章节梗概配置', onBack: () => { this.onBack(); } }) {
        // 2026-12-14（issue #278）：本页清单入搜索索引（原 PENDING_BUCKETS 项随移植搬入屏文件）。
        SettingsGroup({ title: '提示词设置' }) {
          NavRow({
            title: '自定义提示词',
            description: '点击修改或查看当前章节梗概提示词',
            option: this.promptSummary(),
            onClickAction: () => {
              this.openEditor();
            }
          })
          NavRow({
            title: '重置提示词',
            description: '提示词模板',
            onClickAction: () => {
              this.resetPrompt();
            }
          })
        }

        SettingsGroup({ title: '参数设置' }) {
          SliderRow({
            title: '温度',
            description: this.temperature.toString(),
            value: this.temperature,
            min: TranslationConstants.MIN_TEMPERATURE,
            max: TranslationConstants.MAX_TEMPERATURE,
            step: 0.1,
            formatValue: (value: number): string => value.toFixed(1),
            onValueChange: (value: number) => {
              this.temperature = value;
            }
          })
          InputRow({
            title: '最大输出',
            description: this.maxOutputTokens > 0 ? this.maxOutputTokens.toString() + ' tokens' : '未设置（按模型/任务兜底）',
            value: this.maxOutputTokens > 0 ? this.maxOutputTokens.toString() : '',
            numeric: true,
            onConfirm: (value: string) => {
              const parsed: number = Number.parseInt(value, 10);
              this.maxOutputTokens = Number.isNaN(parsed) ? 0 : parsed;
            }
          })
          SettingsHintText({ text: '温度与最大输出按「任务 → 模型 → 类型兜底」三级回退生效。' })
        }

        SettingsGroup() {
          Button('保存')
            .width('100%')
            .height(48)
            .onClick(() => {
              this.saveAll();
            })
        }
      }
    }
    .width('100%')
    .height('100%')
    .bindSheet(this.sheetOpen, this.editorSheet(), {
      height: 480,
      dragBar: true,
      showClose: true,
      onDisappear: () => {
        this.sheetOpen = false;
      }
    })
  }
}

/** 本页设置项清单（搜索索引的唯一来源：新增/删除设置项必须同步这里，否则搜不到） */
export const AI_SUMMARY_SETTING_SPECS: SettingSpec[] = [
  new SettingSpec('summary.ai_custom_prompt', '自定义提示词', '提示词设置', '点击修改或查看当前章节梗概提示词'),
  new SettingSpec('summary.ai_reset_prompt', '重置提示词', '提示词设置', '提示词模板'),
  new SettingSpec('summary.ai_temperature', '温度', '参数设置', ''),
  new SettingSpec('summary.ai_max_output_tokens', '最大输出 Tokens', '参数设置', ''),
]
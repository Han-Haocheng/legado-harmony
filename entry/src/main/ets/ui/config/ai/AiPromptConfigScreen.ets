import { AiConfigData, AiPromptTaskRow } from './AiConfigData';
import { SettingSpec } from '../search/SettingSpec';
import { Logger } from '../../../utils/AppLog';
import { HosColors, HosFontPx, HosSpacing } from '../../theme/HosTokens';
import { SecondaryPage, SettingsGroup, SettingsHintText, NavRow, AppToast } from '../../common';

/**
 * 提示词设置。上游：ui/config/ai/prompt/AiPromptConfigScreen.kt（181 行）+ AiPromptConfigViewModel.kt。
 *
 * 组件映射：AppScaffold+TopAppBar → SecondaryPage；SplicedColumnGroup → SettingsGroup；
 *   NavRow（行尾 IconButton「重置」）→ NavRow + 行内 Button；
 *   AppAlertDialog（编辑提示词 / 全部恢复默认）→ bindSheet（多行 TextArea）+ promptAction.showDialog。
 *
 * 功能点：①8 个任务各一行（名称 + 说明 + 当前提示词摘要）②点行编辑提示词（多行输入，确认保存）
 * ③行内「重置」把该任务恢复默认 ④「全部恢复默认」二次确认后逐任务重置
 * 上游 reset 的等价物：saveTaskPreset(taskType, '', null, null) —— 仓储在 promptTemplate 为空时回落 defaultPrompt。
 */
@Component
export struct AiPromptConfigScreen {
  onBack: () => void = () => {};
  @State private rows: AiPromptTaskRow[] = [];
  @State private sheetOpen: boolean = false;
  @State private editingTaskType: string = '';
  @State private draft: string = '';

  aboutToAppear(): void {
    this.reload();
  }

  private async reload(): Promise<void> {
    try {
      this.rows = await AiConfigData.loadPromptTasks();
    } catch (error) {
      Logger.error('AiPromptConfigScreen.reload failed: ' + (error as Error).message);
      AppToast.show('读取提示词失败：' + (error as Error).message);
    }
  }


  private openEditor(row: AiPromptTaskRow): void {
    this.editingTaskType = row.taskType;
    this.draft = row.currentPrompt;
    this.sheetOpen = true;
  }

  private savePrompt(): void {
    const taskType: string = this.editingTaskType;
    if (taskType.length === 0) {
      return;
    }
    AiConfigData.repository().saveTaskPreset(taskType, this.draft, null, null).then(() => {
      this.sheetOpen = false;
      AppToast.show('提示词已保存');
      this.reload();
    }).catch((error: Error) => {
      Logger.error('AiPromptConfigScreen.savePrompt failed: ' + error.message);
      AppToast.show('保存失败：' + error.message);
    });
  }

  private resetPrompt(taskType: string): void {
    AiConfigData.repository().saveTaskPreset(taskType, '', null, null).then(() => {
      AppToast.show('提示词已重置为默认');
      this.reload();
    }).catch((error: Error) => {
      Logger.error('AiPromptConfigScreen.resetPrompt failed: ' + error.message);
      AppToast.show('重置失败：' + error.message);
    });
  }

  private confirmRestoreAll(): void {
    this.getUIContext().getPromptAction().showDialog({
      title: '全部恢复默认',
      message: '确定要将所有提示词恢复为默认值吗？',
      buttons: [{ text: '取消', color: $r('sys.color.ohos_id_color_text_secondary') },
        { text: '确定', color: $r('sys.color.ohos_id_color_primary') }]
    }).then((result) => {
      if (result.index === 1) {
        this.restoreAll();
      }
    });
  }

  private async restoreAll(): Promise<void> {
    const rows: AiPromptTaskRow[] = this.rows;
    try {
      for (const row of rows) {
        await AiConfigData.repository().saveTaskPreset(row.taskType, '', null, null);
      }
      AppToast.show('所有提示词已恢复为默认值');
      await this.reload();
    } catch (error) {
      Logger.error('AiPromptConfigScreen.restoreAll failed: ' + (error as Error).message);
      AppToast.show('恢复失败：' + (error as Error).message);
    }
  }

  private summaryOf(row: AiPromptTaskRow): string {
    if (row.currentPrompt.length === 0) {
      return '默认';
    }
    if (row.currentPrompt.length > 48) {
      return row.currentPrompt.substring(0, 48) + '…';
    }
    return row.currentPrompt;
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
            this.savePrompt();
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
      SecondaryPage({ title: '提示词设置', onBack: () => { this.onBack(); } }) {
        SettingsGroup({ title: '提示词设置' }) {
          ForEach(this.rows, (row: AiPromptTaskRow) => {
            NavRow({
              title: row.title,
              description: row.description,
              option: this.summaryOf(row),
              onClickAction: () => {
                this.openEditor(row);
              }
            })
            Row() {
              Button('重置')
                .fontSize(HosFontPx.body3)
                .backgroundColor(HosColors.transparent)
                .fontColor(HosColors.emphasize)
                .onClick(() => {
                  this.resetPrompt(row.taskType);
                })
            }
            .width('100%')
            .justifyContent(FlexAlign.End)
            .padding({ right: 16 })
          }, (row: AiPromptTaskRow) => row.taskType)
          if (this.rows.length === 0) {
            SettingsHintText({ text: '正在读取提示词…' })
          }
        }

        SettingsGroup() {
          NavRow({
            title: '全部恢复默认',
            description: '将所有提示词重置为默认值',
            onClickAction: () => {
              this.confirmRestoreAll();
            }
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
export const AI_PROMPT_SETTING_SPECS: SettingSpec[] = [
  new SettingSpec('prompt.ai_prompt_restore_all', '全部恢复默认', '', '将所有提示词重置为默认值'),
]
import { ClickableSettingItem, DropdownSettingItem, InputSettingItem, SettingsGroup, SettingsHintText, SettingsPage } from '../components/SettingItems';
import { ConfigNav } from '../ConfigNav';
import { AiConfigData } from './AiConfigData';
import { HosColors, HosFontPx, HosSpacing } from '../../theme/HosTokens';
import { AiProfileRepository, AiProviderDraft } from '../../../data/repository/AiProfileRepository';
import { AiProtocol, AiProviderPresets } from '../../../domain/model/AiModels';
import { AiModelProfile } from '../../../data/entities/AiModelProfile';
import { AiProviderProfile } from '../../../data/entities/AiProviderProfile';
import { AppModule } from '../../../di/AppModule';
import { Logger } from '../../../utils/AppLog';

/** 自定义请求头一行（上游 HeaderRowsEditor 的 rows 元素） */
class HeaderRow {
  name: string = '';
  value: string = '';

  constructor(name: string, value: string) {
    this.name = name;
    this.value = value;
  }
}

/**
 * 供应商编辑。上游：ui/config/ai/AiProviderEditScreen.kt（552 行）+ AiProviderEditViewModel.kt。
 *
 * 组件映射（docs/ui-baseline.md）：AppScaffold+TopAppBar → SettingsPage；SplicedColumnGroup → SettingsGroup；
 * InputSettingItem/DropdownListSettingItem/SwitchSettingItem → InputSettingItem/DropdownSettingItem；
 * AppModalBottomSheet(API Key / 自定义请求头) → 同一 bindSheet 按 sheetMode 切换；AlertDialog → promptAction.showDialog；
 * FAB 保存 → 页尾整行 Button（ArkUI 没有浮在内容上的系统 FAB，且 FAB 会盖住末项）。
 *
 * 功能点：①服务类型（文本/图像）②供应商名称 ③协议 ④供应商预设 ⑤Base URL ⑥API Key（弹层输入，隐藏明文）
 * ⑦测试连接【不可用：上游走真实 HTTP 探活；本端 AiHttpClient 未提供探活入口】
 * ⑧模型列表（点击进模型编辑）⑨手动添加模型 ⑩拉取并保存模型【不可用：/models 拉取→importProviderModels 的
 *   传输接线未进 AI 传输面，importProviderModels 需要现成 AiAvailableModel[]】
 * ⑪模型列表 URL ⑫自定义请求头（弹层增删）⑬删除供应商（确认后删模型与供应商）⑭保存
 */
@Component
export struct AiProviderEditScreen {
  onBack: () => void = () => {};
  /** 空串 = 新建供应商（上游 onNavigateToProviderEdit(null)） */
  @Prop providerId: string = '';

  @State private providerName: string = '';
  @State private serviceType: string = 'text';
  @State private protocol: string = AiProtocol.OPENAI_CHAT_COMPLETIONS;
  @State private baseUrl: string = '';
  @State private modelsUrl: string = '';
  @State private apiKey: string = '';
  @State private presetId: string = '';
  @State private headers: HeaderRow[] = [];
  @State private models: AiModelProfile[] = [];
  @State private sheetMode: number = 0;
  @State private headerDraftName: string = '';
  @State private headerDraftValue: string = '';
  @State private savedProviderId: string = '';

  aboutToAppear(): void {
    this.savedProviderId = this.providerId;
    this.reload();
  }

  private async reload(): Promise<void> {
    const repo: AiProfileRepository = AiConfigData.repository();
    const id: string = this.savedProviderId;
    if (id.length === 0) {
      this.models = [];
      return;
    }
    try {
      const provider: AiProviderProfile | null = await repo.getProvider(id);
      if (provider === null) {
        this.toast('供应商不存在或已删除');
        return;
      }
      this.providerName = provider.name;
      this.protocol = provider.protocol;
      this.baseUrl = provider.baseUrl;
      this.modelsUrl = provider.modelsUrl === null ? '' : provider.modelsUrl;
      this.apiKey = await repo.getProviderApiKey(id);
      this.serviceType = AiProtocol.imageProtocols().indexOf(provider.protocol) >= 0 ? 'image' : 'text';
      this.headers = this.parseHeaders(provider.customHeadersJson);
      this.models = await AppModule.aiProfile.getModelsByProvider(id);
    } catch (error) {
      Logger.error('AiProviderEditScreen.reload failed: ' + (error as Error).message);
      this.toast('读取供应商失败：' + (error as Error).message);
    }
  }

  private parseHeaders(json: string | null): HeaderRow[] {
    const rows: HeaderRow[] = [];
    if (json === null || json.length === 0) {
      return rows;
    }
    try {
      const parsed: Record<string, Object> = JSON.parse(json) as Record<string, Object>;
      const keys: string[] = Object.keys(parsed);
      for (const key of keys) {
        rows.push(new HeaderRow(key, String(parsed[key])));
      }
    } catch (error) {
      Logger.error('AiProviderEditScreen.parseHeaders failed: ' + (error as Error).message);
    }
    return rows;
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2500 });
  }

  private textProtocols(): string[] {
    return [AiProtocol.OPENAI_CHAT_COMPLETIONS, AiProtocol.OPENAI_RESPONSES, AiProtocol.ANTHROPIC_MESSAGES];
  }

  private imageProtocols(): string[] {
    return AiProtocol.imageProtocols();
  }

  private protocolOptions(): string[] {
    return this.serviceType === 'image' ? this.imageProtocols() : this.textProtocols();
  }

  private protocolLabels(): string[] {
    const values: string[] = this.protocolOptions();
    const labels: string[] = [];
    for (const value of values) {
      labels.push(this.labelOfProtocol(value));
    }
    return labels;
  }

  private labelOfProtocol(value: string): string {
    if (value === AiProtocol.OPENAI_CHAT_COMPLETIONS) {
      return 'OpenAI Chat Completions';
    }
    if (value === AiProtocol.OPENAI_RESPONSES) {
      return 'OpenAI Responses';
    }
    if (value === AiProtocol.ANTHROPIC_MESSAGES) {
      return 'Anthropic Messages';
    }
    if (value === AiProtocol.OPENAI_IMAGES) {
      return 'OpenAI Images';
    }
    if (value === AiProtocol.GEMINI_IMAGES) {
      return 'Gemini Images';
    }
    if (value === AiProtocol.GEMINI_IMAGES_LEGACY) {
      return 'Gemini Images（旧）';
    }
    if (value === AiProtocol.SEEDREAM_IMAGES) {
      return 'Seedream Images';
    }
    if (value === AiProtocol.DASHSCOPE_IMAGES) {
      return 'DashScope Images';
    }
    if (value === AiProtocol.XAI_IMAGES) {
      return 'xAI Images';
    }
    if (value === AiProtocol.SILICONFLOW_IMAGES) {
      return 'SiliconFlow Images';
    }
    return value;
  }

  /** 上游「供应商预设」：Custom + 预设表；选中即铺 Name/Protocol/BaseUrl/ModelsUrl */
  private presetLabels(): string[] {
    const labels: string[] = ['自定义'];
    for (const preset of AiProviderPresets.items()) {
      labels.push(preset.name + '（' + this.labelOfProtocol(preset.protocol) + '）');
    }
    return labels;
  }

  private presetValues(): string[] {
    const values: string[] = [''];
    for (const preset of AiProviderPresets.items()) {
      values.push(preset.id);
    }
    return values;
  }

  private applyPreset(presetId: string): void {
    this.presetId = presetId;
    if (presetId.length === 0) {
      return;
    }
    for (const preset of AiProviderPresets.items()) {
      if (preset.id === presetId) {
        this.providerName = preset.name;
        this.protocol = preset.protocol;
        this.baseUrl = preset.baseUrl;
        this.modelsUrl = preset.modelsUrl;
        this.serviceType = AiProtocol.imageProtocols().indexOf(preset.protocol) >= 0 ? 'image' : 'text';
      }
    }
  }

  private buildDraft(): AiProviderDraft {
    const draft: AiProviderDraft = new AiProviderDraft();
    draft.providerId = this.savedProviderId.length > 0 ? this.savedProviderId : null;
    draft.providerName = this.providerName;
    draft.protocol = this.protocol;
    draft.baseUrl = this.baseUrl;
    draft.modelsUrl = this.modelsUrl.length > 0 ? this.modelsUrl : null;
    draft.apiKey = this.apiKey;
    const map: Map<string, string> = new Map<string, string>();
    for (const row of this.headers) {
      if (row.name.trim().length > 0) {
        map.set(row.name.trim(), row.value);
      }
    }
    draft.customHeaders = map;
    return draft;
  }

  private save(): void {
    AiConfigData.repository().saveProvider(this.buildDraft()).then((provider: AiProviderProfile) => {
      this.savedProviderId = provider.id;
      this.toast('供应商已保存');
      this.reload();
    }).catch((error: Error) => {
      Logger.error('AiProviderEditScreen.save failed: ' + error.message);
      this.toast('保存失败：' + error.message);
    });
  }

  private confirmDelete(): void {
    this.getUIContext().getPromptAction().showDialog({
      title: '删除这个供应商？',
      message: '该供应商下的模型与默认预设会一并失效。',
      buttons: [{ text: '取消', color: $r('sys.color.ohos_id_color_text_secondary') },
        { text: '删除', color: $r('sys.color.ohos_id_color_warning') }]
    }).then((result) => {
      if (result.index === 1) {
        this.deleteProvider();
      }
    });
  }

  private deleteProvider(): void {
    const id: string = this.savedProviderId;
    if (id.length === 0) {
      this.onBack();
      return;
    }
    AiConfigData.repository().deleteProvider(id).then(() => {
      this.toast('已删除供应商');
      this.onBack();
    }).catch((error: Error) => {
      Logger.error('AiProviderEditScreen.delete failed: ' + error.message);
      this.toast('删除失败：' + error.message);
    });
  }

  private removeHeader(index: number): void {
    const next: HeaderRow[] = [];
    for (let i = 0; i < this.headers.length; i++) {
      if (i !== index) {
        next.push(this.headers[i]);
      }
    }
    this.headers = next;
  }

  @Builder
  apiKeySheet() {
    Column() {
      Text('API Key').fontSize(HosFontPx.title4).fontWeight(FontWeight.Medium).width('100%')
        .padding({ left: 16, right: 16, top: 12, bottom: 8 })
      InputSettingItem({
        title: 'API Key',
        description: '只保存在本机偏好设置里',
        value: this.apiKey,
        password: true,
        onConfirm: (value: string) => {
          this.apiKey = value;
          this.sheetMode = 0;
          this.toast('API Key 已填入，记得到页尾保存');
        }
      })
    }
    .width('100%')
  }

  @Builder
  headersSheet() {
    Column() {
      Text('自定义请求头').fontSize(HosFontPx.title4).fontWeight(FontWeight.Medium).width('100%')
        .padding({ left: 16, right: 16, top: 12, bottom: 8 })
      List({ space: HosSpacing.xs }) {
        ForEach(this.headers, (row: HeaderRow) => {
          ListItem() {
            Row() {
              Column() {
                Text(row.name.length > 0 ? row.name : '（未命名）').fontSize(HosFontPx.body1).maxLines(1)
                Text(row.value).fontSize(HosFontPx.body3).maxLines(1)
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
              Button('删除', { type: ButtonType.Normal })
                .fontSize(HosFontPx.body3)
                .onClick(() => {
                  this.removeHeader(this.indexOfHeader(row));
                })
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 8, bottom: 8 })
          }
        }, (row: HeaderRow) => row.name + '=' + row.value)
        ListItem() {
          Column() {
            InputSettingItem({
              title: '请求头名称',
              value: this.headerDraftName,
              onConfirm: (value: string) => {
                this.headerDraftName = value;
              }
            })
            InputSettingItem({
              title: '请求头值',
              value: this.headerDraftValue,
              onConfirm: (value: string) => {
                this.headerDraftValue = value;
              }
            })
            Button('添加一行')
              .width('100%')
              .onClick(() => {
                this.addHeader();
              })
          }
          .width('100%')
        }
      }
      .layoutWeight(1)
      .width('100%')
    }
    .width('100%')
    .height('100%')
  }

  private indexOfHeader(target: HeaderRow): number {
    for (let i = 0; i < this.headers.length; i++) {
      if (this.headers[i] === target) {
        return i;
      }
    }
    return -1;
  }

  private addHeader(): void {
    if (this.headerDraftName.trim().length === 0) {
      this.toast('请求头名称不能为空');
      return;
    }
    this.headers.push(new HeaderRow(this.headerDraftName.trim(), this.headerDraftValue));
    this.headerDraftName = '';
    this.headerDraftValue = '';
  }

  build() {
    Column() {
      SettingsPage({ title: this.savedProviderId.length > 0 ? '编辑供应商' : '新增供应商', onBack: () => { this.onBack(); } }) {
        SettingsGroup({ title: '供应商' }) {
          DropdownSettingItem({
            title: '服务类型',
            selectedValue: this.serviceType,
            displayEntries: ['文本', '图像'],
            entryValues: ['text', 'image'],
            onValueChange: (value: string) => {
              this.serviceType = value;
              this.protocol = value === 'image' ? AiProtocol.OPENAI_IMAGES : AiProtocol.OPENAI_CHAT_COMPLETIONS;
            }
          })
          InputSettingItem({
            title: '供应商名称',
            value: this.providerName,
            onConfirm: (value: string) => {
              this.providerName = value;
            }
          })
          DropdownSettingItem({
            title: '协议',
            selectedValue: this.protocol,
            displayEntries: this.protocolLabels(),
            entryValues: this.protocolOptions(),
            onValueChange: (value: string) => {
              this.protocol = value;
            }
          })
          DropdownSettingItem({
            title: '供应商预设',
            selectedValue: this.presetId,
            displayEntries: this.presetLabels(),
            entryValues: this.presetValues(),
            onValueChange: (value: string) => {
              this.applyPreset(value);
            }
          })
          InputSettingItem({
            title: 'Base URL',
            value: this.baseUrl,
            onConfirm: (value: string) => {
              this.baseUrl = value;
            }
          })
          if (this.serviceType === 'image') {
            SettingsHintText({ text: '图像供应商的模型只用于图像任务，不会出现在对话/翻译的模型列表里。' })
          }
          ClickableSettingItem({
            title: 'API Key',
            description: '点击填入或修改',
            option: this.apiKey.length > 0 ? '已设置' : '未设置',
            onClickAction: () => {
              this.sheetMode = 1;
            }
          })
          ClickableSettingItem({
            title: '测试连接',
            description: '不可用：上游用真实 HTTP 探活，本端 AI 传输面未提供探活入口',
            onClickAction: () => {
              this.toast('不可用：AI 传输面未提供连通性探活接口');
            }
          })
        }

        SettingsGroup({ title: '供应商模型' }) {
          if (this.savedProviderId.length === 0) {
            SettingsHintText({ text: '先保存供应商，再添加模型。' })
          }
          ForEach(this.models, (model: AiModelProfile) => {
            ClickableSettingItem({
              title: model.displayName,
              description: model.modelId,
              option: model.enabled ? '' : '已停用',
              onClickAction: () => {
                ConfigNav.openAiModel(this.savedProviderId, model.id);
              }
            })
          }, (model: AiModelProfile) => model.id)
          ClickableSettingItem({
            title: '手动添加模型',
            onClickAction: () => {
              if (this.savedProviderId.length === 0) {
                this.toast('先保存供应商，再添加模型');
                return;
              }
              ConfigNav.openAiModel(this.savedProviderId, '');
            }
          })
          ClickableSettingItem({
            title: '拉取并保存模型',
            description: '不可用：需要按 /models 拉模型列表的传输接线（上游 SyncModels → importProviderModels）',
            onClickAction: () => {
              this.toast('不可用：模型列表拉取未接线（importProviderModels 需现成 AiAvailableModel[]）');
            }
          })
        }

        SettingsGroup({ title: '高级' }) {
          InputSettingItem({
            title: '模型列表 URL',
            description: '留空则用 Base URL 推导',
            value: this.modelsUrl,
            onConfirm: (value: string) => {
              this.modelsUrl = value;
            }
          })
          ClickableSettingItem({
            title: '自定义请求头',
            option: this.headers.length.toString() + ' 条',
            onClickAction: () => {
              this.sheetMode = 2;
            }
          })
        }

        SettingsGroup() {
          Button('保存供应商')
            .width('100%')
            .height(48)
            .onClick(() => {
              this.save();
            })
          if (this.savedProviderId.length > 0) {
            Button('删除供应商')
              .width('100%')
              .height(48)
              .fontColor(HosColors.warning)
              .backgroundColor(HosColors.transparent)
              .onClick(() => {
                this.confirmDelete();
              })
          }
        }
      }
    }
    .width('100%')
    .height('100%')
    .bindSheet(this.sheetMode !== 0, this.sheetContent(), {
      height: 520,
      dragBar: true,
      showClose: true,
      onDisappear: () => {
        this.sheetMode = 0;
      }
    })
  }

  @Builder
  sheetContent() {
    if (this.sheetMode === 1) {
      this.apiKeySheet()
    } else {
      this.headersSheet()
    }
  }
}

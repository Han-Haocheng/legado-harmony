import { AppModule } from '../../../di/AppModule';
import { AiModelProfile } from '../../../data/entities/AiModelProfile';
import { AiProviderProfile } from '../../../data/entities/AiProviderProfile';
import { AiTaskPreset } from '../../../data/entities/AiTaskPreset';
import { AiImageModels } from '../../../domain/model/AiImageModels';
import { AiTaskType } from '../../../domain/model/AiModels';
import { AiProfileRepository } from '../../../data/repository/AiProfileRepository';

/**
 * AI 设置族的读侧装配（供应商 / 模型 / 任务预设的快照 + 行模型）。
 *
 * 上游对应物：ui/config/ai/AiConfigViewModel.kt 的 combine(observeProviders, observeModels, observePresets)
 * 那一段（providerItems / modelItems / currentModelProfileId / currentModelName 四个派生值，逐条照搬口径）；
 * AiModelEditViewModel / AiProviderEditViewModel 里「当前模型是否可文本」同用 AiImageModels.isTextModel。
 *
 * 仓储：产品已有 1:1 的 data/repository/AiProfileRepository（AiProfileGateway 实现），但 di/AppModule.ets
 * 没有为它暴露单例访问器（本卡片禁写 di/**），因此这里用**本文件级惰性单例**包一层：
 *   - 该仓储无内部可变状态（只有 AiProfileDao 一个字段），多次 new 不会出现两套状态；
 *   - TODO(接线)：di/AppModule.ets 补 aiProfileRepository 访问器后，本类改为读那个 getter，5 屏调用点不动。
 */

/** 模型行（上游 AiModelListItemUi） */
export class AiModelRow {
  providerId: string = '';
  modelProfileId: string = '';
  providerName: string = '';
  protocol: string = '';
  modelName: string = '';
  modelId: string = '';
  /** 供应商与模型都启用才可选中（上游 enabled = provider.enabled && model.enabled） */
  enabled: boolean = false;
  /** 上游 text：AiImageModels.isTextModel 口径 */
  text: boolean = false;
  /** 是否为「我选的 AI」当前模型 */
  isCurrent: boolean = false;
}

/** 供应商行（上游 AiProviderListItemUi） */
export class AiProviderRow {
  providerId: string = '';
  providerName: string = '';
  protocol: string = '';
  baseUrl: string = '';
  modelCount: number = 0;
  enabled: boolean = true;
  models: AiModelRow[] = [];
}

/** 页面快照（上游 AiConfigUiState 里被本端 UI 消费的那几个字段） */
export class AiConfigSnapshot {
  providers: AiProviderRow[] = [];
  models: AiModelRow[] = [];
  currentModelProfileId: string = '';
  currentModelName: string = '';
}

/** 提示词任务行：上游 AiPromptConfigViewModel 的 TaskPromptMeta + AiPromptTaskItem */
export class AiPromptTaskRow {
  taskType: string = '';
  title: string = '';
  description: string = '';
  /** 当前生效的提示词（无预设时为空串，界面显示「默认」） */
  currentPrompt: string = '';

  constructor(taskType: string, title: string, description: string) {
    this.taskType = taskType;
    this.title = title;
    this.description = description;
  }
}

export class AiConfigData {
  /** 仓储实例统一由 AppModule 持有（单实例），UI 侧不再自行 new，避免第二份缓存态。 */
  static repository(): AiProfileRepository {
    return AppModule.aiProfileRepository;
  }

  /** 上游 isTextModel(provider, model) 的两处前置判空合成一个 */
  static isTextModelOf(providerById: Map<string, AiProviderProfile>, model: AiModelProfile): boolean {
    const provider: AiProviderProfile | undefined = providerById.get(model.providerId);
    if (provider === undefined) {
      return false;
    }
    return AiImageModels.isTextModel(provider.protocol, model.modelId, model.capabilities);
  }

  /** 上游 AiConfigViewModel：翻译默认预设的模型优先，否则第一个可文本模型 */
  private static pickCurrentModelId(presets: AiTaskPreset[], models: AiModelProfile[],
    providerById: Map<string, AiProviderProfile>): string {
    for (const preset of presets) {
      if (preset.taskType === AiTaskType.TRANSLATE_CHAPTER && preset.isDefault) {
        const wanted: string = preset.modelProfileId;
        for (const model of models) {
          if (model.id === wanted && AiConfigData.isTextModelOf(providerById, model)) {
            return wanted;
          }
        }
        break;
      }
    }
    for (const model of models) {
      if (AiConfigData.isTextModelOf(providerById, model)) {
        return model.id;
      }
    }
    return '';
  }

  static async loadSnapshot(): Promise<AiConfigSnapshot> {
    const repo: AiProfileRepository = AiConfigData.repository();
    const providers: AiProviderProfile[] = await repo.observeProviders();
    const models: AiModelProfile[] = await repo.observeModels();
    const presets: AiTaskPreset[] = await repo.observePresets();

    const providerById: Map<string, AiProviderProfile> = new Map<string, AiProviderProfile>();
    for (const provider of providers) {
      providerById.set(provider.id, provider);
    }
    const currentId: string = AiConfigData.pickCurrentModelId(presets, models, providerById);

    const modelRows: AiModelRow[] = [];
    for (const model of models) {
      const provider: AiProviderProfile | undefined = providerById.get(model.providerId);
      if (provider === undefined) {
        continue;
      }
      const row: AiModelRow = new AiModelRow();
      row.providerId = provider.id;
      row.modelProfileId = model.id;
      row.providerName = provider.name;
      row.protocol = provider.protocol;
      row.modelName = model.displayName;
      row.modelId = model.modelId;
      row.enabled = provider.enabled && model.enabled;
      row.text = AiImageModels.isTextModel(provider.protocol, model.modelId, model.capabilities);
      row.isCurrent = model.id === currentId;
      modelRows.push(row);
    }

    const providerRows: AiProviderRow[] = [];
    for (const provider of providers) {
      const row: AiProviderRow = new AiProviderRow();
      row.providerId = provider.id;
      row.providerName = provider.name;
      row.protocol = provider.protocol;
      row.baseUrl = provider.baseUrl;
      row.enabled = provider.enabled;
      for (const modelRow of modelRows) {
        if (modelRow.providerId === provider.id) {
          row.models.push(modelRow);
        }
      }
      row.modelCount = row.models.length;
      providerRows.push(row);
    }

    const snapshot: AiConfigSnapshot = new AiConfigSnapshot();
    snapshot.providers = providerRows;
    snapshot.models = modelRows;
    snapshot.currentModelProfileId = currentId;
    for (const modelRow of modelRows) {
      if (modelRow.modelProfileId === currentId) {
        snapshot.currentModelName = modelRow.modelName;
      }
    }
    return snapshot;
  }

  /** 提示词任务清单：上游 AiPromptConfigViewModel.taskPromptMetas 的 8 项（顺序即界面顺序） */
  static promptTasks(): AiPromptTaskRow[] {
    return [
      new AiPromptTaskRow(AiTaskType.CHAT, '对话', 'AI 对话的系统提示词'),
      new AiPromptTaskRow(AiTaskType.TRANSLATE_CHAPTER, '翻译', '章节翻译的系统提示词'),
      new AiPromptTaskRow(AiTaskType.SUMMARIZE_CHAPTER, '章节梗概', '章节摘要的系统提示词'),
      new AiPromptTaskRow(AiTaskType.CLEAN_SELECTION, '文本净化', '清除文本中意外噪声的系统提示词'),
      new AiPromptTaskRow(AiTaskType.TEXT_FACTORY, '文本工厂', '小说文本处理的系统提示词'),
      new AiPromptTaskRow(AiTaskType.ANALYZE_SPEECH, '朗读分片分析', '识别发言人、旁白、情感和稳定的朗读片段'),
      new AiPromptTaskRow(AiTaskType.IDENTIFY_CHARACTERS, '人物识别', '从章节正文中识别登场人物与其别名'),
      new AiPromptTaskRow(AiTaskType.BOOKSHELF_AUTO_GROUP, '书架自动分组', '按书名与简介给出分组建议的系统提示词')
    ];
  }

  /** 读每个任务当前生效的提示词（上游 getTaskPreset(t).promptTemplate ?: defaultPrompt） */
  static async loadPromptTasks(): Promise<AiPromptTaskRow[]> {
    const rows: AiPromptTaskRow[] = AiConfigData.promptTasks();
    const repo: AiProfileRepository = AiConfigData.repository();
    const presets: AiTaskPreset[] = await repo.observePresets();
    for (const row of rows) {
      for (const preset of presets) {
        if (preset.taskType === row.taskType) {
          row.currentPrompt = preset.promptTemplate;
        }
      }
    }
    return rows;
  }
}

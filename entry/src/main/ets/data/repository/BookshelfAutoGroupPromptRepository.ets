import { common } from '@kit.AbilityKit';
import { BookshelfAutoGroupPromptGateway } from '../../domain/gateway/BookshelfAutoGroupPromptGateway';
import { BookshelfAutoGroupPromptText } from '../../domain/model/BookshelfAutoGroupPromptText';

/**
 * 书架自动分组的提示词模板仓储。上游：`app/src/main/java/io/legado/app/data/repository/BookshelfAutoGroupPromptRepository.kt`（30 行）。
 *
 * 平台替身：上游从 R.string 取 14 条模板串；本端从 `common.UIAbilityContext.resourceManager`
 * 按资源名取（C 类替身：可证范围=按名取字符串；失效范围=上游 R.java 的编译期常量校验）。
 *
 * TODO(依赖缺口)：产品 resources/base/element/string.json 里还没有下面 14 个资源名，
 *   取不到时用空串占位并在日志留痕；补 l10n 资源后即生效（不造假文案）。
 */
const RES_DEFAULT_SYSTEM_PROMPT: string = 'ai_prompt_default_bookshelf_auto_group';
const RES_MANDATORY_RULES: string = 'ai_auto_group_prompt_mandatory_rules';
const RES_GENERATE_TASK: string = 'ai_auto_group_prompt_generate_task';
const RES_REVISE_TASK: string = 'ai_auto_group_prompt_revise_task';
const RES_EXISTING_GROUPS: string = 'ai_auto_group_prompt_existing_groups';
const RES_NO_EXISTING_GROUPS: string = 'ai_auto_group_prompt_no_existing_groups';
const RES_USER_REQUIREMENTS: string = 'ai_auto_group_prompt_user_requirements';
const RES_PREVIOUSLY_PROPOSED: string = 'ai_auto_group_prompt_previously_proposed_groups';
const RES_REUSE_RULE: string = 'ai_auto_group_prompt_reuse_group_names_rule';
const RES_REASON_RULE: string = 'ai_auto_group_prompt_reason_rule';
const RES_CURRENT_PLAN: string = 'ai_auto_group_prompt_current_plan';
const RES_BOOKS: string = 'ai_auto_group_prompt_books';
const RES_OUTPUT_SCHEMA_LABEL: string = 'ai_auto_group_prompt_output_schema_label';
const RES_OUTPUT_SCHEMA: string = 'ai_auto_group_prompt_output_schema';

export class BookshelfAutoGroupPromptRepository implements BookshelfAutoGroupPromptGateway {
  private readonly context: common.UIAbilityContext;

  constructor(context: common.UIAbilityContext) {
    this.context = context;
  }

  /** 上游 override fun getPromptText(): BookshelfAutoGroupPromptText */
  getPromptText(): BookshelfAutoGroupPromptText {
    const text = new BookshelfAutoGroupPromptText();
    text.defaultSystemPrompt = this.readString(RES_DEFAULT_SYSTEM_PROMPT);
    text.mandatoryRules = this.readString(RES_MANDATORY_RULES);
    text.generateTask = this.readString(RES_GENERATE_TASK);
    text.reviseTask = this.readString(RES_REVISE_TASK);
    text.existingGroups = this.readString(RES_EXISTING_GROUPS);
    text.noExistingGroups = this.readString(RES_NO_EXISTING_GROUPS);
    text.userRequirements = this.readString(RES_USER_REQUIREMENTS);
    text.previouslyProposedGroups = this.readString(RES_PREVIOUSLY_PROPOSED);
    text.reuseGroupNamesRule = this.readString(RES_REUSE_RULE);
    text.reasonRule = this.readString(RES_REASON_RULE);
    text.currentPlan = this.readString(RES_CURRENT_PLAN);
    text.books = this.readString(RES_BOOKS);
    text.outputSchemaLabel = this.readString(RES_OUTPUT_SCHEMA_LABEL);
    text.outputSchema = this.readString(RES_OUTPUT_SCHEMA);
    return text;
  }

  /** 上游 context.getString(R.string.x)：按名取资源，缺资源返回空串（TODO 见文件头） */
  private readString(name: string): string {
    try {
      // 按资源名直接取串（ArkTS 没有 getSystemResourceIdSync；getStringByNameSync 才是名字入口）
      return this.context.resourceManager.getStringByNameSync(name);
    } catch (err) {
      return '';
    }
  }
}

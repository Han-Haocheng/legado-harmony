/**
 * 逐项取自上游 `domain/model/BookshelfAutoGroupPromptText.kt`（14 字段）。
 * 本类型是先落的数据类：`BookshelfAutoGroupPromptRepository` 需要它做返回值。
 */
export class BookshelfAutoGroupPromptText {
  defaultSystemPrompt: string = '';
  mandatoryRules: string = '';
  generateTask: string = '';
  reviseTask: string = '';
  existingGroups: string = '';
  noExistingGroups: string = '';
  userRequirements: string = '';
  previouslyProposedGroups: string = '';
  reuseGroupNamesRule: string = '';
  reasonRule: string = '';
  currentPlan: string = '';
  books: string = '';
  outputSchemaLabel: string = '';
  outputSchema: string = '';
}

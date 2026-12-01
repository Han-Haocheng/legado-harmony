import { BookGroupUpdate, NewBookGroup, TagGroupRuleUpdate } from '../model/BookGroupMutation';

/** 逐项取自上游 `domain/gateway/BookGroupMutationGateway.kt`（19 行）。 */
export interface BookGroupMutationGateway {
  addGroup(group: NewBookGroup): Promise<void>;

  saveGroup(bookGroup: BookGroupUpdate, ruleToSave: TagGroupRuleUpdate | null, ruleIdToDelete: number | null): Promise<void>;

  saveTagGroupRule(rule: TagGroupRuleUpdate): Promise<void>;

  deleteTagGroupRule(ruleId: number): Promise<void>;

  deleteGroup(groupId: number): Promise<void>;
}

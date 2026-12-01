/**
 * 分组变更领域模型。逐项取自上游 `domain/model/BookGroupMutation.kt`（108 行中的 3 个 data class：
 * NewBookGroup / BookGroupUpdate / TagGroupRuleUpdate；同文件其它类型归其调用方）。
 */
export class NewBookGroup {
  groupName: string = '';
  bookSort: number = -1;
  enableRefresh: boolean = true;
  isPrivate: boolean = false;
  cover: string | null = null;
  pattern: string | null = null;
}

export class BookGroupUpdate {
  groupId: number = 0;
  groupName: string = '';
  cover: string | null = null;
  order: number = 0;
  enableRefresh: boolean = true;
  show: boolean = true;
  bookSort: number = -1;
  isPrivate: boolean = false;
}

export class TagGroupRuleUpdate {
  id: number = 0;
  pattern: string = '';
  groupName: string = '';
  order: number = 0;
}

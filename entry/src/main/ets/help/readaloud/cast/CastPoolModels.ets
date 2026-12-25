/**
 * CastPoolModels —— 上游 help/readaloud/cast/CastPoolModels.kt（67 行）逐项复刻。
 *
 * 角色声音池与背景音乐池共用的行模型：两套池在数据上是两张表
 * （VoicePoolStore / BgmPoolStore），但页面的树形列表、计数、拖动语义要求一致，
 * 行模型只有一份；两个 Store 各自把自家实体映射到这里，界面与 CastPoolTree 只认这套。
 *
 * 形态差异：Kotlin data class + 计算属性 -> ArkTS class + getter（usable）；
 * 默认值与上游一致（subtitle = ""）。
 */

/** 池行（含计数）。[groupId] 是权威归属（空串 = 未分组），[groupName] 只是显示路径。 */
export class CastPoolRow {
  id: string = '';
  name: string = '';
  groupId: string = '';
  groupName: string = '';
  order: number = 0;
  enabled: boolean = false;
  groupEnabled: boolean = false;
  isDefault: boolean = false;
  total: number = 0;
  enabledCount: number = 0;
  /** 卡片第二行的说明（正则角色用它显示「命中什么 → 变成什么」）；空 = 不占行。 */
  subtitle: string = '';

  /** 能不能作为新建分配的候选池。 */
  get usable(): boolean {
    return this.enabled && this.groupEnabled;
  }
}

/** 分组行：可嵌套树拉平后的样子。[path] = 父/子 显示路径，[depth] = 缩进层数。 */
export class CastGroupRow {
  id: string = '';
  name: string = '';
  parentId: string = '';
  path: string = '';
  depth: number = 0;
  order: number = 0;
  enabled: boolean = false;
  /** 自己加上所有祖先都启用；父组关掉，子组和池整体都不可用。 */
  usable: boolean = false;
}

/** 成员行：池内一条素材（角色池 = 音色，背景音乐池 = 配乐）+ 启用标志（复选框）。 */
export class CastMemberRow {
  id: string = '';
  displayName: string = '';
  /** 音色来自哪个引擎（角色池用；背景音乐池没有引擎，留空）。 */
  engineName: string = '';
  enabled: boolean = false;
}

/** 池行 + 展开后的成员列表（成员页数据）。 */
export class CastPoolDetail {
  pool: CastPoolRow = new CastPoolRow();
  members: CastMemberRow[] = [];
}

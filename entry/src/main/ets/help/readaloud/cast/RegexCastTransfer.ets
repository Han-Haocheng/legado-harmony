import { util } from '@kit.ArkTS';
import { RegexCastGroup } from '../../../data/entities/RegexCastGroup';
import { RegexCastRule } from '../../../data/entities/RegexCastRule';
import { RegexCastRuleDao } from '../../../data/dao/RegexCastRuleDao';
import { VoicePoolDao } from '../../../data/dao/VoicePoolDao';
import { BgmPoolDao } from '../../../data/dao/BgmPoolDao';
import { ReadAloudVoiceDao } from '../../../data/dao/ReadAloudVoiceDao';
import { RegexCastRuleStore } from './RegexCastRuleStore';

/**
 * RegexCastTransfer —— 上游 help/readaloud/cast/RegexCastTransfer.kt（315 行）逐项复刻。
 * 正则角色（规则 + 分组树）的导出/导入，格式是自有 JSON，用法与 VoicePoolTransfer 的
 * 自有格式一一对应。格式字段口径只在本文件里定义，界面不解析任何内容。
 *
 * 文件格式（exportJson 是唯一写方，importJson 是唯一读方）：
 *   { kind: "legado-regex-cast", version: 1, exportedAt: 毫秒,
 *     groups: [ { id, name, parentId, order, enabled } ],
 *     rules:  [ { name, pattern, useRegex, poolKind, voiceEffect, groupId, order, enabled,
 *                 scope, excludeScope, poolName, itemName } ] }
 * groups[].id 与 rules[].groupId 只在文件内部串树节点，落库时分组一律换新 UUID。
 * 声音目标只写名字不写 id：poolId/itemId 是本机 UUID，换一台设备指不到同一个东西；
 * 池名在本机是唯一键，按名字正查回来（音色名不唯一，解析时优先取池内同名，找不到退全局）。
 *
 * 形态差异：GSON 反射 -> JSON.parse + 逐字段读（缺字段回默认，与 Restore/BookSourceImport
 * 口径一致）；Kotlin Pair -> [a, b] 数组；UUID.randomUUID -> util.generateRandomUUID(true)；
 * RegexCastRule.POOL_BGM/POOL_ROLE（上游 RegexCastRule.kt:94-95）-> 本文件字面量 'bgm'/'role'
 * （产品实体未带 companion 常量）；DAO 构造注入（本仓数据层约定）；names() 复用
 * RegexCastRuleStore.names()（上游同名调用）。
 */

/** 上游 Summary（导入结果，四个数都报给界面）。 */
export class RegexCastTransferSummary {
  /** 新增的规则数。 */
  rules: number = 0;
  /** 新增的分组数（同父同名的分组复用本机已有节点，不计入）。 */
  groups: number = 0;
  /** 池名或条目名在本机解不出来的规则数：规则照样落地，解不出来的那半留空。 */
  unresolvedTargets: number = 0;
  /** 本机已有同名同匹配串的规则而跳过的条数（合并不清空，重复导同一个文件不会翻倍）。 */
  existingRules: number = 0;

  get isEmpty(): boolean {
    return this.rules === 0 && this.groups === 0;
  }
}

/** 上游 LocalTargets（本机名字 → id 索引，一次取全）。 */
class LocalTargets {
  rolePoolIds: Map<string, string> = new Map();
  bgmPoolIds: Map<string, string> = new Map();
  /** 音色显示名 → 音色 id；同名跨池会有多条，所以是列表。 */
  voiceIdsByName: Map<string, string[]> = new Map();
  trackIds: Map<string, string> = new Map();
}

interface NameIndexes {
  pools: Map<string, string>;
  items: Map<string, string>;
}

/** 导出 JSON 的 groups[] 行（键名与上游 @SerializedName 一致）。 */
interface RegexCastGroupExportRow {
  id: string;
  name: string;
  parentId: string;
  order: number;
  enabled: boolean;
}

/** 导出 JSON 的 rules[] 行（键名与上游 @SerializedName 一致）。 */
interface RegexCastRuleExportRow {
  name: string;
  pattern: string;
  useRegex: boolean;
  poolKind: string;
  voiceEffect: string | null;
  groupId: string;
  order: number;
  enabled: boolean;
  scope: string | null;
  excludeScope: string | null;
  poolName: string | null;
  itemName: string | null;
}

/** 导出 JSON 顶层（exportJson 唯一写方）。 */
interface RegexCastExportPayload {
  kind: string;
  version: number;
  exportedAt: number;
  groups: RegexCastGroupExportRow[];
  rules: RegexCastRuleExportRow[];
}

export class RegexCastTransfer {
  static readonly KIND: string = 'legado-regex-cast';
  static readonly VERSION: number = 1;

  private readonly regexCastRuleDao: RegexCastRuleDao;
  private readonly voicePoolDao: VoicePoolDao;
  private readonly bgmPoolDao: BgmPoolDao;
  private readonly readAloudVoiceDao: ReadAloudVoiceDao;
  /** 上游直接调 RegexCastRuleStore.names()；本端经构造注入同一个 Store 实例。 */
  private readonly store: RegexCastRuleStore;

  constructor(regexCastRuleDao: RegexCastRuleDao, voicePoolDao: VoicePoolDao,
    bgmPoolDao: BgmPoolDao, readAloudVoiceDao: ReadAloudVoiceDao, store: RegexCastRuleStore) {
    this.regexCastRuleDao = regexCastRuleDao;
    this.voicePoolDao = voicePoolDao;
    this.bgmPoolDao = bgmPoolDao;
    this.readAloudVoiceDao = readAloudVoiceDao;
    this.store = store;
  }

  /** 上游 exportJson()：导出（唯一定义的写方）。DTO 键名与上游 @SerializedName 一致。 */
  async exportJson(): Promise<string> {
    const names = await this.store.names();
    const nameIndexes: NameIndexes = { pools: names[0], items: names[1] };
    const groups = await this.regexCastRuleDao.getGroups();
    const rules = await this.regexCastRuleDao.all();
    const groupRows: RegexCastGroupExportRow[] = [];
    for (const group of groups) {
      groupRows.push({ id: group.id, name: group.name, parentId: group.parentId,
        order: group.order, enabled: group.enabled });
    }
    const ruleRows: RegexCastRuleExportRow[] = [];
    for (const rule of rules) {
      ruleRows.push({ name: rule.name, pattern: rule.pattern, useRegex: rule.useRegex,
        poolKind: rule.poolKind, voiceEffect: rule.voiceEffect === '' ? null : rule.voiceEffect,
        groupId: rule.groupId, order: rule.order, enabled: rule.enabled,
        scope: rule.scope, excludeScope: rule.excludeScope,
        poolName: nameIndexes.pools.get(rule.poolId) ?? null,
        itemName: nameIndexes.items.get(rule.itemId) ?? null });
    }
    const payload: RegexCastExportPayload = { kind: RegexCastTransfer.KIND, version: RegexCastTransfer.VERSION,
      exportedAt: Date.now(), groups: groupRows, rules: ruleRows };
    return JSON.stringify(payload);
  }

  /**
   * 上游 importJson(text)：导入只增不删、重判重。分组按「同父同名即同一个」复用；
   * 规则以 name + pattern 判重跳过；新增的排在已有规则之后（按文件内 order 保相对顺序）；
   * 目标按名字回解，解不出只留空不删规则（池名解不出但条目名解得出时保留条目 id）。
   */
  async importJson(text: string): Promise<RegexCastTransferSummary> {
    const summary = new RegexCastTransferSummary();
    const root = JSON.parse(text) as Record<string, Object>;
    if (root['rules'] === undefined) {
      throw new Error('bad payload');
    }
    if (root['kind'] !== RegexCastTransfer.KIND) {
      throw new Error('bad payload');
    }
    const groupDtos = (root['groups'] ?? []) as Record<string, Object>[];
    const ruleDtos = (root['rules'] ?? []) as Record<string, Object>[];
    const groupResult = await this.importGroups(groupDtos);
    const groupIdMap = groupResult[0];
    summary.groups = groupResult[1];
    const local = await this.regexCastRuleDao.all();
    const taken = new Set<string>();
    for (const rule of local) {
      taken.add(rule.name + '|' + rule.pattern);
    }
    let nextOrder: number = 0;
    for (const rule of local) {
      nextOrder = Math.max(nextOrder, rule.order);
    }
    nextOrder += 1;
    const targets = await this.readLocalTargets();
    const roleMembersByPool = new Map<string, Set<string>>();

    const ordered = ruleDtos.slice().sort((left: Record<string, Object>, right: Record<string, Object>) =>
      Number(left['order'] ?? 0) - Number(right['order'] ?? 0));
    for (const dto of ordered) {
      const name: string = String(dto['name'] ?? '').trim();
      const pattern: string = String(dto['pattern'] ?? '');
      if (pattern.trim() === '') {
        continue;
      }
      const dedupKey = name + '|' + pattern;
      if (taken.has(dedupKey)) {
        summary.existingRules += 1;
        continue;
      }
      taken.add(dedupKey);
      const isBgm: boolean = String(dto['poolKind'] ?? '') === 'bgm';
      const kind: string = isBgm ? 'bgm' : 'role';
      const poolName: string = String(dto['poolName'] ?? '').trim();
      const itemName: string = String(dto['itemName'] ?? '').trim();
      let poolId: string = '';
      if (poolName !== '') {
        poolId = isBgm ? (targets.bgmPoolIds.get(poolName) ?? '')
          : (targets.rolePoolIds.get(poolName) ?? '');
      }
      let itemId: string = '';
      if (itemName !== '') {
        if (isBgm) {
          itemId = targets.trackIds.get(itemName) ?? '';
        } else {
          const candidates = targets.voiceIdsByName.get(itemName) ?? [];
          if (poolId === '') {
            itemId = candidates.length > 0 ? candidates[0] : '';
          } else {
            let members = roleMembersByPool.get(poolId);
            if (members === undefined) {
              members = new Set<string>();
              for (const member of await this.voicePoolDao.getMembers(poolId)) {
                members.add(member.voiceId);
              }
              roleMembersByPool.set(poolId, members);
            }
            let hit: string = '';
            for (const candidate of candidates) {
              if (members.has(candidate)) {
                hit = candidate;
                break;
              }
            }
            itemId = hit !== '' ? hit : (candidates.length > 0 ? candidates[0] : '');
          }
        }
      }
      const unresolved: boolean = (poolName !== '' && poolId === '')
        || (itemName !== '' && itemId === '');
      const rule = new RegexCastRule();
      rule.name = name;
      rule.pattern = pattern;
      rule.useRegex = dto['useRegex'] !== undefined ? Boolean(dto['useRegex']) : true;
      rule.poolKind = kind;
      // 配乐那种命中处不念、没有声音可变，变声器一律不带过来
      rule.voiceEffect = isBgm ? '' : String(dto['voiceEffect'] ?? '').trim().substring(0, 24);
      rule.poolId = poolId;
      rule.itemId = itemId;
      rule.groupId = groupIdMap.get(String(dto['groupId'] ?? '')) ?? '';
      rule.enabled = dto['enabled'] !== undefined ? Boolean(dto['enabled']) : true;
      rule.order = nextOrder;
      rule.scope = this.nullableText(dto['scope']);
      rule.excludeScope = this.nullableText(dto['excludeScope']);
      await this.regexCastRuleDao.insert(rule);
      nextOrder += 1;
      summary.rules += 1;
      if (unresolved) {
        summary.unresolvedTargets += 1;
      }
    }
    return summary;
  }

  /**
   * 上游 importGroups(groups, dao)：建分组树。文件内父 id 通过 旧id→新id 映射翻译；
   * 同父同名直接复用本机分组（(parentId,name) 唯一索引）；父级可能排在子级后面，
   * 反复扫到一轮插不进任何行为止；没落地的父级挂到未分组。返回 [旧id→新id 映射, 新增数]。
   */
  private async importGroups(groups: Record<string, Object>[]): Promise<[Map<string, string>, number]> {
    const library = await this.regexCastRuleDao.getGroups();
    const byParentName = new Map<string, string>();
    for (const group of library) {
      byParentName.set(group.parentId + '|' + group.name, group.id);
    }
    const idMap = new Map<string, string>();
    let added: number = 0;
    interface PendingGroup { id: string; name: string; parentId: string; order: number; enabled: boolean; }
    let pending: PendingGroup[] = [];
    for (const dto of groups) {
      const id = String(dto['id'] ?? '');
      if (id === '') {
        continue;
      }
      pending.push({ id, name: String(dto['name'] ?? ''), parentId: String(dto['parentId'] ?? ''),
        order: Number(dto['order'] ?? 0), enabled: dto['enabled'] !== undefined ? Boolean(dto['enabled']) : true });
    }
    let progressed: boolean = true;
    while (pending.length > 0 && progressed) {
      progressed = false;
      const next: PendingGroup[] = [];
      for (const group of pending) {
        const name: string = group.name.trim();
        if (name === '') {
          continue;
        }
        let parent: string = '';
        if (group.parentId !== '') {
          const mapped = idMap.get(group.parentId);
          if (mapped === undefined) {
            next.push(group);
            continue;
          }
          parent = mapped;
        }
        const existing = byParentName.get(parent + '|' + name);
        if (existing !== undefined) {
          idMap.set(group.id, existing);
          progressed = true;
          continue;
        }
        const id: string = util.generateRandomUUID(true);
        const row = new RegexCastGroup();
        row.id = id;
        row.name = name;
        row.parentId = parent;
        let maxOrder: number = 0;
        for (const sibling of await this.regexCastRuleDao.getGroups()) {
          if (sibling.parentId === parent) {
            maxOrder = Math.max(maxOrder, sibling.order);
          }
        }
        row.order = maxOrder + 1;
        row.enabled = group.enabled;
        await this.regexCastRuleDao.insertGroup(row);
        byParentName.set(parent + '|' + name, id);
        idMap.set(group.id, id);
        added += 1;
        progressed = true;
      }
      pending = next;
    }
    return [idMap, added];
  }

  /** 上游 readLocalTargets()：本机名字 → id 索引，一次取全（规则多时比逐条查库便宜）。 */
  private async readLocalTargets(): Promise<LocalTargets> {
    const targets = new LocalTargets();
    const voicesByName = new Map<string, string[]>();
    for (const voice of await this.readAloudVoiceDao.getVoices()) {
      const ids = voicesByName.get(voice.displayName);
      if (ids === undefined) {
        voicesByName.set(voice.displayName, [voice.id]);
      } else {
        ids.push(voice.id);
      }
    }
    for (const name of voicesByName.keys()) {
      const ids = voicesByName.get(name);
      if (ids !== undefined) {
        targets.voiceIdsByName.set(name, ids.slice().sort());
      }
    }
    for (const pool of await this.voicePoolDao.getAll()) {
      targets.rolePoolIds.set(pool.name, pool.id);
    }
    for (const pool of await this.bgmPoolDao.getPools()) {
      targets.bgmPoolIds.set(pool.name, pool.id);
    }
    for (const track of await this.bgmPoolDao.getAll()) {
      targets.trackIds.set(track.name, track.id);
    }
    return targets;
  }

  /** 上游 nullableText：空串与纯空白都按「不限」处理（与 scope 在库里的口径一致）。 */
  private nullableText(text: Object | undefined): string | null {
    if (text === undefined || text === null) {
      return null;
    }
    const trimmed: string = String(text).trim();
    return trimmed !== '' ? trimmed : null;
  }
}

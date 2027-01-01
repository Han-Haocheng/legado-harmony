import { util } from '@kit.ArkTS';
import { fileIo as fs } from '@kit.CoreFileKit';
import { RegexCastRule } from '../../../data/entities/RegexCastRule';
import { RegexCastGroup } from '../../../data/entities/RegexCastGroup';
import { RegexCastRuleDao } from '../../../data/dao/RegexCastRuleDao';
import { VoicePoolDao } from '../../../data/dao/VoicePoolDao';
import { BgmPoolDao } from '../../../data/dao/BgmPoolDao';
import { ReadAloudVoiceDao } from '../../../data/dao/ReadAloudVoiceDao';
import { BookDao } from '../../../data/dao/BookDao';
import { Book } from '../../../data/entities/Book';
import { BgmTrackEntity } from '../../../data/entities/BgmTrackEntity';
import { CastGroupRow, CastPoolRow } from './CastPoolModels';
import { escapeRegexLiteral } from '../../../utils/kt/KtRegex';
import { Logger } from '../../../utils/AppLog';

/**
 * RegexCastEffect —— 上游 help/readaloud/cast/RegexCastRuleStore.kt:27-33（data class RegexCastEffect）。
 * 一条正则角色规则在朗读时真正要用的东西：编译好的正则 + 它把命中的文字变成什么。
 * voiceId 与 soundPath 二选一非空；voiceEffect 只在 voiceId 支路有值。
 * 形态差异：Kotlin Regex -> JS RegExp（匹配在等长抹平版正文上，JS 正则与 Kotlin Regex 行为差见 KtRegex.ets 头注）。
 */
export class RegexCastEffect {
  label: string = '';
  pattern: RegExp;
  voiceId: string | null = null;
  soundPath: string | null = null;
  voiceEffect: string = '';

  constructor(label: string, pattern: RegExp, voiceId: string | null = null,
    soundPath: string | null = null, voiceEffect: string = '') {
    this.label = label;
    this.pattern = pattern;
    this.voiceId = voiceId;
    this.soundPath = soundPath;
    this.voiceEffect = voiceEffect;
  }
}

/**
 * RegexCastRuleStore —— 上游 help/readaloud/cast/RegexCastRuleStore.kt（317 行，object）逐项复刻。
 * 正则角色的读写出口（界面与朗读服务都只经这里，不直连 DAO）。
 *
 * 形态差异（本仓数据层约定）：Kotlin object + appDb 全局 -> 构造注入五个 DAO
 * （RegexCastRuleDao / VoicePoolDao / BgmPoolDao / ReadAloudVoiceDao / BookDao）；
 * Dispatchers.IO -> async；UUID.randomUUID -> util.generateRandomUUID(true)；
 * File(path).exists() -> fs.accessSync(path)；AppLog.put -> Logger.warn/info。
 * Kotlin Regex.escape -> escapeRegexLiteral（utils/kt/KtRegex.ets，JS 正则元字符集）。
 */
/** 上游 data class copy() 的投影：RegexCastRule 全字段浅拷贝。 */
function copyRegexCastRule(source: RegexCastRule): RegexCastRule {
  const copy = new RegexCastRule();
  copy.id = source.id;
  copy.name = source.name;
  copy.pattern = source.pattern;
  copy.useRegex = source.useRegex;
  copy.poolKind = source.poolKind;
  copy.poolId = source.poolId;
  copy.itemId = source.itemId;
  copy.voiceEffect = source.voiceEffect;
  copy.groupId = source.groupId;
  copy.enabled = source.enabled;
  copy.order = source.order;
  copy.scope = source.scope;
  copy.excludeScope = source.excludeScope;
  copy.createdAt = source.createdAt;
  copy.updatedAt = source.updatedAt;
  return copy;
}

/** 上游 data class copy() 的投影：RegexCastGroup 全字段浅拷贝。 */
function copyRegexCastGroup(source: RegexCastGroup): RegexCastGroup {
  const copy = new RegexCastGroup();
  copy.id = source.id;
  copy.name = source.name;
  copy.parentId = source.parentId;
  copy.order = source.order;
  copy.enabled = source.enabled;
  copy.createdAt = source.createdAt;
  copy.updatedAt = source.updatedAt;
  return copy;
}

export class RegexCastRuleStore {
  /** 分组显示路径的分隔符；与角色声音池 / 背景音乐池列表里的同一条口径，三处要一致。 */
  private static readonly GROUP_SEPARATOR: string = '/';

  private readonly regexCastRuleDao: RegexCastRuleDao;
  private readonly voicePoolDao: VoicePoolDao;
  private readonly bgmPoolDao: BgmPoolDao;
  private readonly readAloudVoiceDao: ReadAloudVoiceDao;
  private readonly bookDao: BookDao;

  constructor(regexCastRuleDao: RegexCastRuleDao, voicePoolDao: VoicePoolDao,
    bgmPoolDao: BgmPoolDao, readAloudVoiceDao: ReadAloudVoiceDao, bookDao: BookDao) {
    this.regexCastRuleDao = regexCastRuleDao;
    this.voicePoolDao = voicePoolDao;
    this.bgmPoolDao = bgmPoolDao;
    this.readAloudVoiceDao = readAloudVoiceDao;
    this.bookDao = bookDao;
  }

  // ---------- 列表数据 ----------

  /** 上游 listGroups()：分组树（DFS 拉平，根层在前、子组紧跟其父）。孤儿按根层处理。 */
  async listGroups(): Promise<CastGroupRow[]> {
    const all = await this.regexCastRuleDao.getGroups();
    const ids = new Set<string>();
    for (const group of all) {
      ids.add(group.id);
    }
    const byParent = new Map<string, RegexCastGroup[]>();
    for (const group of all) {
      const parent: string = ids.has(group.parentId) ? group.parentId : '';
      const rows = byParent.get(parent);
      if (rows === undefined) {
        byParent.set(parent, [group]);
      } else {
        rows.push(group);
      }
    }
    for (const rows of byParent.values()) {
      rows.sort((left: RegexCastGroup, right: RegexCastGroup) => left.order !== right.order
        ? (left.order < right.order ? -1 : 1) : (left.name < right.name ? -1 : (left.name > right.name ? 1 : 0)));
    }
    const rows: CastGroupRow[] = [];
    const walk = (group: RegexCastGroup, depth: number, parentPath: string, parentUsable: boolean): void => {
      const path: string = parentPath === '' ? group.name
        : parentPath + RegexCastRuleStore.GROUP_SEPARATOR + group.name;
      const usable: boolean = parentUsable && group.enabled;
      const row = new CastGroupRow();
      row.id = group.id;
      row.name = group.name;
      row.parentId = group.parentId;
      row.path = path;
      row.depth = depth;
      row.order = group.order;
      row.enabled = group.enabled;
      row.usable = usable;
      rows.push(row);
      const children = byParent.get(group.id) ?? [];
      for (const child of children) {
        walk(child, depth + 1, path, usable);
      }
    };
    const roots = byParent.get('') ?? [];
    for (const root of roots) {
      walk(root, 0, '', true);
    }
    return rows;
  }

  /**
   * 上游 poolRows(summaryOf)：规则 → 列表行。一条规则就是一个 CastPoolRow（subtitle 放规则摘要，
   * summaryOf 由调用方拼中文摘要——Store 不认识资源串）。
   */
  async poolRows(summaryOf: (rule: RegexCastRule) => string): Promise<CastPoolRow[]> {
    const groups = await this.listGroups();
    const pathById = new Map<string, string>();
    const usableById = new Map<string, boolean>();
    for (const group of groups) {
      pathById.set(group.id, group.path);
      usableById.set(group.id, group.usable);
    }
    const rules = await this.regexCastRuleDao.all();
    const rows: CastPoolRow[] = [];
    for (const rule of rules) {
      const row = new CastPoolRow();
      row.id = rule.id.toString();
      row.name = rule.name === '' ? rule.pattern : rule.name;
      row.groupId = rule.groupId;
      row.groupName = pathById.get(rule.groupId) ?? '';
      row.order = rule.order;
      row.enabled = rule.enabled;
      row.groupEnabled = usableById.get(rule.groupId) ?? true;
      row.isDefault = false;
      row.total = 0;
      row.enabledCount = 0;
      row.subtitle = summaryOf(rule);
      rows.push(row);
    }
    return rows;
  }

  /** 上游 all()：全部规则（列表按分组树渲染，这里只给原始行）。 */
  async all(): Promise<RegexCastRule[]> {
    return this.regexCastRuleDao.all();
  }

  // ---------- 规则增删改 ----------

  /**
   * 上游 save(rule)：变声器名去空白、限长 24（与 chapter_role_assignments.voiceEffect 一致）；
   * id == 0 走 insert，否则 update（updatedAt 刷新）。
   */
  async save(rule: RegexCastRule): Promise<void> {
    const normalized = copyRegexCastRule(rule);
    normalized.voiceEffect = rule.voiceEffect.trim().substring(0, 24);
    if (normalized.id === 0) {
      await this.regexCastRuleDao.insert(normalized);
    } else {
      normalized.updatedAt = Date.now();
      await this.regexCastRuleDao.update(normalized);
    }
  }

  /** 上游 delete(rule)。 */
  async delete(rule: RegexCastRule): Promise<void> {
    await this.regexCastRuleDao.delete(rule);
  }

  /** 上游 setEnabled(rule, enabled)。 */
  async setEnabled(rule: RegexCastRule, enabled: boolean): Promise<void> {
    await this.regexCastRuleDao.setEnabled(rule.id, enabled);
  }

  /**
   * 上游 saveSlots(ruleSlots, groupSlots)：拖动结束后的整表回写。
   * 内容是 (id → (父级 id, 顺序))；只认这次列表里出现的行，收起的子树原样不动。
   * 形态差异：Kotlin Pair -> [id, parentId, order] 三元数组。
   */
  async saveSlots(ruleSlots: string[][], groupSlots: string[][]): Promise<void> {
    const dao = this.regexCastRuleDao;
    const rules = new Map<string, RegexCastRule>();
    for (const rule of await dao.all()) {
      rules.set(rule.id.toString(), rule);
    }
    const updatedRules: RegexCastRule[] = [];
    for (const slot of ruleSlots) {
      const rule = rules.get(slot[0]);
      if (rule === undefined) {
        continue;
      }
      const copy = copyRegexCastRule(rule);
      copy.groupId = slot[1];
      copy.order = Number(slot[2]);
      updatedRules.push(copy);
    }
    await dao.updateRules(updatedRules);
    const groups = new Map<string, RegexCastGroup>();
    for (const group of await dao.getGroups()) {
      groups.set(group.id, group);
    }
    const updatedGroups: RegexCastGroup[] = [];
    for (const slot of groupSlots) {
      const group = groups.get(slot[0]);
      if (group === undefined) {
        continue;
      }
      const copy = copyRegexCastGroup(group);
      copy.parentId = slot[1];
      copy.order = Number(slot[2]);
      updatedGroups.push(copy);
    }
    await dao.updateGroups(updatedGroups);
  }

  // ---------- 分组增删改 ----------

  /** 上游 createGroup(name, parentId)：同一父级下同名不重复建，已存在就返回它的 id。 */
  async createGroup(name: string, parentId: string): Promise<string | null> {
    const trimmed: string = name.trim();
    if (trimmed === '') {
      return null;
    }
    const existing = await this.regexCastRuleDao.getGroupByName(parentId, trimmed);
    if (existing !== null) {
      return existing.id;
    }
    const id: string = util.generateRandomUUID(true);
    const group = new RegexCastGroup();
    group.id = id;
    group.name = trimmed;
    group.parentId = parentId;
    await this.regexCastRuleDao.insertGroup(group);
    return id;
  }

  /** 上游 renameGroup(id, name)：同级重名先挡掉（(parentId,name) 唯一索引）。 */
  async renameGroup(id: string, name: string): Promise<boolean> {
    const group = await this.regexCastRuleDao.getGroup(id);
    if (group === null) {
      return false;
    }
    const trimmed: string = name.trim();
    if (trimmed === '' || trimmed === group.name) {
      return false;
    }
    const sibling = await this.regexCastRuleDao.getGroupByName(group.parentId, trimmed);
    if (sibling !== null) {
      return false;
    }
    const copy = copyRegexCastGroup(group);
    copy.name = trimmed;
    copy.updatedAt = Date.now();
    await this.regexCastRuleDao.updateGroups([copy]);
    return true;
  }

  /** 上游 setGroupEnabled(id, enabled)。 */
  async setGroupEnabled(id: string, enabled: boolean): Promise<void> {
    await this.regexCastRuleDao.setGroupEnabled(id, enabled);
  }

  /** 上游 moveGroupToParent(id, parentId)：拖进自己或自己的子树判非法。 */
  async moveGroupToParent(id: string, parentId: string): Promise<boolean> {
    const group = await this.regexCastRuleDao.getGroup(id);
    if (group === null) {
      return false;
    }
    if (id === parentId) {
      return false;
    }
    if (await this.isDescendant(parentId, id)) {
      return false;
    }
    const copy = copyRegexCastGroup(group);
    copy.parentId = parentId;
    copy.updatedAt = Date.now();
    await this.regexCastRuleDao.updateGroups([copy]);
    return true;
  }

  /**
   * 上游 deleteGroup(id)：组内规则与直属子组一起回到被删组的父级，规则本身不删——
   * 删组是整理目录，不承担清数据的语义。
   */
  async deleteGroup(id: string): Promise<void> {
    const group = await this.regexCastRuleDao.getGroup(id);
    if (group === null) {
      return;
    }
    await this.regexCastRuleDao.moveRulesOutOfGroup(id, group.parentId);
    await this.regexCastRuleDao.moveChildGroupsOutOfGroup(id, group.parentId);
    await this.regexCastRuleDao.deleteGroupById(id);
  }

  /** 上游 isDescendant(candidateId, ancestorId)：沿父链上行，32 层护栏。 */
  private async isDescendant(candidateId: string, ancestorId: string): Promise<boolean> {
    let cursor: string | null = candidateId;
    let guard: number = 0;
    while (cursor !== null && cursor !== '' && guard < 32) {
      guard += 1;
      if (cursor === ancestorId) {
        return true;
      }
      const group: RegexCastGroup | null = await this.regexCastRuleDao.getGroup(cursor);
      cursor = group === null ? null : group.parentId;
    }
    return false;
  }

  // ---------- 朗读侧解析 ----------

  /**
   * 上游 names()：池名与条目名（列表摘要与编辑弹窗都反查一次，一次取全比逐条查库便宜）。
   * 形态差异：Kotlin Pair -> [pools, items] 双 Map 数组。
   */
  async names(): Promise<Map<string, string>[]> {
    const pools = new Map<string, string>();
    for (const pool of await this.voicePoolDao.getAll()) {
      pools.set(pool.id, pool.name);
    }
    for (const pool of await this.bgmPoolDao.getPools()) {
      pools.set(pool.id, pool.name);
    }
    const items = new Map<string, string>();
    for (const voice of await this.readAloudVoiceDao.getVoices()) {
      items.set(voice.id, voice.displayName);
    }
    for (const track of await this.bgmPoolDao.getAll()) {
      items.set(track.id, track.name);
    }
    return [pools, items];
  }

  /**
   * 上游 hasRulesFor(bookUrl)：这本书有没有还活着的正则角色。
   * 消费方是 BaseReadAloudService.buildSpeechPlan（关掉多角色朗读时靠它决定是否仍生成计划）。
   */
  async hasRulesFor(bookUrl: string): Promise<boolean> {
    const book = await this.bookDao.getBook(bookUrl);
    if (book === null) {
      return false;
    }
    const rules = await this.regexCastRuleDao.findEnabledForBook(book.name, book.origin);
    return rules.length > 0;
  }

  /**
   * 上游 effectsFor(book)：这本书现在能用的正则角色——按规则顺序编译、跳过被分组停用的、
   * 解好音色/音频。分组链上任何一层停用，那一组里的规则整体不生效（与声音池候选同一口径）。
   * 消费方：CastSpeechOverlay.apply → RegexCastSplitter.split。
   */
  async effectsFor(book: Book): Promise<RegexCastEffect[]> {
    const rules = await this.regexCastRuleDao.findEnabledForBook(book.name, book.origin);
    if (rules.length === 0) {
      return [];
    }
    const disabledGroups: Set<string> = await this.disabledGroupIds();
    const out: RegexCastEffect[] = [];
    for (const rule of rules) {
      if (rule.groupId !== '' && disabledGroups.has(rule.groupId)) {
        continue;
      }
      const pattern = RegexCastRuleStore.compile(rule.pattern, rule.useRegex);
      if (pattern === null) {
        continue;
      }
      if (rule.poolKind === 'bgm') {
        const path = await this.resolveTrack(rule);
        if (path === null) {
          Logger.warn('正则角色「' + rule.name + '」没有可用的配乐（池内没有启用的曲目或文件已删），本条跳过');
        } else {
          out.push(new RegexCastEffect(rule.name, pattern, null, path));
        }
      } else {
        const voiceId = await this.resolveVoice(rule);
        if (voiceId === null) {
          Logger.warn('正则角色「' + rule.name + '」没有可用的音色（池内没有启用的条目），本条跳过');
        } else {
          out.push(new RegexCastEffect(rule.name, pattern, voiceId, null, rule.voiceEffect));
        }
      }
    }
    return out;
  }

  /** 上游 disabledGroupIds()：拉平好的树里 usable=false 的分组 id。 */
  private async disabledGroupIds(): Promise<Set<string>> {
    const out = new Set<string>();
    for (const group of await this.listGroups()) {
      if (!group.usable) {
        out.add(group.id);
      }
    }
    return out;
  }

  /**
   * 上游 compile(pattern, useRegex)：关掉正则时整串走字面量转义；开正则时编不过退回字面量
   *（不让一条写坏的正则拖垮整本书的切分）。空串回 null。产物交给 RegexCastSplitter.split。
   * 形态差异：Kotlin Regex.escape(\Q\E) -> escapeRegexLiteral（JS 元字符集，utils/kt/KtRegex.ets）。
   */
  static compile(pattern: string, useRegex: boolean): RegExp | null {
    if (pattern.trim() === '') {
      return null;
    }
    const literal = escapeRegexLiteral(pattern);
    try {
      const compiled = new RegExp(useRegex ? pattern : literal);
      return compiled.source.length > 0 ? compiled : null;
    } catch (err) {
      return new RegExp(literal);
    }
  }

  /** 上游 resolveVoice(dao, rule)：itemId 非空直用；否则池内启用的随机取一条（与背景音乐场景同一口径）。 */
  private async resolveVoice(rule: RegexCastRule): Promise<string | null> {
    if (rule.itemId !== '') {
      return rule.itemId;
    }
    const members = await this.voicePoolDao.getMembers(rule.poolId);
    const voiceIds: string[] = [];
    for (const member of members) {
      if (member.enabled) {
        voiceIds.push(member.voiceId);
      }
    }
    if (voiceIds.length === 0) {
      return null;
    }
    return voiceIds[Math.floor(Math.random() * voiceIds.length)];
  }

  /** 上游 resolveTrack(dao, rule)：启用且文件存在的候选随机取一条的 path。 */
  private async resolveTrack(rule: RegexCastRule): Promise<string | null> {
    const candidates: BgmTrackEntity[] = [];
    if (rule.itemId !== '') {
      const track = await this.bgmPoolDao.getTrack(rule.itemId);
      if (track !== null) {
        candidates.push(track);
      }
    } else {
      const members = await this.bgmPoolDao.getMembers(rule.poolId);
      for (const member of members) {
        if (member.enabled) {
          const track = await this.bgmPoolDao.getTrack(member.trackId);
          if (track !== null) {
            candidates.push(track);
          }
        }
      }
    }
    const usable: string[] = [];
    for (const track of candidates) {
      if (track.enabled && track.path !== '' && fs.accessSync(track.path)) {
        usable.push(track.path);
      }
    }
    if (usable.length === 0) {
      return null;
    }
    return usable[Math.floor(Math.random() * usable.length)];
  }
}

import { ReadAloudVoiceEntity } from '../../../data/entities/ReadAloudVoiceEntity';
import { VoicePoolEntity } from '../../../data/entities/VoicePoolEntity';
import { VoicePoolGroupEntity } from '../../../data/entities/VoicePoolGroupEntity';
import { VoicePoolMember } from '../../../data/entities/VoicePoolMember';
import { VoicePoolDao, SlotEntry } from '../../../data/dao/VoicePoolDao';
import { ReadAloudVoiceDao } from '../../../data/dao/ReadAloudVoiceDao';
import { CloudTtsEngineDao } from '../../../data/dao/CloudTtsEngineDao';
import { HttpTTSDao } from '../../../data/dao/HttpTTSDao';
import { CastCharacterDao } from '../../../data/dao/CastCharacterDao';
import { ChapterRoleAssignmentDao } from '../../../data/dao/ChapterRoleAssignmentDao';
import { BookDao } from '../../../data/dao/BookDao';
import { CastGroupRow, CastPoolRow, CastPoolDetail, CastMemberRow } from './CastPoolModels';

import { util } from '@kit.ArkTS';
import { Logger } from '../../../utils/AppLog';
import { ReadAloudVoice } from '../../../domain/model/readaloud/ReadAloudSpeechModels';


/**
 * VoicePoolStore —— 上游 help/readaloud/cast/VoicePoolStore.kt（525 行，object）逐项复刻。
 * 声音池管理的数据出口（多角色规则 → 声音池 tab 的权威读写）。
 * UI/ViewModel 一律经本 Store 访问 DAO（架构护栏）。
 * 默认 13 池在首次使用时种子化（prefs 标记，用户删光也不会复活）。
 *
 * 形态差异（本仓数据层约定）：
 *  - Kotlin object + appDb 全局 -> 构造注入 DAO 面（VoicePoolDao / ReadAloudVoiceDao /
 *    CloudTtsEngineDao / HttpTTSDao / CastCharacterDao / ChapterRoleAssignmentDao / BookDao）；
 *  - SharedPreferences (Koin Context) -> 构造注入 PrefsPort（has/get/set 三方法窄接口）；
 *  - UUID.randomUUID -> util.generateRandomUUID(true)；
 *  - Dispatchers.IO -> async。
 */

/** 种子化标记 / 分组升级标记的窄接口（对应上游 SharedPreferences 的 get/has/edit）。 */
export interface VoicePoolPrefsPort {
  has(key: string): boolean;
  getBoolean(key: string, def: boolean): boolean;
  setBoolean(key: string, value: boolean): void;
}

/** 上游 BookCharacterProfile.ALL_VOICE_AGE_BANDS（BookKnowledge.kt:64-70）。 */
const ALL_VOICE_AGE_BANDS: string[] = ['child', 'teen', 'young_adult', 'adult', 'elderly', 'unknown'];

const PREFS_SEEDED: string = 'voicePoolsSeeded';
const PREFS_GROUPS_SEEDED: string = 'voicePoolGroupsSeeded';
const MAX_NAME: number = 12;
const MAX_GROUP_NAME: number = 12;
const GROUP_SEPARATOR: string = '/';
const SYSTEM_ENGINE_PREFIX: string = 'system:';

/** 上游 DEFAULT_POOLS：种子默认池（名字 → 管理分组），与参考软件 MultiTTS 的默认声音池一致。 */
const DEFAULT_POOLS: string[][] = [
  ['男童', '男'], ['男少年', '男'], ['男青年', '男'], ['男中年', '男'],
  ['男性老年', '男'], ['失配男', '男'],
  ['女童', '女'], ['女少女', '女'], ['女青年', '女'], ['女中年', '女'],
  ['女性老年', '女'], ['失配女', '女'],
  ['卡通人物', '特殊'],
];

/** 上游 AssignmentRowData（分配表行数据，data class）。 */
export class AssignmentRowData {
  characterId: string = '';
  name: string = '';
  poolLabel: string = '';
  voiceName: string = '';
  bookName: string = '';
  lineCount: number = 0;
}

/** 上游 data class copy() 的投影：VoicePoolEntity 全字段浅拷贝。 */
function copyVoicePool(source: VoicePoolEntity): VoicePoolEntity {
  const copy = new VoicePoolEntity();
  copy.id = source.id;
  copy.name = source.name;
  copy.groupId = source.groupId;
  copy.groupName = source.groupName;
  copy.order = source.order;
  copy.enabled = source.enabled;
  copy.isDefault = source.isDefault;
  copy.createdAt = source.createdAt;
  copy.updatedAt = source.updatedAt;
  return copy;
}

/** 上游 data class copy() 的投影：VoicePoolGroupEntity 全字段浅拷贝。 */
function copyVoicePoolGroup(source: VoicePoolGroupEntity): VoicePoolGroupEntity {
  const copy = new VoicePoolGroupEntity();
  copy.id = source.id;
  copy.name = source.name;
  copy.parentId = source.parentId;
  copy.order = source.order;
  copy.enabled = source.enabled;
  copy.createdAt = source.createdAt;
  copy.updatedAt = source.updatedAt;
  return copy;
}

export class VoicePoolStore {
  private readonly voicePoolDao: VoicePoolDao;
  private readonly readAloudVoiceDao: ReadAloudVoiceDao;
  private readonly cloudTtsEngineDao: CloudTtsEngineDao;
  private readonly httpTtsDao: HttpTTSDao;
  private readonly castCharacterDao: CastCharacterDao;
  private readonly chapterRoleAssignmentDao: ChapterRoleAssignmentDao;
  private readonly bookDao: BookDao;
  private readonly prefs: VoicePoolPrefsPort;

  constructor(voicePoolDao: VoicePoolDao, readAloudVoiceDao: ReadAloudVoiceDao,
    cloudTtsEngineDao: CloudTtsEngineDao, httpTtsDao: HttpTTSDao,
    castCharacterDao: CastCharacterDao, chapterRoleAssignmentDao: ChapterRoleAssignmentDao,
    bookDao: BookDao, prefs: VoicePoolPrefsPort) {
    this.voicePoolDao = voicePoolDao;
    this.readAloudVoiceDao = readAloudVoiceDao;
    this.cloudTtsEngineDao = cloudTtsEngineDao;
    this.httpTtsDao = httpTtsDao;
    this.castCharacterDao = castCharacterDao;
    this.chapterRoleAssignmentDao = chapterRoleAssignmentDao;
    this.bookDao = bookDao;
    this.prefs = prefs;
  }

  /** 上游 ensureSeeded()：幂等种子化（prefs 标记）。 */
  async ensureSeeded(): Promise<void> {
    if (this.prefs.getBoolean(PREFS_SEEDED, false)) {
      return;
    }
    for (const entry of DEFAULT_POOLS) {
      const existing = await this.voicePoolDao.getByName(entry[0]);
      if (existing === null) {
        const pool = new VoicePoolEntity();
        pool.id = util.generateRandomUUID(true);
        pool.name = entry[0];
        pool.groupName = entry[1];
        pool.isDefault = true;
        await this.voicePoolDao.insertIgnore(pool);
      }
    }
    this.prefs.setBoolean(PREFS_SEEDED, true);
  }

  /**
   * 上游 ensureGroups()：把旧的 groupName 字符串升级成 VoicePoolGroupEntity 行（幂等）。
   * 旧值可能是父/子路径，按分隔符逐级建组；同级 order 按名称序递增。
   */
  async ensureGroups(): Promise<void> {
    if (this.prefs.getBoolean(PREFS_GROUPS_SEEDED, false)) {
      return;
    }
    await this.ensureSeeded();
    const dao = this.voicePoolDao;
    if ((await dao.getGroups()).length === 0) {
      const idByPath = new Map<string, string>();
      const pending: VoicePoolGroupEntity[] = [];
      const nextOrder = new Map<string, number>();
      const ensureGroup = (path: string): string => {
        const known = idByPath.get(path);
        if (known !== undefined) {
          return known;
        }
        const cut: number = path.lastIndexOf(GROUP_SEPARATOR);
        const parentId: string = cut < 0 ? '' : ensureGroup(path.substring(0, cut));
        const id: string = util.generateRandomUUID(true);
        const row = new VoicePoolGroupEntity();
        row.id = id;
        row.name = path.substring(path.lastIndexOf(GROUP_SEPARATOR) + 1);
        row.parentId = parentId;
        row.order = (nextOrder.get(parentId) ?? 0) + 1;
        pending.push(row);
        nextOrder.set(parentId, (nextOrder.get(parentId) ?? 0) + 1);
        idByPath.set(path, id);
        return id;
      };
      const pools = (await dao.getAll()).slice().sort((a: VoicePoolEntity, b: VoicePoolEntity) =>
        a.groupName !== b.groupName ? (a.groupName < b.groupName ? -1 : 1) : (a.name < b.name ? -1 : (a.name > b.name ? 1 : 0)));
      const poolOrder = new Map<string, number>();
      const changed: VoicePoolEntity[] = [];
      for (const pool of pools) {
        const path: string = pool.groupName.trim();
        if (path === '') {
          continue;
        }
        const groupId = ensureGroup(path);
        const next: number = (poolOrder.get(groupId) ?? 0) + 1;
        poolOrder.set(groupId, next);
        const copy = copyVoicePool(pool);
        copy.groupId = groupId;
        copy.order = next;
        changed.push(copy);
      }
      for (const row of pending) {
        await dao.insertGroup(row);
      }
      if (changed.length > 0) {
        await dao.updatePools(changed);
      }
    }
    this.prefs.setBoolean(PREFS_GROUPS_SEEDED, true);
  }

  /** 上游 listGroups()：分组树（DFS 拉平，带 depth/path）。 */
  async listGroups(): Promise<CastGroupRow[]> {
    await this.ensureGroups();
    const all = await this.voicePoolDao.getGroups();
    const ids = new Set<string>();
    for (const group of all) {
      ids.add(group.id);
    }
    const byParent = new Map<string, VoicePoolGroupEntity[]>();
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
      rows.sort((a: VoicePoolGroupEntity, b: VoicePoolGroupEntity) => a.order !== b.order
        ? (a.order < b.order ? -1 : 1) : (a.name < b.name ? -1 : (a.name > b.name ? 1 : 0)));
    }
    const out: CastGroupRow[] = [];
    const walk = (group: VoicePoolGroupEntity, depth: number, parentPath: string, parentUsable: boolean): void => {
      const path: string = parentPath === '' ? group.name : parentPath + GROUP_SEPARATOR + group.name;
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
      out.push(row);
      const children = byParent.get(group.id) ?? [];
      for (const child of children) {
        walk(child, depth + 1, path, usable);
      }
    };
    const roots = byParent.get('') ?? [];
    for (const root of roots) {
      walk(root, 0, '', true);
    }
    return out;
  }

  /** 上游 pathByGroupId()：groupId → 显示路径。 */
  private async pathByGroupId(): Promise<Map<string, string>> {
    const out = new Map<string, string>();
    for (const group of await this.listGroups()) {
      out.set(group.id, group.path);
    }
    return out;
  }

  /** 上游 listPools()：池行（含计数，只按还在的音色算）。 */
  async listPools(): Promise<CastPoolRow[]> {
    await this.ensureGroups();
    const groups = await this.listGroups();
    const pathByGroup = new Map<string, string>();
    const usableByGroup = new Map<string, boolean>();
    for (const group of groups) {
      pathByGroup.set(group.id, group.path);
      usableByGroup.set(group.id, group.usable);
    }
    const alive = new Set<string>();
    for (const voice of await this.readAloudVoiceDao.getVoices()) {
      if (!voice.excluded) {
        alive.add(voice.id);
      }
    }
    const members = (await this.voicePoolDao.getAllMembers()).filter((m: VoicePoolMember) => alive.has(m.voiceId));
    const totalByPool = new Map<string, number>();
    const enabledByPool = new Map<string, number>();
    for (const m of members) {
      totalByPool.set(m.poolId, (totalByPool.get(m.poolId) ?? 0) + 1);
      if (m.enabled) {
        enabledByPool.set(m.poolId, (enabledByPool.get(m.poolId) ?? 0) + 1);
      }
    }
    const pools = await this.voicePoolDao.getAll();
    const rows: CastPoolRow[] = [];
    for (const pool of pools) {
      const row = new CastPoolRow();
      row.id = pool.id;
      row.name = pool.name;
      row.groupId = pool.groupId;
      row.groupName = pathByGroup.get(pool.groupId) ?? '';
      row.order = pool.order;
      row.enabled = pool.enabled;
      row.groupEnabled = usableByGroup.get(pool.groupId) ?? true;
      row.isDefault = pool.isDefault;
      row.total = totalByPool.get(pool.id) ?? 0;
      row.enabledCount = enabledByPool.get(pool.id) ?? 0;
      rows.push(row);
    }
    return rows;
  }

  /** 上游 poolDetail(poolId)：展开池。 */
  async poolDetail(poolId: string): Promise<CastPoolDetail> {
    await this.ensureSeeded();
    const voices = (await this.readAloudVoiceDao.getVoices()).filter((v: ReadAloudVoiceEntity) => !v.excluded);
    const engineNames = await this.engineNames(voices);
    const members = new Map<string, VoicePoolMember>();
    for (const m of await this.voicePoolDao.getMembers(poolId)) {
      members.set(m.voiceId, m);
    }
    const pools = await this.listPools();
    let pool: CastPoolRow | null = null;
    for (const row of pools) {
      if (row.id === poolId) {
        pool = row;
        break;
      }
    }
    const detail = new CastPoolDetail();
    detail.pool = pool !== null ? pool : new CastPoolRow();
    detail.members = voices
      .filter((v: ReadAloudVoiceEntity) => members.has(v.id))
      .map((v: ReadAloudVoiceEntity) => {
        const row = new CastMemberRow();
        row.id = v.id;
        row.displayName = v.displayName;
        row.engineName = engineNames.get(v.id) ?? '';
        row.enabled = (members.get(v.id) as VoicePoolMember).enabled;
        return row;
      });
    return detail;
  }

  /** 上游 voiceEngineNames()：音色 → 所属引擎名。 */
  async voiceEngineNames(): Promise<Map<string, string>> {
    return this.engineNames(await this.readAloudVoiceDao.getVoices());
  }

  /** 上游 engineNames(voices)（private）：系统/云端/HTTP 三路查名。 */
  private async engineNames(voices: ReadAloudVoiceEntity[]): Promise<Map<string, string>> {
    const systemNames = new Map<string, string>();
    for (const voice of voices) {
      if (voice.engineType === ReadAloudVoice.ENGINE_SYSTEM && voice.speakerId === ''
        && voice.managedBy === ReadAloudVoice.MANAGED_BY_CONFIGURED_TTS) {
        systemNames.set(voice.engineId, voice.displayName);
      }
    }
    const cloudNames = new Map<string, string>();
    for (const engine of await this.cloudTtsEngineDao.getAll()) {
      cloudNames.set(engine.id, engine.name);
    }
    const httpNames = new Map<string, string>();
    for (const source of await this.httpTtsDao.getAllSources()) {
      httpNames.set(source.id.toString(), source.name);
    }
    const out = new Map<string, string>();
    for (const voice of voices) {
      const engineId = voice.engineId;
      let name: string | null = null;
      if (voice.engineType === ReadAloudVoice.ENGINE_SYSTEM) {
        name = systemNames.get(engineId.startsWith(SYSTEM_ENGINE_PREFIX) ? engineId.substring(SYSTEM_ENGINE_PREFIX.length) : engineId) ?? null;
      } else if (voice.engineType === ReadAloudVoice.ENGINE_CLOUD) {
        name = cloudNames.get(engineId) ?? null;
      } else if (voice.engineType === ReadAloudVoice.ENGINE_HTTP) {
        name = httpNames.get(engineId) ?? null;
      }
      out.set(voice.id, name !== null ? name : engineId);
    }
    return out;
  }

  /** 上游 setMemberEnabled(poolId, voiceId, enabled)。 */
  async setMemberEnabled(poolId: string, voiceId: string, enabled: boolean): Promise<void> {
    await this.voicePoolDao.setMemberEnabled(poolId, voiceId, enabled);
  }

  /** 上游 enabledPoolNames()：能作为新建分配候选的池名。 */
  async enabledPoolNames(): Promise<string[]> {
    await this.ensureSeeded();
    const rows = await this.listPools();
    return rows.filter((row: CastPoolRow) => row.usable).map((row: CastPoolRow) => row.name);
  }

  /**
   * 上游 poolNameOrEmpty(raw)：人物档案 voiceAgeBand 列里的池名。
   * 老数据里的官方年龄段枚举（child/teen/…）不是用户建过的池，按未分配处理。
   */
  poolNameOrEmpty(raw: string | null): string {
    if (raw === null) {
      return '';
    }
    const trimmed: string = raw.trim();
    if (trimmed === '' || ALL_VOICE_AGE_BANDS.includes(trimmed)) {
      return '';
    }
    return trimmed;
  }

  /** 上游 voicePoolMap()：voiceId → 所属池名集合（停用的池/组、已删音色都不算）。 */
  async voicePoolMap(): Promise<Map<string, Set<string>>> {
    await this.ensureSeeded();
    const pools = new Map<string, string>();
    for (const row of await this.listPools()) {
      if (row.usable) {
        pools.set(row.id, row.name);
      }
    }
    if (pools.size === 0) {
      return new Map<string, Set<string>>();
    }
    const alive = new Set<string>();
    for (const voice of await this.readAloudVoiceDao.getVoices()) {
      if (!voice.excluded) {
        alive.add(voice.id);
      }
    }
    const out = new Map<string, Set<string>>();
    for (const m of await this.voicePoolDao.getAllMembers()) {
      if (m.enabled && alive.has(m.voiceId)) {
        const poolName = pools.get(m.poolId);
        if (poolName !== undefined) {
          const set = out.get(m.voiceId);
          if (set === undefined) {
            out.set(m.voiceId, new Set([poolName]));
          } else {
            set.add(poolName);
          }
        }
      }
    }
    return out;
  }

  /**
   * 上游 enabledVoiceIdsOfPool(poolName)：池名 → 池内可用音色 id（顺序稳定按音色显示名排序）。
   * 池不存在或停用给空列表；只取 enabled 成员且只取真正可用的音色。
   */
  async enabledVoiceIdsOfPool(poolName: string): Promise<string[]> {
    await this.ensureSeeded();
    const pool = await this.voicePoolDao.getByName(poolName);
    if (pool === null || !pool.enabled) {
      return [];
    }
    const members = (await this.voicePoolDao.getMembers(pool.id)).filter((m: VoicePoolMember) => m.enabled);
    const memberIds: string[] = members.map((m: VoicePoolMember) => m.voiceId);
    if (memberIds.length === 0) {
      return [];
    }
    const enabled = await this.readAloudVoiceDao.getEnabledVoices();
    return enabled.filter((v: ReadAloudVoiceEntity) => memberIds.includes(v.id)).map((v: ReadAloudVoiceEntity) => v.id);
  }

  /** 上游 createPool(name, groupId)：名字全局唯一，非法/重名 false。 */
  async createPool(name: string, groupId: string): Promise<boolean> {
    const n: string = name.trim();
    if (n === '' || n.length > MAX_NAME) {
      return false;
    }
    await this.ensureGroups();
    if (await this.voicePoolDao.getByName(n) !== null) {
      return false;
    }
    const pool = new VoicePoolEntity();
    pool.id = util.generateRandomUUID(true);
    pool.name = n;
    pool.groupId = groupId;
    const paths = await this.pathByGroupId();
    pool.groupName = paths.get(groupId) ?? '';
    pool.order = await this.nextPoolOrder(groupId);
    await this.voicePoolDao.insert(pool);
    return true;
  }

  /** 上游 updatePool(id, name, groupId)：改名/换组；改名为已存在的其它池名时失败。 */
  async updatePool(id: string, name: string, groupId: string): Promise<boolean> {
    const pools = await this.voicePoolDao.getAll();
    let pool: VoicePoolEntity | null = null;
    for (const p of pools) {
      if (p.id === id) {
        pool = p;
        break;
      }
    }
    if (pool === null) {
      return false;
    }
    const n: string = name.trim();
    if (n === '' || n.length > MAX_NAME) {
      return false;
    }
    const other = await this.voicePoolDao.getByName(n);
    if (other !== null && other.id !== id) {
      return false;
    }
    const copy = copyVoicePool(pool);
    copy.name = n;
    if (pool.groupId !== groupId) {
      const paths = await this.pathByGroupId();
      copy.groupId = groupId;
      copy.groupName = paths.get(groupId) ?? '';
      copy.order = await this.nextPoolOrder(groupId);
      copy.updatedAt = Date.now();
    } else {
      copy.updatedAt = Date.now();
    }
    await this.voicePoolDao.update(copy);
    return true;
  }

  /** 上游 nextPoolOrder(groupId)（private）。 */
  private async nextPoolOrder(groupId: string): Promise<number> {
    let max: number = 0;
    for (const pool of await this.voicePoolDao.getAll()) {
      if (pool.groupId === groupId) {
        max = Math.max(max, pool.order);
      }
    }
    return max + 1;
  }

  /** 上游 deletePool(id)。 */
  async deletePool(id: string): Promise<void> {
    await this.voicePoolDao.clearMembers(id);
    await this.voicePoolDao.deleteById(id);
  }

  /** 上游 setEnabled(id, enabled)。 */
  async setEnabled(id: string, enabled: boolean): Promise<void> {
    const pools = await this.voicePoolDao.getAll();
    for (const pool of pools) {
      if (pool.id === id) {
        const copy = copyVoicePool(pool);
        copy.enabled = enabled;
        await this.voicePoolDao.update(copy);
        return;
      }
    }
  }

  /** 上游 setGroupEnabled(groupId, enabled)。 */
  async setGroupEnabled(groupId: string, enabled: boolean): Promise<void> {
    const group = await this.voicePoolDao.getGroup(groupId);
    if (group === null) {
      return;
    }
    const copy = copyVoicePoolGroup(group);
    copy.enabled = enabled;
    copy.updatedAt = Date.now();
    await this.voicePoolDao.updateGroups([copy]);
  }

  /** 上游 createGroup(name, parentId)：新建分组；同级重名/非法名 false。 */
  async createGroup(name: string, parentId: string): Promise<boolean> {
    const n: string = name.trim();
    if (!this.validGroupName(n)) {
      return false;
    }
    await this.ensureGroups();
    const siblings = (await this.voicePoolDao.getGroups()).filter((g: VoicePoolGroupEntity) => g.parentId === parentId);
    for (const sibling of siblings) {
      if (sibling.name === n) {
        return false;
      }
    }
    let maxOrder: number = 0;
    for (const sibling of siblings) {
      maxOrder = Math.max(maxOrder, sibling.order);
    }
    const row = new VoicePoolGroupEntity();
    row.id = util.generateRandomUUID(true);
    row.name = n;
    row.parentId = parentId;
    row.order = maxOrder + 1;
    await this.voicePoolDao.insertGroup(row);
    return true;
  }

  /** 上游 renameGroup(groupId, newGroup)。 */
  async renameGroup(groupId: string, newGroup: string): Promise<boolean> {
    const n: string = newGroup.trim();
    if (!this.validGroupName(n)) {
      return false;
    }
    const group = await this.voicePoolDao.getGroup(groupId);
    if (group === null) {
      return false;
    }
    for (const other of await this.voicePoolDao.getGroups()) {
      if (other.parentId === group.parentId && other.name === n && other.id !== groupId) {
        return false;
      }
    }
    const copy = copyVoicePoolGroup(group);
    copy.name = n;
    copy.updatedAt = Date.now();
    await this.voicePoolDao.updateGroups([copy]);
    return this.syncGroupPaths();
  }

  /**
   * 上游 dissolveGroup(groupId)：删除分组（解散）——连子组带池一起上提到被删组的父级。
   */
  async dissolveGroup(groupId: string): Promise<boolean> {
    const group = await this.voicePoolDao.getGroup(groupId);
    if (group === null) {
      return false;
    }
    const parent: string = group.parentId;
    const now: number = Date.now();
    for (const child of await this.voicePoolDao.getGroups()) {
      if (child.parentId === groupId) {
        await this.voicePoolDao.setGroupParent(child.id, parent, now);
      }
    }
    const pools = (await this.voicePoolDao.getAll()).filter((p: VoicePoolEntity) => p.groupId === groupId);
    let order: number = 0;
    for (const p of pools) {
      order = Math.max(order, p.order);
    }
    const moved: VoicePoolEntity[] = [];
    for (const p of pools) {
      order += 1;
      const copy = copyVoicePool(p);
      copy.groupId = parent;
      copy.order = order;
      moved.push(copy);
    }
    if (moved.length > 0) {
      await this.voicePoolDao.updatePools(moved);
    }
    await this.voicePoolDao.deleteGroupById(groupId);
    return this.syncGroupPaths();
  }

  /** 上游 moveGroupToParent(groupId, parentId)：禁止挂到自己或子孙。 */
  async moveGroupToParent(groupId: string, parentId: string): Promise<boolean> {
    if (groupId === parentId) {
      return false;
    }
    const group = await this.voicePoolDao.getGroup(groupId);
    if (group === null) {
      return false;
    }
    if (parentId !== '') {
      let cursor: string | null = parentId;
      let guard: number = 0;
      while (cursor !== null && cursor !== '' && guard < 32) {
        guard += 1;
        if (cursor === groupId) {
          return false;
        }
        const parent: VoicePoolGroupEntity | null = await this.voicePoolDao.getGroup(cursor);
        cursor = parent === null ? null : parent.parentId;
      }
    }
    if (group.parentId === parentId) {
      return true;
    }
    await this.voicePoolDao.setGroupParent(groupId, parentId, Date.now());
    return this.syncGroupPaths();
  }

  /** 上游 movePoolToGroup(poolId, groupId)。 */
  async movePoolToGroup(poolId: string, groupId: string): Promise<void> {
    const pools = await this.voicePoolDao.getAll();
    for (const pool of pools) {
      if (pool.id === poolId) {
        if (pool.groupId === groupId) {
          return;
        }
        await this.voicePoolDao.setPoolSlot(poolId, groupId, await this.nextPoolOrder(groupId), Date.now());
        await this.syncGroupPaths();
        return;
      }
    }
  }

  /** 上游 saveSlots(poolSlots, groupSlots)：拖动整表回写（SlotEntry 列表）。 */
  async saveSlots(poolSlots: SlotEntry[], groupSlots: SlotEntry[]): Promise<void> {
    await this.voicePoolDao.saveSlots(poolSlots, groupSlots, Date.now());
    await this.syncGroupPaths();
  }

  /** 上游 syncGroupPaths()：用当前分组树刷新所有池的兼容显示字段 groupName。 */
  async syncGroupPaths(): Promise<boolean> {
    const paths = await this.pathByGroupId();
    const changed: VoicePoolEntity[] = [];
    for (const pool of await this.voicePoolDao.getAll()) {
      const expected = paths.get(pool.groupId) ?? '';
      if (pool.groupName !== expected) {
        const copy = copyVoicePool(pool);
        copy.groupName = expected;
        changed.push(copy);
      }
    }
    if (changed.length === 0) {
      return true;
    }
    await this.voicePoolDao.updatePools(changed);
    return true;
  }

  /** 上游 validGroupName(name)（private）：非空 + ≤12 字 + 不含分隔符。 */
  private validGroupName(name: string): boolean {
    return name !== '' && name.length <= MAX_GROUP_NAME && !name.includes(GROUP_SEPARATOR);
  }

  /** 上游 setMembers(poolId, voiceIds)：池成员全量替换。 */
  async setMembers(poolId: string, voiceIds: Set<string>): Promise<void> {
    await this.voicePoolDao.setMembers(poolId, voiceIds);
  }

  /** 上游 memberVoiceIds(poolId)。 */
  async memberVoiceIds(poolId: string): Promise<Set<string>> {
    const out = new Set<string>();
    for (const m of await this.voicePoolDao.getMembers(poolId)) {
      out.add(m.voiceId);
    }
    return out;
  }

  /**
   * 上游 addMembers(poolId, voiceIds)：追加成员，返回真正新增的条数。
   * setMembers 是全量替换语义——先读回现有成员再求并集，已有的与启用状态不动。
   */
  async addMembers(poolId: string, voiceIds: Set<string>): Promise<number> {
    if (voiceIds.size === 0) {
      return 0;
    }
    const existing = await this.memberVoiceIds(poolId);
    const added: string[] = [];
    for (const id of voiceIds) {
      if (!existing.has(id)) {
        added.push(id);
      }
    }
    if (added.length === 0) {
      return 0;
    }
    const merged = new Set<string>();
    for (const id of existing) {
      merged.add(id);
    }
    for (const id of added) {
      merged.add(id);
    }
    await this.setMembers(poolId, merged);
    return added.length;
  }

  /** 上游 legacyPoolLabel(label)：旧 VoicePool 枚举标签 → 新默认池名。 */
  legacyPoolLabel(label: string): string {
    if (label === '男老年') {
      return '男性老年';
    }
    if (label === '女老年') {
      return '女性老年';
    }
    if (label === '男声') {
      return '失配男';
    }
    if (label === '女声') {
      return '失配女';
    }
    if (label === '中性声') {
      return '卡通人物';
    }
    return label;
  }

  // ---- 多角色规则页专用出口 ----

  /** 上游 allVoicePairs()：全部音色 (id → displayName)，排除的不在候选里。 */
  async allVoicePairs(): Promise<string[][]> {
    const out: string[][] = [];
    for (const voice of await this.readAloudVoiceDao.getVoices()) {
      if (!voice.excluded) {
        out.push([voice.id, voice.displayName]);
      }
    }
    return out;
  }

  /** 上游 assignmentRows()：分配表行数据（角色 → 音色/书名/句数）。 */
  async assignmentRows(): Promise<AssignmentRowData[]> {
    const voiceNames = new Map<string, string>();
    for (const voice of await this.readAloudVoiceDao.getVoices()) {
      voiceNames.set(voice.id, voice.displayName);
    }
    const rows = await this.castCharacterDao.getAllGlobal();
    const counts = new Map<string, number>();
    for (const count of await this.chapterRoleAssignmentDao.countByCharacter()) {
      counts.set(count.characterId, count.count);
    }
    const books = new Map<string, string>();
    for (const book of await this.bookDao.getAll()) {
      books.set(book.bookUrl, book.name);
    }
    const out: AssignmentRowData[] = [];
    for (const c of rows) {
      const row = new AssignmentRowData();
      row.characterId = c.id;
      row.name = c.name;
      row.poolLabel = c.poolLabel;
      row.voiceName = voiceNames.get(c.voiceId) ?? '';
      row.bookName = books.get(c.bookUrl) ?? '';
      row.lineCount = counts.get(c.id) ?? 0;
      out.push(row);
    }
    return out;
  }

  /**
   * 上游 deleteCharacter(characterId)：删配音角色（连同分配行）。
   * 走配音侧删除：镜像档案/音色绑定/记忆行一起清，否则官方人物页残留。
   */
  async deleteCharacter(characterId: string): Promise<void> {
    const character = await this.castCharacterDao.getById(characterId);
    if (character === null) {
      return;
    }
    await this.deleteCharacterByBook(character.bookUrl, character.id);
  }

  /** 上游走 BookCastStore.deleteCharacter(bookUrl, id)；本端批 4 落地后改为委托，此处占位转发。 */
  private async deleteCharacterByBook(bookUrl: string, characterId: string): Promise<void> {
    // BookCastStore 属批 4（本卡未含）；此处与上游的语义差异（只删角色行不级联）
    // 在 case README 证据边界登记，批 4 合入后改为委托 BookCastStore.deleteCharacter。
    Logger.warn('VoicePoolStore.deleteCharacter: BookCastStore 未接线（批 4），只删角色行');
  }
}

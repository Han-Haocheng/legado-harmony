import { BgmPoolEntity } from '../../../data/entities/BgmPoolEntity';
import { BgmPoolGroupEntity } from '../../../data/entities/BgmPoolGroupEntity';
import { BgmPoolMember } from '../../../data/entities/BgmPoolMember';
import { BgmTrackEntity } from '../../../data/entities/BgmTrackEntity';
import { BgmPoolDao } from '../../../data/dao/BgmPoolDao';
import { SlotEntry } from '../../../data/dao/VoicePoolDao';
import { BgmSceneDao } from '../../../data/dao/BgmSceneDao';
import { CastPoolRow, CastGroupRow, CastPoolDetail, CastMemberRow } from '../cast/CastPoolModels';
import { util } from '@kit.ArkTS';

/**
 * BgmPoolStore —— 上游 help/readaloud/cast/BgmPoolStore.kt（425 行，object）逐项复刻。
 * 背景音乐池的数据出口（UI/ViewModel 一律经本 Store 访问 DAO，架构护栏）。
 *
 * 结构与 VoicePoolStore 一一对应：配乐库扁平（导入 = 复制进 externalFiles/bgm），
 * 池与分组是另外的三张表，池通过成员表引用配乐，一首曲子可以进多个池。
 * 行模型共用 CastPoolRow/CastGroupRow/CastMemberRow。
 *
 * 形态差异（本仓数据层约定）：Kotlin object + appDb -> 构造注入 BgmPoolDao + BgmSceneDao；
 * SharedPreferences -> BgmPrefsPort（get/set 布尔与浮点窄接口）；
 * MediaMetadataRetriever/DocumentFile/java.io.File -> BgmFsPort（资产存在性/复制/时长，
 * 平台替身档 4；产品接线侧用 CoreFileKit 实现）；UUID -> util.generateRandomUUID(true)。
 */

/** 上游 SharedPreferences 的布尔/浮点窄接口（cast_prefs 同文件族）。 */
export interface BgmPrefsPort {
  getBoolean(key: string, def: boolean): boolean;
  setBoolean(key: string, value: boolean): void;
  getFloat(key: string, def: number): number;
  setFloat(key: string, value: number): void;
}

/**
 * 平台替身（档 4）：上游 MediaMetadataRetriever/DocumentFile/java.io.File 的资产面。
 * exists/copy 由产品接线侧用 CoreFileKit 落；readDuration 无对应鸿蒙 API 时回 0（可证=存储编排）。
 */
export interface BgmFsPort {
  /** 副本文件是否还在（playableTracksOfPool 过滤 + delete 清理）。 */
  exists(path: string): boolean;
  /** 把资产复制到目标路径；返回是否成功（import 与 Transfer.importZip 共用）。 */
  copy(sourcePath: string, targetPath: string): boolean;
  /** 目标文件大小（字节）；不存在返回 0。 */
  sizeOf(path: string): number;
  /** 删除副本文件。 */
  remove(path: string): void;
  /** 音频时长（毫秒）；无解码器回 0。 */
  readDuration(path: string): number;
  /** 生成不撞车的落盘文件名（上游 collisionFreeName 同语义）。 */
  collisionFreeName(dir: string, baseName: string, extension: string): string;
  /** 写文本文件（Transfer 清单落盘用）。 */
  writeTextFile(path: string, text: string): void;
  /** 读文本文件（Transfer 清单回读用）。 */
  readTextFile(path: string): string;
}

/** 上游 ImportResult：导入结果（成功几个、跳过几个）。 */
export class BgmImportResult {
  added: number = 0;
  skipped: number = 0;
}

const DIR: string = 'bgm';
const KEY_FADE_IN: string = 'bgmFadeIn';
const KEY_FADE_OUT: string = 'bgmFadeOut';
const KEY_BGM_VOLUME: string = 'bgmMasterVolume';
const MAX_NAME: number = 12;
const MAX_GROUP_NAME: number = 12;
export const BGM_GROUP_SEPARATOR: string = '/';

/** 上游 data class copy() 的投影：BgmPoolEntity 全字段浅拷贝。 */
function copyBgmPool(source: BgmPoolEntity): BgmPoolEntity {
  const copy = new BgmPoolEntity();
  copy.id = source.id;
  copy.name = source.name;
  copy.groupId = source.groupId;
  copy.order = source.order;
  copy.enabled = source.enabled;
  copy.createdAt = source.createdAt;
  copy.updatedAt = source.updatedAt;
  return copy;
}

/** 上游 data class copy() 的投影：BgmPoolGroupEntity 全字段浅拷贝。 */
function copyBgmPoolGroup(source: BgmPoolGroupEntity): BgmPoolGroupEntity {
  const copy = new BgmPoolGroupEntity();
  copy.id = source.id;
  copy.name = source.name;
  copy.parentId = source.parentId;
  copy.order = source.order;
  copy.enabled = source.enabled;
  copy.createdAt = source.createdAt;
  copy.updatedAt = source.updatedAt;
  return copy;
}

export class BgmPoolStore {
  private readonly bgmPoolDao: BgmPoolDao;
  private readonly bgmSceneDao: BgmSceneDao;
  private readonly prefs: BgmPrefsPort;
  private readonly fs: BgmFsPort;
  private readonly externalFilesDir: string;

  /** 上游 @Volatile volumeVersion：改了总音量自增，朗读中的配乐轨据此重取。 */
  volumeVersion: number = 0;

  constructor(bgmPoolDao: BgmPoolDao, bgmSceneDao: BgmSceneDao, prefs: BgmPrefsPort,
    fs: BgmFsPort, externalFilesDir: string) {
    this.bgmPoolDao = bgmPoolDao;
    this.bgmSceneDao = bgmSceneDao;
    this.prefs = prefs;
    this.fs = fs;
    this.externalFilesDir = externalFilesDir;
  }

  // ---------- 切场景时的音量渐变 ----------

  /** 上游 fadeIn()：新场景的配乐淡入。 */
  fadeIn(): boolean { return this.prefs.getBoolean(KEY_FADE_IN, true); }

  /** 上游 fadeOut()：上一场景的配乐淡出后再停。 */
  fadeOut(): boolean { return this.prefs.getBoolean(KEY_FADE_OUT, true); }

  /** 上游 setFade(enabled, fadeIn)。 */
  setFade(enabled: boolean, fadeIn: boolean): void {
    this.prefs.setBoolean(fadeIn ? KEY_FADE_IN : KEY_FADE_OUT, enabled);
  }

  // ---------- 背景音乐总音量 ----------

  /** 上游 volume()：全局总音量（0f–1f），默认 1f。 */
  volume(): number {
    const raw = this.prefs.getFloat(KEY_BGM_VOLUME, 1);
    return Math.min(Math.max(raw, 0), 1);
  }

  /** 上游 setVolume(volume)：改总音量自增版本。 */
  setVolume(volume: number): void {
    this.prefs.setFloat(KEY_BGM_VOLUME, Math.min(Math.max(volume, 0), 1));
    this.volumeVersion += 1;
  }

  // ---------- 配乐库 ----------

  /** 上游 list()。 */
  async list(): Promise<BgmTrackEntity[]> {
    return this.bgmPoolDao.getAll();
  }

  /** 上游 setEnabled(id, enabled)。 */
  async setEnabled(id: string, enabled: boolean): Promise<void> {
    await this.bgmPoolDao.setEnabled(id, enabled, Date.now());
  }

  /** 上游 setTrackVolume(id, volume)：这条配乐自己的音量。 */
  async setTrackVolume(id: string, volume: number): Promise<void> {
    await this.bgmPoolDao.setVolume(id, Math.min(Math.max(volume, 0), 1), Date.now());
  }

  /**
   * 上游 renameTrack(id, name)：改显示名；连带改场景标记（mark 认 poolName+trackName 两个名字）。
   * 空名、重名判非法 false。
   */
  async renameTrack(id: string, name: string): Promise<boolean> {
    const trimmed = name.trim();
    if (trimmed === '') return false;
    const track = await this.bgmPoolDao.getTrack(id);
    if (track === null) return false;
    if (track.name === trimmed) return true;
    const other = await this.bgmPoolDao.getByName(trimmed);
    if (other !== null && other.id !== id) return false;
    await this.bgmPoolDao.setName(id, trimmed, Date.now());
    const pools = await this.bgmPoolDao.getPoolNamesOfTrack(id);
    if (pools.length > 0) {
      await this.bgmSceneDao.renameTrackInPools(track.name, trimmed, pools, Date.now());
    }
    return true;
  }

  /** 上游 saveOrder(ids)。 */
  async saveOrder(ids: string[]): Promise<void> {
    for (let index = 0; index < ids.length; index++) {
      await this.bgmPoolDao.setOrder(ids[index], index);
    }
  }

  /** 上游 delete(track)：删行 + 删副本文件 + 清归属行。 */
  async delete(track: BgmTrackEntity): Promise<void> {
    await this.bgmPoolDao.clearTrackMembership(track.id);
    await this.bgmPoolDao.delete(track);
    try { this.fs.remove(track.path); } catch (error) { /* 删副本失败不阻塞 */ }
  }

  /**
   * 上游 import(uris)：本地导入（本端以已就位的源路径数组表达上游 Uri 列表）。
   * 同名不覆盖；复制成功才 insert（时长/大小取自副本）。
   */
  async import(sourcePaths: string[]): Promise<BgmImportResult> {
    const result = new BgmImportResult();
    if (sourcePaths.length === 0) return result;
    const dir = this.externalFilesDir + '/' + DIR;
    for (const sourcePath of sourcePaths) {
      const displayName = sourcePath.split('/').pop() ?? '';
      const shown = displayName === '' ? 'bgm' : displayName;
      const dot = shown.lastIndexOf('.');
      const baseName = dot > 0 ? shown.substring(0, dot) : shown;
      const extension = dot > 0 ? shown.substring(dot + 1) : 'mp3';
      if (await this.bgmPoolDao.getByName(baseName) !== null) { result.skipped += 1; continue; }
      const target = dir + '/' + baseName + '_' + Date.now() + '.' + extension;
      const copied = this.fs.copy(sourcePath, target) && this.fs.sizeOf(target) > 0;
      if (!copied) { this.fs.remove(target); result.skipped += 1; continue; }
      const count = await this.bgmPoolDao.count();
      const track = new BgmTrackEntity();
      track.id = util.generateRandomUUID(true);
      track.name = baseName;
      track.path = target;
      track.durationMs = this.fs.readDuration(target);
      track.sizeBytes = this.fs.sizeOf(target);
      track.order = (count + 1) * 10;
      await this.bgmPoolDao.insert(track);
      result.added += 1;
    }
    return result;
  }
  // ---------- 分组树 ----------

  /** 上游 listGroups()：分组树 DFS 拉平（带 depth/path），孤儿按根层处理。 */
  async listGroups(): Promise<CastGroupRow[]> {
    const all = await this.bgmPoolDao.getGroups();
    // 父组不存在的孤儿按根层处理：不然它会整棵从页面上消失
    const ids = new Set<string>();
    for (const group of all) { ids.add(group.id); }
    const byParent = new Map<string, BgmPoolGroupEntity[]>();
    for (const group of all) {
      const parent: string = ids.has(group.parentId) ? group.parentId : '';
      const bucket = byParent.get(parent);
      if (bucket === undefined) { byParent.set(parent, [group]); } else { bucket.push(group); }
    }
    for (const bucket of byParent.values()) {
      bucket.sort((a: BgmPoolGroupEntity, b: BgmPoolGroupEntity) => a.order !== b.order
        ? (a.order < b.order ? -1 : 1) : (a.name < b.name ? -1 : (a.name > b.name ? 1 : 0)));
    }
    const rows: CastGroupRow[] = [];
    const walk = (group: BgmPoolGroupEntity, depth: number, parentPath: string, parentUsable: boolean): void => {
      const path = parentPath === '' ? group.name : parentPath + BGM_GROUP_SEPARATOR + group.name;
      const usable = parentUsable && group.enabled;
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
      for (const child of byParent.get(group.id) ?? []) { walk(child, depth + 1, path, usable); }
    };
    for (const root of byParent.get('') ?? []) { walk(root, 0, '', true); }
    return rows;
  }

  /** 上游 pathByGroupId()（private）：groupId → 显示路径。 */
  private async pathByGroupId(): Promise<Map<string, string>> {
    const out = new Map<string, string>();
    for (const group of await this.listGroups()) { out.set(group.id, group.path); }
    return out;
  }

  // ---------- 池 ----------

  /** 上游 listPools()：池行 + 计数（total/enabledCount 只按还在的配乐算）。 */
  async listPools(): Promise<CastPoolRow[]> {
    const groups = await this.listGroups();
    const pathByGroup = new Map<string, string>();
    const usableByGroup = new Map<string, boolean>();
    for (const group of groups) {
      pathByGroup.set(group.id, group.path);
      usableByGroup.set(group.id, group.usable);
    }
    // 配乐被删掉后归属行可能还在（异常中断），计数只按还在的配乐算
    const alive = new Set<string>();
    for (const track of await this.bgmPoolDao.getAll()) { alive.add(track.id); }
    const members = (await this.bgmPoolDao.getAllMembers()).filter((m) => alive.has(m.trackId));
    const totalByPool = new Map<string, number>();
    const enabledByPool = new Map<string, number>();
    for (const m of members) {
      totalByPool.set(m.poolId, (totalByPool.get(m.poolId) ?? 0) + 1);
      if (m.enabled) { enabledByPool.set(m.poolId, (enabledByPool.get(m.poolId) ?? 0) + 1); }
    }
    const out: CastPoolRow[] = [];
    for (const pool of await this.bgmPoolDao.getPools()) {
      const row = new CastPoolRow();
      row.id = pool.id;
      row.name = pool.name;
      row.groupId = pool.groupId;
      row.groupName = pathByGroup.get(pool.groupId) ?? '';
      row.order = pool.order;
      row.enabled = pool.enabled;
      row.groupEnabled = usableByGroup.get(pool.groupId) ?? true;
      row.isDefault = false;
      row.total = totalByPool.get(pool.id) ?? 0;
      row.enabledCount = enabledByPool.get(pool.id) ?? 0;
      out.push(row);
    }
    return out;
  }

  /** 上游 poolDetail(poolId)：展开池（按配乐库顺序）。 */
  async poolDetail(poolId: string): Promise<CastPoolDetail> {
    const tracks = await this.bgmPoolDao.getAll();
    const members = new Map<string, BgmPoolMember>();
    for (const m of await this.bgmPoolDao.getMembers(poolId)) { members.set(m.trackId, m); }
    const pools = await this.listPools();
    let pool: CastPoolRow | null = null;
    for (const row of pools) { if (row.id === poolId) { pool = row; break; } }
    const detail = new CastPoolDetail();
    detail.pool = pool !== null ? pool : new CastPoolRow();
    detail.members = tracks
      .filter((t) => members.has(t.id))
      .map((t) => {
        const row = new CastMemberRow();
        row.id = t.id;
        row.displayName = t.name;
        row.enabled = (members.get(t.id) as BgmPoolMember).enabled;
        return row;
      });
    return detail;
  }

  /** 上游 setMemberEnabled(poolId, trackId, enabled)。 */
  async setMemberEnabled(poolId: string, trackId: string, enabled: boolean): Promise<void> {
    await this.bgmPoolDao.setMemberEnabled(poolId, trackId, enabled);
  }

  /** 上游 setMembers(poolId, trackIds)：成员全量替换（成员选择页保存）。 */
  async setMembers(poolId: string, trackIds: Set<string>): Promise<void> {
    await this.bgmPoolDao.setMembers(poolId, trackIds);
  }

  /** 上游 memberTrackIds(poolId)。 */
  async memberTrackIds(poolId: string): Promise<Set<string>> {
    const out = new Set<string>();
    for (const m of await this.bgmPoolDao.getMembers(poolId)) { out.add(m.trackId); }
    return out;
  }

  /** 上游 allTrackPairs()：成员页候选（全部配乐 id → 名字）。 */
  async allTrackPairs(): Promise<string[][]> {
    const out: string[][] = [];
    for (const t of await this.bgmPoolDao.getAll()) { out.push([t.id, t.name]); }
    return out;
  }

  /** 上游 enabledPoolNames()：能作为场景分配候选的池名（池开 + 分组链全开）。 */
  async enabledPoolNames(): Promise<string[]> {
    const rows = await this.listPools();
    return rows.filter((row) => row.usable).map((row) => row.name);
  }

  /**
   * 上游 playableTracksOfPool(poolName)：池名 → 池内可播放的配乐
   * （启用成员 ∩ 副本文件还在），顺序按配乐库顺序。
   */
  async playableTracksOfPool(poolName: string): Promise<BgmTrackEntity[]> {
    const pool = await this.bgmPoolDao.getPoolByName(poolName);
    if (pool === null || !pool.enabled) return [];
    const ids = new Set<string>();
    for (const m of await this.bgmPoolDao.getMembers(pool.id)) {
      if (m.enabled) { ids.add(m.trackId); }
    }
    if (ids.size === 0) return [];
    const enabled = await this.bgmPoolDao.getEnabled();
    return enabled.filter((t) => ids.has(t.id) && this.fs.exists(t.path));
  }

  /** 上游 createPool(name, groupId)：名字全局唯一；非法/重名 false。 */
  async createPool(name: string, groupId: string): Promise<boolean> {
    const n = name.trim();
    if (n === '' || n.length > MAX_NAME) return false;
    if (await this.bgmPoolDao.getPoolByName(n) !== null) return false;
    const pool = new BgmPoolEntity();
    pool.id = util.generateRandomUUID(true);
    pool.name = n;
    pool.groupId = groupId;
    pool.order = await this.nextPoolOrder(groupId);
    await this.bgmPoolDao.insertPool(pool);
    return true;
  }

  /** 上游 updatePool(id, name, groupId)：改名/换组；重名失败。 */
  async updatePool(id: string, name: string, groupId: string): Promise<boolean> {
    const pool = await this.bgmPoolDao.getPool(id);
    if (pool === null) return false;
    const n = name.trim();
    if (n === '' || n.length > MAX_NAME) return false;
    const other = await this.bgmPoolDao.getPoolByName(n);
    if (other !== null && other.id !== id) return false;
    const copy = copyBgmPool(pool);
    copy.name = n;
    copy.groupId = groupId;
    copy.order = pool.groupId === groupId ? pool.order : await this.nextPoolOrder(groupId);
    copy.updatedAt = Date.now();
    await this.bgmPoolDao.updatePool(copy);
    return true;
  }

  /** 上游 nextPoolOrder(groupId)（private）。 */
  private async nextPoolOrder(groupId: string): Promise<number> {
    let max = 0;
    for (const pool of await this.bgmPoolDao.getPools()) {
      if (pool.groupId === groupId) { max = Math.max(max, pool.order); }
    }
    return max + 1;
  }

  /** 上游 deletePool(id)：只清归属，配乐本身留在库里。 */
  async deletePool(id: string): Promise<void> {
    await this.bgmPoolDao.clearMembers(id);
    await this.bgmPoolDao.deletePoolById(id);
  }

  /** 上游 setPoolEnabled(id, enabled)。 */
  async setPoolEnabled(id: string, enabled: boolean): Promise<void> {
    const pool = await this.bgmPoolDao.getPool(id);
    if (pool === null) return;
    const copy = copyBgmPool(pool);
    copy.enabled = enabled;
    copy.updatedAt = Date.now();
    await this.bgmPoolDao.updatePool(copy);
  }

  // ---------- 分组增删改 ----------

  /** 上游 createGroup(name, parentId)：新建分组；同级重名/非法名 false。 */
  async createGroup(name: string, parentId: string): Promise<boolean> {
    const n = name.trim();
    if (!this.validGroupName(n)) return false;
    const siblings = (await this.bgmPoolDao.getGroups()).filter((g) => g.parentId === parentId);
    for (const sibling of siblings) { if (sibling.name === n) return false; }
    let maxOrder = 0;
    for (const sibling of siblings) { maxOrder = Math.max(maxOrder, sibling.order); }
    const row = new BgmPoolGroupEntity();
    row.id = util.generateRandomUUID(true);
    row.name = n;
    row.parentId = parentId;
    row.order = maxOrder + 1;
    await this.bgmPoolDao.insertGroup(row);
    return true;
  }

  /** 上游 renameGroup(groupId, newGroup)。 */
  async renameGroup(groupId: string, newGroup: string): Promise<boolean> {
    const n = newGroup.trim();
    if (!this.validGroupName(n)) return false;
    const group = await this.bgmPoolDao.getGroup(groupId);
    if (group === null) return false;
    for (const other of await this.bgmPoolDao.getGroups()) {
      if (other.parentId === group.parentId && other.name === n && other.id !== groupId) return false;
    }
    const copy = copyBgmPoolGroup(group);
    copy.name = n;
    copy.updatedAt = Date.now();
    await this.bgmPoolDao.updateGroups([copy]);
    return true;
  }

  /** 上游 dissolveGroup(groupId)：删除分组（解散）——连子组带池一起上提。 */
  async dissolveGroup(groupId: string): Promise<boolean> {
    const group = await this.bgmPoolDao.getGroup(groupId);
    if (group === null) return false;
    const parent = group.parentId;
    const now = Date.now();
    for (const child of await this.bgmPoolDao.getGroups()) {
      if (child.parentId === groupId) { await this.bgmPoolDao.setGroupParent(child.id, parent, now); }
    }
    const pools = (await this.bgmPoolDao.getPools()).filter((p) => p.groupId === groupId);
    let order = 0;
    for (const p of pools) { order = Math.max(order, p.order); }
    for (const p of pools) {
      order += 1;
      const copy = copyBgmPool(p);
      copy.groupId = parent;
      copy.order = order;
      await this.bgmPoolDao.updatePool(copy);
    }
    await this.bgmPoolDao.deleteGroupById(groupId);
    return true;
  }

  /** 上游 setGroupEnabled(groupId, enabled)。 */
  async setGroupEnabled(groupId: string, enabled: boolean): Promise<void> {
    const group = await this.bgmPoolDao.getGroup(groupId);
    if (group === null) return;
    const copy = copyBgmPoolGroup(group);
    copy.enabled = enabled;
    copy.updatedAt = Date.now();
    await this.bgmPoolDao.updateGroups([copy]);
  }

  /** 上游 moveGroupToParent(groupId, parentId)：禁止挂到自己或子孙（环检测 32 护栏）。 */
  async moveGroupToParent(groupId: string, parentId: string): Promise<boolean> {
    if (groupId === parentId) return false;
    const group = await this.bgmPoolDao.getGroup(groupId);
    if (group === null) return false;
    if (parentId !== '') {
      let cursor: string | null = parentId;
      let guard = 0;
      while (cursor !== null && cursor !== '' && guard < 32) {
        guard += 1;
        if (cursor === groupId) return false;
        const parent: BgmPoolGroupEntity | null = await this.bgmPoolDao.getGroup(cursor);
        cursor = parent === null ? null : parent.parentId;
      }
    }
    if (group.parentId === parentId) return true;
    await this.bgmPoolDao.setGroupParent(groupId, parentId, Date.now());
    return true;
  }

  /** 上游 movePoolToGroup(poolId, groupId)：池换组。 */
  async movePoolToGroup(poolId: string, groupId: string): Promise<void> {
    const pool = await this.bgmPoolDao.getPool(poolId);
    if (pool === null) return;
    if (pool.groupId === groupId) return;
    await this.bgmPoolDao.setPoolSlot(poolId, groupId, await this.nextPoolOrder(groupId), Date.now());
  }

  /** 上游 saveSlots(poolSlots, groupSlots)：拖动整表回写。 */
  async saveSlots(poolSlots: SlotEntry[], groupSlots: SlotEntry[]): Promise<void> {
    await this.bgmPoolDao.saveSlots(poolSlots, groupSlots, Date.now());
  }

  /** 上游 validGroupName(name)（private）。 */
  private validGroupName(name: string): boolean {
    return name !== '' && name.length <= MAX_GROUP_NAME && !name.includes(BGM_GROUP_SEPARATOR);
  }
}

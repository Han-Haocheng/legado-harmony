import { relationalStore } from '@kit.ArkData';
import { AppDatabase } from './AppDatabase';
import { BgmTrackEntity } from './entities/BgmTrackEntity';
import { BgmPoolEntity } from './entities/BgmPoolEntity';
import { BgmPoolMember } from './entities/BgmPoolMember';
import { BgmPoolGroupEntity } from './entities/BgmPoolGroupEntity';
import { BgmPoolDao } from './dao/BgmPoolDao';
// SlotEntry 定义在 VoicePoolDao.ets（BgmPoolDao 只 import 不 re-export，故引用定义处）
import { SlotEntry } from './dao/VoicePoolDao';

const TRACK_COLUMNS: string = 'id, name, path, durationMs, sizeBytes, "order", enabled, volume, createdAt, updatedAt';
const POOL_COLUMNS: string = 'id, name, groupId, "order", enabled, createdAt, updatedAt';
const GROUP_COLUMNS: string = 'id, name, parentId, "order", enabled, createdAt, updatedAt';
const MEMBER_COLUMNS: string = 'poolId, trackId, enabled';

/**
 * bgm_tracks / bgm_pools / bgm_pool_members / bgm_pool_groups 四表的 RDB 实现 ——
 * 上游 data/dao/BgmPoolDao.kt（169 行，36 个成员）逐项对位。
 *
 * order 是 SQL 关键字，一律按 "order" 引用；排序照抄上游 `ORDER BY \`order\`, name COLLATE NOCASE`。
 * @Transaction 默认实现（setMembers / saveSlots）用 AppDatabase.withTransaction 包住。
 */
export class BgmPoolDaoImpl implements BgmPoolDao {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  /** 上游 ORDER BY order, name COLLATE NOCASE */
  async getAll(): Promise<BgmTrackEntity[]> {
    return this.queryTracks('SELECT ' + TRACK_COLUMNS + ' FROM bgm_tracks ORDER BY "order", name COLLATE NOCASE');
  }

  /** 上游 WHERE enabled = 1，同一排序 */
  async getEnabled(): Promise<BgmTrackEntity[]> {
    return this.queryTracks('SELECT ' + TRACK_COLUMNS
      + ' FROM bgm_tracks WHERE enabled = 1 ORDER BY "order", name COLLATE NOCASE');
  }

  /** 上游 SELECT COUNT(*) FROM bgm_tracks */
  async count(): Promise<number> {
    return this.scalar('SELECT COUNT(*) FROM bgm_tracks');
  }

  /** 上游 WHERE name = :name LIMIT 1 */
  async getByName(name: string): Promise<BgmTrackEntity | null> {
    const list: BgmTrackEntity[] = await this.queryTracks('SELECT ' + TRACK_COLUMNS
      + ' FROM bgm_tracks WHERE name = ? LIMIT 1', [name]);
    return list.length > 0 ? list[0] : null;
  }

  /** 上游 WHERE id = :id LIMIT 1 */
  async getTrack(id: string): Promise<BgmTrackEntity | null> {
    const list: BgmTrackEntity[] = await this.queryTracks('SELECT ' + TRACK_COLUMNS
      + ' FROM bgm_tracks WHERE id = ? LIMIT 1', [id]);
    return list.length > 0 ? list[0] : null;
  }

  /** 上游 @Insert(onConflict = REPLACE) */
  async insert(track: BgmTrackEntity): Promise<void> {
    await this.store.executeSql(
      'INSERT OR REPLACE INTO bgm_tracks(' + TRACK_COLUMNS + ') VALUES(?,?,?,?,?,?,?,?,?,?)',
      BgmPoolDaoImpl.trackArgs(track));
  }

  /** 上游 @Update */
  async update(track: BgmTrackEntity): Promise<void> {
    await this.store.executeSql(
      'UPDATE bgm_tracks SET name = ?, path = ?, durationMs = ?, sizeBytes = ?, "order" = ?,'
      + ' enabled = ?, volume = ?, createdAt = ?, updatedAt = ? WHERE id = ?',
      [track.name, track.path, track.durationMs, track.sizeBytes, track.order, track.enabled ? 1 : 0,
        track.volume, track.createdAt, track.updatedAt, track.id]);
  }

  /** 上游 UPDATE bgm_tracks SET enabled, updatedAt WHERE id */
  async setEnabled(id: string, enabled: boolean, now: number): Promise<void> {
    await this.store.executeSql('UPDATE bgm_tracks SET enabled = ?, updatedAt = ? WHERE id = ?',
      [enabled ? 1 : 0, now, id]);
  }

  /** 上游 UPDATE bgm_tracks SET order WHERE id（不改 updatedAt） */
  async setOrder(id: string, order: number): Promise<void> {
    await this.store.executeSql('UPDATE bgm_tracks SET "order" = ? WHERE id = ?', [order, id]);
  }

  /** 上游 UPDATE bgm_tracks SET volume, updatedAt WHERE id */
  async setVolume(id: string, volume: number, now: number): Promise<void> {
    await this.store.executeSql('UPDATE bgm_tracks SET volume = ?, updatedAt = ? WHERE id = ?',
      [volume, now, id]);
  }

  /** 上游 UPDATE bgm_tracks SET name, updatedAt WHERE id */
  async setName(id: string, name: string, now: number): Promise<void> {
    await this.store.executeSql('UPDATE bgm_tracks SET name = ?, updatedAt = ? WHERE id = ?',
      [name, now, id]);
  }

  /** 上游：这条配乐所在的全部池名（JOIN bgm_pool_members） */
  async getPoolNamesOfTrack(trackId: string): Promise<string[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(
      'SELECT p.name FROM bgm_pools p JOIN bgm_pool_members m ON m.poolId = p.id WHERE m.trackId = ?',
      [trackId]);
    const names: string[] = [];
    try {
      while (rs.goToNextRow()) {
        names.push(rs.getString(rs.getColumnIndex('name')));
      }
    } finally {
      rs.close();
    }
    return names;
  }

  /** 上游 @Delete（按主键 id 删） */
  async delete(track: BgmTrackEntity): Promise<void> {
    await this.store.executeSql('DELETE FROM bgm_tracks WHERE id = ?', [track.id]);
  }

  /** 上游 ORDER BY groupId, order, name COLLATE NOCASE */
  async getPools(): Promise<BgmPoolEntity[]> {
    return this.queryPools('SELECT ' + POOL_COLUMNS
      + ' FROM bgm_pools ORDER BY groupId, "order", name COLLATE NOCASE');
  }

  /** 上游 WHERE id = :id LIMIT 1 */
  async getPool(id: string): Promise<BgmPoolEntity | null> {
    const list: BgmPoolEntity[] = await this.queryPools('SELECT ' + POOL_COLUMNS
      + ' FROM bgm_pools WHERE id = ? LIMIT 1', [id]);
    return list.length > 0 ? list[0] : null;
  }

  /** 上游 WHERE name = :name LIMIT 1 */
  async getPoolByName(name: string): Promise<BgmPoolEntity | null> {
    const list: BgmPoolEntity[] = await this.queryPools('SELECT ' + POOL_COLUMNS
      + ' FROM bgm_pools WHERE name = ? LIMIT 1', [name]);
    return list.length > 0 ? list[0] : null;
  }

  /** 上游 @Insert(onConflict = REPLACE) */
  async insertPool(pool: BgmPoolEntity): Promise<void> {
    await this.store.executeSql(
      'INSERT OR REPLACE INTO bgm_pools(' + POOL_COLUMNS + ') VALUES(?,?,?,?,?,?,?)',
      [pool.id, pool.name, pool.groupId, pool.order, pool.enabled ? 1 : 0, pool.createdAt, pool.updatedAt]);
  }

  /** 上游 @Update */
  async updatePool(pool: BgmPoolEntity): Promise<void> {
    await this.store.executeSql(
      'UPDATE bgm_pools SET name = ?, groupId = ?, "order" = ?, enabled = ?, createdAt = ?, updatedAt = ?'
      + ' WHERE id = ?',
      [pool.name, pool.groupId, pool.order, pool.enabled ? 1 : 0, pool.createdAt, pool.updatedAt, pool.id]);
  }

  /** 上游 @Update 批量 */
  async updatePools(pools: BgmPoolEntity[]): Promise<void> {
    for (let i: number = 0; i < pools.length; i++) {
      await this.updatePool(pools[i]);
    }
  }

  /** 上游 DELETE FROM bgm_pools WHERE id = :id */
  async deletePoolById(id: string): Promise<void> {
    await this.store.executeSql('DELETE FROM bgm_pools WHERE id = ?', [id]);
  }

  /** 上游 UPDATE bgm_pools SET groupId, order, updatedAt WHERE id */
  async setPoolSlot(id: string, groupId: string, order: number, now: number): Promise<void> {
    await this.store.executeSql(
      'UPDATE bgm_pools SET groupId = ?, "order" = ?, updatedAt = ? WHERE id = ?', [groupId, order, now, id]);
  }

  /** 上游 SELECT * FROM bgm_pool_members（全表） */
  async getAllMembers(): Promise<BgmPoolMember[]> {
    return this.queryMembers('SELECT ' + MEMBER_COLUMNS + ' FROM bgm_pool_members');
  }

  /** 上游 WHERE poolId = :poolId */
  async getMembers(poolId: string): Promise<BgmPoolMember[]> {
    return this.queryMembers('SELECT ' + MEMBER_COLUMNS + ' FROM bgm_pool_members WHERE poolId = ?', [poolId]);
  }

  /** 上游 @Insert(onConflict = IGNORE) 批量 */
  async insertMembers(members: BgmPoolMember[]): Promise<void> {
    for (let i: number = 0; i < members.length; i++) {
      await this.store.executeSql('INSERT OR IGNORE INTO bgm_pool_members(' + MEMBER_COLUMNS + ') VALUES(?,?,?)',
        [members[i].poolId, members[i].trackId, members[i].enabled ? 1 : 0]);
    }
  }

  /** 上游 DELETE ... WHERE poolId AND trackId IN (:trackIds) */
  async removeMembers(poolId: string, trackIds: string[]): Promise<void> {
    if (trackIds.length === 0) {
      return;
    }
    const marks: string = trackIds.map((): string => '?').join(', ');
    const args: Array<relationalStore.ValueType> = [poolId];
    for (let i: number = 0; i < trackIds.length; i++) {
      args.push(trackIds[i]);
    }
    await this.store.executeSql('DELETE FROM bgm_pool_members WHERE poolId = ? AND trackId IN (' + marks + ')', args);
  }

  /** 上游 DELETE ... WHERE poolId */
  async clearMembers(poolId: string): Promise<void> {
    await this.store.executeSql('DELETE FROM bgm_pool_members WHERE poolId = ?', [poolId]);
  }

  /** 上游：配乐从库里删掉后清掉它的归属行（否则池计数「有数没项」） */
  async clearTrackMembership(trackId: string): Promise<void> {
    await this.store.executeSql('DELETE FROM bgm_pool_members WHERE trackId = ?', [trackId]);
  }

  /** 上游 UPDATE bgm_pool_members SET enabled ... */
  async setMemberEnabled(poolId: string, trackId: string, enabled: boolean): Promise<void> {
    await this.store.executeSql(
      'UPDATE bgm_pool_members SET enabled = ? WHERE poolId = ? AND trackId = ?',
      [enabled ? 1 : 0, poolId, trackId]);
  }

  /** 上游 @Transaction setMembers：保留既有成员启用状态，新增成员默认启用 */
  async setMembers(poolId: string, trackIds: Set<string>): Promise<void> {
    await AppDatabase.withTransaction(async (): Promise<void> => {
      const existing: BgmPoolMember[] = await this.getMembers(poolId);
      const current: Set<string> = new Set<string>();
      for (let i: number = 0; i < existing.length; i++) {
        current.add(existing[i].trackId);
      }
      const toRemove: string[] = [];
      current.forEach((trackId: string) => {
        if (!trackIds.has(trackId)) {
          toRemove.push(trackId);
        }
      });
      const added: BgmPoolMember[] = [];
      trackIds.forEach((trackId: string) => {
        if (!current.has(trackId)) {
          const member: BgmPoolMember = new BgmPoolMember();
          member.poolId = poolId;
          member.trackId = trackId;
          member.enabled = true;
          added.push(member);
        }
      });
      if (toRemove.length > 0) {
        await this.removeMembers(poolId, toRemove);
      }
      if (added.length > 0) {
        await this.insertMembers(added);
      }
    });
  }

  /** 上游 ORDER BY parentId, order, name COLLATE NOCASE */
  async getGroups(): Promise<BgmPoolGroupEntity[]> {
    return this.queryGroups('SELECT ' + GROUP_COLUMNS
      + ' FROM bgm_pool_groups ORDER BY parentId, "order", name COLLATE NOCASE');
  }

  /** 上游 WHERE id = :id LIMIT 1 */
  async getGroup(id: string): Promise<BgmPoolGroupEntity | null> {
    const list: BgmPoolGroupEntity[] = await this.queryGroups('SELECT ' + GROUP_COLUMNS
      + ' FROM bgm_pool_groups WHERE id = ? LIMIT 1', [id]);
    return list.length > 0 ? list[0] : null;
  }

  /** 上游 @Insert(onConflict = REPLACE) */
  async insertGroup(group: BgmPoolGroupEntity): Promise<void> {
    await this.store.executeSql(
      'INSERT OR REPLACE INTO bgm_pool_groups(' + GROUP_COLUMNS + ') VALUES(?,?,?,?,?,?,?)',
      [group.id, group.name, group.parentId, group.order, group.enabled ? 1 : 0,
        group.createdAt, group.updatedAt]);
  }

  /** 上游 @Update 批量 */
  async updateGroups(groups: BgmPoolGroupEntity[]): Promise<void> {
    for (let i: number = 0; i < groups.length; i++) {
      const g: BgmPoolGroupEntity = groups[i];
      await this.store.executeSql(
        'UPDATE bgm_pool_groups SET name = ?, parentId = ?, "order" = ?, enabled = ?,'
        + ' createdAt = ?, updatedAt = ? WHERE id = ?',
        [g.name, g.parentId, g.order, g.enabled ? 1 : 0, g.createdAt, g.updatedAt, g.id]);
    }
  }

  /** 上游 DELETE FROM bgm_pool_groups WHERE id = :id */
  async deleteGroupById(id: string): Promise<void> {
    await this.store.executeSql('DELETE FROM bgm_pool_groups WHERE id = ?', [id]);
  }

  /** 上游 UPDATE bgm_pool_groups SET parentId, updatedAt WHERE id */
  async setGroupParent(id: string, parentId: string, now: number): Promise<void> {
    await this.store.executeSql('UPDATE bgm_pool_groups SET parentId = ?, updatedAt = ? WHERE id = ?',
      [parentId, now, id]);
  }

  /** 上游 @Transaction saveSlots（规则同 VoicePoolDao.saveSlots：池按 id 写槽位，分组整表重写） */
  async saveSlots(poolSlots: SlotEntry[], groupSlots: SlotEntry[], now: number): Promise<void> {
    await AppDatabase.withTransaction(async (): Promise<void> => {
      for (let i: number = 0; i < poolSlots.length; i++) {
        const entry: SlotEntry = poolSlots[i];
        await this.setPoolSlot(entry.first, entry.second.first, entry.second.second, now);
      }
      if (groupSlots.length > 0) {
        const groups: BgmPoolGroupEntity[] = await this.getGroups();
        const updated: BgmPoolGroupEntity[] = [];
        for (let i: number = 0; i < groupSlots.length; i++) {
          const entry: SlotEntry = groupSlots[i];
          for (let j: number = 0; j < groups.length; j++) {
            if (groups[j].id === entry.first) {
              const g: BgmPoolGroupEntity = groups[j];
              g.parentId = entry.second.first;
              g.order = entry.second.second;
              g.updatedAt = now;
              updated.push(g);
              break;
            }
          }
        }
        if (updated.length > 0) {
          await this.updateGroups(updated);
        }
      }
    });
  }

  private async scalar(sql: string, args?: Array<relationalStore.ValueType>): Promise<number> {
    const rs: relationalStore.ResultSet = args === undefined
      ? await this.store.querySql(sql) : await this.store.querySql(sql, args);
    let value: number = 0;
    try {
      if (rs.goToFirstRow()) {
        value = rs.getLong(0);
      }
    } finally {
      rs.close();
    }
    return value;
  }

  private async queryTracks(sql: string, args?: Array<relationalStore.ValueType>): Promise<BgmTrackEntity[]> {
    const rs: relationalStore.ResultSet = args === undefined
      ? await this.store.querySql(sql) : await this.store.querySql(sql, args);
    const list: BgmTrackEntity[] = [];
    try {
      while (rs.goToNextRow()) {
        const t: BgmTrackEntity = new BgmTrackEntity();
        t.id = rs.getString(rs.getColumnIndex('id'));
        t.name = rs.getString(rs.getColumnIndex('name'));
        t.path = rs.getString(rs.getColumnIndex('path'));
        t.durationMs = rs.getLong(rs.getColumnIndex('durationMs'));
        t.sizeBytes = rs.getLong(rs.getColumnIndex('sizeBytes'));
        t.order = rs.getLong(rs.getColumnIndex('order'));
        t.enabled = rs.getLong(rs.getColumnIndex('enabled')) === 1;
        t.volume = rs.getDouble(rs.getColumnIndex('volume'));
        t.createdAt = rs.getLong(rs.getColumnIndex('createdAt'));
        t.updatedAt = rs.getLong(rs.getColumnIndex('updatedAt'));
        list.push(t);
      }
    } finally {
      rs.close();
    }
    return list;
  }

  private async queryPools(sql: string, args?: Array<relationalStore.ValueType>): Promise<BgmPoolEntity[]> {
    const rs: relationalStore.ResultSet = args === undefined
      ? await this.store.querySql(sql) : await this.store.querySql(sql, args);
    const list: BgmPoolEntity[] = [];
    try {
      while (rs.goToNextRow()) {
        const p: BgmPoolEntity = new BgmPoolEntity();
        p.id = rs.getString(rs.getColumnIndex('id'));
        p.name = rs.getString(rs.getColumnIndex('name'));
        p.groupId = rs.getString(rs.getColumnIndex('groupId'));
        p.order = rs.getLong(rs.getColumnIndex('order'));
        p.enabled = rs.getLong(rs.getColumnIndex('enabled')) === 1;
        p.createdAt = rs.getLong(rs.getColumnIndex('createdAt'));
        p.updatedAt = rs.getLong(rs.getColumnIndex('updatedAt'));
        list.push(p);
      }
    } finally {
      rs.close();
    }
    return list;
  }

  private async queryMembers(sql: string, args?: Array<relationalStore.ValueType>): Promise<BgmPoolMember[]> {
    const rs: relationalStore.ResultSet = args === undefined
      ? await this.store.querySql(sql) : await this.store.querySql(sql, args);
    const list: BgmPoolMember[] = [];
    try {
      while (rs.goToNextRow()) {
        const m: BgmPoolMember = new BgmPoolMember();
        m.poolId = rs.getString(rs.getColumnIndex('poolId'));
        m.trackId = rs.getString(rs.getColumnIndex('trackId'));
        m.enabled = rs.getLong(rs.getColumnIndex('enabled')) === 1;
        list.push(m);
      }
    } finally {
      rs.close();
    }
    return list;
  }

  private async queryGroups(sql: string, args?: Array<relationalStore.ValueType>): Promise<BgmPoolGroupEntity[]> {
    const rs: relationalStore.ResultSet = args === undefined
      ? await this.store.querySql(sql) : await this.store.querySql(sql, args);
    const list: BgmPoolGroupEntity[] = [];
    try {
      while (rs.goToNextRow()) {
        const g: BgmPoolGroupEntity = new BgmPoolGroupEntity();
        g.id = rs.getString(rs.getColumnIndex('id'));
        g.name = rs.getString(rs.getColumnIndex('name'));
        g.parentId = rs.getString(rs.getColumnIndex('parentId'));
        g.order = rs.getLong(rs.getColumnIndex('order'));
        g.enabled = rs.getLong(rs.getColumnIndex('enabled')) === 1;
        g.createdAt = rs.getLong(rs.getColumnIndex('createdAt'));
        g.updatedAt = rs.getLong(rs.getColumnIndex('updatedAt'));
        list.push(g);
      }
    } finally {
      rs.close();
    }
    return list;
  }

  private static trackArgs(track: BgmTrackEntity): Array<relationalStore.ValueType> {
    return [track.id, track.name, track.path, track.durationMs, track.sizeBytes, track.order,
      track.enabled ? 1 : 0, track.volume, track.createdAt, track.updatedAt];
  }
}
import { relationalStore } from '@kit.ArkData';
import { AppDatabase } from './AppDatabase';
import { VoicePoolEntity } from './entities/VoicePoolEntity';
import { VoicePoolMember } from './entities/VoicePoolMember';
import { VoicePoolGroupEntity } from './entities/VoicePoolGroupEntity';
import { SlotEntry, VoicePoolDao } from './dao/VoicePoolDao';

const POOL_COLUMNS: string = 'id, name, groupId, groupName, "order", enabled, isDefault, createdAt, updatedAt';
const GROUP_COLUMNS: string = 'id, name, parentId, "order", enabled, createdAt, updatedAt';
const MEMBER_COLUMNS: string = 'poolId, voiceId, enabled';

/**
 * voice_pools / voice_pool_members / voice_pool_groups 三表的 RDB 实现 ——
 * 上游 data/dao/VoicePoolDao.kt（126 行，26 个成员）逐项对位。
 *
 * order 是 SQL 关键字，一律按 "order" 引用；排序照抄上游 `ORDER BY groupId, order, name COLLATE NOCASE`。
 * insertIgnore / insertGroupIgnore 用 store.insert + ON_CONFLICT_IGNORE：冲突时返回 -1（与 Room @Insert(IGNORE) 一致），
 * 不能用 executeSql + last_insert_rowid —— IGNORE 不插新行时 last_insert_rowid 会返回上一条的旧值。
 * 两个 @Transaction 默认实现（setMembers / saveSlots）用 AppDatabase.withTransaction 包住。
 */
export class VoicePoolDaoImpl implements VoicePoolDao {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  /** 上游 ORDER BY groupId, order, name COLLATE NOCASE */
  async getAll(): Promise<VoicePoolEntity[]> {
    return this.queryPools('SELECT ' + POOL_COLUMNS + ' FROM voice_pools'
      + ' ORDER BY groupId, "order", name COLLATE NOCASE');
  }

  /** 上游 WHERE enabled = 1，同一排序 */
  async getEnabled(): Promise<VoicePoolEntity[]> {
    return this.queryPools('SELECT ' + POOL_COLUMNS + ' FROM voice_pools WHERE enabled = 1'
      + ' ORDER BY groupId, "order", name COLLATE NOCASE');
  }

  /** 上游 SELECT COUNT(*) FROM voice_pools */
  async count(): Promise<number> {
    return this.scalar('SELECT COUNT(*) FROM voice_pools');
  }

  /** 上游 WHERE name = :name LIMIT 1 */
  async getByName(name: string): Promise<VoicePoolEntity | null> {
    const list: VoicePoolEntity[] = await this.queryPools('SELECT ' + POOL_COLUMNS
      + ' FROM voice_pools WHERE name = ? LIMIT 1', [name]);
    return list.length > 0 ? list[0] : null;
  }

  /** 上游 @Insert(onConflict = IGNORE)：冲突返回 -1，不覆盖既有池 */
  async insertIgnore(pool: VoicePoolEntity): Promise<number> {
    return this.store.insert('voice_pools', VoicePoolDaoImpl.poolValues(pool),
      relationalStore.ConflictResolution.ON_CONFLICT_IGNORE);
  }

  /** 上游 @Insert(onConflict = REPLACE) */
  async insert(pool: VoicePoolEntity): Promise<void> {
    await this.store.executeSql(
      'INSERT OR REPLACE INTO voice_pools(' + POOL_COLUMNS + ') VALUES(?,?,?,?,?,?,?,?,?)',
      VoicePoolDaoImpl.poolArgs(pool));
  }

  /** 上游 @Update */
  async update(pool: VoicePoolEntity): Promise<void> {
    await this.store.executeSql(
      'UPDATE voice_pools SET name = ?, groupId = ?, groupName = ?, "order" = ?, enabled = ?,'
      + ' isDefault = ?, createdAt = ?, updatedAt = ? WHERE id = ?',
      [pool.name, pool.groupId, pool.groupName, pool.order, pool.enabled ? 1 : 0,
        pool.isDefault ? 1 : 0, pool.createdAt, pool.updatedAt, pool.id]);
  }

  /** 上游 DELETE FROM voice_pools WHERE id = :id */
  async deleteById(id: string): Promise<void> {
    await this.store.executeSql('DELETE FROM voice_pools WHERE id = ?', [id]);
  }

  /** 上游 SELECT * FROM voice_pool_members（全表，不排序） */
  async getAllMembers(): Promise<VoicePoolMember[]> {
    return this.queryMembers('SELECT ' + MEMBER_COLUMNS + ' FROM voice_pool_members');
  }

  /** 上游 WHERE poolId = :poolId */
  async getMembers(poolId: string): Promise<VoicePoolMember[]> {
    return this.queryMembers('SELECT ' + MEMBER_COLUMNS + ' FROM voice_pool_members WHERE poolId = ?', [poolId]);
  }

  /** 上游 @Insert(onConflict = IGNORE) 批量：逐条插入，冲突跳过 */
  async insertMembers(members: VoicePoolMember[]): Promise<void> {
    for (let i: number = 0; i < members.length; i++) {
      await this.store.executeSql('INSERT OR IGNORE INTO voice_pool_members(' + MEMBER_COLUMNS + ') VALUES(?,?,?)',
        [members[i].poolId, members[i].voiceId, members[i].enabled ? 1 : 0]);
    }
  }

  /** 上游 DELETE ... WHERE poolId = :poolId AND voiceId IN (:voiceIds) */
  async removeMembers(poolId: string, voiceIds: string[]): Promise<void> {
    if (voiceIds.length === 0) {
      return;
    }
    const marks: string = voiceIds.map((): string => '?').join(', ');
    const args: Array<relationalStore.ValueType> = [poolId];
    for (let i: number = 0; i < voiceIds.length; i++) {
      args.push(voiceIds[i]);
    }
    await this.store.executeSql('DELETE FROM voice_pool_members WHERE poolId = ? AND voiceId IN (' + marks + ')', args);
  }

  /** 上游 DELETE ... WHERE poolId = :poolId */
  async clearMembers(poolId: string): Promise<void> {
    await this.store.executeSql('DELETE FROM voice_pool_members WHERE poolId = ?', [poolId]);
  }

  /** 上游 UPDATE voice_pool_members SET enabled = :enabled ... */
  async setMemberEnabled(poolId: string, voiceId: string, enabled: boolean): Promise<void> {
    await this.store.executeSql(
      'UPDATE voice_pool_members SET enabled = ? WHERE poolId = ? AND voiceId = ?',
      [enabled ? 1 : 0, poolId, voiceId]);
  }

  /**
   * 上游 @Transaction setMembers：保留既有成员启用状态，新增成员默认启用。
   * 步骤照抄：current → toAdd = voiceIds - current、toRemove = current - voiceIds → removeMembers → insertMembers(toAdd)。
   */
  async setMembers(poolId: string, voiceIds: Set<string>): Promise<void> {
    await AppDatabase.withTransaction(async (): Promise<void> => {
      const existing: VoicePoolMember[] = await this.getMembers(poolId);
      const current: Set<string> = new Set<string>();
      for (let i: number = 0; i < existing.length; i++) {
        current.add(existing[i].voiceId);
      }
      const toRemove: string[] = [];
      current.forEach((voiceId: string) => {
        if (!voiceIds.has(voiceId)) {
          toRemove.push(voiceId);
        }
      });
      const toAdd: string[] = [];
      const added: VoicePoolMember[] = [];
      voiceIds.forEach((voiceId: string) => {
        if (!current.has(voiceId)) {
          toAdd.push(voiceId);
          const member: VoicePoolMember = new VoicePoolMember();
          member.poolId = poolId;
          member.voiceId = voiceId;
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
  async getGroups(): Promise<VoicePoolGroupEntity[]> {
    return this.queryGroups('SELECT ' + GROUP_COLUMNS + ' FROM voice_pool_groups'
      + ' ORDER BY parentId, "order", name COLLATE NOCASE');
  }

  /** 上游 WHERE id = :id LIMIT 1 */
  async getGroup(id: string): Promise<VoicePoolGroupEntity | null> {
    const list: VoicePoolGroupEntity[] = await this.queryGroups('SELECT ' + GROUP_COLUMNS
      + ' FROM voice_pool_groups WHERE id = ? LIMIT 1', [id]);
    return list.length > 0 ? list[0] : null;
  }

  /** 上游 SELECT COUNT(*) FROM voice_pool_groups WHERE parentId = :parentId */
  async countChildren(parentId: string): Promise<number> {
    return this.scalar('SELECT COUNT(*) FROM voice_pool_groups WHERE parentId = ?', [parentId]);
  }

  /** 上游 @Insert(onConflict = IGNORE)：冲突返回 -1 */
  async insertGroupIgnore(group: VoicePoolGroupEntity): Promise<number> {
    return this.store.insert('voice_pool_groups', VoicePoolDaoImpl.groupValues(group),
      relationalStore.ConflictResolution.ON_CONFLICT_IGNORE);
  }

  /** 上游 @Insert(onConflict = REPLACE) */
  async insertGroup(group: VoicePoolGroupEntity): Promise<void> {
    await this.store.executeSql(
      'INSERT OR REPLACE INTO voice_pool_groups(' + GROUP_COLUMNS + ') VALUES(?,?,?,?,?,?,?)',
      [group.id, group.name, group.parentId, group.order, group.enabled ? 1 : 0,
        group.createdAt, group.updatedAt]);
  }

  /** 上游 @Update 批量 */
  async updateGroups(groups: VoicePoolGroupEntity[]): Promise<void> {
    for (let i: number = 0; i < groups.length; i++) {
      const g: VoicePoolGroupEntity = groups[i];
      await this.store.executeSql(
        'UPDATE voice_pool_groups SET name = ?, parentId = ?, "order" = ?, enabled = ?,'
        + ' createdAt = ?, updatedAt = ? WHERE id = ?',
        [g.name, g.parentId, g.order, g.enabled ? 1 : 0, g.createdAt, g.updatedAt, g.id]);
    }
  }

  /** 上游 DELETE FROM voice_pool_groups WHERE id = :id */
  async deleteGroupById(id: string): Promise<void> {
    await this.store.executeSql('DELETE FROM voice_pool_groups WHERE id = ?', [id]);
  }

  /** 上游 UPDATE voice_pool_groups SET parentId = :parentId, updatedAt = :now WHERE id = :id */
  async setGroupParent(id: string, parentId: string, now: number): Promise<void> {
    await this.store.executeSql('UPDATE voice_pool_groups SET parentId = ?, updatedAt = ? WHERE id = ?',
      [parentId, now, id]);
  }

  /** 上游 UPDATE voice_pools SET groupId = :groupId, order = :order, updatedAt = :now WHERE id = :id */
  async setPoolSlot(id: string, groupId: string, order: number, now: number): Promise<void> {
    await this.store.executeSql('UPDATE voice_pools SET groupId = ?, "order" = ?, updatedAt = ? WHERE id = ?',
      [groupId, order, now, id]);
  }

  /** 上游 @Update 批量 */
  async updatePools(pools: VoicePoolEntity[]): Promise<void> {
    for (let i: number = 0; i < pools.length; i++) {
      await this.update(pools[i]);
    }
  }

  /**
   * 上游 @Transaction saveSlots：先逐条 setPoolSlot，再按 id 取出现有分组、用 copy(parentId/order/updatedAt)
   * 全量 updateGroups。SlotEntry.first = 行 id，SlotEntry.second = SlotTarget(first = 目标父/分组, second = 顺序)。
   */
  async saveSlots(poolSlots: SlotEntry[], groupSlots: SlotEntry[], now: number): Promise<void> {
    await AppDatabase.withTransaction(async (): Promise<void> => {
      for (let i: number = 0; i < poolSlots.length; i++) {
        const entry: SlotEntry = poolSlots[i];
        await this.setPoolSlot(entry.first, entry.second.first, entry.second.second, now);
      }
      if (groupSlots.length > 0) {
        const groups: VoicePoolGroupEntity[] = await this.getGroups();
        const updated: VoicePoolGroupEntity[] = [];
        for (let i: number = 0; i < groupSlots.length; i++) {
          const entry: SlotEntry = groupSlots[i];
          for (let j: number = 0; j < groups.length; j++) {
            if (groups[j].id === entry.first) {
              const g: VoicePoolGroupEntity = groups[j];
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

  private async queryPools(sql: string, args?: Array<relationalStore.ValueType>): Promise<VoicePoolEntity[]> {
    const rs: relationalStore.ResultSet = args === undefined
      ? await this.store.querySql(sql) : await this.store.querySql(sql, args);
    const list: VoicePoolEntity[] = [];
    try {
      while (rs.goToNextRow()) {
        const p: VoicePoolEntity = new VoicePoolEntity();
        p.id = rs.getString(rs.getColumnIndex('id'));
        p.name = rs.getString(rs.getColumnIndex('name'));
        p.groupId = rs.getString(rs.getColumnIndex('groupId'));
        p.groupName = rs.getString(rs.getColumnIndex('groupName'));
        p.order = rs.getLong(rs.getColumnIndex('order'));
        p.enabled = rs.getLong(rs.getColumnIndex('enabled')) === 1;
        p.isDefault = rs.getLong(rs.getColumnIndex('isDefault')) === 1;
        p.createdAt = rs.getLong(rs.getColumnIndex('createdAt'));
        p.updatedAt = rs.getLong(rs.getColumnIndex('updatedAt'));
        list.push(p);
      }
    } finally {
      rs.close();
    }
    return list;
  }

  private async queryMembers(sql: string, args?: Array<relationalStore.ValueType>): Promise<VoicePoolMember[]> {
    const rs: relationalStore.ResultSet = args === undefined
      ? await this.store.querySql(sql) : await this.store.querySql(sql, args);
    const list: VoicePoolMember[] = [];
    try {
      while (rs.goToNextRow()) {
        const m: VoicePoolMember = new VoicePoolMember();
        m.poolId = rs.getString(rs.getColumnIndex('poolId'));
        m.voiceId = rs.getString(rs.getColumnIndex('voiceId'));
        m.enabled = rs.getLong(rs.getColumnIndex('enabled')) === 1;
        list.push(m);
      }
    } finally {
      rs.close();
    }
    return list;
  }

  private async queryGroups(sql: string, args?: Array<relationalStore.ValueType>): Promise<VoicePoolGroupEntity[]> {
    const rs: relationalStore.ResultSet = args === undefined
      ? await this.store.querySql(sql) : await this.store.querySql(sql, args);
    const list: VoicePoolGroupEntity[] = [];
    try {
      while (rs.goToNextRow()) {
        const g: VoicePoolGroupEntity = new VoicePoolGroupEntity();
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

  private static poolValues(pool: VoicePoolEntity): relationalStore.ValuesBucket {
    const values: relationalStore.ValuesBucket = {
      'id': pool.id,
      'name': pool.name,
      'groupId': pool.groupId,
      'groupName': pool.groupName,
      'order': pool.order,
      'enabled': pool.enabled ? 1 : 0,
      'isDefault': pool.isDefault ? 1 : 0,
      'createdAt': pool.createdAt,
      'updatedAt': pool.updatedAt
    };
    return values;
  }

  private static groupValues(group: VoicePoolGroupEntity): relationalStore.ValuesBucket {
    const values: relationalStore.ValuesBucket = {
      'id': group.id,
      'name': group.name,
      'parentId': group.parentId,
      'order': group.order,
      'enabled': group.enabled ? 1 : 0,
      'createdAt': group.createdAt,
      'updatedAt': group.updatedAt
    };
    return values;
  }

  private static poolArgs(pool: VoicePoolEntity): Array<relationalStore.ValueType> {
    return [pool.id, pool.name, pool.groupId, pool.groupName, pool.order, pool.enabled ? 1 : 0,
      pool.isDefault ? 1 : 0, pool.createdAt, pool.updatedAt];
  }
}
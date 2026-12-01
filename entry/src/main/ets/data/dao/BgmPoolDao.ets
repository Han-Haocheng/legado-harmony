import { BgmPoolEntity } from '../entities/BgmPoolEntity';
import { BgmPoolGroupEntity } from '../entities/BgmPoolGroupEntity';
import { BgmPoolMember } from '../entities/BgmPoolMember';
import { BgmTrackEntity } from '../entities/BgmTrackEntity';
import { SlotEntry } from './VoicePoolDao';

/**
 * BgmPoolDao 存储契约 —— 上游 data/dao/BgmPoolDao.kt（169 行，36 个成员）逐项复刻。
 *
 * 形态差异（沿用本端数据层约定，语义不动）：
 *  - 全部 suspend -> async（Promise）；没有 Flow；
 *  - 上游带默认值的参数（setEnabled / setVolume / setName 的 now = System.currentTimeMillis()）
 *    在本端是必填参数，默认值语义由调用侧或实现类补（接口表达不了函数调用默认值）；
 *  - saveSlots 的参数是嵌套 Pair，复用 VoicePoolDao.ets 里同形状的 SlotEntry/SlotTarget
 *    （两个 DAO 的上游签名完全一致，共用一套投影，避免两处定义漂移）；
 *  - setMembers / saveSlots 两个 @Transaction 默认实现只留契约，实现体步骤写在注释里。
 */
export interface BgmPoolDao {
  // ---------- 配乐库（扁平） ----------

  /** 上游 @Query("SELECT * FROM bgm_tracks ORDER BY `order`, name COLLATE NOCASE") */
  getAll(): Promise<BgmTrackEntity[]>;

  /** 上游 @Query("SELECT * FROM bgm_tracks WHERE enabled = 1 ORDER BY `order`, name COLLATE NOCASE") */
  getEnabled(): Promise<BgmTrackEntity[]>;

  /** 上游 @Query("SELECT COUNT(*) FROM bgm_tracks") */
  count(): Promise<number>;

  /** 上游 @Query("SELECT * FROM bgm_tracks WHERE name = :name LIMIT 1") */
  getByName(name: string): Promise<BgmTrackEntity | null>;

  /** 上游 @Query("SELECT * FROM bgm_tracks WHERE id = :id LIMIT 1") */
  getTrack(id: string): Promise<BgmTrackEntity | null>;

  /** 上游 @Insert(onConflict = OnConflictStrategy.REPLACE) fun insert(track: BgmTrackEntity) */
  insert(track: BgmTrackEntity): Promise<void>;

  /** 上游 @Update fun update(track: BgmTrackEntity) */
  update(track: BgmTrackEntity): Promise<void>;

  /** 上游 @Query("UPDATE bgm_tracks SET enabled = :enabled, updatedAt = :now WHERE id = :id")；上游 now 默认 System.currentTimeMillis() */
  setEnabled(id: string, enabled: boolean, now: number): Promise<void>;

  /** 上游 @Query("UPDATE bgm_tracks SET `order` = :order WHERE id = :id") */
  setOrder(id: string, order: number): Promise<void>;

  /** 上游 @Query("UPDATE bgm_tracks SET volume = :volume, updatedAt = :now WHERE id = :id")；上游 now 默认 System.currentTimeMillis() */
  setVolume(id: string, volume: number, now: number): Promise<void>;

  /** 上游 @Query("UPDATE bgm_tracks SET name = :name, updatedAt = :now WHERE id = :id")；上游 now 默认 System.currentTimeMillis() */
  setName(id: string, name: string, now: number): Promise<void>;

  /**
   * 上游 @Query("SELECT p.name FROM bgm_pools p JOIN bgm_pool_members m ON m.poolId = p.id
   * WHERE m.trackId = :trackId")
   *
   * 这条配乐所在的全部池名。BgmSceneMark 记的是 poolName + trackName 两个名字而不是 id，
   * 所以改配乐名必须连带把引用它的场景一起改掉，且只能限在这些池里（别的池可能有同名项）。
   * 消费方：BgmPoolStore.renameTrack。
   */
  getPoolNamesOfTrack(trackId: string): Promise<string[]>;

  /** 上游 @Delete fun delete(track: BgmTrackEntity) */
  delete(track: BgmTrackEntity): Promise<void>;

  // ---------- 池 ----------

  /** 上游 @Query("SELECT * FROM bgm_pools ORDER BY groupId, `order`, name COLLATE NOCASE") */
  getPools(): Promise<BgmPoolEntity[]>;

  /** 上游 @Query("SELECT * FROM bgm_pools WHERE id = :id LIMIT 1") */
  getPool(id: string): Promise<BgmPoolEntity | null>;

  /** 上游 @Query("SELECT * FROM bgm_pools WHERE name = :name LIMIT 1") */
  getPoolByName(name: string): Promise<BgmPoolEntity | null>;

  /** 上游 @Insert(onConflict = OnConflictStrategy.REPLACE) fun insertPool(pool: BgmPoolEntity) */
  insertPool(pool: BgmPoolEntity): Promise<void>;

  /** 上游 @Update fun updatePool(pool: BgmPoolEntity) */
  updatePool(pool: BgmPoolEntity): Promise<void>;

  /** 上游 @Update fun updatePools(pools: List<BgmPoolEntity>) */
  updatePools(pools: BgmPoolEntity[]): Promise<void>;

  /** 上游 @Query("DELETE FROM bgm_pools WHERE id = :id") */
  deletePoolById(id: string): Promise<void>;

  /** 上游 @Query("UPDATE bgm_pools SET groupId = :groupId, `order` = :order, updatedAt = :now WHERE id = :id") */
  setPoolSlot(id: string, groupId: string, order: number, now: number): Promise<void>;

  // ---------- 池内成员 ----------

  /** 上游 @Query("SELECT * FROM bgm_pool_members") */
  getAllMembers(): Promise<BgmPoolMember[]>;

  /** 上游 @Query("SELECT * FROM bgm_pool_members WHERE poolId = :poolId") */
  getMembers(poolId: string): Promise<BgmPoolMember[]>;

  /** 上游 @Insert(onConflict = OnConflictStrategy.IGNORE) fun insertMembers(members: List<BgmPoolMember>) */
  insertMembers(members: BgmPoolMember[]): Promise<void>;

  /** 上游 @Query("DELETE FROM bgm_pool_members WHERE poolId = :poolId AND trackId IN (:trackIds)") */
  removeMembers(poolId: string, trackIds: string[]): Promise<void>;

  /** 上游 @Query("DELETE FROM bgm_pool_members WHERE poolId = :poolId") */
  clearMembers(poolId: string): Promise<void>;

  /** 上游 @Query("DELETE FROM bgm_pool_members WHERE trackId = :trackId")；配乐删库后清归属行，否则池计数「有数没项」 */
  clearTrackMembership(trackId: string): Promise<void>;

  /** 上游 @Query("UPDATE bgm_pool_members SET enabled = :enabled WHERE poolId = :poolId AND trackId = :trackId") */
  setMemberEnabled(poolId: string, trackId: string, enabled: boolean): Promise<void>;

  /**
   * 上游 @Transaction 默认实现（成员全量替换，保留既有成员启用状态、新成员默认启用）：
   *   current = getMembers(poolId).map{it.trackId}.toSet()
   *   toAdd = trackIds - current; toRemove = current - trackIds
   *   toRemove 非空 -> removeMembers(poolId, toRemove.toList())
   *   toAdd 非空 -> insertMembers(toAdd.map{ BgmPoolMember(poolId, it) })
   */
  setMembers(poolId: string, trackIds: Set<string>): Promise<void>;

  // ---------- 分组（可嵌套） ----------

  /** 上游 @Query("SELECT * FROM bgm_pool_groups ORDER BY parentId, `order`, name COLLATE NOCASE") */
  getGroups(): Promise<BgmPoolGroupEntity[]>;

  /** 上游 @Query("SELECT * FROM bgm_pool_groups WHERE id = :id LIMIT 1") */
  getGroup(id: string): Promise<BgmPoolGroupEntity | null>;

  /** 上游 @Insert(onConflict = OnConflictStrategy.REPLACE) fun insertGroup(group: BgmPoolGroupEntity) */
  insertGroup(group: BgmPoolGroupEntity): Promise<void>;

  /** 上游 @Update fun updateGroups(groups: List<BgmPoolGroupEntity>) */
  updateGroups(groups: BgmPoolGroupEntity[]): Promise<void>;

  /** 上游 @Query("DELETE FROM bgm_pool_groups WHERE id = :id") */
  deleteGroupById(id: string): Promise<void>;

  /** 上游 @Query("UPDATE bgm_pool_groups SET parentId = :parentId, updatedAt = :now WHERE id = :id") */
  setGroupParent(id: string, parentId: string, now: number): Promise<void>;

  /**
   * 上游 @Transaction 默认实现（一次拖动结束后的整表回写；与 VoicePoolDao.saveSlots 同规则）：
   *   poolSlots.forEach { (id, slot) -> setPoolSlot(id, slot.first, slot.second, now) }
   *   groupSlots 非空 -> groups = getGroups().associateBy{it.id};
   *     updateGroups(groupSlots.mapNotNull { (id, slot) -> groups[id]?.copy(parentId = slot.first, order = slot.second, updatedAt = now) })
   * 只重算被拖那行的父级由调用方负责。
   */
  saveSlots(poolSlots: SlotEntry[], groupSlots: SlotEntry[], now: number): Promise<void>;
}

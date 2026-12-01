import { VoicePoolEntity } from '../entities/VoicePoolEntity';
import { VoicePoolGroupEntity } from '../entities/VoicePoolGroupEntity';
import { VoicePoolMember } from '../entities/VoicePoolMember';

/**
 * VoicePoolDao 存储契约 —— 上游 data/dao/VoicePoolDao.kt（126 行，26 个成员）逐项复刻。
 *
 * 形态差异（沿用本端数据层约定，语义不动）：
 *  - 全部 suspend -> async（Promise）；没有 Flow；
 *  - 插入返回的 Long（rowId）-> number；
 *  - 上游 saveSlots 的参数是嵌套 Pair<String, Pair<String, Int>>，本端没有 Pair，
 *    用同形状的 SlotEntry / SlotTarget（first/second）投影，字段名照抄，调用侧一一对应；
 *  - 三个 @Transaction 默认实现（setMembers / saveSlots + 各自的辅助）只保留契约，
 *    实现体的步骤写在注释里，由实现类照抄。
 */
export interface VoicePoolDao {
  /** 上游 @Query("SELECT * FROM voice_pools ORDER BY groupId, `order`, name COLLATE NOCASE") */
  getAll(): Promise<VoicePoolEntity[]>;

  /** 上游 @Query("SELECT * FROM voice_pools WHERE enabled = 1 ORDER BY groupId, `order`, name COLLATE NOCASE") */
  getEnabled(): Promise<VoicePoolEntity[]>;

  /** 上游 @Query("SELECT COUNT(*) FROM voice_pools") */
  count(): Promise<number>;

  /** 上游 @Query("SELECT * FROM voice_pools WHERE name = :name LIMIT 1") */
  getByName(name: string): Promise<VoicePoolEntity | null>;

  /** 上游 @Insert(onConflict = OnConflictStrategy.IGNORE) fun insertIgnore(pool: VoicePoolEntity): Long */
  insertIgnore(pool: VoicePoolEntity): Promise<number>;

  /** 上游 @Insert(onConflict = OnConflictStrategy.REPLACE) fun insert(pool: VoicePoolEntity) */
  insert(pool: VoicePoolEntity): Promise<void>;

  /** 上游 @Update fun update(pool: VoicePoolEntity) */
  update(pool: VoicePoolEntity): Promise<void>;

  /** 上游 @Query("DELETE FROM voice_pools WHERE id = :id") */
  deleteById(id: string): Promise<void>;

  /** 上游 @Query("SELECT * FROM voice_pool_members") */
  getAllMembers(): Promise<VoicePoolMember[]>;

  /** 上游 @Query("SELECT * FROM voice_pool_members WHERE poolId = :poolId") */
  getMembers(poolId: string): Promise<VoicePoolMember[]>;

  /** 上游 @Insert(onConflict = OnConflictStrategy.IGNORE) fun insertMembers(members: List<VoicePoolMember>) */
  insertMembers(members: VoicePoolMember[]): Promise<void>;

  /** 上游 @Query("DELETE FROM voice_pool_members WHERE poolId = :poolId AND voiceId IN (:voiceIds)") */
  removeMembers(poolId: string, voiceIds: string[]): Promise<void>;

  /** 上游 @Query("DELETE FROM voice_pool_members WHERE poolId = :poolId") */
  clearMembers(poolId: string): Promise<void>;

  /** 上游 @Query("UPDATE voice_pool_members SET enabled = :enabled WHERE poolId = :poolId AND voiceId = :voiceId") */
  setMemberEnabled(poolId: string, voiceId: string, enabled: boolean): Promise<void>;

  /**
   * 上游 @Transaction 默认实现（成员全量替换，保留既有成员的启用状态、新成员默认启用）：
   *   current = getMembers(poolId).map{it.voiceId}.toSet()
   *   toAdd = voiceIds - current; toRemove = current - voiceIds
   *   toRemove 非空 -> removeMembers(poolId, toRemove.toList())
   *   toAdd 非空 -> insertMembers(toAdd.map{ VoicePoolMember(poolId, it) })
   */
  setMembers(poolId: string, voiceIds: Set<string>): Promise<void>;

  /** 上游 @Query("SELECT * FROM voice_pool_groups ORDER BY parentId, `order`, name COLLATE NOCASE") */
  getGroups(): Promise<VoicePoolGroupEntity[]>;

  /** 上游 @Query("SELECT * FROM voice_pool_groups WHERE id = :id LIMIT 1") */
  getGroup(id: string): Promise<VoicePoolGroupEntity | null>;

  /** 上游 @Query("SELECT COUNT(*) FROM voice_pool_groups WHERE parentId = :parentId") */
  countChildren(parentId: string): Promise<number>;

  /** 上游 @Insert(onConflict = OnConflictStrategy.IGNORE) fun insertGroupIgnore(group: VoicePoolGroupEntity): Long */
  insertGroupIgnore(group: VoicePoolGroupEntity): Promise<number>;

  /** 上游 @Insert(onConflict = OnConflictStrategy.REPLACE) fun insertGroup(group: VoicePoolGroupEntity) */
  insertGroup(group: VoicePoolGroupEntity): Promise<void>;

  /** 上游 @Update fun updateGroups(groups: List<VoicePoolGroupEntity>) */
  updateGroups(groups: VoicePoolGroupEntity[]): Promise<void>;

  /** 上游 @Query("DELETE FROM voice_pool_groups WHERE id = :id") */
  deleteGroupById(id: string): Promise<void>;

  /** 上游 @Query("UPDATE voice_pool_groups SET parentId = :parentId, updatedAt = :now WHERE id = :id") */
  setGroupParent(id: string, parentId: string, now: number): Promise<void>;

  /** 上游 @Query("UPDATE voice_pools SET groupId = :groupId, `order` = :order, updatedAt = :now WHERE id = :id") */
  setPoolSlot(id: string, groupId: string, order: number, now: number): Promise<void>;

  /** 上游 @Update fun updatePools(pools: List<VoicePoolEntity>) */
  updatePools(pools: VoicePoolEntity[]): Promise<void>;

  /**
   * 上游 @Transaction 默认实现（一次拖动结束后的整表回写）：
   *   poolSlots.forEach { (id, slot) -> setPoolSlot(id, slot.first, slot.second, now) }
   *   groupSlots 非空 -> groups = getGroups().associateBy{it.id};
   *     updateGroups(groupSlots.mapNotNull { (id, slot) -> groups[id]?.copy(parentId = slot.first, order = slot.second, updatedAt = now) })
   * 兼容字段 voice_pools.groupName 由 VoicePoolStore 在事务外刷新（不在本 DAO）。
   */
  saveSlots(poolSlots: SlotEntry[], groupSlots: SlotEntry[], now: number): Promise<void>;
}

/** 上游 kotlin.Pair 的内层投影：（分组/父级 id, 顺序号） */
export class SlotTarget {
  readonly first: string;
  readonly second: number;

  constructor(first: string, second: number) {
    this.first = first;
    this.second = second;
  }
}

/** 上游 List<Pair<String, Pair<String, Int>>> 的外层投影：（池/分组 id, 目标槽位） */
export class SlotEntry {
  readonly first: string;
  readonly second: SlotTarget;

  constructor(first: string, second: SlotTarget) {
    this.first = first;
    this.second = second;
  }
}

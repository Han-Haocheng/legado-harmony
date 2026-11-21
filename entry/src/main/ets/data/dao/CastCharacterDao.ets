import { CastCharacter } from '../entities/CastCharacter';

/**
 * CastCharacterDao 存储契约 —— 上游 data/dao/CastCharacterDao.kt（10 个方法）逐方法复刻。
 * 上游是 Room 的同步 / Flow 形态，本端统一 Promise；方法注释保留上游 @Query 原文。
 */
export interface CastCharacterDao {
  /** 上游 Query： SELECT * FROM cast_characters WHERE bookUrl = :bookUrl ORDER BY name COLLATE NOCASE, updatedAt ；返回 List<CastCharacter> */
  getByBook(bookUrl: string): Promise<CastCharacter[]>;
  /** 上游 Query：SELECT * FROM cast_characters WHERE id = :id；返回 CastCharacter? */
  getById(id: string): Promise<CastCharacter | null>;
  /** 上游 Query：SELECT * FROM cast_characters WHERE bookUrl = :bookUrl AND name = :name；返回 List<CastCharacter> */
  getByName(bookUrl: string, name: string): Promise<CastCharacter[]>;
  /** 上游 Query：SELECT * FROM cast_characters ORDER BY name COLLATE NOCASE；返回 List<CastCharacter> */
  getAllGlobal(): Promise<CastCharacter[]>;
  /** 上游 Query：SELECT bubbleRuleJson FROM cast_characters WHERE bubbleRuleJson <> ''；返回 List<String> */
  getBubbleRefs(): Promise<string[]>;
  /** 上游 Query： SELECT * FROM cast_characters WHERE bookUrl = :bookUrl AND name = :name AND poolLabel = :poolLabel ；返回 CastCharacter? */
  getByNameAndPool(bookUrl: string, name: string, poolLabel: string): Promise<CastCharacter | null>;
  /** 上游 Insert；返回 Long */
  insertIgnore(character: CastCharacter): Promise<number>;
  /** 上游 Update；返回 Unit */
  update(character: CastCharacter): Promise<void>;
  /** 上游 Query：UPDATE cast_characters SET sortOrder = :sortOrder WHERE id = :id；返回 Unit */
  setSortOrder(id: string, sortOrder: number): Promise<void>;
  /** 上游 Query：DELETE FROM cast_characters WHERE id = :id；返回 Unit */
  delete(id: string): Promise<void>;
}

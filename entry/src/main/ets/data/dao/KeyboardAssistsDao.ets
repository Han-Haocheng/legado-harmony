import { KeyboardAssist } from '../entities/KeyboardAssist';

/**
 * KeyboardAssistsDao 存储契约 —— 上游 data/dao/KeyboardAssistsDao.kt（5 个方法）逐方法复刻。
 * 上游是 Room 的同步 / Flow 形态，本端统一 Promise；方法注释保留上游 @Query 原文。
 */
export interface KeyboardAssistsDao {
  /** 上游 Query：select * from keyboardAssists where type = :type order by serialNo；返回 List<KeyboardAssist> */
  getByType(type: number): Promise<KeyboardAssist[]>;
  /** 上游 Query：select * from keyboardAssists where type = :type order by serialNo；返回 Flow<List<KeyboardAssist>> */
  flowByType(type: number): Promise<KeyboardAssist[]>;
  /** 上游 Insert；返回 Unit */
  insert(keyboardAssist: KeyboardAssist): Promise<void>;
  /** 上游 Update；返回 Unit */
  update(keyboardAssist: KeyboardAssist): Promise<void>;
  /** 上游 Delete；返回 Unit */
  delete(keyboardAssist: KeyboardAssist): Promise<void>;
}

import { TxtTocRule } from '../entities/TxtTocRule';

/** TXT 分章规则存储契约 */
export interface TxtTocRuleRepository {
  /** 全部规则，按 serialNumber 升序 */
  queryAll(): Promise<TxtTocRule[]>;
  insert(rule: TxtTocRule): Promise<void>;
  /** 只切开关，避免整行重写 */
  setEnabled(id: number, enable: boolean): Promise<void>;
  delete(id: number): Promise<void>;
  deleteAll(): Promise<void>;
}

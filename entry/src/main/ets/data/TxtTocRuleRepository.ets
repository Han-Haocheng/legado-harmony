import { TxtTocRule } from '../model/TxtTocRule';

/** TXT 分章规则存储契约 */
export interface TxtTocRuleRepository {
  /** 全部规则，按 serialNumber 升序 */
  queryAll(): Promise<TxtTocRule[]>;
  insert(rule: TxtTocRule): Promise<void>;
  deleteAll(): Promise<void>;
}

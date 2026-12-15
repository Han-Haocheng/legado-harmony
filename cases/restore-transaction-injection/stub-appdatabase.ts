/**
 * cases/restore-transaction-injection/stub-appdatabase.ts —— data/AppDatabase.withTransaction 的替身。
 *
 * 本 case 在 #29 未修时不被触达（Restore.apply 尚未包事务）。真实修复
 * （AppDatabase.withTransaction 包住整段恢复）合入后，在 replay-plan.json 的 Restore.ets
 * replaces 里增补一条 ["from '../../data/AppDatabase'", "from './stub-appdatabase.ts'"]
 * 本 case 即转绿——判据不用改。替身语义对齐产品 AppDatabase.ets:357-363：
 * 嵌套时复用外层提交/回滚点；块内抛错回滚到 begin 时刻的全表快照并把错误原样透出。
 */
import { store } from './stub-appmodule.ts';

type TRow = Record<string, unknown>;
type TableLike = { rows: TRow[] };
type Snapshot = Array<{ table: TableLike; rows: TRow[] }>;

const allTables = (): Snapshot =>
  (Object.values(store) as TableLike[]).map((table) => ({ table, rows: table.rows.map((r) => ({ ...r })) }));

let depth = 0;
let saved: Snapshot | null = null;

export const AppDatabase = {
  /** 观测用：当前嵌套深度（0 = 不在事务内） */
  nestedDepth(): number {
    return depth;
  },
  async withTransaction<T>(fn: () => Promise<T>): Promise<T> {
    if (depth > 0) {
      return await fn();
    }
    depth += 1;
    saved = allTables();
    try {
      const out = await fn();
      saved = null;
      return out;
    } catch (e) {
      for (const snap of saved ?? []) {
        snap.table.rows = snap.rows;
      }
      saved = null;
      throw e;
    } finally {
      depth -= 1;
    }
  },
};

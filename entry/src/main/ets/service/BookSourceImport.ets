import { BookSource } from '../data/entities/BookSource';
import type { BookSourceJson } from '../data/entities/BookSource';
import type { BookSourceRepository } from '../data/repository/BookSourceRepository';

/** 错误明细最多保留几条：导入 2000+ 源时全量保存没有意义，统计数字才是结论 */
const MAX_ERRORS: number = 20;

/** bookSource.json 的解析结果（纯解析，不碰数据库，可在 Node 里直接跑真实备份） */
export class BookSourceParseResult {
  sources: BookSource[] = [];
  /** JSON 数组里的行数（含被丢弃的） */
  total: number = 0;
  /** bookSourceUrl / bookSourceName 为空被丢弃的行数 */
  skipped: number = 0;
  errors: string[] = [];
}

/** 导入落库统计：新增 / 更新 / 跳过 / 失败 */
export class BookSourceImportResult {
  /** 本次处理的条目数（书源包 = JSON 数组行数；备份 = 解析出的条数） */
  total: number = 0;
  /** 库里原本没有该 bookSourceUrl，本次插入 */
  inserted: number = 0;
  /** 库里已有该 bookSourceUrl，本次整行覆盖 */
  updated: number = 0;
  /** 无效行（缺 URL / 名称）与同批重复 URL */
  skipped: number = 0;
  /** 单条写库抛异常 */
  failed: number = 0;
  errors: string[] = [];

  /** 一行摘要，供 toast / 日志使用（如「新增 12 · 更新 2500」） */
  summary(): string {
    const parts: string[] = [];
    parts.push('新增 ' + this.inserted.toString());
    parts.push('更新 ' + this.updated.toString());
    if (this.skipped > 0) {
      parts.push('跳过 ' + this.skipped.toString());
    }
    if (this.failed > 0) {
      parts.push('失败 ' + this.failed.toString());
    }
    return parts.join(' · ');
  }
}

/**
 * bookSource.json（上游备份格式：对象数组，键名是 Gson 字段名）→ 书源表。
 *
 * 与上游 Web 导入（BookSourceController.saveSources）及备份恢复（Restore.kt）的共同点：
 *   - 按主键 bookSourceUrl 去重：库里已存在则更新，不存在则插入（Room 侧是
 *     @Insert(onConflict = REPLACE)，语义相同）；
 *   - bookSourceUrl 与 bookSourceName 任一为空的行不落库（上游 Web 导入同样要求两者非空）。
 *
 * 与上游 UI 导入（BookSourceViewModel.saveImportedSources）的有意差异：
 *   - 不套用「保留原名称 / 保留原分组 / 保留原启用状态」三个开关，也不保留原 customOrder：
 *     本端还没有导入预览界面，这里按「备份恢复 = 以包内容为准」的整行覆盖语义处理，
 *     与上游 Restore.kt 的 bookSourceDao.insert(*sources) 一致。
 *   - 同一批里出现重复 URL 时只写第一条，后面的记 skipped，避免一次导入里同一行被反复覆盖，
 *     也让「新增 / 更新」统计与文件内容对得上。
 *   - 逐条写入、单条失败不影响后续（失败计数 + 错误明细），不整批回滚：导入规模常在数千条，
 *     单条脏数据（超长字段 / 磁盘错误）不该让整包导入失败。
 */
export class BookSourceImport {
  /**
   * 解析书源包文本。只做「JSON → 模型 + 丢弃无效行」，不碰数据库。
   * JSON 不是数组 / 不是合法 JSON 时抛错（结构性错误，调用方决定怎么提示）；
   * 单行字段缺失是正常情况（Gson 不写 null 字段），按上游实体默认值补齐。
   */
  static parse(text: string): BookSourceParseResult {
    const parsed: Object = JSON.parse(text);
    if (!Array.isArray(parsed)) {
      throw new Error('书源文件不是 JSON 数组');
    }
    const raw: (BookSourceJson | null)[] = parsed as (BookSourceJson | null)[];
    const result = new BookSourceParseResult();
    result.total = raw.length;
    for (let i: number = 0; i < raw.length; i++) {
      const item: BookSourceJson | null = raw[i];
      if (item === undefined || item === null) {
        result.skipped++;
        BookSourceImport.recordError(result.errors, '第 ' + (i + 1).toString() + ' 行不是对象');
        continue;
      }
      const source: BookSource = BookSource.fromJson(item);
      if (!source.isValid()) {
        result.skipped++;
        BookSourceImport.recordError(result.errors,
          '第 ' + (i + 1).toString() + ' 行缺少 bookSourceUrl 或 bookSourceName');
        continue;
      }
      result.sources.push(source);
    }
    return result;
  }

  /**
   * 解析并落库。repo 由调用方传入（pages/Index.ets 传 AppModule.bookSources）：
   * 这里不 import AppModule，纯粹是「模型 + 仓储接口」两个依赖，Node 里可跑真实备份做冒烟。
   */
  static async importText(text: string, repo: BookSourceRepository): Promise<BookSourceImportResult> {
    const parsed: BookSourceParseResult = BookSourceImport.parse(text);
    const result = new BookSourceImportResult();
    result.total = parsed.total;
    result.skipped = parsed.skipped;
    for (const error of parsed.errors) {
      BookSourceImport.recordError(result.errors, error);
    }
    await BookSourceImport.writeList(parsed.sources, repo, result);
    return result;
  }

  /**
   * 已解析出的书源列表落库（备份恢复路径用：help/storage/Restore.ets 的 RestoreDataParser 已经解析过包内 JSON）。
   * 去重 / 覆盖 / 跳过 / 失败语义同 importText。
   */
  static async importList(list: BookSource[], repo: BookSourceRepository): Promise<BookSourceImportResult> {
    const result = new BookSourceImportResult();
    result.total = list.length;
    await BookSourceImport.writeList(list, repo, result);
    return result;
  }

  private static async writeList(
    list: BookSource[],
    repo: BookSourceRepository,
    result: BookSourceImportResult
  ): Promise<void> {
    const seen: Set<string> = new Set<string>();
    for (const source of list) {
      const url: string = source.bookSourceUrl;
      if (!source.isValid()) {
        result.skipped++;
        BookSourceImport.recordError(result.errors, '书源缺少 bookSourceUrl 或 bookSourceName');
        continue;
      }
      if (seen.has(url)) {
        result.skipped++;
        BookSourceImport.recordError(result.errors, '同一批内重复 URL：' + url);
        continue;
      }
      seen.add(url);
      try {
        const inserted: boolean = await repo.upsert(source);
        if (inserted) {
          result.inserted++;
        } else {
          result.updated++;
        }
      } catch (err) {
        result.failed++;
        BookSourceImport.recordError(result.errors, '写入失败 ' + url + '：' + (err as Error).message);
      }
    }
  }

  private static recordError(errors: string[], message: string): void {
    if (errors.length < MAX_ERRORS) {
      errors.push(message);
    }
  }
}

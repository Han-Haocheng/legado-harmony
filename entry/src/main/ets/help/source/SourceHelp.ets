/**
 * 上游：app/src/main/java/io/legado/app/help/source/SourceHelp.kt（175 行）
 *
 * 源管理：getSource / deleteSource / deleteBookSource(s) / deleteBookSourceParts / deleteRssSource(s) /
 * enableSource / insertBookSource / insertRssSource / adjustSortNumber。
 *
 * 平台替换（平台替身，档 4；登记见 docs/known-deviations.md「help 批 H5」）：
 *  - Room 同步 DAO（appDb.bookSourceDao / rssSourceDao / cacheDao，上游同步阻塞）→ 产品 Promise 面：
 *    AppModule.bookSourceDao（BookSourceDao）、AppModule.rssSources（RssRepository，rssSourceDao 未单列）、
 *    AppModule.rssArticle（RssArticleDao）、AppModule.cache（CacheDao）；方法全改 async。
 *    rss 删源：上游 rssSourceDao.delete(key) + rssArticleDao.delete(key) + cacheDao.deleteSourceVariables(key)
 *    → AppModule.rssSources.deleteSourceRow(key)（RssRepository 暴露的 DAO 级删源行端口，替代此前经 deleteByIds 的
 *    回环路径：RssRepositoryImpl.deleteSources/deleteByIds 已委托本类，SourceHelp 不得再回调它）
 *    + AppModule.rssArticle.delete(key) + AppModule.cache.deleteSourceVariables(key)。
 *  - appDb.runInTransaction { ... }（同步）→ AppDatabase.withTransaction(async fn)（产品事务入口，嵌套复用外层）。
 *  - ReadBook.bookSource / AudioPlay.bookSource 全局单例 → 可注入 current-source 钩子（configureCurrentSources）；
 *    产品无 ReadBook 全局、无 AudioPlay 单例实例 → 未注入时跳过这两条快路径，直接查库。
 *  - appCtx.assets.open("18PlusList.txt")（base64 行）→ 可注入资产文本（configure18PlusAsset(assetText)），
 *    未注入 = 空集（等价上游读取失败 catch → emptySet）；失效范围：未注入时 18+ 站点拦截不生效。
 *  - appCtx.toastOnUi(msg) → 可注入 toast 钩子（configureToast）；未注入只记 Logger.warn，不弹 UI。
 *  - Coroutine.async { adjustSortNumber() }（kotlinx 协程）→ 直接启动 Promise 任务（fire-and-forget，不建协程调度器）。
 *  - 上游 getSource / getSource(key, type) 重载 → 单方法可选 type 参数（undefined = 上游无 type 版）。
 *  - 上游 vararg insertRssSource/insertBookSource → 数组参数。
 */
import { SourceType } from '../../constant/SourceType';
import { AppDatabase } from '../../data/AppDatabase';
import { BookSource } from '../../data/entities/BookSource';
import { BookSourcePart } from '../../data/entities/BookSourcePart';
import { RssSource } from '../../data/entities/RssSource';
import { AppCacheManager } from '../CacheManager';
import { SourceConfig } from '../config/SourceConfig';
import { AppModule } from '../../di/AppModule';
import { EncoderUtils } from '../../utils/EncoderUtils';
import { getBaseUrl } from '../../utils/NetworkUtils';
import { splitNotBlank } from '../../utils/StringExtensions';
import { Logger } from '../../utils/AppLog';

export class SourceHelp {
  private static readBookSourceProvider: (() => BookSource | null) | null = null;
  private static audioPlaySourceProvider: (() => BookSource | null) | null = null;
  private static toastHook: ((message: string) => void) | null = null;
  private static plus18Asset: string | null = null;
  private static plus18Set: Set<string> | null = null;

  /** 注入 ReadBook.bookSource / AudioPlay.bookSource 的当前源（上游为全局单例字段）。 */
  static configureCurrentSources(readBookSource: (() => BookSource | null) | null,
    audioPlaySource: (() => BookSource | null) | null): void {
    SourceHelp.readBookSourceProvider = readBookSource;
    SourceHelp.audioPlaySourceProvider = audioPlaySource;
  }

  /** 注入 toast 出口（上游 appCtx.toastOnUi）。 */
  static configureToast(hook: ((message: string) => void) | null): void {
    SourceHelp.toastHook = hook;
  }

  /** 注入 18PlusList.txt 资产文本（每行一个 base64 站点域名；上游 appCtx.assets.open）。 */
  static configure18PlusAsset(assetText: string | null): void {
    SourceHelp.plus18Asset = assetText;
    SourceHelp.plus18Set = null;
  }

  private static list18Plus(): Set<string> {
    if (SourceHelp.plus18Set !== null) {
      return SourceHelp.plus18Set;
    }
    const set: Set<string> = new Set<string>();
    const asset: string | null = SourceHelp.plus18Asset;
    if (asset !== null) {
      try {
        const lines: string[] = splitNotBlank(asset, '\n');
        for (let i: number = 0; i < lines.length; i++) {
          set.add(EncoderUtils.base64Decode(lines[i]));
        }
      } catch (err) {
        // 上游 catch (_: Exception) { return@lazy emptySet() }：读取/解码失败按空集
        set.clear();
      }
    }
    SourceHelp.plus18Set = set;
    return set;
  }

  private static toast(message: string): void {
    if (SourceHelp.toastHook !== null) {
      SourceHelp.toastHook(message);
    } else {
      Logger.warn(message);
    }
  }

  static async getSource(key: string | null, type?: number): Promise<BookSource | RssSource | null> {
    if (key === null) {
      return null;
    }
    if (type === undefined) {
      const readBook: BookSource | null = SourceHelp.readBookSourceProvider !== null
        ? SourceHelp.readBookSourceProvider() : null;
      if (readBook !== null && readBook.bookSourceUrl === key) {
        return readBook;
      }
      const audioPlay: BookSource | null = SourceHelp.audioPlaySourceProvider !== null
        ? SourceHelp.audioPlaySourceProvider() : null;
      if (audioPlay !== null && audioPlay.bookSourceUrl === key) {
        return audioPlay;
      }
      const book: BookSource | null = await AppModule.bookSourceDao.getBookSource(key);
      if (book !== null) {
        return book;
      }
      return await AppModule.rssSources.getByKey(key);
    }
    if (type === SourceType.book) {
      return await AppModule.bookSourceDao.getBookSource(key);
    }
    if (type === SourceType.rss) {
      return await AppModule.rssSources.getByKey(key);
    }
    return null;
  }

  static async deleteSource(key: string, type: number): Promise<void> {
    if (type === SourceType.book) {
      await SourceHelp.deleteBookSource(key);
    } else if (type === SourceType.rss) {
      await SourceHelp.deleteRssSource(key);
    }
  }

  static async deleteBookSourceParts(sources: BookSourcePart[]): Promise<void> {
    await AppDatabase.withTransaction(async (): Promise<void> => {
      for (let i: number = 0; i < sources.length; i++) {
        await SourceHelp.deleteBookSourceInternal(sources[i].bookSourceUrl);
      }
    });
    AppCacheManager.clearSourceVariables();
  }

  static async deleteBookSources(sources: BookSource[]): Promise<void> {
    await AppDatabase.withTransaction(async (): Promise<void> => {
      for (let i: number = 0; i < sources.length; i++) {
        await SourceHelp.deleteBookSourceInternal(sources[i].bookSourceUrl);
      }
    });
    AppCacheManager.clearSourceVariables();
  }

  private static async deleteBookSourceInternal(key: string): Promise<void> {
    await AppModule.bookSourceDao.deleteByKey(key);
    await AppModule.cache.deleteSourceVariables(key);
    SourceConfig.removeSource(key);
  }

  static async deleteBookSource(key: string): Promise<void> {
    await SourceHelp.deleteBookSourceInternal(key);
    AppCacheManager.clearSourceVariables();
  }

  static async deleteRssSources(sources: RssSource[]): Promise<void> {
    await AppDatabase.withTransaction(async (): Promise<void> => {
      for (let i: number = 0; i < sources.length; i++) {
        await SourceHelp.deleteRssSourceInternal(sources[i].sourceUrl);
      }
    });
    AppCacheManager.clearSourceVariables();
  }

  private static async deleteRssSourceInternal(key: string): Promise<void> {
    // 上游直接 appDb.rssSourceDao.delete(key)；本端 AppModule 未单列 rssSourceDao 槽位，走 RssRepository 的
    // DAO 级删源行端口（不能用 deleteByIds/deleteSources——它们委托本类，会回环）
    await AppModule.rssSources.deleteSourceRow(key);
    await AppModule.rssArticle.delete(key);
    await AppModule.cache.deleteSourceVariables(key);
  }

  static async deleteRssSource(key: string): Promise<void> {
    await SourceHelp.deleteRssSourceInternal(key);
    AppCacheManager.clearSourceVariables();
  }

  static async enableSource(key: string, type: number, enable: boolean): Promise<void> {
    if (type === SourceType.book) {
      await AppModule.bookSourceDao.enable(key, enable);
    } else if (type === SourceType.rss) {
      await AppModule.rssSources.setEnabled([key], enable);
    }
  }

  static async insertRssSource(rssSources: RssSource[]): Promise<void> {
    const blocked: RssSource[] = [];
    const allowed: RssSource[] = [];
    for (let i: number = 0; i < rssSources.length; i++) {
      if (SourceHelp.is18Plus(rssSources[i].sourceUrl)) {
        blocked.push(rssSources[i]);
      } else {
        allowed.push(rssSources[i]);
      }
    }
    for (let i: number = 0; i < blocked.length; i++) {
      SourceHelp.toast(blocked[i].sourceName + '是18+网址,禁止导入.');
    }
    if (allowed.length > 0) {
      await AppModule.rssSources.insertSources(allowed);
    }
  }

  static async insertBookSource(bookSources: BookSource[]): Promise<void> {
    const blocked: BookSource[] = [];
    const allowed: BookSource[] = [];
    for (let i: number = 0; i < bookSources.length; i++) {
      if (SourceHelp.is18Plus(bookSources[i].bookSourceUrl)) {
        blocked.push(bookSources[i]);
      } else {
        allowed.push(bookSources[i]);
      }
    }
    for (let i: number = 0; i < blocked.length; i++) {
      SourceHelp.toast(blocked[i].bookSourceName + '是18+网址,禁止导入.');
    }
    if (allowed.length > 0) {
      await AppModule.bookSourceDao.insert(allowed);
    }
    // 上游 Coroutine.async { adjustSortNumber() }：fire-and-forget，不等回调
    SourceHelp.adjustSortNumber().catch((err: Object) => {
      Logger.error('SourceHelp.adjustSortNumber failed: ' + String(err));
    });
  }

  private static is18Plus(url: string | null): boolean {
    const list: Set<string> = SourceHelp.list18Plus();
    if (list.size === 0) {
      return false;
    }
    if (url === null) {
      return false;
    }
    const baseUrl: string | null = getBaseUrl(url);
    if (baseUrl === null) {
      return false;
    }
    try {
      const parts: string[] = baseUrl.split(/\/\/|\./);
      if (parts.length <= 2) {
        return false;
      }
      const host: string = parts[parts.length - 2] + '.' + parts[parts.length - 1];
      return list.has(host);
    } catch (err) {
      return false;
    }
  }

  /** 调整排序序号：maxOrder > 99999 || minOrder < -99999 || hasDuplicateOrder 时全部重排为 0..n-1。 */
  static async adjustSortNumber(): Promise<void> {
    const maxOrder: number = await AppModule.bookSourceDao.maxOrder();
    const minOrder: number = await AppModule.bookSourceDao.minOrder();
    const duplicate: boolean = await AppModule.bookSourceDao.hasDuplicateOrder();
    if (maxOrder > 99999 || minOrder < -99999 || duplicate) {
      const sources: BookSourcePart[] = await AppModule.bookSourceDao.allPart();
      for (let index: number = 0; index < sources.length; index++) {
        sources[index].customOrder = index;
      }
      await AppModule.bookSourceDao.upOrderAll(sources);
    }
  }
}

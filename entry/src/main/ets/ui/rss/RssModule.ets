/**
 * RSS 模块的运行时装配（DI 门面）—— 上游靠 Koin/appDb 全局单例注入，本端用一个显式 holder 收口。
 *
 * 为什么不在 di/AppModule.ets 加 RSS 仓库：那里是别的域；本文件只 import W4 已落地的
 * data/dao + data/*Impl，首次访问时用 AppDatabase.getStore() 现场 new，不改任何别人的文件。
 *
 * 数据源就位情况（2026-11-21 W4 确认）：
 *  - RssSourceDaoImpl / RssArticleDaoImpl / RssReadRecordDaoImpl 已有；
 *  - RssStarDaoImpl 已由 W4 落地（2026-11-21），收藏页直接可用；stars 仍返回可空类型，
 *    装配失败时页面显示「收藏数据层未装配」而不是静默空列表。
 *
 * 装配时机：页面 aboutToAppear 调 RssModule.ensure()。AppDatabase 必须在 App 启动时已 init，
 * 否则 getStore() 会抛错 —— 这里不吞异常，直接抛给页面显示（避免「点了没反应」）。
 */
import { AppDatabase } from '../../data/AppDatabase';
import { RssSourceDao } from '../../data/dao/RssSourceDao';
import { RssArticleDao } from '../../data/dao/RssArticleDao';
import { RssReadRecordDao } from '../../data/dao/RssReadRecordDao';
import { RssSourceDaoImpl } from '../../data/RssSourceDaoImpl';
import { RssArticleDaoImpl } from '../../data/RssArticleDaoImpl';
import { RssReadRecordDaoImpl } from '../../data/RssReadRecordDaoImpl';
import { Rss } from '../../model/rss/Rss';
import { RssStarDao } from '../../data/dao/RssStarDao';
import { RssStarDaoImpl } from '../../data/RssStarDaoImpl';

export class RssModule {
  private static initialized: boolean = false;
  private static sourcesDao: RssSourceDao | null = null;
  private static articlesDao: RssArticleDao | null = null;
  private static recordsDao: RssReadRecordDao | null = null;
  private static starDao: RssStarDao | null = null;
  private static rssModel: Rss | null = null;

  /** 幂等装配；AppDatabase 未 init 时会抛错（由调用方 toast 显示） */
  static ensure(): void {
    if (RssModule.initialized) {
      return;
    }
    const store = AppDatabase.getStore();
    RssModule.sourcesDao = new RssSourceDaoImpl(store);
    RssModule.articlesDao = new RssArticleDaoImpl(store);
    RssModule.recordsDao = new RssReadRecordDaoImpl(store);
    RssModule.starDao = new RssStarDaoImpl(store);
    RssModule.rssModel = new Rss();
    RssModule.initialized = true;
  }

  static get sources(): RssSourceDao {
    RssModule.ensure();
    const dao: RssSourceDao | null = RssModule.sourcesDao;
    if (dao === null) {
      throw new Error('RssSourceDao 未装配');
    }
    return dao;
  }

  static get articles(): RssArticleDao {
    RssModule.ensure();
    const dao: RssArticleDao | null = RssModule.articlesDao;
    if (dao === null) {
      throw new Error('RssArticleDao 未装配');
    }
    return dao;
  }

  static get records(): RssReadRecordDao {
    RssModule.ensure();
    const dao: RssReadRecordDao | null = RssModule.recordsDao;
    if (dao === null) {
      throw new Error('RssReadRecordDao 未装配');
    }
    return dao;
  }

  /** 收藏 DAO：可能为 null（W4 尚未落地），调用方必须判空 */
  static get stars(): RssStarDao | null {
    return RssModule.starDao;
  }

  /** 共享的 Rss 实例（HttpFetcher 的并发上限与 host 熔断器都在实例上，不能每次 new） */
  static get rss(): Rss {
    RssModule.ensure();
    const model: Rss | null = RssModule.rssModel;
    if (model === null) {
      throw new Error('Rss 模型未装配');
    }
    return model;
  }
}